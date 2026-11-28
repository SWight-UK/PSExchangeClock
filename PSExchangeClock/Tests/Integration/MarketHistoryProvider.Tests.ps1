BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\MarketObservation.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\Instrument.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Persistence\CacheStore.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Providers\ProviderAdapter.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\HistoricalSeriesService.ps1')
    $providerPath = Join-Path $PSScriptRoot '..\..\Private\Providers\MarketHistoryProvider.ps1'
    if (Test-Path -LiteralPath $providerPath) { . $providerPath }
    $script:frankfurterFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\Frankfurter-ECB-History.json'
    ) -Raw | ConvertFrom-Json
    $script:frankfurterCoverageFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\Frankfurter-ECB-Coverage.json'
    ) -Raw | ConvertFrom-Json

    function New-TestHistoricalTransport {
        param([pscustomobject]$State)
        $capturedState = $State
        {
            param($Uri, $TimeoutSeconds, $CancellationToken)
            $capturedState.Calls++
            $capturedState.Uri = [uri]$Uri
            $capturedState.Payload
        }.GetNewClosure()
    }

    function New-TestFetchCounter {
        param([pscustomobject]$State)
        $capturedState = $State
        {
            param($ignoredRequest)
            $capturedState.Calls++
        }.GetNewClosure()
    }
}

