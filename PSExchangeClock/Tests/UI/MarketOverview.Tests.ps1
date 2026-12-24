BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName WindowsBase
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\MarketActivity.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\ExchangeSessionService.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\MarketOverviewService.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\MarketOverview.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\MapOverlayRefresh.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\SolarBoundary.ps1')

    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    [xml]$viewXml = Get-Content (Join-Path $moduleRoot 'Views\MarketOverview.xaml') -Raw
    $viewReader = [System.Xml.XmlNodeReader]::new($viewXml)
    $script:view = [Windows.Markup.XamlReader]::Load($viewReader)
    [xml]$themeXml = Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw
    $themeReader = [System.Xml.XmlNodeReader]::new($themeXml)
    $view.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load($themeReader))
}

Describe 'Market overview view' {
    It 'filters fixture exchanges and shows selected state, local time, source, and activity freshness' {
        $sessions = @(
            [pscustomobject]@{
                exchangeId = 'XNYS'; name = 'New York Stock Exchange'; region = 'North America'
                state = 'open'; localTime = [datetime]::Parse('2026-03-09T10:00:00')
                timeZoneId = 'Eastern Standard Time'; sourceId = 'fixture-schedule'
                nextBoundaryAtUtc = [DateTimeOffset]::Parse('2026-03-09T20:00:00Z')
                nextBoundaryType = 'close'; holidayCoverageStatus = 'verified'
            }
            [pscustomobject]@{
                exchangeId = 'XTKS'; name = 'Tokyo Stock Exchange'; region = 'Asia'
                state = 'break'; localTime = [datetime]::Parse('2026-03-09T12:00:00')
                timeZoneId = 'Tokyo Standard Time'; sourceId = 'fixture-schedule'
            }
        )
        $activity = New-MarketActivity -ExchangeId 'XNYS' -SourceId 'fixture-volume' `
            -Value 1250 -Unit 'contracts' -Interval '1 day' `
            -ObservedAtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')) `
            -RetrievedAtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:02Z')) -Freshness delayed

        Set-MarketOverviewData -View $view -Sessions $sessions -Activities @($activity) `
            -ActivityAvailabilityMessage 'No activity source is approved.'

        $regionFilter = $view.FindName('cmbMarketOverviewRegion')
        $grid = $view.FindName('gridMarketOverview')
        $regionFilter.SelectedItem | Should -Be 'All regions'
        @($grid.ItemsSource).Count | Should -Be 2
        $regionFilter.SelectedItem = 'Asia'
        @($grid.ItemsSource).Count | Should -Be 1
        $grid.SelectedItem = @($grid.ItemsSource | Where-Object exchangeId -eq 'XTKS')[0]
        $grid.SelectedItem.exchangeId | Should -Be 'XTKS'

        $regionFilter.SelectedItem = 'All regions'
        $grid.SelectedItem = @($grid.ItemsSource | Where-Object exchangeId -eq 'XNYS')[0]
        $grid.SelectedItem.activityDisplay | Should -Match '1250 contracts'
        $grid.SelectedItem.activityDisplay | Should -Match 'delayed'
        $grid.SelectedItem.nextBoundaryDisplay | Should -Be 'Next close: 2026-03-09 16:00 local'
        $view.FindName('txtMarketOverviewDetails').Text | Should -Match 'Eastern Standard Time'
        $view.FindName('txtMarketOverviewDetails').Text | Should -Match 'fixture-schedule'
        $view.FindName('txtMarketOverviewDetails').Text | Should -Match 'Next close: 2026-03-09 16:00 local'
    }

    It 'labels the next boundary as uncertain when holiday coverage is unverified' {
        $session = [pscustomobject]@{
            exchangeId = 'XNYS'; name = 'New York Stock Exchange'; region = 'North America'
            state = 'unknown'; localTime = [datetime]::Parse('2026-03-09T10:00:00')
            timeZoneId = 'Eastern Standard Time'; sourceId = 'fixture-schedule'
            nextBoundaryAtUtc = [DateTimeOffset]::Parse('2026-03-09T20:00:00Z')
            nextBoundaryType = 'close'; holidayCoverageStatus = 'unverified'
        }
        Set-MarketOverviewData -View $view -Sessions @($session)

        $grid = $view.FindName('gridMarketOverview')
        $grid.SelectedItem.nextBoundaryDisplay | Should -Match 'Schedule uncertain \(holiday coverage unverified\)'
    }

    It 'labels provisional early-close boundaries explicitly' {
        $session = [pscustomobject]@{
            exchangeId = 'XNYS'; name = 'New York Stock Exchange'; region = 'North America'
            state = 'unknown'; localTime = [datetime]::Parse('2026-12-24T12:00:00')
            timeZoneId = 'Eastern Standard Time'; sourceId = 'fixture-schedule'
            nextBoundaryAtUtc = [DateTimeOffset]::Parse('2026-12-24T18:00:00Z')
            nextBoundaryType = 'close'; holidayCoverageStatus = 'unverified'
            earlyCloseCoverageStatus = 'unverified'; isEarlyClose = $true
            closeAtUtc = [DateTimeOffset]::Parse('2026-12-24T18:00:00Z')
        }
        Set-MarketOverviewData -View $view -Sessions @($session)

        $grid = $view.FindName('gridMarketOverview')
        $grid.SelectedItem = @($grid.ItemsSource)[0]
        $display = $grid.SelectedItem.nextBoundaryDisplay
        $display | Should -Match '^Early close: 2026-12-24 13:00 local'
        $display | Should -Match 'early-close time estimated'
    }

    It 'surfaces unavailable and failed schedule status without presenting records as live' {
        Set-MarketOverviewData -View $view -Sessions @() -Activities @() `
            -FailureMessage 'Exchange schedule is unavailable.'

        $view.FindName('txtMarketOverviewStatus').Text | Should -Be 'Exchange schedule is unavailable.'
        @($view.FindName('gridMarketOverview').ItemsSource).Count | Should -Be 0
    }

    Context 'Refresh continuity and activity provenance' {
        BeforeEach {
            $view = [Windows.Markup.XamlReader]::Parse(
                (Get-Content (Join-Path $moduleRoot 'Views\MarketOverview.xaml') -Raw))
            $view.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Parse(
                (Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw)))
            $sessions = @(
                [pscustomobject]@{
                    exchangeId = 'XNYS'; name = 'New York Stock Exchange'; region = 'North America'
                    state = 'open'; localTime = [datetime]::Parse('2026-03-09T10:00:00')
                    timeZoneId = 'Eastern Standard Time'; sourceId = 'fixture-schedule'
                }
                [pscustomobject]@{
                    exchangeId = 'XTKS'; name = 'Tokyo Stock Exchange'; region = 'Asia'
                    state = 'break'; localTime = [datetime]::Parse('2026-03-09T12:00:00')
                    timeZoneId = 'Tokyo Standard Time'; sourceId = 'fixture-schedule'
                }
            )
            Set-MarketOverviewData -View $view -Sessions $sessions
            $grid = $view.FindName('gridMarketOverview')
            $regionFilter = $view.FindName('cmbMarketOverviewRegion')
            $details = $view.FindName('txtMarketOverviewDetails')
        }

        It 'preserves the region, selected exchange and keyboard column while updating selected details' {
            $regionFilter.SelectedItem = 'Asia'
            $selected = @($grid.ItemsSource)[0]
            $grid.SelectedItem = $selected
            $grid.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($selected, $grid.Columns[3])
            $sessions[1].state = 'open'
            $sessions[1].localTime = $sessions[1].localTime.AddMinutes(30)

            Set-MarketOverviewData -View $view -Sessions @($sessions[1], $sessions[0])

            $regionFilter.SelectedItem | Should -Be 'Asia'
            $grid.SelectedItem.exchangeId | Should -Be 'XTKS'
            $grid.CurrentCell.Item.exchangeId | Should -Be 'XTKS'
            $grid.CurrentCell.Column | Should -Be $grid.Columns[3]
            $details.Text | Should -Match 'State: open'
            $details.Text | Should -Match '12:30:00'
            $details.Text | Should -Match 'Tokyo Standard Time'
        }

        It 'clears details when the selected exchange disappears without resetting a valid region' {
            $regionFilter.SelectedItem = 'Asia'
            $grid.SelectedItem = @($grid.ItemsSource)[0]
            $replacement = [pscustomobject]@{
                exchangeId = 'XHKG'; name = 'Hong Kong Exchange'; region = 'Asia'; state = 'closed'
                localTime = [datetime]::Parse('2026-03-09T11:00:00')
                timeZoneId = 'China Standard Time'; sourceId = 'fixture-schedule'
            }
            Set-MarketOverviewData -View $view -Sessions @($replacement, $sessions[0])

            $regionFilter.SelectedItem | Should -Be 'Asia'
            $grid.SelectedItem | Should -BeNullOrEmpty
            $details.Text | Should -Be 'Select an exchange for its time zone and source details.'
        }

        It 'keeps rendered grid keyboard focus and the current column through a refresh' {
            $window = [System.Windows.Window]::new()
            $window.Width = 900; $window.Height = 550; $window.ShowInTaskbar = $false
            $window.Content = $view
            try {
                $window.Show()
                $window.UpdateLayout()
                $selected = @($grid.ItemsSource)[0]
                $grid.SelectedItem = $selected
                $grid.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($selected, $grid.Columns[3])
                [void]$grid.Focus()
                $grid.IsKeyboardFocusWithin | Should -BeTrue

                Set-MarketOverviewData -View $view -Sessions @($sessions[1], $sessions[0])
                $window.UpdateLayout()

                $grid.IsKeyboardFocusWithin | Should -BeTrue
                $grid.CurrentCell.Item.exchangeId | Should -Be 'XNYS'
                $grid.CurrentCell.Column | Should -Be $grid.Columns[3]
                $focused = [System.Windows.Input.Keyboard]::FocusedElement
                $focused | Should -BeOfType ([System.Windows.Controls.DataGridCell])
                $focused.DataContext.exchangeId | Should -Be 'XNYS'
                $focused.Column | Should -Be $grid.Columns[3]
                $key = [System.Windows.Input.KeyEventArgs]::new(
                    [System.Windows.Input.Keyboard]::PrimaryDevice,
                    [System.Windows.PresentationSource]::FromVisual($grid), 0,
                    [System.Windows.Input.Key]::Up)
                $key.RoutedEvent = [System.Windows.Input.Keyboard]::KeyDownEvent
                ([System.Windows.Input.Keyboard]::FocusedElement).RaiseEvent($key)
                $grid.SelectedItem.exchangeId | Should -Be 'XTKS'
                $details.Text | Should -Match 'Tokyo Stock Exchange'
            }
            finally { $window.Close() }
        }

        It 'uses all regions when a region disappears and clears selection on failure' {
            $regionFilter.SelectedItem = 'Asia'
            $grid.SelectedItem = @($grid.ItemsSource)[0]
            Set-MarketOverviewData -View $view -Sessions @($sessions[0])
            $regionFilter.SelectedItem | Should -Be 'All regions'
            @($grid.ItemsSource).Count | Should -Be 1
            $grid.SelectedItem | Should -BeNullOrEmpty

            $grid.SelectedItem = @($grid.ItemsSource)[0]
            Set-MarketOverviewData -View $view -Sessions @() -FailureMessage 'Schedule failed.'
            $grid.SelectedItem | Should -BeNullOrEmpty
            $details.Text | Should -Not -Match 'New York'
            $view.FindName('txtMarketOverviewStatus').Text | Should -Be 'Schedule failed.'
        }

        It 'retains cached observation and retrieval times, interval and proxy identity on refresh' {
            $activity = New-MarketActivity -ExchangeId 'XNYS' -SourceId 'fixture-volume' `
                -Value 1250 -Unit 'contracts' -Interval '1 day' `
                -ObservedAtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')) `
                -RetrievedAtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:02Z')) `
                -Freshness cached -IsProxy -ProxyLabel 'Fixture futures volume'
            $grid.SelectedItem = @($grid.ItemsSource | Where-Object exchangeId -eq 'XNYS')[0]
            Set-MarketOverviewData -View $view -Sessions $sessions -Activities @($activity)

            $grid.SelectedItem.exchangeId | Should -Be 'XNYS'
            $details.Text | Should -Match 'State: open'
            $details.Text | Should -Match '1250 contracts'
            $details.Text | Should -Match 'Interval: 1 day'
            $details.Text | Should -Match 'cached'
            $details.Text | Should -Match 'Proxy: Fixture futures volume'
            $details.Text | Should -Match 'observed 2026-03-09 14:00:00 UTC'
            $details.Text | Should -Match 'retrieved 2026-03-09 14:00:02 UTC'
            $activity.observedAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))
            $activity.retrievedAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T14:00:02Z'))
            $view.FindName('txtMarketOverviewStatus').Text | Should -Match 'Activity available for 1 of 2 exchanges'
            $view.FindName('txtMarketOverviewStatus').Text | Should -Not -Match 'Activity data is unavailable'
        }

        It 'keeps selection and exposes unavailable or missing activity without claiming availability' {
            $activity = New-MarketActivity -ExchangeId 'XTKS' -SourceId 'fixture-volume' `
                -Value 25 -Unit 'contracts' -Interval '1 day' `
                -ObservedAtUtc ([DateTimeOffset]::Parse('2026-03-09T03:00:00Z')) `
                -RetrievedAtUtc ([DateTimeOffset]::Parse('2026-03-09T03:00:02Z')) -Freshness cached
            Set-MarketOverviewData -View $view -Sessions $sessions -Activities @($activity)
            $grid.SelectedItem = @($grid.ItemsSource | Where-Object exchangeId -eq 'XTKS')[0]
            $activity.freshness = 'unavailable'
            Set-MarketOverviewData -View $view -Sessions $sessions -Activities @($activity)
            $details.Text | Should -Match 'unavailable'
            $view.FindName('txtMarketOverviewStatus').Text | Should -Match 'Activity data is unavailable'
            $view.FindName('txtMarketOverviewStatus').Text | Should -Not -Match 'Activity available for'
            Set-MarketOverviewData -View $view -Sessions $sessions `
                -ActivityAvailabilityMessage 'Activity source is unavailable.'

            $grid.SelectedItem.exchangeId | Should -Be 'XTKS'
            $details.Text | Should -Match 'Activity source is unavailable'
            $details.Text | Should -Not -Match '25 contracts|fixture-volume|cached'
        }
    }

    It 'runs the dashboard refresh callback with module-private helpers available' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        try {
            $action = & $module {
                param($marketOverviewView, $root)
                New-MarketOverviewRefreshAction -View $marketOverviewView `
                    -ExchangeDataPath (Join-Path $root 'Data\exchange-data.json') `
                    -HolidayDataPath (Join-Path $root 'Data\holidays.json') `
                    -SourceRegisterPath (Join-Path $root 'Data\data-source-register.json')
            } $view $moduleRoot

            { & $action } | Should -Not -Throw
            $view.FindName('txtMarketOverviewStatus').Text | Should -Not -Match 'not approved|terms-unreviewed'
            $view.FindName('txtMarketOverviewStatus').Text | Should -Not -Match 'Set-MarketOverviewData'
            @($view.FindName('gridMarketOverview').ItemsSource).Count | Should -BeGreaterThan 0
        }
        finally {
            Remove-Module $module.Name -ErrorAction SilentlyContinue
        }
    }

    It 'refreshes map overlays without requiring globe rotation' {
        $script:mapRefreshState = @{ count = 0 }
        function Invoke-MapOverlayRefreshFixture {
            $script:mapRefreshState.count++
        }

        $refreshCommand = Get-Command Invoke-MapOverlayRefreshFixture
        $canvas = [pscustomobject]@{ ActualWidth = 320; ActualHeight = 240 }
        $refreshAction = New-MapOverlayRefreshAction -Canvas $canvas -RefreshCommand $refreshCommand

        try {
            & $refreshAction
            $script:mapRefreshState.count | Should -Be 1
        }
        finally {
            Remove-Item Function:\Invoke-MapOverlayRefreshFixture -ErrorAction SilentlyContinue
            Remove-Variable mapRefreshState -Scope Script -ErrorAction SilentlyContinue
        }
    }

    It 'advances the daylight boundary at a fixed globe orientation as UTC time advances' {
        $morning = Get-SolarBoundaryPosition -AtUtc ([DateTimeOffset]::Parse('2026-03-09T12:00:00Z'))
        $evening = Get-SolarBoundaryPosition -AtUtc ([DateTimeOffset]::Parse('2026-03-09T18:00:00Z'))

        $morning.subSolarLongitudeDegrees | Should -Not -Be $evening.subSolarLongitudeDegrees
        $morning.declinationDegrees | Should -Be $evening.declinationDegrees
    }

    It 'shades the night hemisphere correctly across globe rotations and solar positions' {
        $cases = @(
            @{ CenterLat = 20; CenterLon = 0; Declination = 23.44; SunLon = 0 }
            @{ CenterLat = 45; CenterLon = 170; Declination = 23.44; SunLon = -175 }
            @{ CenterLat = -60; CenterLon = -175; Declination = -23.44; SunLon = 175 }
            @{ CenterLat = 0; CenterLon = 90; Declination = 0; SunLon = 0 }
            @{ CenterLat = 23.44; CenterLon = 0; Declination = 23.44; SunLon = 0 }
            @{ CenterLat = -23.44; CenterLon = 180; Declination = 23.44; SunLon = 0 }
        )
        $mismatches = [System.Collections.Generic.List[string]]::new()
        foreach ($case in $cases) {
            $canvas = [System.Windows.Controls.Canvas]::new()
            Add-GlobeNightOverlay -Canvas $canvas -Width 400 -Height 400 `
                -CenterLat $case.CenterLat -CenterLon $case.CenterLon `
                -Declination $case.Declination -SubSolarLon $case.SunLon

            $polygon = @($canvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polygon] })
            $polygon.Count | Should -BeLessOrEqual 1
            $lines = @($canvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polyline] })
            foreach ($line in $lines) {
                for ($i = 1; $i -lt $line.Points.Count; $i++) {
                    $dx = $line.Points[$i].X - $line.Points[$i - 1].X
                    $dy = $line.Points[$i].Y - $line.Points[$i - 1].Y
                    if ([Math]::Sqrt($dx * $dx + $dy * $dy) -gt 7) {
                        $mismatches.Add("disconnected terminator at center=$($case.CenterLat),$($case.CenterLon)")
                    }
                }
            }
            $geometry = $null
            if ($polygon.Count -eq 1) {
                $geometry = [System.Windows.Media.StreamGeometry]::new()
                $context = $geometry.Open()
                try {
                    $points = $polygon[0].Points
                    $context.BeginFigure($points[0], $true, $true)
                    for ($i = 1; $i -lt $points.Count; $i++) {
                        $context.LineTo($points[$i], $true, $false)
                    }
                }
                finally { $context.Close() }
            }

            $radians = [Math]::PI / 180
            $centerLat = $case.CenterLat * $radians
            $declination = $case.Declination * $radians
            $delta = ($case.SunLon - $case.CenterLon) * $radians
            $sunX = [Math]::Cos($declination) * [Math]::Sin($delta)
            $sunY = -([Math]::Cos($centerLat) * [Math]::Sin($declination) -
                [Math]::Sin($centerLat) * [Math]::Cos($declination) * [Math]::Cos($delta))
            $sunZ = [Math]::Sin($centerLat) * [Math]::Sin($declination) +
                [Math]::Cos($centerLat) * [Math]::Cos($declination) * [Math]::Cos($delta)

            foreach ($x in -0.8, -0.4, 0.0, 0.4, 0.8) {
                foreach ($y in -0.8, -0.4, 0.0, 0.4, 0.8) {
                    $distanceSquared = $x * $x + $y * $y
                    if ($distanceSquared -ge 0.9) { continue }
                    $illumination = $sunX * $x + $sunY * $y +
                        $sunZ * [Math]::Sqrt(1 - $distanceSquared)
                    if ([Math]::Abs($illumination) -lt 0.05) { continue }
                    $point = [System.Windows.Point]::new(200 + 184 * $x, 200 + 184 * $y)
                    $shaded = $null -ne $geometry -and $geometry.FillContains($point)
                    if ($shaded -ne ($illumination -lt 0)) {
                        $mismatches.Add("center=$($case.CenterLat),$($case.CenterLon) point=$x,$y")
                    }
                }
            }
        }
        $mismatches | Should -BeNullOrEmpty
    }

    It 'renders the globe overlay through the dashboard drawing function in module scope' {
        $dashboardPath = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($dashboardPath, [ref]$tokens, [ref]$errors)
        $drawFunction = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Draw-SolarTerminator'
            }, $true)
        $drawFunction | Should -Not -BeNullOrEmpty
        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        try {
            $canvas = [System.Windows.Controls.Canvas]::new()
            & $module {
                param($functionText, $targetCanvas)
                . ([scriptblock]::Create($functionText))
                $canvasMap = $targetCanvas
                $script:mapProjection = 'Globe'
                $script:globeCenterLat = 45
                $script:globeCenterLon = 170
                Draw-SolarTerminator -Width 400 -Height 400
            } $drawFunction.Extent.Text $canvas
            @($canvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polygon] }).Count | Should -Be 1
        }
        finally {
            Remove-Module $module.Name -ErrorAction SilentlyContinue
        }
    }

    It 'adds a high-contrast daylight boundary on satellite map styles' {
        $dashboardPath = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($dashboardPath, [ref]$tokens, [ref]$errors)
        $drawFunction = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Draw-SolarTerminator'
            }, $true)
        $module = Import-Module (Join-Path $moduleRoot 'PSExchangeClock.psd1') -Force -PassThru
        try {
            foreach ($style in @('BlueMarble', 'NightSatellite', 'VectorDark')) {
                $canvas = [System.Windows.Controls.Canvas]::new()
                & $module {
                    param($functionText, $targetCanvas, $styleName)
                    . ([scriptblock]::Create($functionText))
                    function Get-SolarTerminator {
                        param($Width, $Height)
                        @{ Points = @(@{ X = 0; Y = 40 }, @{ X = 200; Y = 80 }, @{ X = 400; Y = 40 }); Declination = 10 }
                    }
                    $canvasMap = $targetCanvas
                    $cmbMapStyle = [pscustomobject]@{ SelectedItem = [pscustomobject]@{ Tag = $styleName } }
                    $script:mapProjection = 'Flat'
                    Draw-SolarTerminator -Width 400 -Height 200
                } $drawFunction.Extent.Text $canvas $style
                $polygon = @($canvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polygon] })[0]
                $lines = @($canvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polyline] })
                if ($style -eq 'VectorDark') {
                    $polygon.Fill.Color.A | Should -Be 64
                    $lines.Count | Should -Be 0
                }
                else {
                    $polygon.Fill.Color.A | Should -Be 128
                    $lines.Count | Should -Be 1
                    $lines[0].Stroke.Color.A | Should -BeGreaterThan 200
                }
            }
        }
        finally {
            Remove-Module $module.Name -ErrorAction SilentlyContinue
        }
    }
}
