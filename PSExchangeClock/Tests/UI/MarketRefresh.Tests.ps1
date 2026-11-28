BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
    foreach ($file in @('RefreshCoordinator', 'Diagnostics', 'DashboardMarketRefresh')) {
        . (Join-Path $PSScriptRoot "..\..\Private\Application\$file.ps1")
    }
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    $path = Join-Path $PSScriptRoot '..\..\Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null; $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        (Resolve-Path $path), [ref]$tokens, [ref]$errors)
    foreach ($name in @('Get-ForexRates', 'Get-CryptoPrices', 'Get-StockIndices',
            'Get-CommodityPrices', 'Invoke-ForexFetch', 'Invoke-ForexReferenceFetch', 'Invoke-CryptoFetch',
            'Invoke-FredLatestObservations', 'Invoke-AlphaVantageDailySupplement', 'Get-AlphaVantageSupplementKey',
            'Invoke-IndicesFetch', 'Invoke-CommoditiesFetch', 'Complete-MarketRefresh',
            'Add-MarketRefreshStatus', 'Update-MarketDataContent', 'Render-FxPanel', 'Render-CryptoPanel',
            'Render-IndicesPanel', 'Render-CommoditiesPanel', 'Add-MarketDataRow',
            'Add-MarketSeparator', 'Format-RelativeTime')) {
        $definition = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        if (-not $definition) { throw "Dashboard function $name was not found." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $assignment = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$script:marketWorkerDefinitions'
        }, $true)
    . ([scriptblock]::Create($assignment.Extent.Text))
    $productionDefinitions = $script:marketWorkerDefinitions
    function New-ThemedComboBox { [System.Windows.Controls.ComboBox]::new() }
    function Get-DashboardApiKeyForRequest { param($CredentialName) 'fixture-key' }
    function New-TestMarketSourceRegister {
        $sourceIds = @('frankfurter', 'ecb-reference-rates', 'coinmarketcap-basic', 'fred')
        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                foreach ($sourceId in $sourceIds) {
                    New-DataSource -SourceId $sourceId -Name $sourceId `
                        -CapabilityClass 'fixture-market-data' -Attribution "Fixture $sourceId" `
                        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
                        -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
                        -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
                }
            )
        }
    }
    function Wait-FixtureMarket {
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        do {
            Complete-MarketRefresh
            $pending = @($script:marketRefreshState.Entries.Values | Where-Object Request).Count
            if ($pending) { Start-Sleep -Milliseconds 10 }
        } while ($pending -and [datetime]::UtcNow -lt $deadline)
        if ($pending) { throw 'Fixture market refresh did not complete within five seconds.' }
    }
    $httpFixtures = @'

function Invoke-RestMethod {
    param($Uri, $Headers, $TimeoutSec, $UserAgent, $ErrorAction)
    if ($Uri -like '*frankfurter*') {
        return [pscustomobject]@{ date = '2026-11-14'; rates = [pscustomobject]@{ EUR = 0.9; USD = 1.1 } }
    }
    if ($Uri -like '*api.stlouisfed.org*') {
        if ($Uri -notmatch 'api_key=fixture-key') { throw 'FRED fixture request was missing its key.' }
        $latest = if ($Uri -match 'series_id=(SP500|DCOILWTICO)&') { '200.0' } else { '100.0' }
        return [pscustomobject]@{
            observations = @(
                [pscustomobject]@{ date = '2026-11-16'; value = '.' }
                [pscustomobject]@{ date = '2026-11-13'; value = $latest }
                [pscustomobject]@{ date = '2026-11-12'; value = '190.0' }
            )
        }
    }
    if ($Uri -like '*pro-api.coinmarketcap.com*') {
        if ($Headers['X-CMC_PRO_API_KEY'] -ne 'fixture-key' -or $Uri -notmatch 'convert=USD') {
            throw 'CoinMarketCap fixture request was missing its key header or currency.'
        }
        return [pscustomobject]@{
            status = [pscustomobject]@{ error_code = 0 }
            data = @(
                1..10 | ForEach-Object {
                    [pscustomobject]@{
                        symbol = if ($_ -eq 1) { 'BTC' } else { "C$_" }
                        name = if ($_ -eq 1) { 'Bitcoin' } else { "Coin $_" }
                        quote = @([pscustomobject]@{
                            price = 100.0; percent_change_24h = 2.0; market_cap = 1000.0
                        })
                    }
                }
            )
        }
    }
    if ($Uri -like '*alphavantage.co*') {
        if ($Uri -match 'function=GLOBAL_QUOTE&symbol=IWM&') {
            return [pscustomobject]@{ 'Global Quote' = [pscustomobject]@{
                    '05. price' = '210.50'; '07. latest trading day' = '2026-11-13'; '10. change percent' = '-0.42%' } }
        }
        return [pscustomobject]@{ Information = 'Fixture daily allowance reached.' }
    }
    throw 'Unexpected fixture URI'
}
function Invoke-WebRequest { param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction) throw 'Fixture fallback unavailable' }
'@
}

