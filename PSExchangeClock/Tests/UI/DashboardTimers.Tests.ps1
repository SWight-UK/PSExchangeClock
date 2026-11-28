BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $path = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null
    $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        $path, [ref]$tokens, [ref]$errors)
}

Describe 'Dashboard timer lifetime' {
    It 'preserves dashboard-local controls in captured timer callbacks and ignores ticks after shutdown' {
        $assignments = @(
            foreach ($name in @('$countdownAction', '$stockQuoteAction', '$newsRefreshAction', '$marketRefreshAction', '$mapRefreshAction')) {
                $assignment = $dashboardAst.Find({
                        param($node)
                        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                            $node.Left.Extent.Text -eq $name
                    }, $true)
                $assignment.Extent.Text
            }
        )
        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        try {
            $text = & $module {
                param($callbackAssignments)
                $clock = [System.Windows.Controls.TextBox]::new()
                $dashboardLifetime = @{ Active = $true }
                function Update-AllDisplays { $clock.AppendText('countdown;') }
                function Complete-StockQuote { $clock.AppendText('stock;') }
                function Complete-NewsRefresh { $clock.AppendText('news;') }
                function Complete-MarketRefresh { $clock.AppendText('market;') }
                function Complete-MapRefresh { $clock.AppendText('map;') }
                foreach ($assignment in $callbackAssignments) {
                    . ([scriptblock]::Create($assignment))
                }
                $window = [System.Windows.Window]::new()
                $window.Width = 200
                $window.Height = 100
                $window.ShowInTaskbar = $false
                $window.Content = $clock
                $timer = [System.Windows.Threading.DispatcherTimer]::new()
                $timer.Interval = [timespan]::FromMilliseconds(20)
                $timer.Add_Tick($countdownAction)
                $timer.Add_Tick($stockQuoteAction)
                $timer.Add_Tick($newsRefreshAction)
                $timer.Add_Tick($marketRefreshAction)
                $timer.Add_Tick($mapRefreshAction)
                $closeAction = { $window.Close() }.GetNewClosure()
                $timer.Add_Tick($closeAction)
                try {
                    $timer.Start()
                    [void]$window.ShowDialog()
                }
                finally {
                    $timer.Stop()
                    if ($window.IsVisible) { $window.Close() }
                }
                $dashboardLifetime.Active = $false
                Remove-Item Function:\Update-AllDisplays
                Remove-Item Function:\Complete-StockQuote
                Remove-Item Function:\Complete-NewsRefresh
                Remove-Item Function:\Complete-MarketRefresh
                Remove-Item Function:\Complete-MapRefresh
                & $countdownAction
                & $stockQuoteAction
                & $newsRefreshAction
                & $marketRefreshAction
                & $mapRefreshAction
                $clock.Text
            } $assignments
            $text | Should -Be 'countdown;stock;news;market;map;'
        }
        finally {
            Remove-Module $module.Name -ErrorAction SilentlyContinue
        }
    }

    It 'stops all six dashboard timers when showing the window fails' {
        $path = Join-Path $PSScriptRoot '..\..\Public\New-StockExchangeCountdownDashboard.ps1'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            (Resolve-Path $path), [ref]$tokens, [ref]$errors)
        $cleanup = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.TryStatementAst] -and
                    $node.Body.Extent.Text -match '\$window\.ShowDialog\(\)' -and
                    $null -ne $node.Finally
            }, $true)
        $cleanup | Should -Not -BeNullOrEmpty
        $dashboardLifetime = @{ Active = $true }
        $timers = @(
            foreach ($i in 1..6) {
                $fixture = [pscustomobject]@{ Stopped = $false; HandlerRemoved = $false }
                $fixture | Add-Member -MemberType ScriptMethod -Name Stop -Value { $this.Stopped = $true }
                $fixture | Add-Member -MemberType ScriptMethod -Name Remove_Tick -Value {
                    param($action)
                    $this.HandlerRemoved = $true
                }
                $fixture
            }
        )
        $timer, $marketDataTimer, $stockQuoteTimer, $marketOverviewTimer, $mapOverlayTimer, $globeSpinTimer = $timers
        $countdownAction = {}
        $stockQuoteAction = {}
        $newsRefreshAction = {}
        $marketRefreshAction = {}
        $mapRefreshAction = {}
        $historicalRefreshAction = {}
        $historicalChartState = $null
        $script:stockQuoteCoordinator = $null
        $script:newsRefreshCoordinator = $null
        $script:marketRefreshState = $null
        $script:mapRefreshState = $null
        $script:notifyIcon = $null
        $window = [pscustomobject]@{}
        $window | Add-Member -MemberType ScriptMethod -Name ShowDialog -Value { throw 'Fixture window failure' }

        { . ([scriptblock]::Create($cleanup.Extent.Text)) } | Should -Throw
        $dashboardLifetime.Active | Should -BeFalse
        @($timers | Where-Object { -not $_.Stopped }).Count | Should -Be 0
        $timer.HandlerRemoved | Should -BeTrue
        $stockQuoteTimer.HandlerRemoved | Should -BeTrue
    }
}

Describe 'Exchange schedule refresh stays off the network' {
    It 'reloads the curated catalog for <Case> without any network call' -TestCases @(
        @{ Case = 'a forced refresh'; Force = $true; CacheAgeDays = 1 }
        @{ Case = 'an expired startup cache'; Force = $false; CacheAgeDays = 45 }
    ) {
        param($Case, $Force, $CacheAgeDays)
        $outputPath = Join-Path $TestDrive "exchange-$CacheAgeDays.json"
        [pscustomobject]@{
            LastUpdated = (Get-Date).AddDays(-$CacheAgeDays).ToString('o')
            Exchanges = @([pscustomobject]@{ Code = 'OLD' })
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $outputPath -Encoding utf8

        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        Mock -ModuleName PSExchangeClock Invoke-WebRequest { Start-Sleep -Seconds 30; throw 'network used' }
        Mock -ModuleName PSExchangeClock Invoke-RestMethod { Start-Sleep -Seconds 30; throw 'network used' }
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        $exchanges = @(& $module { param($Path, $ForceRefresh)
                Get-StockExchangeData -OutputPath $Path -ForceRefresh:$ForceRefresh } $outputPath $Force)
        $elapsed.Stop()

        $elapsed.Elapsed.TotalSeconds | Should -BeLessThan 5
        $exchanges.Count | Should -Be 20
        $exchanges.Code | Should -Not -Contain 'OLD'
        Should -Invoke -ModuleName PSExchangeClock Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke -ModuleName PSExchangeClock Invoke-RestMethod -Times 0 -Exactly
    }

    It 'routes the dashboard refresh button through the local schedule reload' {
        $reload = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Invoke-ExchangeScheduleReload'
            }, $true)
        $reload | Should -Not -BeNullOrEmpty
        $reload.Extent.Text | Should -Not -Match 'Invoke-WebRequest|Invoke-RestMethod|scraperPath'

        $click = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                    $node.Expression.Extent.Text -eq '$btnRefresh' -and $node.Member.Extent.Text -eq 'Add_Click'
            }, $true)
        $click.Extent.Text | Should -Match 'Invoke-ExchangeScheduleReload'
        $dashboardAst.Extent.Text | Should -Not -Match '\$scraperPath'
    }
}
