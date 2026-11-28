BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\RefreshCoordinator.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
    $dashboardPath = Join-Path $PSScriptRoot '..\..\Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null
    $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        (Resolve-Path $dashboardPath), [ref]$tokens, [ref]$errors)
    $productionFeedDefinition = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Get-MarketNewsFeedDefinitions'
        }, $true)
    if (-not $productionFeedDefinition) { throw 'Dashboard function Get-MarketNewsFeedDefinitions was not found.' }
    $script:productionNewsFeedDefinition = $productionFeedDefinition.Extent.Text.Replace(
        'function Get-MarketNewsFeedDefinitions',
        'function Get-ProductionMarketNewsFeedDefinitions'
    )
    foreach ($name in @('Get-FinancialNews', 'Complete-NewsRefresh', 'Set-NewsRefreshFailure',
            'Refresh-NewsPanel', 'Render-NewsPanel', 'Initialize-NewsFilters',
            'Get-NewsFilterOptions', 'Add-NewsStatus', 'Add-MarketSeparator', 'Format-RelativeTime',
            'Invoke-FinancialNewsFetch', 'ConvertTo-MarketNewsItems', 'Get-MarketNewsFailureCategory')) {
        $definition = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq $name
            }, $true)
        if (-not $definition) { throw "Dashboard function $name was not found." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $workerAssignment = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$script:newsWorker'
        }, $true).Extent.Text
    $definitionsAssignment = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$script:newsWorkerDefinitions'
        }, $true).Extent.Text
    function Get-MarketNewsFeedDefinitions {
        @([pscustomobject]@{ Name = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets' })
    }
    function Update-MarketDataContent {
        $script:newsRenderCount++
        $marketDataContent.Children.Clear()
        Render-NewsPanel -Converter ([System.Windows.Media.BrushConverter]::new())
    }
    function Wait-FixtureNews {
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        while ($script:newsRefreshRequest -and
            -not $script:newsRefreshRequest.AsyncResult.IsCompleted -and
            [datetime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 10
        }
        if ($script:newsRefreshRequest -and
            -not $script:newsRefreshRequest.AsyncResult.IsCompleted) {
            throw 'Fixture news refresh did not complete within five seconds.'
        }
        Complete-NewsRefresh
    }
}

Describe 'Asynchronous dashboard news refresh' {
    BeforeEach {
        $dataDir = $TestDrive
        $script:activeMarketTab = 'News'
        $script:useFixtureData = $false
        $script:newsAllowedSourceIds = @('fixture-feed')
        $marketDataContent = [System.Windows.Controls.StackPanel]::new()
        $txtStatus = [System.Windows.Controls.TextBlock]::new()
        $script:newsCache = @{
            Data = $null; LastFetch = [datetime]::MinValue
            LastAttempt = [datetime]::MinValue; Failures = @(); FailureDetails = @()
            Status = 'Unavailable'; IsRefreshing = $false; Error = $null
        }
        $script:newsFilters = @{ Sources = @(); Categories = @(); Initialized = $false }
        $script:newsRefreshCoordinator = $null
        $script:newsRefreshRequest = $null
        $script:marketRefreshState = $null
        $script:mapRefreshState = $null
        $script:newsRenderCount = 0
        $script:newsWorkerDefinitions = ''
        $script:newsWorker = {
            param($definitions, $dataDirectory, $cache)
            Start-Sleep -Milliseconds 600
            [pscustomobject]@{
                Data = @([pscustomobject]@{
                    Title = 'Fixture headline'; Source = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets'
                    Tier = 1; Published = [datetime]::Now; Link = 'https://example.invalid/news'
                })
                LastFetch = [datetime]::Now; Status = 'Live'; Failures = @()
            }
        }
    }

    AfterEach {
        if ($script:newsRefreshCoordinator) {
            Close-RefreshCoordinator -Coordinator $script:newsRefreshCoordinator
        }
    }

    It 'clears cached headlines and does not request feeds when no source rights are approved' {
        $script:newsAllowedSourceIds = @()
        $script:newsCache.Data = @([pscustomobject]@{
            Title = 'Unapproved headline'; SourceId = 'unreviewed-feed'
        })
        $script:newsCache.LastFetch = [datetime]::Now.AddMinutes(-1)

        $news = @(Get-FinancialNews)

        $news | Should -BeNullOrEmpty
        $script:newsCache.Data | Should -BeNullOrEmpty
        $script:newsCache.LastFetch | Should -Be ([datetime]::MinValue)
        $script:newsCache.Error | Should -Match 'No news source is approved'
        $script:newsRefreshRequest | Should -BeNullOrEmpty
    }

    It 'offers the reviewed EIA and Federal Reserve feeds while excluding unreviewed publishers' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $dataDir = Join-Path $moduleRoot 'Data'
        $script:newsAllowedSourceIds = @(
            foreach ($sourceId in @(
                    'bbc-business', 'cnbc-markets', 'eia-today-in-energy',
                    'federal-reserve-press-releases', 'ecb-press-news', 'sec-press-releases',
                    'nist-news', 'nasa-news-releases', 'census-press-releases',
                    'boe-news', 'bea-news-releases', 'npr-business', 'npr-technology', 'npr-news',
                    'dw-news', 'dw-business', 'pbs-newshour'
                )) {
                $display = Get-SourcePolicyDecision -Sources $register.sources -SourceId $sourceId -Use display
                $persistence = Get-SourcePolicyDecision -Sources $register.sources -SourceId $sourceId -Use persistence
                if ($display.allowed -and $persistence.allowed) { $sourceId }
            }
        )
        . ([scriptblock]::Create($script:productionNewsFeedDefinition))

        $feeds = @(Get-ProductionMarketNewsFeedDefinitions)

        $feeds.SourceId | Should -Contain 'eia-today-in-energy'
        $feeds.SourceId | Should -Contain 'federal-reserve-press-releases'
        $feeds.SourceId | Should -Contain 'ecb-press-news'
        $feeds.SourceId | Should -Contain 'sec-press-releases'
        ($feeds | Where-Object SourceId -eq 'sec-press-releases').UserAgent |
            Should -Match 'PSExchangeClock'
        $feeds.SourceId | Should -Not -Contain 'bbc-business'
        $feeds.SourceId | Should -Not -Contain 'cnbc-markets'
        ($feeds | Where-Object SourceId -eq 'nist-news').Category | Should -Be 'Technology'
        ($feeds | Where-Object SourceId -eq 'nasa-news-releases').Category | Should -Be 'General'
        ($feeds | Where-Object SourceId -eq 'census-press-releases').Category | Should -Be 'Business'
        ($feeds | Where-Object SourceId -eq 'boe-news').Category | Should -Be 'Central Banking'
        ($feeds | Where-Object SourceId -eq 'bea-news-releases').Category | Should -Be 'Economy'
        ($feeds | Where-Object SourceId -eq 'npr-business').Name | Should -Match '^NPR'
        $feeds.SourceId | Should -Contain 'npr-technology'
        $feeds.SourceId | Should -Contain 'npr-news'
        ($feeds | Where-Object SourceId -eq 'dw-news').Category | Should -Be 'General'
        ($feeds | Where-Object SourceId -eq 'dw-business').Category | Should -Be 'Business'
        ($feeds | Where-Object SourceId -eq 'pbs-newshour').Category | Should -Be 'General'
    }

    It 'shows sanitized source-specific failures in the news status line' {
        $script:newsCache.Status = 'Partial'
        $script:newsCache.LastFetch = [datetime]::Now
        $script:newsCache.LastAttempt = [datetime]::Now
        $script:newsCache.Failures = @('Federal Reserve')
        $script:newsCache.FailureDetails = @('Federal Reserve (invalid XML feed)')
        $marketDataContent.Children.Clear()

        Add-NewsStatus -Converter ([System.Windows.Media.BrushConverter]::new())

        $marketDataContent.Children[0].Text | Should -Match 'Federal Reserve \(invalid XML feed\)'
    }

    It 'parses a Federal Reserve RSS document with a leading UTF-8 BOM' {
        $content = [string][char]0xFEFF + '<rss><channel><item><title>Fed fixture</title><link>https://example.invalid/fed</link></item></channel></rss>'
        $feed = [pscustomobject]@{
            Name = 'Federal Reserve'; SourceId = 'federal-reserve-press-releases'
            Category = 'Central Banking'; Tier = 1; Format = 'Rss'; ItemLimit = 5
        }

        $items = @(ConvertTo-MarketNewsItems -Feed $feed -XmlContent $content)

        $items.Count | Should -Be 1
        $items[0].Title | Should -Be 'Fed fixture'
        $items[0].Link | Should -Be 'https://example.invalid/fed'
    }

    It 'reports HTTP status and malformed XML as useful feed failure categories' {
        $httpException = [System.Net.Http.HttpRequestException]::new(
            'Fixture forbidden', $null, [System.Net.HttpStatusCode]::Forbidden
        )
        $httpError = [System.Management.Automation.ErrorRecord]::new(
            $httpException, 'FixtureHttpError',
            [System.Management.Automation.ErrorCategory]::InvalidOperation, $null
        )
        $invalidXmlError = $null
        try {
            $null = ConvertTo-MarketNewsItems -Feed ([pscustomobject]@{ Format = 'Rss' }) `
                -XmlContent '<rss><channel>'
        }
        catch {
            $invalidXmlError = $_
        }

        Get-MarketNewsFailureCategory -ErrorRecord $httpError | Should -Be 'HTTP 403'
        Get-MarketNewsFailureCategory -ErrorRecord $invalidXmlError | Should -Be 'invalid XML feed'
    }

    It 'shows synthetic news and filter options in fixture mode without requesting a provider' {
        $script:useFixtureData = $true
        $script:newsAllowedSourceIds = @()
        $script:newsCache.Data = @([pscustomobject]@{
            Title = 'Offline fixture headline'; Source = 'Offline demo'
            SourceId = 'fixture-local'; Category = 'Markets'
        })
        $script:newsCache.Status = 'Fixture'

        $news = @(Get-FinancialNews -ForceRefresh)
        $options = Get-NewsFilterOptions

        $news[0].Title | Should -Be 'Offline fixture headline'
        $options.Sources | Should -Contain 'Offline demo'
        $options.Categories | Should -Contain 'Markets'
        $script:newsCache.Status | Should -Be 'Fixture'
        $script:newsRefreshRequest | Should -BeNullOrEmpty
        $script:newsRefreshCoordinator | Should -BeNullOrEmpty
    }

    It 'returns without waiting for a slow feed and keeps dispatcher interaction responsive' {
        $releasePath = Join-Path $TestDrive 'news-release.signal'
        $script:newsWorker = {
            param($definitions, $dataDirectory, $cache)
            $release = Join-Path $dataDirectory 'news-release.signal'
            $deadline = [datetime]::UtcNow.AddSeconds(10)
            while (-not [System.IO.File]::Exists($release)) {
                if ([datetime]::UtcNow -ge $deadline) { throw 'Fixture interaction did not arrive.' }
                Start-Sleep -Milliseconds 10
            }
            Start-Sleep -Milliseconds 150
            [pscustomobject]@{
                Data = @([pscustomobject]@{
                    Title = 'Fixture headline'; Source = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets'
                    Published = [datetime]::Now; Link = 'https://example.invalid/news'
                })
                LastFetch = [datetime]::Now; Status = 'Live'; Failures = @()
            }
        }
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-FinancialNews
        $elapsed.Stop()
        $elapsed.Elapsed.TotalMilliseconds | Should -BeLessThan 250
        $script:newsRefreshRequest.AsyncResult.IsCompleted | Should -BeFalse
        $script:newsCache.IsRefreshing | Should -BeTrue

        Render-NewsPanel -Converter ([System.Windows.Media.BrushConverter]::new())
        $refresh = @($marketDataContent.Children |
            Where-Object { $_ -is [System.Windows.Controls.Button] })[0]
        $refresh.IsEnabled | Should -BeFalse
        @($marketDataContent.Children | Where-Object Text -like '*Loading financial news*').Count |
            Should -Be 1
        $interaction = @{ Count = 0; MaxMilliseconds = 0.0; Last = [datetime]::UtcNow }
        $window = [System.Windows.Window]::new()
        $window.Width = 250; $window.Height = 150; $window.ShowInTaskbar = $false
        $window.Content = $marketDataContent
        $timer = [System.Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [timespan]::FromMilliseconds(20)
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        $requestForTimer = $script:newsRefreshRequest
        $action = {
            $now = [datetime]::UtcNow
            if (-not $requestForTimer.AsyncResult.IsCompleted) {
                $interaction.Count++
                $interaction.MaxMilliseconds = [math]::Max(
                    $interaction.MaxMilliseconds, ($now - $interaction.Last).TotalMilliseconds)
                [System.IO.File]::WriteAllText($releasePath, 'release')
            }
            $interaction.Last = $now
            if ($requestForTimer.AsyncResult.IsCompleted -or $now -ge $deadline) {
                $window.Close()
            }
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
        Wait-FixtureNews
        $script:newsCache.Data[0].Title | Should -Be 'Fixture headline'
        $script:newsCache.IsRefreshing | Should -BeFalse
    }

    It 'deduplicates render and manual refresh requests while preserving cached timestamps' {
        $timestamp = [datetime]::Now.AddMinutes(-10)
        $script:newsCache.Data = @([pscustomobject]@{ Title = 'Previous headline' })
        $script:newsCache.LastFetch = $timestamp
        $script:newsCache.Status = 'Live'
        @(Get-FinancialNews)[0].Title | Should -Be 'Previous headline'
        $request = $script:newsRefreshRequest
        $null = Get-FinancialNews -ForceRefresh
        [object]::ReferenceEquals($request, $script:newsRefreshRequest) | Should -BeTrue
        $script:newsRefreshCoordinator.InFlight.Count | Should -Be 1
        $script:newsCache.LastFetch | Should -Be $timestamp
        $script:newsCache.Status | Should -Be 'Cached'
        Wait-FixtureNews
        $script:newsCache.Status | Should -Be 'Live'
        $script:newsCache.LastFetch | Should -BeGreaterThan $timestamp
    }

    It 'retains cached news and shows a failure without immediately retrying a failed worker' {
        $timestamp = [datetime]::Now.AddMinutes(-10)
        $script:newsCache.Data = @([pscustomobject]@{
            Title = 'Previous headline'; Source = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets'
            Published = $timestamp; Link = 'https://example.invalid/previous'
        })
        $script:newsCache.LastFetch = $timestamp
        $script:newsWorker = { throw 'Fixture worker failure' }
        $null = Get-FinancialNews
        Wait-FixtureNews
        $script:newsCache.Data[0].Title | Should -Be 'Previous headline'
        $script:newsCache.LastFetch | Should -Be $timestamp
        $script:newsCache.Status | Should -Be 'Cached'
        $script:newsCache.Error | Should -Not -BeNullOrEmpty
        $script:newsCache.IsRefreshing | Should -BeFalse
        $script:newsRefreshRequest | Should -BeNullOrEmpty
        @($marketDataContent.Children | Where-Object Text -like '*Refresh failed*').Count |
            Should -Be 1
        $null = Get-FinancialNews
        $script:newsRefreshRequest | Should -BeNullOrEmpty
    }

    It 'applies partial news without resetting filters or replacing a different active tab' {
        $script:newsFilters = @{ Sources = @('Fixture'); Categories = @(); Initialized = $true }
        $script:newsWorker = {
            param($definitions, $dataDirectory, $cache)
            [pscustomobject]@{
                Data = @([pscustomobject]@{
                    Title = 'Partial headline'; Source = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets'
                    Published = [datetime]::Now; Link = 'https://example.invalid/partial'
                })
                LastFetch = [datetime]::Now; Status = 'Partial'; Failures = @('Other fixture')
            }
        }
        $null = Get-FinancialNews
        $script:activeMarketTab = 'FX'
        Wait-FixtureNews
        $script:newsRenderCount | Should -Be 0
        $script:newsCache.Status | Should -Be 'Partial'
        $script:newsCache.Failures | Should -Contain 'Other fixture'
        $script:newsFilters.Categories.Count | Should -Be 0
        $script:activeMarketTab = 'News'
        Update-MarketDataContent
        $script:newsRenderCount | Should -Be 1
        $script:newsRefreshRequest | Should -BeNullOrEmpty
        @($marketDataContent.Children | Where-Object Text -eq 'No stories match the selected filters').Count |
            Should -Be 1
        $filterExpander = @($marketDataContent.Children | Where-Object { $_ -is [System.Windows.Controls.Expander] })
        $filterExpander.Count | Should -Be 1
        $filterExpander[0].IsExpanded | Should -BeFalse
        $filterExpander[0].Header | Should -Be 'Filters: 1/1 sources, 0/1 categories'
        @($filterExpander[0].Content.Children | ForEach-Object { $_.Children } |
            Where-Object { $_ -is [System.Windows.Controls.CheckBox] }).Count | Should -Be 2
    }

    It 'treats an empty failed refresh as unavailable without advancing the successful timestamp' {
        $script:newsWorker = {
            param($definitions, $dataDirectory, $cache)
            [pscustomobject]@{
                Data = $cache.Data; LastFetch = $cache.LastFetch
                Status = 'Unavailable'; Failures = @('Fixture')
            }
        }
        $null = Get-FinancialNews
        Wait-FixtureNews
        $script:newsCache.Status | Should -Be 'Unavailable'
        $script:newsCache.LastFetch | Should -Be ([datetime]::MinValue)
        $script:newsCache.Failures | Should -Contain 'Fixture'
        $script:newsRefreshRequest | Should -BeNullOrEmpty
    }

    It 'runs the production news worker and parser with isolated HTTP fixtures and partial-source failure' {
        . ([scriptblock]::Create($workerAssignment))
        . ([scriptblock]::Create($definitionsAssignment))
        $script:newsWorkerDefinitions += @'

function Get-MarketNewsFeedDefinitions {
    @(
        [pscustomobject]@{ Name = 'Fixture'; SourceId = 'fixture-feed'; Category = 'Markets'; Tier = 1; Format = 'Rss'; ItemLimit = 5; Url = 'https://example.invalid/rss' }
        [pscustomobject]@{ Name = 'Failed fixture'; SourceId = 'other-fixture'; Category = 'Markets'; Tier = 1; Format = 'Rss'; ItemLimit = 5; Url = 'https://example.invalid/failure' }
    )
}
function Invoke-WebRequest {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction, $Headers)
    if ($Uri -ne 'https://example.invalid/rss') { throw 'Fixture source unavailable' }
    [pscustomobject]@{ Content = '<rss><channel><item><title>Production parser fixture</title><link>https://example.invalid/story</link><pubDate>2026-11-14T20:00:00Z</pubDate></item></channel></rss>' }
}
'@
        $null = Get-FinancialNews
        Wait-FixtureNews
        $script:newsCache.Status | Should -Be 'Partial'
        @($script:newsCache.Data)[0].Title | Should -Be 'Production parser fixture'
        @($script:newsCache.Data)[0].Source | Should -Be 'Fixture'
        @($script:newsCache.Data)[0].Published | Should -Be ([datetime]::Parse('2026-11-14T20:00:00Z').ToUniversalTime())
        @($script:newsCache.Data)[0].RetrievedAt | Should -BeOfType ([datetime])
        @($script:newsCache.Data)[0].Link | Should -Be 'https://example.invalid/story'
        $script:newsCache.Failures | Should -Contain 'Failed fixture'
        $script:newsCache.FailureDetails | Should -Contain 'Failed fixture (request failed)'
        $script:newsCache.LastFetch | Should -BeGreaterThan ([datetime]::MinValue)
    }

    It 'cancels the pending news worker and disposes its coordinator when the dashboard exits' {
        $null = Get-FinancialNews
        $coordinator = $script:newsRefreshCoordinator
        $request = $script:newsRefreshRequest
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
        $script:notifyIcon = $null
        $window = [pscustomobject]@{}
        $window | Add-Member -MemberType ScriptMethod -Name ShowDialog -Value { throw 'Fixture exit' }
        { . ([scriptblock]::Create($cleanup.Extent.Text)) } | Should -Throw
        $dashboardLifetime.Active | Should -BeFalse
        $coordinator.IsDisposed | Should -BeTrue
        $request.IsDisposed | Should -BeTrue
        $request.StopReason | Should -Be 'cancelled'
    }
}
