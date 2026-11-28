BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Persistence\StockWatchlistStore.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\RefreshCoordinator.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    $dashboardPath = Join-Path $PSScriptRoot '..\..\Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Resolve-Path $dashboardPath), [ref]$tokens, [ref]$errors)
    foreach ($name in @('Get-DashboardEligibleSourceIds', 'Update-StockResultPanel', 'Start-NextStockQuote', 'Complete-StockQuote',
            'Add-StockWatchSymbol', 'Render-StocksPanel', 'Set-FixtureStockQuote', 'Get-StockQuote', 'Get-StockProfile',
            'Get-StockStatistics')) {
        $definition = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        if (-not $definition) { throw "Dashboard function $name was not found." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $workerAssignment = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$script:stockWorker'
        }, $true)
    if (-not $workerAssignment) { throw 'Stock worker was not found.' }
    . ([scriptblock]::Create($workerAssignment.Extent.Text))

    function New-ThemedComboBox { [System.Windows.Controls.ComboBox]::new() }
    function Get-DashboardApiKeyForRequest {
        param($CredentialName)
        if ($CredentialName -eq 'AlphaVantage') { return $script:fixtureAlphaKey }
        return $null
    }
    function Render-SingleStockQuote {
        param($Quote, $Profile, $Statistics, $Panel, $Converter)
        $text = [System.Windows.Controls.TextBlock]::new()
        $text.Text = $Quote.Symbol
        $Panel.Children.Add($text) | Out-Null
    }
    function New-TestStockSourceRegister {
        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                foreach ($sourceId in @('alpha-vantage', 'twelve-data')) {
                    New-DataSource -SourceId $sourceId -Name $sourceId `
                        -CapabilityClass 'fixture-stock-data' -Attribution "Fixture $sourceId" `
                        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
                        -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
                        -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
                }
            )
        }
    }
}