Describe 'Background market sidebar refresh' {
    BeforeEach {
        $script:useFixtureData = $false
        $appDataDir = $TestDrive
        $script:fxCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
        $script:cryptoCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
        $script:indicesCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
        $script:commoditiesCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
        $script:fxBaseCurrency = 'USD'
        $script:cryptoCurrency = 'usd'
        $script:commodityBaseCurrency = 'USD'
        $script:activeMarketTab = 'FX'
        $script:marketRenderCount = 0
        $marketDataContent = [System.Windows.Controls.StackPanel]::new()
        $script:marketRefreshState = New-DashboardMarketRefreshState `
            -Definitions ($productionDefinitions + $httpFixtures) -Caches @{
                FX = $script:fxCache; Crypto = $script:cryptoCache
                Indices = $script:indicesCache; Commodities = $script:commoditiesCache
            } -SourceRegister (New-TestMarketSourceRegister)
    }
    AfterEach {
        if ($script:marketRefreshState.Coordinator) {
            Close-RefreshCoordinator -Coordinator $script:marketRefreshState.Coordinator
        }
    }

    It 'renders <Kind> through its production worker with provenance and completion status' -TestCases @(
        @{ Kind = 'FX'; Expected = 'Fetched' }
        @{ Kind = 'Crypto'; Expected = 'Fetched' }
        @{ Kind = 'Indices'; Expected = 'Fetched' }
        @{ Kind = 'Commodities'; Expected = 'Fetched' }
    ) {
        param($Kind, $Expected)
        $script:activeMarketTab = $Kind
        Update-MarketDataContent
        Wait-FixtureMarket
        $cache = $script:marketRefreshState.Entries[$Kind].Cache
        $cache.Data | Should -Not -BeNullOrEmpty
        $cache.Status | Should -Be $Expected
        $cache.LastFetch | Should -BeGreaterThan ([datetime]::MinValue)
        $status = @($marketDataContent.Children | Where-Object Tag -eq 'MarketRefreshStatus')[0]
        $status.Text | Should -Match $Expected
        $status.Text | Should -Match 'Source:'
    }

    It 'asks for a free FRED key for <Kind> and reads latest FRED closes once a key is configured' -TestCases @(
        @{ Kind = 'Indices'; Renderer = 'Render-IndicesPanel'; Noun = 'index'; Name = 'S&P 500 (2026-11-13)' }
        @{ Kind = 'Commodities'; Renderer = 'Render-CommoditiesPanel'; Noun = 'commodity'; Name = 'Crude Oil WTI (daily, per barrel) (2026-11-13)' }
    ) {
        param($Kind, $Renderer, $Noun, $Name)
        $script:activeMarketTab = $Kind
        $script:marketRefreshState.SourceRegister = Import-SourceRightsRegister `
            -Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Data\data-source-register.json')
        Mock Get-DashboardApiKeyForRequest { $null }

        & $Renderer -Converter ([System.Windows.Media.BrushConverter]::new())

        @($marketDataContent.Children | ForEach-Object Text) -join "`n" |
            Should -Match "Enter a free FRED API key in Settings to view $Noun data"
        $script:marketRefreshState.Entries[$Kind].Request | Should -BeNullOrEmpty

        Mock Get-DashboardApiKeyForRequest { 'fixture-key' }
        Update-MarketDataContent
        Wait-FixtureMarket

        $first = @($script:marketRefreshState.Entries[$Kind].Cache.Data)[0]
        $first.Price | Should -Be 200
        $first.Change | Should -Be 5.26
        $first.AsOf | Should -Be '2026-11-13'
        @($marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.Grid] } |
            ForEach-Object { $_.Children } | Where-Object Text -eq $Name).Count | Should -Be 1
        @($marketDataContent.Children | Where-Object Text -like 'Source: FRED, Federal Reserve Bank of St. Louis*').Count |
            Should -Be 1
    }

    It 'passes every eligible source to the worker so Alpha Vantage ETF proxies supplement FRED indices' {
        $script:activeMarketTab = 'Indices'
        $script:marketRefreshState.SourceRegister.sources += New-DataSource -SourceId 'alpha-vantage' -Name 'alpha-vantage' `
            -CapabilityClass 'fixture-market-data' -Attribution 'Fixture alpha-vantage' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
            -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }

        Update-MarketDataContent
        Wait-FixtureMarket

        $rows = @($script:marketRefreshState.Entries.Indices.Cache.Data)
        $rows.Count | Should -Be 9
        $etf = @($rows | Where-Object Symbol -eq 'IWM')[0]
        $etf.Price | Should -Be 210.5
        $etf.Change | Should -Be -0.42
        $etf.Source | Should -Be 'Alpha Vantage'
        @($marketDataContent.Children | Where-Object Text -like '*ETF proxies: Alpha Vantage*').Count | Should -Be 1
    }

    It 'does not refresh or return cached market data when the source has unapproved rights' {
        $script:marketRefreshState.SourceRegister = Import-SourceRightsRegister `
            -Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Data\data-source-register.json')
        $cmcSource = @($script:marketRefreshState.SourceRegister.sources |
            Where-Object sourceId -eq 'coinmarketcap-basic')[0]
        $cmcSource.approvedUses.Display = $false
        $script:cryptoCache.Data = @([pscustomobject]@{ Symbol = 'BTC'; Price = 100 })
        $script:cryptoCache.LastFetch = [datetime]::Now

        $data = Get-CryptoPrices

        $data | Should -BeNullOrEmpty
        $script:cryptoCache.Data | Should -BeNullOrEmpty
        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
        $script:cryptoCache.Status | Should -Be 'Unavailable'
        $script:cryptoCache.Error | Should -Match 'cached values are cleared'
        $script:cryptoCache.Error | Should -Match 'coinmarketcap-basic \(right-not-approved:Display\)'
    }

    It 'uses an approved FX provider without calling an unreviewed alternate provider' {
        $frankfurter = @($script:marketRefreshState.SourceRegister.sources |
            Where-Object sourceId -eq 'frankfurter')[0]
        $frankfurter.termsReviewStatus = 'unreviewed'
        $frankfurter.termsReviewedAtUtc = $null
        foreach ($right in $frankfurter.approvedUses.PSObject.Properties) {
            $right.Value = $false
        }
        $unapprovedCallPath = Join-Path $TestDrive 'unapproved-fx-provider-called.txt'
        $approvedCallPath = Join-Path $TestDrive 'approved-fx-provider-called.txt'
        $script:marketRefreshState.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    [System.IO.File]::WriteAllText('__UNAPPROVED__', 'Frankfurter')
    throw 'The unreviewed Frankfurter provider must not be called.'
}
function Invoke-WebRequest {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    [System.IO.File]::WriteAllText('__APPROVED__', 'ECB')
    [pscustomobject]@{
        Content = '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" xmlns:ecb="http://www.ecb.int/vocabulary/2002-08-01/eurofxref"><ecb:Cube><ecb:Cube time="2026-11-14"><ecb:Cube currency="USD" rate="1.1"/><ecb:Cube currency="GBP" rate="0.8"/></ecb:Cube></ecb:Cube></gesmes:Envelope>'
    }
}
'@.Replace('__UNAPPROVED__', $unapprovedCallPath.Replace("'", "''")).Replace(
            '__APPROVED__', $approvedCallPath.Replace("'", "''"))

        $null = Get-ForexRates
        Wait-FixtureMarket

        $script:fxCache.Data | Should -Not -BeNullOrEmpty
        $script:fxCache.Status | Should -Be 'Fetched'
        [System.IO.File]::ReadAllText($approvedCallPath) | Should -Be 'ECB'
        [System.IO.File]::Exists($unapprovedCallPath) | Should -BeFalse
        $script:fxCache.Data.Date | Should -Be '2026-11-14'
        @($marketDataContent.Children | Where-Object Text -like '*Reference date: 2026-11-14*').Count |
            Should -BeGreaterThan 0
        @($marketDataContent.Children | Where-Object Text -like '*not live quotes*').Count |
            Should -BeGreaterThan 0
    }

    It 'does not substitute retrieval date when the ECB omits its publication date' {
        $script:marketRefreshState.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    throw 'Fixture Frankfurter unavailable'
}
function Invoke-WebRequest {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    [pscustomobject]@{
        Content = '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" xmlns:ecb="http://www.ecb.int/vocabulary/2002-08-01/eurofxref"><ecb:Cube><ecb:Cube><ecb:Cube currency="USD" rate="1.1"/></ecb:Cube></ecb:Cube></gesmes:Envelope>'
    }
}
'@

        $null = Get-ForexRates
        Wait-FixtureMarket

        $script:fxCache.Data | Should -BeNullOrEmpty
        $script:fxCache.Status | Should -Be 'Unavailable'
        $script:fxCache.LastFetch | Should -Be ([datetime]::MinValue)
        $script:fxCache.Error | Should -Match 'no usable data'
    }

    It 'returns labeled offline market fixtures without starting provider workers when rights are unapproved' {
        $script:useFixtureData = $true
        $script:marketRefreshState = New-DashboardMarketRefreshState `
            -Definitions $productionDefinitions -Caches @{
                FX = $script:fxCache; Crypto = $script:cryptoCache
                Indices = $script:indicesCache; Commodities = $script:commoditiesCache
            } -SourceRegister ([pscustomobject]@{ sources = @() }) -UseFixtureData
        Initialize-DashboardMarketFixtureData -State $script:marketRefreshState

        $data = Get-DashboardMarketData -State $script:marketRefreshState `
            -Kind Crypto -Key 'usd'

        @($data).Count | Should -Be 3
        $data[0].Symbol | Should -Be 'BTC'
        $script:cryptoCache.Status | Should -Be 'Fixture'
        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
        $script:marketRefreshState.Coordinator | Should -BeNullOrEmpty
    }

    It 'renders crypto fixtures without requiring a CoinMarketCap credential' {
        Mock Get-DashboardApiKeyForRequest { $null }
        $script:useFixtureData = $true
        $script:marketRefreshState = New-DashboardMarketRefreshState `
            -Definitions $productionDefinitions -Caches @{
                FX = $script:fxCache; Crypto = $script:cryptoCache
                Indices = $script:indicesCache; Commodities = $script:commoditiesCache
            } -SourceRegister ([pscustomobject]@{ sources = @() }) -UseFixtureData
        Initialize-DashboardMarketFixtureData -State $script:marketRefreshState

        $data = Get-CryptoPrices

        @($data).Count | Should -Be 3
        $data[0].Symbol | Should -Be 'BTC'
        Should -Invoke Get-DashboardApiKeyForRequest -Times 0
        $script:marketRefreshState.Coordinator | Should -BeNullOrEmpty
    }

    It 'clears crypto cache and avoids a provider request when the CMC key is unavailable' {
        Mock Get-DashboardApiKeyForRequest { $null }
        $script:cryptoCache.Data = @([pscustomobject]@{ Symbol = 'BTC'; Price = 100.0 })
        $script:cryptoCache.LastFetch = [datetime]::Now.AddMinutes(-20)
        $script:cryptoCache.Status = 'Fetched'

        $data = Get-CryptoPrices

        $data | Should -BeNullOrEmpty
        $script:cryptoCache.Data | Should -BeNullOrEmpty
        $script:cryptoCache.Status | Should -Be 'Unavailable'
        $script:cryptoCache.Error | Should -Match 'API key is not configured'
        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
        $script:marketRefreshState.Coordinator | Should -BeNullOrEmpty
    }

    It 'renders the offline fixture banner and fixture source labels in the market panel' {
        $script:useFixtureData = $true
        $script:marketRefreshState = New-DashboardMarketRefreshState `
            -Definitions $productionDefinitions -Caches @{
                FX = $script:fxCache; Crypto = $script:cryptoCache
                Indices = $script:indicesCache; Commodities = $script:commoditiesCache
            } -SourceRegister ([pscustomobject]@{ sources = @() }) -UseFixtureData
        Initialize-DashboardMarketFixtureData -State $script:marketRefreshState

        Update-MarketDataContent

        @($marketDataContent.Children | Where-Object Text -like '*OFFLINE DEMO*').Count |
            Should -Be 1
        @($marketDataContent.Children | Where-Object Text -like '*Source: TEST FIXTURE*').Count |
            Should -Be 1
        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
    }

    It 'retains stale quotes after failure, shows a sanitized error and avoids a render retry loop' {
        $script:activeMarketTab = 'Crypto'
        $null = Get-CryptoPrices
        Wait-FixtureMarket
        $timestamp = [datetime]::Now.AddMinutes(-20)
        $script:cryptoCache.LastFetch = $timestamp
        $script:cryptoCache.LastAttempt = [datetime]::MinValue
        $previous = $script:cryptoCache.Data
        $script:marketRefreshState.Coordinator.LastStartedBySource['coinmarketcap-basic'] =
            [datetimeoffset]::UtcNow.AddSeconds(-901)
        $script:marketRefreshState.Definitions = $productionDefinitions + @'

function Invoke-RestMethod { param($Uri, $Headers, $TimeoutSec, $ErrorAction) throw 'Denied https://example.invalid/?apikey=fixture-key' }
'@
        $null = Get-CryptoPrices
        Wait-FixtureMarket
        $script:cryptoCache.Data | Should -Be $previous
        $script:cryptoCache.LastFetch | Should -Be $timestamp
        $script:cryptoCache.Status | Should -Be 'Cached'
        $script:cryptoCache.Error | Should -Not -Match 'fixture-key'
        @($marketDataContent.Children | Where-Object Tag -eq 'MarketRefreshStatus')[0].Text |
            Should -Match 'Refresh failed'
        $null = Get-CryptoPrices
        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
    }

    It 'cancels obsolete currency work without waiting and never applies the old currency result' {
        $script:marketRefreshState.Definitions = $productionDefinitions + @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    Start-Sleep -Seconds 1
    [pscustomobject]@{ date = '2026-11-14'; rates = [pscustomobject]@{ GBP = 0.8 } }
}
'@
        $null = Get-ForexRates -BaseCurrency 'USD'
        $request = $script:marketRefreshState.Entries.FX.Request
        $script:fxBaseCurrency = 'EUR'
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-ForexRates -BaseCurrency 'EUR'
        $elapsed.Stop()
        $elapsed.Elapsed.TotalMilliseconds | Should -BeLessThan 250
        Wait-FixtureMarket
        $request.StopReason | Should -Be 'cancelled'
        $script:fxCache.Data.Base | Should -Be 'EUR'
        $script:marketRefreshState.Entries.FX.Request | Should -BeNullOrEmpty
    }

    It 'keeps <FailureMode> currency conversion explicitly in USD rather than labelling USD quotes as EUR' -TestCases @(
        @{ FailureMode = 'failed' }
        @{ FailureMode = 'missing' }
    ) {
        param($FailureMode)
        $script:activeMarketTab = 'Commodities'
        $script:commodityBaseCurrency = 'EUR'
        $script:marketRefreshState.Definitions += @'

function Invoke-WebRequest {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    __CONVERSION__
}
'@.Replace('__CONVERSION__', $(if ($FailureMode -eq 'missing') {
                "[pscustomobject]@{ Content = '<gesmes:Envelope xmlns:gesmes=""http://www.gesmes.org/xml/2002-08-01"" xmlns:ecb=""http://www.ecb.int/vocabulary/2002-08-01/eurofxref""><ecb:Cube><ecb:Cube time=""2026-11-14""><ecb:Cube currency=""GBP"" rate=""0.8""/></ecb:Cube></ecb:Cube></gesmes:Envelope>' }"
            } else { "throw 'Fixture conversion unavailable'" }))
        Update-MarketDataContent
        Wait-FixtureMarket
        @($script:commoditiesCache.Data)[0].Currency | Should -Be 'USD'
        $script:commoditiesCache.Status | Should -Be 'Partial'
        $status = @($marketDataContent.Children | Where-Object Tag -eq 'MarketRefreshStatus')[0]
        $status.Text | Should -Match 'USD'
        $prices = @($marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.Grid] } |
            ForEach-Object { $_.Children } | Where-Object Text -eq '$200.00')
        $prices.Count | Should -Be 1
    }

    It 'loads FRED indices and commodities back to back without retaining credentials in the refresh entry' {
        $script:activeMarketTab = 'Indices'
        $null = Get-StockIndices -ApiKey 'fixture-key'
        Wait-FixtureMarket
        $script:activeMarketTab = 'Commodities'
        $null = Get-CommodityPrices -ApiKey 'fixture-key' -BaseCurrency 'USD'
        $script:marketRefreshState.Entries.Commodities.Request | Should -Not -BeNullOrEmpty
        $script:commoditiesCache.RetryAtUtc | Should -BeNullOrEmpty
        $script:marketRefreshState.Entries.Commodities.PSObject.Properties.Name |
            Should -Not -Contain 'Arguments'
        Wait-FixtureMarket
        @($script:commoditiesCache.Data).Count | Should -Be 10
        @($script:indicesCache.Data).Count | Should -Be 8
    }

    It 'shows CoinMarketCap observation times separately from retrieval and flags stale or missing timestamps' {
        $fresh = [datetimeoffset]::UtcNow.AddMinutes(-2).ToString('o')
        $stale = [datetimeoffset]::UtcNow.AddHours(-3).ToString('o')
        $script:activeMarketTab = 'Crypto'
        $script:marketRefreshState.Definitions = $productionDefinitions + @'

function Invoke-RestMethod {
    param($Uri, $Headers, $TimeoutSec, $ErrorAction)
    [pscustomobject]@{
        status = [pscustomobject]@{ error_code = 0 }
        data = @(
            [pscustomobject]@{ symbol = 'BTC'; name = 'Bitcoin'; quote = @([pscustomobject]@{
                price = 100.0; percent_change_24h = 2.0; market_cap = 1000.0; last_updated = '__FRESH__' }) }
            [pscustomobject]@{ symbol = 'ETH'; name = 'Ether'; last_updated = '__STALE__'; quote = @([pscustomobject]@{
                price = 50.0; percent_change_24h = -1.0; market_cap = 500.0 }) }
            [pscustomobject]@{ symbol = 'XRP'; name = 'XRP'; quote = @([pscustomobject]@{
                price = 0.5; percent_change_24h = 1.0; market_cap = 50.0 }) }
        )
    }
}
'@.Replace('__FRESH__', $fresh).Replace('__STALE__', $stale)

        Update-MarketDataContent
        Wait-FixtureMarket

        $data = @($script:cryptoCache.Data)
        $data[0].ObservedAtUtc | Should -BeOfType ([datetimeoffset])
        $data[1].ObservedAtUtc | Should -BeOfType ([datetimeoffset])
        $data[2].ObservedAtUtc | Should -BeNullOrEmpty

        $rows = @($marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.Grid] -and $_.ToolTip })
        $rows.Count | Should -Be 3
        $rows[0].ToolTip | Should -Match 'Provider observation time: \d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC$'
        $rows[1].ToolTip | Should -Match '\(stale\)$'
        $rows[2].ToolTip | Should -Be 'Provider observation time: missing'
        @($rows[1].Children | Where-Object Text -like '*(stale)').Count | Should -Be 1
        @($rows[2].Children | Where-Object Text -like '*(no time)').Count | Should -Be 1

        $footer = @($marketDataContent.Children | Where-Object {
                $_ -is [System.Windows.Controls.TextBlock] -and $_.Text -like 'Source: CoinMarketCap*'
            })[0]
        $footer.Text | Should -Match 'Observed: \d{2}:\d{2} UTC'
        $footer.Text | Should -Match '1 stale quote\(s\) older than 30 min'
        $footer.Text | Should -Match '1 quote\(s\) without provider timestamp'
        $footer.Text | Should -Match 'Retrieved:'
    }

    It 'limits CoinMarketCap refreshes to the 15-minute free-plan cadence across currency changes' {
        $script:activeMarketTab = 'Crypto'
        $null = Get-CryptoPrices -VsCurrency 'usd'
        Wait-FixtureMarket
        $script:marketRefreshState.Entries.Crypto.Profile.IntervalSeconds | Should -Be 900
        $script:marketRefreshState.Coordinator.LastStartedBySource['coinmarketcap-basic'] |
            Should -BeGreaterThan ([datetimeoffset]::MinValue)

        $null = Get-CryptoPrices -VsCurrency 'eur'

        $script:marketRefreshState.Entries.Crypto.Request | Should -BeNullOrEmpty
        $script:cryptoCache.RetryAtUtc | Should -BeGreaterThan ([datetimeoffset]::UtcNow)
    }

    It 'keeps dispatcher input under 250 milliseconds while a real market worker waits for its source' {
        $releasePath = Join-Path $TestDrive 'market-release.signal'
        $script:marketRefreshState.Definitions = $productionDefinitions + @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    $deadline = [datetime]::UtcNow.AddSeconds(10)
    while (-not [System.IO.File]::Exists('__RELEASE__')) {
        if ([datetime]::UtcNow -ge $deadline) { throw 'Fixture interaction did not arrive' }
        Start-Sleep -Milliseconds 10
    }
    Start-Sleep -Milliseconds 100
    [pscustomobject]@{ date = '2026-11-14'; rates = [pscustomobject]@{ EUR = 0.9 } }
}
'@.Replace('__RELEASE__', $releasePath.Replace("'", "''"))
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-ForexRates
        $elapsed.Stop()
        $elapsed.Elapsed.TotalMilliseconds | Should -BeLessThan 250
        $request = $script:marketRefreshState.Entries.FX.Request
        Update-MarketDataContent
        [object]::ReferenceEquals($request, $script:marketRefreshState.Entries.FX.Request) |
            Should -BeTrue
        $interaction = @{ Count = 0; MaxMilliseconds = 0.0; Last = [datetime]::UtcNow }
        $window = [System.Windows.Window]::new()
        $window.Width = 250; $window.Height = 150; $window.ShowInTaskbar = $false
        $window.Content = $marketDataContent
        $timer = [System.Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [timespan]::FromMilliseconds(20)
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        $action = {
            $now = [datetime]::UtcNow
            if (-not $request.AsyncResult.IsCompleted) {
                $interaction.Count++
                $interaction.MaxMilliseconds = [math]::Max(
                    $interaction.MaxMilliseconds, ($now - $interaction.Last).TotalMilliseconds)
                [System.IO.File]::WriteAllText($releasePath, 'release')
            }
            $interaction.Last = $now
            if ($request.AsyncResult.IsCompleted -or $now -ge $deadline) { $window.Close() }
        }.GetNewClosure()
        try {
            $timer.Add_Tick($action)
            $window.Add_Loaded({
                    $interaction.Last = [datetime]::UtcNow
                    $timer.Start()
                }.GetNewClosure())
            [void]$window.ShowDialog()
        }
        finally {
            $timer.Stop()
            $timer.Remove_Tick($action)
            if ($window.IsVisible) { $window.Close() }
        }
        $interaction.Count | Should -BeGreaterThan 0
        $interaction.MaxMilliseconds | Should -BeLessThan 250
        Wait-FixtureMarket
        $script:fxCache.Data.Base | Should -Be 'USD'
    }

    It 'disposes pending market requests through the production dashboard cleanup' {
        $script:marketRefreshState.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    Start-Sleep -Seconds 3
    [pscustomobject]@{ date = '2026-11-14'; rates = [pscustomobject]@{ EUR = 0.9 } }
}
'@
        $null = Get-ForexRates
        $coordinator = $script:marketRefreshState.Coordinator
        $request = $script:marketRefreshState.Entries.FX.Request
        $cleanup = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.TryStatementAst] -and
                    $node.Body.Extent.Text -match '\$window\.ShowDialog\(\)' -and
                    $null -ne $node.Finally
            }, $true)
        $dashboardLifetime = @{ Active = $true }
        $timers = @(
            foreach ($i in 1..6) {
                $fixture = [pscustomobject]@{}
                $fixture | Add-Member -MemberType ScriptMethod -Name Stop -Value {}
                $fixture | Add-Member -MemberType ScriptMethod -Name Remove_Tick -Value { param($action) }
                $fixture
            }
        )
        $timer, $marketDataTimer, $stockQuoteTimer, $marketOverviewTimer, $mapOverlayTimer, $globeSpinTimer = $timers
        $countdownAction = {}; $stockQuoteAction = {}; $newsRefreshAction = {}; $marketRefreshAction = {}; $mapRefreshAction = {}
        $script:stockQuoteCoordinator = $null
        $script:newsRefreshCoordinator = $null
        $script:mapRefreshState = $null
        $script:notifyIcon = $null
        $window = [pscustomobject]@{}
        $window | Add-Member -MemberType ScriptMethod -Name ShowDialog -Value { throw 'Fixture exit' }
        { . ([scriptblock]::Create($cleanup.Extent.Text)) } | Should -Throw
        $dashboardLifetime.Active | Should -BeFalse
        $coordinator.IsDisposed | Should -BeTrue
        $request.IsDisposed | Should -BeTrue
    }
}

