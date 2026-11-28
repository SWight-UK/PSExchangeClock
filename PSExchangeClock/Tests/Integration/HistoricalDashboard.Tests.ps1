BeforeAll {
    foreach ($path in @(
            '..\..\Private\Domain\SourcePolicy.ps1'
            '..\..\Private\Domain\Instrument.ps1'
            '..\..\Private\Domain\MarketObservation.ps1'
            '..\..\Private\Domain\SourceStatus.ps1'
            '..\..\Private\Persistence\CacheStore.ps1'
            '..\..\Private\Providers\ProviderAdapter.ps1'
            '..\..\Private\Providers\MarketHistoryProvider.ps1'
            '..\..\Private\Application\HistoricalSeriesService.ps1'
            '..\..\Private\Application\RefreshCoordinator.ps1'
            '..\..\Private\Application\Diagnostics.ps1'
            '..\..\Private\Application\HistoricalDashboard.ps1'
        )) {
        . (Join-Path $PSScriptRoot $path)
    }

    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:sourceRegister = Import-SourceRightsRegister -Path (
        Join-Path $moduleRoot 'Data\data-source-register.json'
    )
    $script:instrument = New-HistoricalDashboardInstrument
    $script:coverageFirstFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-Coverage-First.csv'
    ) -Raw
    $script:coverageLastFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-Coverage-Last.csv'
    ) -Raw
    $script:historyFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-History.csv'
    ) -Raw

    function New-HistoricalDashboardTransport {
        param([pscustomobject]$State)

        $capturedState = $State
        {
            param($Uri, $TimeoutSeconds, $CancellationToken)
            $capturedState.Calls++
            $capturedState.Uris.Add([uri]$Uri)
            if ($capturedState.Calls -gt $capturedState.Payloads.Count) {
                throw 'Fixture transport has no response for this request.'
            }
            $capturedState.Payloads[$capturedState.Calls - 1]
        }.GetNewClosure()
    }

    function New-HistoricalDashboardTransportState {
        param([string[]]$Payloads)

        [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = $Payloads
        }
    }
}

Describe 'Dashboard historical refresh orchestration' {
    It 'loads and caches only approved ECB history through the fixture transport' {
        $nowUtc = [DateTimeOffset]::Parse('2026-11-15T21:00:00Z')
        $cacheDirectory = Join-Path $TestDrive 'historical-dashboard-cache'
        $transportState = New-HistoricalDashboardTransportState -Payloads @(
            $coverageFirstFixture
            $coverageLastFixture
            $historyFixture
        )
        $series = Invoke-HistoricalDashboardRefresh -Instrument $instrument `
            -SourceRegister $sourceRegister -CacheDirectory $cacheDirectory `
            -Range '1w' -NowUtc $nowUtc `
            -Transport (New-HistoricalDashboardTransport -State $transportState)

        $series.sourceId | Should -Be 'ecb-reference-rates'
        $series.sourceName | Should -Be 'European Central Bank'
        $series.attribution | Should -Be 'ECB statistics'
        $series.status | Should -Be 'delayed'
        $series.observations.Count | Should -Be 3
        $series.startUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-06T00:00:00Z'))
        $series.endUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z'))
        $transportState.Calls | Should -Be 3
        $transportState.Uris[2].Query | Should -Match 'startPeriod=2026-11-06'
        $transportState.Uris[2].Query | Should -Match 'endPeriod=2026-11-13'

        $cachedTransport = New-HistoricalDashboardTransportState -Payloads @(
            $coverageFirstFixture
            $coverageLastFixture
        )
        $cachedSeries = Invoke-HistoricalDashboardRefresh -Instrument $instrument `
            -SourceRegister $sourceRegister -CacheDirectory $cacheDirectory `
            -Range '1w' -NowUtc $nowUtc.AddHours(1) `
            -Transport (New-HistoricalDashboardTransport -State $cachedTransport)

        $cachedSeries.freshness | Should -Be 'cached'
        $cachedSeries.observations.Count | Should -Be 3
        $cachedTransport.Calls | Should -Be 2
    }

    It 'applies a user-selected custom date range exactly' {
        $transportState = New-HistoricalDashboardTransportState -Payloads @(
            $coverageFirstFixture
            $coverageLastFixture
            $historyFixture
        )
        $series = Invoke-HistoricalDashboardRefresh -Instrument $instrument `
            -SourceRegister $sourceRegister `
            -CacheDirectory (Join-Path $TestDrive 'custom-history-cache') `
            -Range custom -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z')) `
            -CustomStartUtc ([DateTimeOffset]::Parse('2026-11-09T00:00:00Z')) `
            -CustomEndUtc ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z')) `
            -Transport (New-HistoricalDashboardTransport -State $transportState)

        $series.range | Should -Be 'custom'
        $series.startUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-09T00:00:00Z'))
        $series.endUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z'))
        $series.observations.Count | Should -Be 3
        $transportState.Uris[2].Query | Should -Match 'startPeriod=2026-11-09'
        $transportState.Uris[2].Query | Should -Match 'endPeriod=2026-11-13'
    }

    It 'discloses out-of-coverage custom dates without requesting rate data' {
        $transportState = New-HistoricalDashboardTransportState -Payloads @(
            $coverageFirstFixture
            $coverageLastFixture
        )
        $series = Invoke-HistoricalDashboardRefresh -Instrument $instrument `
            -SourceRegister $sourceRegister `
            -CacheDirectory (Join-Path $TestDrive 'unsupported-history-cache') `
            -Range custom -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z')) `
            -CustomStartUtc ([DateTimeOffset]::Parse('1998-12-30T00:00:00Z')) `
            -CustomEndUtc ([DateTimeOffset]::Parse('1999-01-05T23:59:59Z')) `
            -Transport (New-HistoricalDashboardTransport -State $transportState)

        $series.status | Should -Be 'unavailable'
        $series.reason | Should -Match 'outside the verified history bounds'
        $transportState.Calls | Should -Be 2
    }

    It 'blocks history before transport when ECB display rights are not approved' {
        $original = $sourceRegister.sources | Where-Object sourceId -eq 'ecb-reference-rates'
        $deniedSource = New-DataSource -SourceId $original.sourceId -Name $original.name `
            -CapabilityClass $original.capabilityClass -Attribution $original.attribution `
            -QuotaPolicy $original.quotaPolicy -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc $original.termsReviewedAtUtc `
            -ApprovedUses @{ Display = $false; Cache = $true; Retention = $true }
        $deniedRegister = [pscustomobject]@{
            schemaVersion = 1
            sources = @($deniedSource)
        }
        $transportState = New-HistoricalDashboardTransportState -Payloads @()

        {
            Invoke-HistoricalDashboardRefresh -Instrument $instrument `
                -SourceRegister $deniedRegister `
                -CacheDirectory (Join-Path $TestDrive 'denied-history-cache') `
                -Range '1w' -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z')) `
                -Transport (New-HistoricalDashboardTransport -State $transportState)
        } | Should -Throw '*rights*'
        $transportState.Calls | Should -Be 0
    }

    It 'labels offline demo data as synthetic and never as an ECB observation' {
        $fixture = New-HistoricalDashboardFixtureSeries -Instrument $instrument `
            -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z'))

        $fixture.sourceId | Should -Be 'offline-market-history-fixture'
        $fixture.sourceName | Should -Be 'Offline demo fixture'
        $fixture.attribution | Should -Match 'Synthetic fixture'
        $fixture.reason | Should -Match 'not market data'
        $fixture.observations.Count | Should -Be 30
        $fixture.observations[0].sourceId | Should -Be 'offline-market-history-fixture'
    }
}