Describe 'Frankfurter ECB historical FX adapter' {
    BeforeEach {
        $script:nowUtc = [DateTimeOffset]::Parse('2026-11-15T18:00:00Z')
        $script:authorizedSources = @(
            New-DataSource -SourceId 'frankfurter' -Name 'Frankfurter' `
                -CapabilityClass 'reference-fx' `
                    -Attribution 'Frankfurter API' `
                -QuotaPolicy 'Unverified; local request throttling required' `
                -TermsReviewStatus reviewed -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
                -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
            New-DataSource -SourceId 'ecb-reference-rates' -Name 'European Central Bank' `
                -CapabilityClass 'reference-fx' -Attribution 'ECB statistics' `
                -QuotaPolicy 'Not applicable to ECB; Frankfurter API limits unverified' `
                -TermsReviewStatus reviewed -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
                -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
        )
        $script:instrument = New-Instrument -InstrumentId 'eur-usd' -Symbol 'EUR/USD' `
            -ProviderSymbol 'EUR/USD' -DisplayName 'Euro / US Dollar' -AssetClass forex `
            -QuoteCurrency USD -Unit 'USD per EUR' `
            -SourceIds @('frankfurter')
        $script:request = [pscustomobject]@{
            range = '1w'
            startUtc = [DateTimeOffset]::Parse('2026-11-09T00:00:00Z')
            endUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
            interval = '1d'
            sourceId = 'frankfurter'
            upstreamSourceIds = @('ecb-reference-rates')
            isSupported = $true
            reason = $null
        }
        $script:capability = [pscustomobject]@{
            InstrumentId = 'eur-usd'
            SourceId = 'frankfurter'
            UpstreamSourceIds = @('ecb-reference-rates')
            ProviderKey = 'ECB'
            BaseCurrency = 'EUR'
            QuoteCurrency = 'USD'
            Intervals = @('1d')
            HistoryStartUtc = [DateTimeOffset]::Parse('1999-01-04T00:00:00Z')
            HistoryEndUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
            IsSupported = $true
            Reason = $null
        }
        $script:transportState = [pscustomobject]@{
            Calls = 0
            Uri = $null
            Payload = $script:frankfurterFixture
        }
        $script:transport = New-TestHistoricalTransport -State $script:transportState
    }

    It 'requests a single explicit ECB EUR-base pair and normalizes date-only delayed observations' {
        $result = Get-FrankfurterHistoricalRates -Instrument $instrument `
            -Request $request -Capability $capability -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
            -Transport $transport

        $transportState.Calls | Should -Be 1
        $transportState.Uri.AbsolutePath | Should -Be '/v2/rates'
        $transportState.Uri.Query | Should -Match 'base=EUR'
        $transportState.Uri.Query | Should -Match 'quotes=USD'
        $transportState.Uri.Query | Should -Match 'providers=ECB'
        $result.sourceId | Should -Be 'frankfurter'
        $result.freshness | Should -Be 'delayed'
        $result.records.Count | Should -Be 3
        $result.records[0].instrumentId | Should -Be 'eur-usd'
        $result.records[0].sourceId | Should -Be 'frankfurter'
        $result.records[0].interval | Should -Be '1d'
        $result.records[0].value | Should -Be ([decimal]::Parse(
                '1.155',
                [System.Globalization.CultureInfo]::InvariantCulture
            ))
        $result.records[0].currency | Should -Be 'USD'
        $result.records[0].unit | Should -Be 'USD per EUR'
        $result.records[0].freshness | Should -Be 'delayed'
        $result.records[0].observedAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-09T00:00:00Z'))
        $result.records[0].timestampPrecision | Should -Be 'date'
        $result.warnings | Should -Contain 'ECB observations are date-only; UTC midnight is a date anchor, not a publication time.'

        $series = New-HistoricalSeries -Instrument $instrument `
            -Source $authorizedSources[0] `
            -SourceRegister ([pscustomobject]@{ sources = $authorizedSources }) `
            -Request $request -Observations $result.records -NowUtc $nowUtc
        $series.status | Should -Be 'delayed'
        $series.freshness | Should -Be 'delayed'
        $series.observations.Count | Should -Be 3
        $series.attribution | Should -Be 'Frankfurter API; ECB statistics'
        $series.upstreamSourceNames | Should -Contain 'European Central Bank'
    }

    It 'discovers pair-specific date coverage before enabling a history range' {
        $coverageState = [pscustomobject]@{
            Calls = 0
            Uri = $null
            Payload = $script:frankfurterCoverageFixture
        }
        $coverageTransport = New-TestHistoricalTransport -State $coverageState
        $coverage = Get-FrankfurterHistoricalCoverage -Instrument $instrument `
            -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
            -Transport $coverageTransport

        $coverageState.Calls | Should -Be 1
        $coverageState.Uri.AbsolutePath | Should -Be '/v2/coverage'
        $coverageState.Uri.Query | Should -Match 'base=EUR'
        $coverageState.Uri.Query | Should -Match 'quotes=USD'
        $coverageState.Uri.Query | Should -Match 'providers=ECB'
        $coverage.InstrumentId | Should -Be 'eur-usd'
        $coverage.UpstreamSourceIds | Should -Contain 'ecb-reference-rates'
        $coverage.Intervals | Should -Contain '1d'
        $coverage.HistoryStartUtc | Should -Be ([DateTimeOffset]::Parse('1999-01-04T00:00:00Z'))
        $coverage.HistoryEndUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z'))

        $planned = Get-HistoricalRangeRequest -Capability $coverage `
            -Range '1w' -Interval '1d' -AsOfUtc $coverage.HistoryEndUtc
        $planned.isSupported | Should -BeTrue
        $planned.sourceId | Should -Be 'frankfurter'
        $planned.upstreamSourceIds | Should -Contain 'ecb-reference-rates'
    }

    It 'reports no queryable history without inventing coverage bounds' {
        $emptyCoverage = [pscustomobject]@{
            base = 'EUR'
            quotes = @('USD')
            providers = @('ECB')
            start_date = $null
            end_date = $null
        }
        $emptyState = [pscustomobject]@{
            Calls = 0
            Uri = $null
            Payload = $emptyCoverage
        }
        $coverage = Get-FrankfurterHistoricalCoverage -Instrument $instrument `
            -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
            -Transport (New-TestHistoricalTransport -State $emptyState)

        $coverage.IsSupported | Should -BeFalse
        $coverage.HistoryStartUtc | Should -BeNullOrEmpty
        $coverage.HistoryEndUtc | Should -BeNullOrEmpty
        $coverage.Reason | Should -Match 'no queryable history'
        $unsupportedRange = Get-HistoricalRangeRequest -Capability $coverage `
            -Range '1w' -Interval '1d' -AsOfUtc $nowUtc
        $unsupportedRange.isSupported | Should -BeFalse
        $unsupportedRange.reason | Should -Match 'no queryable history'
    }

    It 'does not call the transport unless both the API and underlying-data rights allow display and persistence' {
        $unapprovedSources = @(
            $authorizedSources[0]
            New-DataSource -SourceId 'ecb-reference-rates' -Name 'European Central Bank' `
                -CapabilityClass 'reference-fx' -Attribution 'European Central Bank' `
                -QuotaPolicy 'Review required' -TermsReviewStatus unreviewed
        )

        {
            Get-FrankfurterHistoricalRates -Instrument $instrument -Request $request `
                -Capability $capability -Sources $unapprovedSources -RetrievedAtUtc $nowUtc -Transport $transport
        } | Should -Throw '*rights*'
        $transportState.Calls | Should -Be 0
    }

    It 'does not query pair coverage while either source remains unapproved' {
        $unapprovedSources = @(
            $authorizedSources[0]
            New-DataSource -SourceId 'ecb-reference-rates' -Name 'European Central Bank' `
                -CapabilityClass 'reference-fx' -Attribution 'European Central Bank' `
                -QuotaPolicy 'Review required' -TermsReviewStatus unreviewed
        )

        {
            Get-FrankfurterHistoricalCoverage -Instrument $instrument `
                -Sources $unapprovedSources -RetrievedAtUtc $nowUtc -Transport $transport
        } | Should -Throw '*rights*'
        $transportState.Calls | Should -Be 0
    }

    It 'keeps live acquisition blocked by the repository source register' {
        $sourceRegister = Import-SourceRightsRegister -Path (
            Join-Path $PSScriptRoot '..\..\Data\data-source-register.json'
        )
        $frankfurter = @($sourceRegister.sources | Where-Object sourceId -eq 'frankfurter')
        $ecb = @($sourceRegister.sources | Where-Object sourceId -eq 'ecb-reference-rates')

        $frankfurter.Count | Should -Be 1
        (Get-SourcePolicyDecision -Sources $frankfurter -SourceId 'frankfurter' -Use display).allowed |
            Should -BeFalse
        $ecb.Count | Should -Be 1
        foreach ($use in @('display', 'cache', 'retention', 'commercialUse', 'redistribution')) {
            (Get-SourcePolicyDecision -Sources $ecb -SourceId 'ecb-reference-rates' -Use $use).allowed |
                Should -BeTrue
        }

        {
            Get-FrankfurterHistoricalRates -Instrument $instrument -Request $request `
                -Capability $capability -Sources $sourceRegister.sources -RetrievedAtUtc $nowUtc -Transport $transport
        } | Should -Throw '*rights*'
        $transportState.Calls | Should -Be 0
    }

    It 'does not display cached observations if the upstream data source loses its rights' {
        $observations = @(
            New-MarketObservation -InstrumentId 'eur-usd' -SourceId 'frankfurter' `
                -ObservedAtUtc $request.startUtc -RetrievedAtUtc $nowUtc `
                -Interval '1d' -Value ([decimal]::Parse('1.155')) `
                -Currency USD -Unit 'USD per EUR' -Freshness delayed
        )
        Add-Member -InputObject $observations[0] -NotePropertyName upstreamSourceId `
            -NotePropertyValue 'ecb-reference-rates'
        $unapprovedSources = @(
            $authorizedSources[0]
            New-DataSource -SourceId 'ecb-reference-rates' -Name 'European Central Bank' `
                -CapabilityClass 'reference-fx' -Attribution 'European Central Bank' `
                -QuotaPolicy 'Review required' -TermsReviewStatus unreviewed
        )

        $series = New-HistoricalSeries -Instrument $instrument -Source $authorizedSources[0] `
            -SourceRegister ([pscustomobject]@{ sources = $unapprovedSources }) `
            -Request $request -Observations $observations -NowUtc $nowUtc

        $series.status | Should -Be 'unavailable'
        $series.observations | Should -BeNullOrEmpty
        $series.reason | Should -Match 'ecb-reference-rates'
    }

    It 'blocks cache reads and fetch callbacks while an upstream provider is unapproved' {
        $unapprovedSources = @(
            $authorizedSources[0]
            New-DataSource -SourceId 'ecb-reference-rates' -Name 'European Central Bank' `
                -CapabilityClass 'reference-fx' -Attribution 'European Central Bank' `
                -QuotaPolicy 'Review required' -TermsReviewStatus unreviewed
        )
        $sourceRegister = [pscustomobject]@{ sources = $unapprovedSources }
        $capability = [pscustomobject]@{
            SourceId = 'frankfurter'
            UpstreamSourceIds = @('ecb-reference-rates')
            HistoryStartUtc = [DateTimeOffset]::Parse('2026-11-09T00:00:00Z')
            HistoryEndUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
            Intervals = @('1d')
        }
        $store = New-CacheStore -Directory (Join-Path $TestDrive 'upstream-rights-cache')
        $fetchState = [pscustomobject]@{ Calls = 0 }
        $fetch = New-TestFetchCounter -State $fetchState

        $series = Get-HistoricalSeries -Store $store -Instrument $instrument `
            -Capability $capability -SourceRegister $sourceRegister `
            -Request $request -Fetch $fetch -NowUtc $nowUtc

        $fetchState.Calls | Should -Be 0
        $series.status | Should -Be 'unavailable'
        $series.observations | Should -BeNullOrEmpty
    }

    It 'rejects non-EUR base pairs and unsupported intervals before requesting data' {
        $unsupportedInstrument = New-Instrument -InstrumentId 'usd-jpy' -Symbol 'USD/JPY' `
            -ProviderSymbol 'USD/JPY' -DisplayName 'US Dollar / Japanese Yen' `
            -AssetClass forex -QuoteCurrency JPY -Unit 'JPY per USD' -SourceIds @('frankfurter')
        {
            Get-FrankfurterHistoricalRates -Instrument $unsupportedInstrument `
                -Request $request -Capability $capability -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
                -Transport $transport
        } | Should -Throw '*EUR-base*'

        $unsupportedRequest = $request.PSObject.Copy()
        $unsupportedRequest.interval = '1h'
        {
            Get-FrankfurterHistoricalRates -Instrument $instrument `
                -Request $unsupportedRequest -Capability $capability -Sources $authorizedSources `
                -RetrievedAtUtc $nowUtc -Transport $transport
        } | Should -Throw '*daily*'
        $transportState.Calls | Should -Be 0
    }

    It 'rejects malformed, out-of-range, duplicate, or non-positive rate records' {
        $invalidFixtures = @(
            [pscustomobject]@{ Rows = @([pscustomobject]@{ date = '2026-11-09'; base = 'EUR'; quote = 'USD'; rate = 0 }) }
            [pscustomobject]@{ Rows = @([pscustomobject]@{ date = '2026-11-09'; base = 'EUR'; quote = 'GBP'; rate = 0.86 }) }
            [pscustomobject]@{
                Rows = @(
                    [pscustomobject]@{ date = '2026-11-09'; base = 'EUR'; quote = 'USD'; rate = 1.15 }
                    [pscustomobject]@{ date = '2026-11-09'; base = 'EUR'; quote = 'USD'; rate = 1.16 }
                )
            }
            [pscustomobject]@{ Rows = @([pscustomobject]@{ date = '2026-11-08'; base = 'EUR'; quote = 'USD'; rate = 1.15 }) }
            [pscustomobject]@{ Rows = @([pscustomobject]@{ date = 'not-a-date'; base = 'EUR'; quote = 'USD'; rate = 1.15 }) }
            [pscustomobject]@{ Rows = @([pscustomobject]@{ date = '2026-11-09'; base = 'EUR'; quote = 'USD' }) }
        )

        for ($invalidIndex = 0; $invalidIndex -lt $invalidFixtures.Count; $invalidIndex++) {
            $invalidFixture = $invalidFixtures[$invalidIndex].Rows
            $invalidTransportState = [pscustomobject]@{
                Calls = 0
                Uri = $null
                Payload = $invalidFixture
            }
            $invalidTransport = New-TestHistoricalTransport -State $invalidTransportState
            {
                Get-FrankfurterHistoricalRates -Instrument $instrument -Request $request `
                    -Capability $capability -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
                    -Transport $invalidTransport
            } | Should -Throw -Because "invalid fixture $invalidIndex must be rejected"
        }
    }

    It 'returns an explicit no-data result without inventing observations' {
        $emptyTransport = {
            param($Uri, $TimeoutSeconds, $CancellationToken)
            @()
        }

        $result = Get-FrankfurterHistoricalRates -Instrument $instrument `
            -Request $request -Capability $capability -Sources $authorizedSources -RetrievedAtUtc $nowUtc `
            -Transport $emptyTransport

        $result.freshness | Should -Be 'unavailable'
        $result.records | Should -BeNullOrEmpty
        $result.emptyResultReason | Should -Be 'no-data'
    }
}

Describe 'FRED historical series adapter' {
    BeforeEach {
        $script:nowUtc = [DateTimeOffset]::Parse('2026-11-15T18:00:00Z')
        $script:fredSources = @(
            New-DataSource -SourceId 'fred' -Name 'FRED' -CapabilityClass 'reference-fx' `
                -Attribution 'Federal Reserve Bank of St. Louis' -QuotaPolicy 'Free API key' `
                -TermsReviewStatus reviewed -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
                -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
        )
        $script:fredInstrument = New-Instrument -InstrumentId 'fred-sp500' -Symbol 'SP500' `
            -ProviderSymbol 'SP500' -DisplayName 'S&P 500' -AssetClass index -Unit 'Index' `
            -SourceIds @('fred')
        $script:fredState = [pscustomobject]@{ Calls = 0; Uris = [System.Collections.Generic.List[string]]::new() }
        $capturedState = $script:fredState
        $script:fredTransport = {
            param($Uri, $TimeoutSeconds, $CancellationToken)
            $capturedState.Calls++
            $capturedState.Uris.Add([string]$Uri)
            if ([string]$Uri -match '/series/observations\?') {
                [pscustomobject]@{ observations = @(
                        [pscustomobject]@{ date = '2026-11-12'; value = '6010.5' }
                        [pscustomobject]@{ date = '2026-11-11'; value = '.' }
                        [pscustomobject]@{ date = '2026-11-10'; value = '5990.25' }
                    ) }
            }
            else {
                [pscustomobject]@{ seriess = @([pscustomobject]@{
                            id = 'SP500'; observation_start = '2016-11-14'; observation_end = '2026-11-13' }) }
            }
        }.GetNewClosure()
    }

    It 'reports FRED history as unsupported without calling the API when no key is set' {
        $capability = Get-FredHistoricalCoverage -Instrument $fredInstrument -Sources $fredSources `
            -ApiKey $null -RetrievedAtUtc $nowUtc -Transport $fredTransport

        $capability.IsSupported | Should -BeFalse
        $capability.Reason | Should -Match 'FRED API key'
        $fredState.Calls | Should -Be 0
    }

    It 'reads series coverage and returns ordered daily observations, skipping missing-value markers' {
        $capability = Get-FredHistoricalCoverage -Instrument $fredInstrument -Sources $fredSources `
            -ApiKey 'abc123' -RetrievedAtUtc $nowUtc -Transport $fredTransport
        $capability.IsSupported | Should -BeTrue
        $capability.HistoryStartUtc.UtcDateTime | Should -Be ([DateTime]'2016-11-14')

        $request = [pscustomobject]@{
            isSupported = $true
            startUtc = [DateTimeOffset]::Parse('2026-11-08T00:00:00Z')
            endUtc = [DateTimeOffset]::Parse('2026-11-13T00:00:00Z')
        }
        $result = Get-FredHistoricalRates -Instrument $fredInstrument -Request $request `
            -Capability $capability -Sources $fredSources -ApiKey 'abc123' `
            -RetrievedAtUtc $nowUtc -Transport $fredTransport

        @($result.records).Count | Should -Be 2
        $result.records[0].value | Should -Be 5990.25
        $result.records[1].value | Should -Be 6010.5
        $result.records[0].sourceId | Should -Be 'fred'
        $fredState.Uris[1] | Should -Match 'observation_start=2026-11-08&observation_end=2026-11-13'
        $fredState.Uris[1] | Should -Match 'file_type=json'
    }

    It 'redacts the API key from request failures' {
        $failingTransport = { param($Uri) throw "404 for $Uri" }
        { Get-FredHistoricalCoverage -Instrument $fredInstrument -Sources $fredSources `
                -ApiKey 'secret-key-1' -RetrievedAtUtc $nowUtc -Transport $failingTransport } |
            Should -Throw -ExpectedMessage '*api_key=`[redacted`]*'
        try {
            Get-FredHistoricalCoverage -Instrument $fredInstrument -Sources $fredSources `
                -ApiKey 'secret-key-1' -RetrievedAtUtc $nowUtc -Transport $failingTransport
        }
        catch { $_.Exception.Message | Should -Not -Match 'secret-key-1' }
    }

    It 'blocks FRED calls when the source is not approved for display and persistence' {
        $unapproved = @(New-DataSource -SourceId 'fred' -Name 'FRED' -CapabilityClass 'reference-fx' `
                -Attribution 'FRED' -QuotaPolicy 'Free API key' -TermsReviewStatus unreviewed `
                -ApprovedUses @{ Display = $false; Cache = $false; Retention = $false })
        { Get-FredHistoricalCoverage -Instrument $fredInstrument -Sources $unapproved `
                -ApiKey 'abc123' -RetrievedAtUtc $nowUtc -Transport $fredTransport } | Should -Throw
        $fredState.Calls | Should -Be 0
    }
}