Describe 'Stock watchlist controls' {
    BeforeEach {
        $script:activeMarketTab = 'Stocks'
        $script:useFixtureData = $false
        $script:sourceRightsRegister = New-TestStockSourceRegister
        $script:marketDataContent = [System.Windows.Controls.StackPanel]::new()
        $script:stockWatchSymbols = [System.Collections.Generic.List[string]]::new()
        $script:stockWatchlistStore = New-StockWatchlistStore
        $script:stockWatchlistError = $null
        $script:stockWatchlistPath = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).json"
        $script:stockQuoteCache = @{}
        $script:stockProfileCache = @{}
        $script:stockStatsCache = @{}
        $script:stockQuoteErrors = @{}
        $script:stockQuoteRequest = $null
        $script:stockQuoteRequestTicker = $null
        $script:stockQuoteNextStartUtc = [datetimeoffset]::MinValue
        $script:stockQuoteQuotaMessage = $null
        $script:stockQuoteCoordinator = $null
        $script:stockPresetName = $null
        $script:stockPresetSelector = $null
        $script:fixtureAlphaKey = $null
        $script:majorStocks = [ordered]@{
            US = @(@{ Symbol = 'AAPL'; Name = 'Apple' }, @{ Symbol = 'MSFT'; Name = 'Microsoft' })
        }

        $script:selectedStockRegion = 'US'
        Render-StocksPanel -Converter ([System.Windows.Media.BrushConverter]::new())
    }

    It 'keeps multiple added stocks visible across panel rerenders, then clears only the current list' {
        $script:stockQuoteCache['AAPL'] = @{ Data = [pscustomobject]@{ Symbol = 'AAPL' }; LastFetch = [datetime]::Now }
        $script:stockQuoteCache['MSFT'] = @{ Data = [pscustomobject]@{ Symbol = 'MSFT' }; LastFetch = [datetime]::Now }
        $script:stockButtonsPanel.Children[0].RaiseEvent([System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent))
        $script:stockButtonsPanel.Children[1].RaiseEvent([System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent))
        @($script:stockWatchSymbols.ToArray()) | Should -Be @('AAPL', 'MSFT')
        @($script:stockResultPanel.Children | Where-Object Text -in @('AAPL', 'MSFT')).Count | Should -Be 2

        $script:marketDataContent.Children.Clear()
        Render-StocksPanel -Converter ([System.Windows.Media.BrushConverter]::new())
        @($script:stockResultPanel.Children | Where-Object Text -in @('AAPL', 'MSFT')).Count | Should -Be 2
        $clear = @($script:marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.WrapPanel] } |
                ForEach-Object { $_.Children } | Where-Object Tag -eq 'Clear')[0]
        $clear.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        $script:stockWatchSymbols.Count | Should -Be 0
        $script:stockQuoteCache.Count | Should -Be 2
    }

    It 'renders synthetic stock quotes in fixture mode without creating a provider request' {
        $script:useFixtureData = $true

        Add-StockWatchSymbol -Symbol 'AAPL'
        Update-StockResultPanel

        $script:stockQuoteCache.AAPL.Data.Symbol | Should -Be 'AAPL'
        $script:stockQuoteCache.AAPL.Data.Price | Should -Be 100
        $script:stockQuoteRequest | Should -BeNullOrEmpty
        $script:stockQuoteCoordinator | Should -BeNullOrEmpty
        @($script:stockResultPanel.Children |
            Where-Object { $_ -is [System.Windows.Controls.TextBlock] -and $_.Text -like '*TEST FIXTURE*' }).Count |
            Should -Be 1
    }

    It 'saves, defaults, and loads a preset by replacing the current symbols' {
        Add-StockWatchSymbol -Symbol 'AAPL'
        Add-StockWatchSymbol -Symbol 'MSFT'
        $script:stockPresetName.Text = 'Technology'
        $buttons = @($script:marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.WrapPanel] } |
                ForEach-Object { $_.Children } | Where-Object { $_ -is [System.Windows.Controls.Button] })
        foreach ($action in @('Save', 'Set default')) {
            ($buttons | Where-Object Tag -eq $action).RaiseEvent(
                [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        }
        $persisted = Read-StockWatchlistStore -Path $script:stockWatchlistPath
        $persisted.Default | Should -Be 'Technology'
        @($persisted.Presets['Technology']) | Should -Be @('AAPL', 'MSFT')

        $script:marketDataContent.Children.Clear()
        Render-StocksPanel -Converter ([System.Windows.Media.BrushConverter]::new())
        $script:stockPresetSelector.SelectedItem | Should -Be 'Technology'
        $buttons = @($script:marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.WrapPanel] } |
                ForEach-Object { $_.Children } | Where-Object { $_ -is [System.Windows.Controls.Button] })
        ($buttons | Where-Object Tag -eq 'Clear').RaiseEvent(
            [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        Add-StockWatchSymbol -Symbol 'TSLA'
        ($buttons | Where-Object Tag -eq 'Load').RaiseEvent(
            [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        @($script:stockWatchSymbols.ToArray()) | Should -Be @('AAPL', 'MSFT')
    }

    It 'adds quick-pick stocks from the imported dashboard module context' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        $functionText = @(
            foreach ($name in @('Get-DashboardEligibleSourceIds', 'Update-StockResultPanel', 'Start-NextStockQuote', 'Add-StockWatchSymbol', 'Render-StocksPanel')) {
                $definition = $ast.Find({
                        param($node)
                        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
                    }, $true)
                $definition.Extent.Text
            }
        )
        try {
            $symbols = & $module {
                param($functions)
                foreach ($text in $functions) { . ([scriptblock]::Create($text)) }
                function New-ThemedComboBox { [System.Windows.Controls.ComboBox]::new() }
                function Get-DashboardApiKeyForRequest { param($CredentialName) return $null }
                $script:activeMarketTab = 'Stocks'
                $script:sourceRightsRegister = [pscustomobject]@{
                    sources = @(
                        foreach ($sourceId in @('alpha-vantage', 'twelve-data')) {
                            New-DataSource -SourceId $sourceId -Name $sourceId `
                                -CapabilityClass 'fixture-stock-data' -Attribution "Fixture $sourceId" `
                                -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
                                -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
                                -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
                        }
                    )
                }
                $script:stockWatchSymbols = [System.Collections.Generic.List[string]]::new()
                $script:stockWatchlistStore = New-StockWatchlistStore
                $script:stockWatchlistError = $null
                $script:stockQuoteCache = @{}
                $script:stockProfileCache = @{}
                $script:stockStatsCache = @{}
                $script:stockQuoteErrors = @{}
                $script:stockQuoteRequest = $null
                $script:stockQuoteRequestTicker = $null
                $script:stockQuoteNextStartUtc = [datetimeoffset]::MinValue
                $script:stockQuoteQuotaMessage = $null
                $script:stockPresetName = $null
                $script:stockPresetSelector = $null
                $script:majorStocks = [ordered]@{
                    US = @(@{ Symbol = 'AAPL'; Name = 'Apple' }, @{ Symbol = 'MSFT'; Name = 'Microsoft' })
                }
                $script:selectedStockRegion = 'US'
                $marketDataContent = [System.Windows.Controls.StackPanel]::new()
                Render-StocksPanel -Converter ([System.Windows.Media.BrushConverter]::new())
                foreach ($button in $script:stockButtonsPanel.Children) {
                    $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
                }
                return $script:stockWatchSymbols.ToArray()
            } (,$functionText)
            @($symbols) | Should -Be @('AAPL', 'MSFT')
        }
        finally {
            Remove-Module $module.Name -ErrorAction SilentlyContinue
        }
    }

    It 'suppresses cached stock values and blocks requests when Alpha Vantage is unapproved' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $script:sourceRightsRegister = Import-SourceRightsRegister `
            -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $alpha = @($script:sourceRightsRegister.sources | Where-Object sourceId -eq 'alpha-vantage')[0]
        $alpha.approvedUses.Display = $false
        $script:stockWatchSymbols.Add('AAPL')
        $script:stockQuoteCache['AAPL'] = @{
            Data = [pscustomobject]@{ Symbol = 'AAPL' }; LastFetch = [datetime]::Now
        }
        $script:fixtureAlphaKey = 'fixture-key'

        Start-NextStockQuote
        Update-StockResultPanel

        $script:stockQuoteRequest | Should -BeNullOrEmpty
        $script:stockQuoteCache.ContainsKey('AAPL') | Should -BeFalse
        @($script:stockResultPanel.Children | Where-Object Text -eq 'AAPL').Count | Should -Be 0
        $stockMessage = @($script:stockResultPanel.Children | Where-Object Text -like '*rights are approved*')[0].Text
        $stockMessage | Should -Match 'Alpha Vantage: '
        $stockMessage | Should -Not -Match 'Twelve Data'
        $stockMessage | Should -Match 'Adding an API key will not enable them'
    }

    It 'shows Alpha Vantage quotes under the shipped register even though Twelve Data stays restricted' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $script:sourceRightsRegister = Import-SourceRightsRegister `
            -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $script:stockWatchSymbols.Add('AAPL')
        $script:stockQuoteCache['AAPL'] = @{
            Data = [pscustomobject]@{ Symbol = 'AAPL' }; LastFetch = [datetime]::Now
        }
        $script:fixtureAlphaKey = 'fixture-key'

        Update-StockResultPanel

        @($script:stockResultPanel.Children | Where-Object Text -eq 'AAPL').Count | Should -Be 1
        @($script:stockResultPanel.Children | Where-Object Text -like 'Source: Alpha Vantage*').Count | Should -Be 1
        @($script:stockResultPanel.Children | Where-Object Text -like '*rights are approved*').Count | Should -Be 0
    }

    It 'displays the provider quota response from the background worker without exposing the key' {
        $script:fixtureAlphaKey = 'fixture-secret'
        $script:stockWorkerDefinitions = @(
            foreach ($name in @('ConvertTo-SanitizedDiagnosticText', 'Get-StockQuote', 'Get-StockProfile', 'Get-StockStatistics')) {
                "function $name {`n$((Get-Command $name -CommandType Function).Definition)`n}"
            }
            @'
function Invoke-RestMethod {
    param($Uri, $TimeoutSec)
    [pscustomobject]@{ Note = 'API rate limit reached: 25 requests per day. Key fixture-secret.' }
}
'@
        ) -join "`n"
        try {
            Add-StockWatchSymbol -Symbol 'SAP.DE'
            $deadline = [datetime]::UtcNow.AddSeconds(5)
            while ($script:stockQuoteRequest -and [datetime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 30
                Complete-StockQuote
            }
            $script:stockQuoteErrors['SAP.DE'] | Should -Match 'rate limit'
            $script:stockQuoteErrors['SAP.DE'] | Should -Not -Match 'fixture-secret'
            @($script:stockResultPanel.Children | Where-Object Text -Match '25 requests per day').Count | Should -Be 1
            $script:stockQuoteQuotaMessage | Should -Match 'rate limit'
            $script:stockWatchSymbols.Add('MSFT')
            Complete-StockQuote
            $script:stockQuoteRequest | Should -BeNullOrEmpty
            Update-StockResultPanel
            @($script:stockResultPanel.Children | Where-Object Text -Match 'MSFT: quote requests paused').Count | Should -Be 1
        }
        finally {
            if ($script:stockQuoteCoordinator) {
                Close-RefreshCoordinator -Coordinator $script:stockQuoteCoordinator
            }
        }
    }

    It 'fetches sequentially off the UI thread and never restores a cleared stock' {
        $script:fixtureAlphaKey = 'fixture-key'
        $script:stockWorkerDefinitions = @(
            foreach ($name in @('ConvertTo-SanitizedDiagnosticText', 'Get-StockQuote', 'Get-StockProfile', 'Get-StockStatistics')) {
                "function $name {`n$((Get-Command $name -CommandType Function).Definition)`n}"
            }

            @'
function Invoke-RestMethod {
    param($Uri, $TimeoutSec)
    Start-Sleep -Milliseconds 1000
    $symbol = [regex]::Match($Uri, 'symbol=([^&]+)').Groups[1].Value
    [pscustomobject]@{
        'Global Quote' = [pscustomobject]@{
            '01. symbol' = $symbol; '05. price' = '10'; '09. change' = '1'
            '10. change percent' = '10%'; '02. open' = '9'; '03. high' = '11'
            '04. low' = '8'; '06. volume' = '100'
        }
    }
}
'@
        ) -join "`n"

        try {
            $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            Add-StockWatchSymbol -Symbol 'AAPL'
            $stopwatch.Stop()
            $stopwatch.ElapsedMilliseconds | Should -BeLessThan 800
            $script:stockQuoteRequest | Should -Not -BeNullOrEmpty

            $clear = @($script:marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.WrapPanel] } |
                    ForEach-Object { $_.Children } | Where-Object Tag -eq 'Clear')[0]
            $clear.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
            Add-StockWatchSymbol -Symbol 'MSFT'
            $deadline = [datetime]::UtcNow.AddSeconds(10)
            while (($script:stockQuoteRequest -or -not $script:stockQuoteCache.ContainsKey('MSFT')) -and
                [datetime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 30
                Complete-StockQuote
            }
            $script:stockQuoteCache['MSFT'].Data.Symbol | Should -Be 'MSFT'
            @($script:stockWatchSymbols.ToArray()) | Should -Be @('MSFT')
            @($script:stockResultPanel.Children | Where-Object Text -eq 'AAPL').Count | Should -Be 0
        }
        finally {
            if ($script:stockQuoteCoordinator) {
                Close-RefreshCoordinator -Coordinator $script:stockQuoteCoordinator
            }
        }
    }
}

