BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\MarketObservation.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\Instrument.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Persistence\CacheStore.ps1')
    $servicePath = Join-Path $PSScriptRoot '..\..\Private\Application\HistoricalSeriesService.ps1'
    if (Test-Path -LiteralPath $servicePath) { . $servicePath }
}

Describe 'Historical-series planning and normalization' {
    BeforeEach {
        $script:nowUtc = [DateTimeOffset]::Parse('2026-11-15T12:00:00Z')
        $script:historyStartUtc = $nowUtc.AddYears(-5)
        $script:source = New-DataSource -SourceId 'fixture-history' -Name 'Fixture History' `
            -CapabilityClass 'historical-market-data' -Attribution 'Offline fixture' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
            -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
        $script:sourceRegister = [pscustomobject]@{ sources = @($script:source) }
        $script:capability = [pscustomobject]@{
            InstrumentId = 'gold-etf'
            SourceId = $script:source.sourceId
            HistoryStartUtc = $script:historyStartUtc
            HistoryEndUtc = $script:nowUtc
            Intervals = @('1h', '1d')
        }
        $script:instrument = New-Instrument -InstrumentId 'gold-etf' -Symbol 'GLD' `
            -DisplayName 'Gold ETF (GLD)' -AssetClass commodity -QuoteCurrency USD `
            -IsProxy -ProxyFor 'gold-spot' -Unit 'USD/share' -SourceIds @('fixture-history')
        $script:request = Get-HistoricalRangeRequest -Capability $script:capability `
            -Range '1d' -Interval '1h' -AsOfUtc $script:nowUtc
        $script:observations = @(
            New-MarketObservation -InstrumentId 'gold-etf' -SourceId 'fixture-history' `
                -ObservedAtUtc $script:nowUtc.AddHours(-2) -RetrievedAtUtc $script:nowUtc `
                -Interval '1h' -Value 99.0 -Currency USD -Unit 'USD/share' -Freshness cached
            New-MarketObservation -InstrumentId 'gold-etf' -SourceId 'fixture-history' `
                -ObservedAtUtc $script:nowUtc -RetrievedAtUtc $script:nowUtc `
                -Interval '1h' -Value 101.0 -Currency USD -Unit 'USD/share' -Freshness cached
        )
    }

    It 'plans all common ranges without changing the requested interval' {
        $expectedStarts = @{
            '1d' = $nowUtc.AddDays(-1)
            '1w' = $nowUtc.AddDays(-7)
            '1m' = $nowUtc.AddMonths(-1)
            '3m' = $nowUtc.AddMonths(-3)
            '6m' = $nowUtc.AddMonths(-6)
            '1y' = $nowUtc.AddYears(-1)
            '5y' = $nowUtc.AddYears(-5)
        }

        foreach ($range in $expectedStarts.Keys) {
            $planned = Get-HistoricalRangeRequest -Capability $capability `
                -Range $range -Interval '1d' -AsOfUtc $nowUtc
            $planned.isSupported | Should -BeTrue
            $planned.startUtc | Should -Be $expectedStarts[$range]
            $planned.endUtc | Should -Be $nowUtc
            $planned.interval | Should -Be '1d'
        }
    }

    It 'validates custom bounds and reports unsupported dates or intervals without substituting them' {
        $customStart = $nowUtc.AddDays(-14)
        $customEnd = $nowUtc.AddDays(-2)
        $supported = Get-HistoricalRangeRequest -Capability $capability -Range Custom `
            -Interval '1h' -AsOfUtc $nowUtc -CustomStartUtc $customStart -CustomEndUtc $customEnd
        $supported.isSupported | Should -BeTrue
        $supported.startUtc | Should -Be $customStart
        $supported.interval | Should -Be '1h'

        $outsideHistory = Get-HistoricalRangeRequest -Capability $capability -Range Custom `
            -Interval '1h' -AsOfUtc $nowUtc -CustomStartUtc $historyStartUtc.AddDays(-1) `
            -CustomEndUtc $customEnd
        $outsideHistory.isSupported | Should -BeFalse
        $outsideHistory.reason | Should -Not -BeNullOrEmpty
        $outsideHistory.startUtc | Should -Be $historyStartUtc.AddDays(-1)

        $unsupportedInterval = Get-HistoricalRangeRequest -Capability $capability `
            -Range '1d' -Interval '5m' -AsOfUtc $nowUtc
        $unsupportedInterval.isSupported | Should -BeFalse
        $unsupportedInterval.interval | Should -Be '5m'
        $unsupportedInterval.reason | Should -Not -BeNullOrEmpty
    }

    It 'preserves gaps, source timestamps, and proxy identity instead of interpolating or relabeling' {
        $series = New-HistoricalSeries -Instrument $instrument -Source $source `
            -SourceRegister $sourceRegister -Request $request -Observations $observations `
            -NowUtc $nowUtc

        $series.status | Should -Be 'partial'
        $series.observations.Count | Should -Be 2
        $series.gaps.Count | Should -Be 1
        $series.gaps[0].missingIntervals | Should -Be 1
        $series.isProxy | Should -BeTrue
        $series.proxyFor | Should -Be 'gold-spot'
        $series.symbol | Should -Be 'GLD'
        $series.displayName | Should -Be 'Gold ETF (GLD)'
        $series.quoteCurrency | Should -Be 'USD'
        $series.observations[0].observedAtUtc | Should -Be $nowUtc.AddHours(-2)
    }

    It 'carries reviewed upstream attribution into the displayed series' {
        $upstreamSource = New-DataSource -SourceId 'ecb-reference-rates' `
            -Name 'European Central Bank' -CapabilityClass 'reference-fx' `
            -Attribution 'ECB statistics' -QuotaPolicy 'Public reference rates' `
            -TermsReviewStatus reviewed -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
            -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
        $request.upstreamSourceIds = @('ecb-reference-rates')
        $register = [pscustomobject]@{ sources = @($source, $upstreamSource) }

        $series = New-HistoricalSeries -Instrument $instrument -Source $source `
            -SourceRegister $register -Request $request -Observations $observations `
            -NowUtc $nowUtc

        $series.status | Should -Be 'partial'
        $series.upstreamSourceIds | Should -Contain 'ecb-reference-rates'
        $series.upstreamSourceNames | Should -Contain 'European Central Bank'
        $series.attribution | Should -Be 'Offline fixture; ECB statistics'
    }

    It 'does not return observations when the source is unapproved for display or persistence' {
        $deniedSource = New-DataSource -SourceId 'fixture-history' -Name 'Fixture History' `
            -CapabilityClass 'historical-market-data' -Attribution 'Offline fixture' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus unreviewed
        $deniedRegister = [pscustomobject]@{ sources = @($deniedSource) }

        $series = New-HistoricalSeries -Instrument $instrument -Source $deniedSource `
            -SourceRegister $deniedRegister -Request $request -Observations $observations `
            -NowUtc $nowUtc

        $series.status | Should -Be 'unavailable'
        $series.observations | Should -BeNullOrEmpty
        $series.reason | Should -Match 'rights'
    }

    It 'reuses eligible cached history without invoking the provider fetch callback' {
        $store = New-CacheStore -Directory (Join-Path $TestDrive 'historical-cache')
        $cacheKey = Get-HistoricalSeriesCacheKey -SourceId $source.sourceId `
            -InstrumentId $instrument.instrumentId -Interval $request.interval `
            -RangeStartUtc $request.startUtc -RangeEndUtc $request.endUtc
        $payload = @{ observations = $observations }
        Set-CacheRecord -Store $store -CacheKey $cacheKey -Source $source -Payload $payload `
            -FetchedAtUtc $nowUtc -SourceTimestampUtc $nowUtc `
            -ExpiresAtUtc $nowUtc.AddHours(1) -PayloadVersion '1'
        $script:fetchCount = 0
        $fetch = { param($ignoredRequest) $script:fetchCount++; @() }.GetNewClosure()

        $series = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister -Request $request `
            -Fetch $fetch -NowUtc $nowUtc

        $script:fetchCount | Should -Be 0
        $series.status | Should -Be 'partial'
        $series.freshness | Should -Be 'cached'
        $series.observations.Count | Should -Be 2
        $series.fetchedAtUtc | Should -Be $nowUtc
        $series.reason | Should -Match 'last updated 2026-11-15 12:00 UTC'
    }

    It 'caches delayed daily rates for 24 hours and reuses them without another fetch' {
        $store = New-CacheStore -Directory (Join-Path $TestDrive 'delayed-history-cache')
        $dailyRequest = Get-HistoricalRangeRequest -Capability $capability `
            -Range '1w' -Interval '1d' -AsOfUtc $nowUtc
        $dailyObservations = @(
            New-MarketObservation -InstrumentId 'gold-etf' -SourceId 'fixture-history' `
                -ObservedAtUtc $nowUtc.AddDays(-1) -RetrievedAtUtc $nowUtc `
                -Interval '1d' -Value 99.0 -Currency USD -Unit 'USD/share' -Freshness delayed
            New-MarketObservation -InstrumentId 'gold-etf' -SourceId 'fixture-history' `
                -ObservedAtUtc $nowUtc -RetrievedAtUtc $nowUtc `
                -Interval '1d' -Value 101.0 -Currency USD -Unit 'USD/share' -Freshness delayed
        )
        $dailyFetchState = [pscustomobject]@{ Count = 0 }
        $fetchDailyRates = {
            param($ignoredRequest)
            $dailyFetchState.Count++
            $dailyObservations
        }.GetNewClosure()

        $series = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister -Request $dailyRequest `
            -Fetch $fetchDailyRates -NowUtc $nowUtc `
            -CacheTtl ([TimeSpan]::FromHours(24))

        $series.status | Should -Be 'delayed'
        $series.freshness | Should -Be 'delayed'
        $dailyFetchState.Count | Should -Be 1
        $cacheKey = Get-HistoricalSeriesCacheKey -SourceId $source.sourceId `
            -InstrumentId $instrument.instrumentId -Interval $dailyRequest.interval `
            -RangeStartUtc $dailyRequest.startUtc -RangeEndUtc $dailyRequest.endUtc
        $cache = Get-CacheRecord -Store $store -CacheKey $cacheKey -Source $source `
            -NowUtc $nowUtc.AddHours(1)
        $cache.status | Should -Be 'cached'
        $cache.expiresAtUtc | Should -Be $nowUtc.AddHours(24)

        $cachedSeries = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister -Request $dailyRequest `
            -Fetch $fetchDailyRates -NowUtc $nowUtc.AddHours(1) `
            -CacheTtl ([TimeSpan]::FromHours(24))
        $cachedSeries.freshness | Should -Be 'cached'
        $dailyFetchState.Count | Should -Be 1
    }

    It 'keeps expired cached history visible when refresh returns no observations' {
        $store = New-CacheStore -Directory (Join-Path $TestDrive 'historical-stale-cache')
        $cacheKey = Get-HistoricalSeriesCacheKey -SourceId $source.sourceId `
            -InstrumentId $instrument.instrumentId -Interval $request.interval `
            -RangeStartUtc $request.startUtc -RangeEndUtc $request.endUtc
        $fetchedAtUtc = $nowUtc.AddHours(-2)
        Set-CacheRecord -Store $store -CacheKey $cacheKey -Source $source `
            -Payload @{ observations = $observations } -FetchedAtUtc $fetchedAtUtc `
            -SourceTimestampUtc $fetchedAtUtc -ExpiresAtUtc $nowUtc.AddHours(-1) `
            -PayloadVersion '1'
        $fetch = { param($ignoredRequest) @() }

        $series = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister -Request $request `
            -Fetch $fetch -NowUtc $nowUtc

        $series.status | Should -Be 'partial'
        $series.freshness | Should -Be 'cached'
        $series.observations.Count | Should -Be 2
        $series.fetchedAtUtc | Should -Be $fetchedAtUtc
        $series.reason | Should -Match 'Refresh unavailable; showing cached history'

        $failingFetch = { param($ignoredRequest) throw 'fixture provider timeout' }
        $failedRefreshSeries = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister -Request $request `
            -Fetch $failingFetch -NowUtc $nowUtc
        $failedRefreshSeries.status | Should -Be 'partial'
        $failedRefreshSeries.freshness | Should -Be 'cached'
        $failedRefreshSeries.reason | Should -Match 'Refresh failed; showing cached history'
        $failedRefreshSeries.reason | Should -Not -Match 'fixture provider timeout'
    }
}
