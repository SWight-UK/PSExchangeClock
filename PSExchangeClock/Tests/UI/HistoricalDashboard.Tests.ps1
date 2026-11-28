BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $dashboardPath = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null
    $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        $dashboardPath, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) {
        throw ($errors | Out-String)
    }
    foreach ($relativePath in @(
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
            '..\..\Private\Presentation\HistoricalChart.ps1'
        )) {
        . (Join-Path $PSScriptRoot $relativePath)
    }
    $script:sourceRegister = Import-SourceRightsRegister -Path (
        Join-Path $moduleRoot 'Data\data-source-register.json'
    )
}

Describe 'Dashboard historical chart integration' {
    It 'adds a reachable history tab and wires user refresh, cancellation, and completion' {
        $dashboardText = $dashboardAst.Extent.Text

        $dashboardText | Should -Match '<TabItem x:Name="tabHistoricalChart"'
        $dashboardText | Should -Match '<ContentControl x:Name="historicalChartHost"'
        $dashboardText | Should -Match 'New-HistoricalChartView -Series'
        $dashboardText | Should -Match 'Close-RefreshCoordinator -Coordinator \$historicalChartState\.Coordinator'
        $dashboardText | Should -Match '\$startHistoricalDashboardRefreshCommand = Get-Command Start-HistoricalDashboardRefresh'
        $dashboardText | Should -Match '\$refreshArguments = @\{\s*State = \$historicalChartState\s*Range = \$range'
        $dashboardText | Should -Match 'if \(\$range -eq ''custom''\)'
        $dashboardText | Should -Match '\$refreshArguments\.CustomStartUtc = \$customStartUtc'
        $dashboardText | Should -Match '\$refreshArguments\.CustomEndUtc = \$customEndUtc'
        $dashboardText | Should -Match '\& \$startHistoricalDashboardRefreshCommand @refreshArguments'
        $dashboardText | Should -Match '\$cancelHistoricalDashboardRefreshCommand = Get-Command Cancel-HistoricalDashboardRefresh'
        $dashboardText | Should -Match '\& \$cancelHistoricalDashboardRefreshCommand -State \$historicalChartState'
        $dashboardText | Should -Match '\$completeHistoricalDashboardRefreshCommand = Get-Command Complete-HistoricalDashboardRefresh'
        $dashboardText | Should -Match '\& \$completeHistoricalDashboardRefreshCommand -State \$historicalChartState'
    }

    It 'uses synthetic offline chart data in fixture mode without enabling refresh' {
        $dashboardText = $dashboardAst.Extent.Text

        $dashboardText | Should -Match 'New-HistoricalDashboardFixtureSeries'
        $dashboardText | Should -Match 'if \(\$UseFixtureData\.IsPresent\)'
        $dashboardText | Should -Match 'New-HistoricalDashboardRefreshState'
    }

    It 'applies worker results on the UI thread and supports cancellation' {
        $instrument = New-HistoricalDashboardInstrument
        $fixtureSeries = New-HistoricalDashboardFixtureSeries -Instrument $instrument `
            -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z'))
        $view = New-HistoricalChartView -Series $fixtureSeries `
            -OnRefresh {} -OnCancel {}
        $state = New-HistoricalDashboardRefreshState -ModuleRoot $moduleRoot `
            -SourceRegisterPath (Join-Path $moduleRoot 'Data\data-source-register.json') `
            -CacheDirectory (Join-Path $TestDrive 'historical-ui-cache') `
            -SourceRegister $sourceRegister -View $view
        $state.WorkerScript = {
            param($ModuleRoot, $SourceRegisterPath, $CacheDirectory, $Range, $CustomStartUtc, $CustomEndUtc)
            [pscustomobject]@{
                instrumentId = 'eur-usd'
                symbol = 'EUR/USD'
                displayName = 'Euro / US Dollar'
                quoteCurrency = 'USD'
                unit = 'USD per EUR'
                isProxy = $false
                proxyFor = $null
                sourceId = 'ecb-reference-rates'
                sourceName = 'European Central Bank'
                upstreamSourceIds = @()
                upstreamSourceNames = @()
                attribution = 'ECB statistics'
                range = $Range
                startUtc = [DateTimeOffset]::Parse('2026-11-09T00:00:00Z')
                endUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
                interval = '1d'
                observations = @(
                    [pscustomobject]@{
                        observedAtUtc = [DateTimeOffset]::Parse('2026-11-13T00:00:00Z')
                        value = [decimal]1.15
                        timestampPrecision = 'date'
                    }
                )
                gaps = @()
                status = 'delayed'
                freshness = 'delayed'
                reason = 'Latest available through 2026-11-13.'
            }
        }

        try {
            (Start-HistoricalDashboardRefresh -State $state -Range '1w') | Should -BeTrue
            $view.RefreshButton.IsEnabled | Should -BeFalse
            $view.CancelButton.IsEnabled | Should -BeTrue

            $deadline = [datetime]::UtcNow.AddSeconds(5)
            while (-not $state.Request.AsyncResult.IsCompleted -and [datetime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 10
            }
            $state.Request.AsyncResult.IsCompleted | Should -BeTrue
            (Complete-HistoricalDashboardRefresh -State $state) | Should -BeTrue

            $view.Series.sourceId | Should -Be 'ecb-reference-rates'
            $view.StatusText.Text | Should -Match 'Delayed'
            $view.RefreshButton.IsEnabled | Should -BeTrue
            $view.CancelButton.IsEnabled | Should -BeFalse

            $state.Coordinator.MinimumSourceIntervalMilliseconds = 0
            $state.WorkerScript = {
                param($ModuleRoot, $SourceRegisterPath, $CacheDirectory, $Range, $CustomStartUtc, $CustomEndUtc)
                Start-Sleep -Seconds 30
            }
            (Start-HistoricalDashboardRefresh -State $state -Range '1m') | Should -BeTrue
            Cancel-HistoricalDashboardRefresh -State $state
            $deadline = [datetime]::UtcNow.AddSeconds(5)
            while (-not $state.Request.AsyncResult.IsCompleted -and [datetime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 10
            }
            $state.Request.AsyncResult.IsCompleted | Should -BeTrue
            (Complete-HistoricalDashboardRefresh -State $state) | Should -BeTrue
            $view.StatusText.Text | Should -Be 'Refresh cancelled.'
        }
        finally {
            if ($state.Coordinator) {
                Close-RefreshCoordinator -Coordinator $state.Coordinator
            }
        }
    }
}

Describe 'Historical instrument selection' {
    It 'offers ECB pairs and FRED series, switches the state, and asks for a FRED key before refreshing' {
        $catalogue = @(Get-HistoricalDashboardInstruments)
        @($catalogue | Where-Object { $_.sourceIds -contains 'ecb-reference-rates' }).Count | Should -Be 8
        @($catalogue | Where-Object { $_.sourceIds -contains 'fred' }).Count | Should -Be 9

        $instrument = New-HistoricalDashboardInstrument
        $series = New-HistoricalDashboardInitialSeries -Instrument $instrument `
            -SourceRegister $sourceRegister -NowUtc ([DateTimeOffset]::Parse('2026-11-15T21:00:00Z'))
        $selected = [System.Collections.Generic.List[string]]::new()
        $view = New-HistoricalChartView -Series $series -OnRefresh {} -OnCancel {} `
            -Instruments $catalogue -OnInstrumentChanged { param($id) $selected.Add($id) }.GetNewClosure()
        $state = New-HistoricalDashboardRefreshState -ModuleRoot $moduleRoot `
            -SourceRegisterPath (Join-Path $moduleRoot 'Data\data-source-register.json') `
            -CacheDirectory (Join-Path $TestDrive 'historical-switch-cache') `
            -SourceRegister $sourceRegister -View $view

        $view.InstrumentSelector.IsEnabled | Should -BeTrue
        $view.InstrumentSelector.Items.Count | Should -Be $catalogue.Count
        $view.InstrumentSelector.SelectedItem.Tag | Should -Be 'eur-usd'

        $fredItem = @($view.InstrumentSelector.Items | Where-Object Tag -eq 'fred-sp500')[0]
        $view.InstrumentSelector.SelectedItem = $fredItem
        $selected | Should -Contain 'fred-sp500'

        (Set-HistoricalDashboardInstrument -State $state -InstrumentId 'fred-sp500') | Should -BeTrue
        $state.SourceId | Should -Be 'fred'
        $state.SourceEligible | Should -BeTrue
        $view.Series.instrumentId | Should -Be 'fred-sp500'

        (Start-HistoricalDashboardRefresh -State $state -Range '1m' -FredApiKey '') | Should -BeFalse
        $view.StatusText.Text | Should -Match 'FRED API key'
        $state.Request | Should -BeNullOrEmpty
    }
}