Describe 'Alpha Vantage daily supplement' {
    BeforeEach {
        $cachePath = Join-Path $TestDrive "av-$([guid]::NewGuid()).json"
        $items = @(@{ Id = 'IWM'; Name = 'IWM proxy' }, @{ Id = 'EFA'; Name = 'EFA proxy' }, @{ Id = 'EEM'; Name = 'EEM proxy' })
        Mock Start-Sleep {}
    }

    It 'stops at the quota notice, skips remaining items, and makes no further requests the same UTC day' {
        Mock Invoke-RestMethod {
            if ($Uri -match 'symbol=IWM&') {
                return [pscustomobject]@{ 'Global Quote' = [pscustomobject]@{
                        '05. price' = '200'; '07. latest trading day' = '2026-11-13'; '10. change percent' = '1.5%' } }
            }
            [pscustomobject]@{ Note = 'Thank you for using Alpha Vantage! Our standard API rate limit is 25 requests per day.' }
        }

        $first = @(Invoke-AlphaVantageDailySupplement -ApiKey 'secret' -CachePath $cachePath -Function GLOBAL_QUOTE -Items $items)
        $second = @(Invoke-AlphaVantageDailySupplement -ApiKey 'secret' -CachePath $cachePath -Function GLOBAL_QUOTE -Items $items)

        Should -Invoke Invoke-RestMethod -Times 2 -Exactly
        $first.Count | Should -Be 1
        $first[0].Symbol | Should -Be 'IWM'
        $first[0].Change | Should -Be 1.5
        $second.Count | Should -Be 1
        $second[0].Price | Should -Be 200
    }

    It 'retries items on a new UTC day while keeping the previous values' {
        [pscustomobject]@{
            FetchedUtcDate = '2000-01-01'; Attempted = @('IWM', 'EFA', 'EEM')
            Items = @([pscustomobject]@{ Symbol = 'EFA'; Name = 'EFA proxy'; Price = 80; Change = 0; AsOf = '1999-12-31'; Source = 'Alpha Vantage' })
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cachePath
        Mock Invoke-RestMethod { throw 'offline' }

        $rows = @(Invoke-AlphaVantageDailySupplement -ApiKey 'secret' -CachePath $cachePath -Function GLOBAL_QUOTE -Items $items)

        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        $rows.Count | Should -Be 1
        $rows[0].Price | Should -Be 80
    }

    It 'cross-converts USD-quoted supplementary FX pairs into the selected base currency' {
        $script:fxCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
        Mock Invoke-ForexReferenceFetch {
            [pscustomobject]@{ Base = 'EUR'; Date = '2026-11-13'; Rates = @(
                    [pscustomobject]@{ Currency = 'USD'; Rate = 1.1; Source = 'Frankfurter' }) }
        }
        Mock Invoke-AlphaVantageDailySupplement {
            @([pscustomobject]@{ Symbol = 'AED'; Name = 'UAE dirham'; Price = 3.6725; Change = 0; AsOf = '2026-11-13'; Source = 'Alpha Vantage' })
        }

        $fx = Invoke-ForexFetch -BaseCurrency 'EUR' -AlphaVantageKey 'secret' -SupplementCachePath $cachePath `
            -AllowedSourceIds @('frankfurter', 'alpha-vantage')

        $aed = @($fx.Rates | Where-Object Currency -eq 'AED')[0]
        $aed.Rate | Should -Be 4.0398
        $aed.Source | Should -Be 'Alpha Vantage'
        @($fx.Rates).Count | Should -Be 2
    }

    It 'skips the FX supplement when Alpha Vantage is not an eligible source' {
        Mock Invoke-ForexReferenceFetch {
            [pscustomobject]@{ Base = 'USD'; Date = '2026-11-13'; Rates = @([pscustomobject]@{ Currency = 'EUR'; Rate = 0.9; Source = 'Frankfurter' }) }
        }
        Mock Invoke-AlphaVantageDailySupplement { throw 'must not be called' }

        $fx = Invoke-ForexFetch -BaseCurrency 'USD' -AlphaVantageKey 'secret' -SupplementCachePath $cachePath -AllowedSourceIds @('frankfurter')

        @($fx.Rates).Count | Should -Be 1
        Should -Invoke Invoke-AlphaVantageDailySupplement -Times 0
    }
}