Describe 'Stock provider response handling' {
    BeforeEach {
        $script:stockQuoteCache = @{}
    }

    It 'waits between requests without blocking the UI thread' {
        $script:fixtureAlphaKey = 'fixture-key'
        $script:activeMarketTab = 'Stocks'
        $script:stockQuoteRequest = $null
        $script:stockQuoteQuotaMessage = $null
        $script:stockQuoteNextStartUtc = [datetimeoffset]::UtcNow.AddMinutes(1)
        Mock Start-RefreshRequest { throw 'Must not start during pacing delay' }
        Mock New-RefreshCoordinator { throw 'Must not allocate during pacing delay' }

        Complete-StockQuote

        $script:stockQuoteRequest | Should -BeNullOrEmpty
        Should -Invoke Start-RefreshRequest -Times 0 -Exactly
        Should -Invoke New-RefreshCoordinator -Times 0 -Exactly
    }

    It 'reports quota notices without exposing the API key' {
        Mock Invoke-RestMethod {
            [pscustomobject]@{ Information = 'API rate limit reached for key fixture-secret: 25 requests per day.' }
        }
        $result = Get-StockQuote -ApiKey 'fixture-secret' -Ticker 'SAP.DE'
        $result.Status | Should -Be 'quota'
        $result.Error | Should -Match 'rate limit'
        $result.Error | Should -Not -Match 'fixture-secret'
        $result.Quote | Should -BeNullOrEmpty
        Mock Invoke-RestMethod {
            [pscustomobject]@{ Information = 'Please consider spreading out your free API requests more sparingly (1 request per second).' }
        }
        (Get-StockQuote -ApiKey 'fixture-secret' -Ticker 'SAP.DE').Status | Should -Be 'quota'
    }

    It 'preserves provider errors and does not label empty responses as an invalid symbol' {
        Mock Invoke-RestMethod { [pscustomobject]@{ 'Error Message' = 'Invalid API call. Check the symbol.' } }
        $rejected = Get-StockQuote -ApiKey 'fixture-key' -Ticker '7203.T'
        $rejected.Status | Should -Be 'provider-error'
        $rejected.Error | Should -Match 'Invalid API call'

        Mock Invoke-RestMethod { [pscustomobject]@{ 'Global Quote' = [pscustomobject]@{} } }
        $empty = Get-StockQuote -ApiKey 'fixture-key' -Ticker '7203.T'
        $empty.Status | Should -Be 'unavailable'
        $empty.Error | Should -Match 'No quote'
        $empty.Error | Should -Not -Match 'invalid symbol'
    }

    It 'distinguishes provider notices from network failures' {
        Mock Invoke-RestMethod { [pscustomobject]@{ Information = 'This endpoint requires premium access.' } }
        $notice = Get-StockQuote -ApiKey 'fixture-key' -Ticker 'AAPL'
        $notice.Status | Should -Be 'provider-notice'
        $notice.Error | Should -Match 'premium access'

        Mock Invoke-RestMethod { throw 'Connection failed for fixture-key' }
        $failure = Get-StockQuote -ApiKey 'fixture-key' -Ticker 'AAPL'
        $failure.Status | Should -Be 'request-error'
        $failure.Error | Should -Match 'Connection failed'
        $failure.Error | Should -Not -Match 'fixture-key'
    }
}
