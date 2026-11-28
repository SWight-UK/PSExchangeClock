BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\MarketMapLayers.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'), [ref]$tokens, [ref]$errors)
    foreach ($name in @('Add-MapMarker', 'Add-ClusterMarker', 'New-CountdownCard',
            'Initialize-WorldMap', 'Show-ExchangeFlyout', 'Toggle-ExchangeCluster', 'Close-ExchangeFlyout')) {
        $definition = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        if ($definition) { . ([scriptblock]::Create($definition.Extent.Text)) }
    }
    $shellXaml = Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw
    $spinRegistration = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                $node.Expression.Extent.Text -eq '$globeSpinTimer' -and $node.Member.Value -eq 'Add_Tick'
        }, $true)
    $spinTickBody = $spinRegistration.Arguments[0].ScriptBlock.EndBlock.Extent.Text
    . ([scriptblock]::Create("function Invoke-FixtureGlobeSpin {`n$spinTickBody`n}"))
    function Fetch-LiveFeedData {}
    function Draw-FlatContinents {}
    function Draw-GlobeContinents {}
    function Draw-GlobeOutline {}
    function Draw-OverlayLegend {}
    function Draw-MapFeedStatus {}
    function Update-DashboardResponsiveLayout {}
    function Get-StatusColor { '#777777' }
    function Get-ClusterPriorityColor { '#777777' }
    function Get-ExchangeStatus { [pscustomobject]@{ Status = 'Closed'; Text = 'Closed (fixture)' } }
    function Convert-LatLonToCanvas {
        param($Lat, $Lon, $Width, $Height)
        @{ X = $Width / 2 + $Lon; Y = $Height / 2 - $Lat
            Visible = $null -eq $script:fixtureHiddenLon -or $Lon -ne $script:fixtureHiddenLon }
    }
    function Start-Process {
        param($FilePath, $ErrorAction)
        throw 'Live browser access is blocked in exchange fixtures.'
    }
    function Invoke-FixtureEnter {
        param([System.Windows.Controls.Button]$Control)
        $null = $Control.Focus()
        $key = [System.Windows.Input.KeyEventArgs]::new(
            [System.Windows.Input.Keyboard]::PrimaryDevice,
            [System.Windows.PresentationSource]::FromVisual($Control), 0, [System.Windows.Input.Key]::Enter)
        $key.RoutedEvent = [System.Windows.Input.Keyboard]::KeyDownEvent
        $Control.RaiseEvent($key)
    }
    function Show-FixtureExchangeWindow {
        param([System.Windows.Window]$Window, [scriptblock]$Action)
        try {
            $Window.Show()
            $Window.Dispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
            & $Action
        }
        finally { $Window.Close() }
    }
}

Describe 'Keyboard exchange workflows' {
    BeforeEach {
        $window = [System.Windows.Window]::new()
        $window.Width = 450; $window.Height = 350; $window.ShowInTaskbar = $false
        $window.Resources.MergedDictionaries.Add([System.Windows.Markup.XamlReader]::Parse($shellXaml))
        $root = [System.Windows.Controls.Grid]::new()
        $canvasMap = [System.Windows.Controls.Canvas]::new()
        $canvasMap.Width = 400; $canvasMap.Height = 300; $canvasMap.Focusable = $true
        $null = $root.Children.Add($canvasMap)
        $flyoutPanel = [System.Windows.Controls.Border]::new()
        $flyoutPanel.Visibility = 'Collapsed'; $flyoutPanel.Width = 200; $flyoutPanel.HorizontalAlignment = 'Right'
        $flyoutStack = [System.Windows.Controls.StackPanel]::new()
        $btnCloseFlyout = [System.Windows.Controls.Button]::new(); $btnCloseFlyout.Content = 'Close details'
        $flyoutTitle = [System.Windows.Controls.TextBlock]::new()
        $flyoutContent = [System.Windows.Controls.StackPanel]::new()
        $null = $flyoutStack.Children.Add($btnCloseFlyout)
        $null = $flyoutStack.Children.Add($flyoutTitle)
        $null = $flyoutStack.Children.Add($flyoutContent)
        $flyoutPanel.Child = $flyoutStack; $null = $root.Children.Add($flyoutPanel)
        $outside = [System.Windows.Controls.Button]::new()
        $outside.Content = 'Toolbar'; $outside.Width = 80; $outside.Height = 24
        $outside.HorizontalAlignment = 'Left'; $outside.VerticalAlignment = 'Bottom'
        $null = $root.Children.Add($outside)
        $initializeWorldMap = Get-Command Initialize-WorldMap
        $btnZoomReset = $outside
        $window.Content = $root
        $marketDataPanel = [System.Windows.Controls.Border]::new()
        $chkExchangeLocations = [System.Windows.Controls.CheckBox]::new()
        $chkExchangeLocations.IsChecked = $true
        $chkFinancialCentres = [System.Windows.Controls.CheckBox]::new()
        $chkFinancialCentres.IsChecked = $false
        $chkTZBoundaries = [System.Windows.Controls.CheckBox]::new()
        $chkTZBoundaries.IsChecked = $false
        $chkShowGridLines = [System.Windows.Controls.CheckBox]::new()
        $chkShowGridLines.IsChecked = $false
        $chkPoliticalBounds = [System.Windows.Controls.CheckBox]::new()
        $chkPoliticalBounds.IsChecked = $false
        $chkTimeZoneBands = [System.Windows.Controls.CheckBox]::new()
        $chkTimeZoneBands.IsChecked = $false
        $chkTerminator = [System.Windows.Controls.CheckBox]::new()
        $chkTerminator.IsChecked = $false
        $chkEarthquakes = [System.Windows.Controls.CheckBox]::new()
        $chkEarthquakes.IsChecked = $false
        $chkVolcanoes = [System.Windows.Controls.CheckBox]::new()
        $chkVolcanoes.IsChecked = $false
        $chkNaturalEvents = [System.Windows.Controls.CheckBox]::new()
        $chkNaturalEvents.IsChecked = $false
        $chkSubmarineCables = [System.Windows.Controls.CheckBox]::new()
        $chkSubmarineCables.IsChecked = $false
        $chkPowerPlants = [System.Windows.Controls.CheckBox]::new()
        $chkPowerPlants.IsChecked = $false
        $chkDatacenters = [System.Windows.Controls.CheckBox]::new()
        $chkDatacenters.IsChecked = $false
        $chkConflictZones = [System.Windows.Controls.CheckBox]::new()
        $chkConflictZones.IsChecked = $false
        $txtMapLayerStatus = [System.Windows.Controls.TextBlock]::new()
        $script:mapUnavailableLayers = @()
        $script:mapLayerFailures = @{}
        $cmbMapStyle = [System.Windows.Controls.ComboBox]::new()
        $style = [System.Windows.Controls.ComboBoxItem]::new(); $style.Tag = 'VectorDark'
        $null = $cmbMapStyle.Items.Add($style); $cmbMapStyle.SelectedIndex = 0
        $script:mapProjection = 'Flat'
        $script:fixtureHiddenLon = $null
        $exchangeLocationsAvailability = [pscustomobject]@{ allowed = $true; attribution = 'Keyboard fixture'; reason = $null }
        $financialCentresAvailability = [pscustomobject]@{ allowed = $true; attribution = 'Keyboard fixture'; reason = $null }
        $dataCentersAvailability = [pscustomobject]@{ allowed = $true; attribution = 'Keyboard fixture'; reason = $null }
        $timeZoneBoundariesAvailability = [pscustomobject]@{ allowed = $true; attribution = 'Keyboard fixture'; reason = $null }
        $script:globeCenterLon = 0.0; $script:globeSpinning = $true; $script:globeDragging = $false
        $script:mapMarkers = @{}; $script:mapClusters = @{}; $script:cardElements = @{}
        $script:expandedCluster = $null; $script:currentFlyoutCode = $null
        $script:flyoutReturnControl = $null
        $row = [pscustomobject]@{
            Code = 'AAA'; Symbol = 'AAA'; DisplayName = 'Fixture Alpha Exchange'
            City = 'Fixture city'; Country = 'Fixture country'; Latitude = 0.0; Longitude = -60.0
            TimeZoneId = 'UTC'; OpenTime = '09:00'; CloseTime = '17:00'
            LunchBreakStart = $null; LunchBreakEnd = $null; IsActive = $true
            CountdownText = '01:00:00'; CurrentLocalTime = '12:00:00'
        }
        $script:exchangeRows = @($row)
        $script:marketMapExchangeLocations = @($row)
        $script:exchangeDetails = @{}
        $initialize = Get-Command Initialize-WorldMap
        $enter = Get-Command Invoke-FixtureEnter
        Initialize-DashboardExchangeDetailsKeyboard -Panel $flyoutPanel -CloseButton $btnCloseFlyout `
            -CloseCommand (Get-Command Close-ExchangeFlyout)
    }

    It 'opens details from a native map button and returns focus to its replacement after redraw' {
        $close = Get-Command Close-ExchangeFlyout -ErrorAction SilentlyContinue
        $result = @{ Native = $false; Label = $null; FocusedClose = $false; Returned = $false
            SameShape = $false; FocusColor = $null }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            $entry = $script:mapMarkers.AAA
            $result.Native = $entry.Button -is [System.Windows.Controls.Button]
            if (-not $result.Native) { return }
            $result.Label = [System.Windows.Automation.AutomationProperties]::GetName($entry.Button)
            $result.SameShape = [object]::ReferenceEquals($entry.Marker, $entry.Button.Content)
            $null = $entry.Button.Focus()
            $null = $entry.Button.ApplyTemplate()
            $result.FocusColor = $entry.Button.Template.FindName('focusBorder', $entry.Button).BorderBrush.Color.ToString()
            & $enter -Control $entry.Button
            $result.FocusedClose = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $btnCloseFlyout)
            & $initialize
            & $close
            $result.Returned = [object]::ReferenceEquals(
                [System.Windows.Input.Keyboard]::FocusedElement, $script:mapMarkers.AAA.Button)
        }
        $result.Native | Should -BeTrue
        $result.Label | Should -Match 'Fixture Alpha Exchange'
        $result.SameShape | Should -BeTrue
        $result.FocusColor | Should -Be '#FF00CC66'
        $result.FocusedClose | Should -BeTrue
        $result.Returned | Should -BeTrue
        $flyoutPanel.Visibility | Should -Be 'Collapsed'
    }

    It 'keeps keyboard focus on a map exchange through repeated real renderer calls' {
        $result = @{ Restored = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            $button = $script:mapMarkers.AAA.Button
            if ($null -eq $button) { return }
            $null = $button.Focus()
            1..3 | ForEach-Object { & $initialize }
            $result.Restored = [object]::ReferenceEquals(
                [System.Windows.Input.Keyboard]::FocusedElement, $script:mapMarkers.AAA.Button)
        }
        $result.Restored | Should -BeTrue
    }

    It 'opens a countdown card with Enter while preserving the existing status binding targets' {
        $card = New-CountdownCard -Row $row
        $card | Should -BeOfType ([System.Windows.Controls.Button])
        [object]::ReferenceEquals($script:cardElements.AAA.Border, $card.Content) | Should -BeTrue
        $null = $root.Children.Add($card)
        Show-FixtureExchangeWindow -Window $window -Action { & $enter -Control $card }
        $script:currentFlyoutCode | Should -Be 'AAA'
        $flyoutTitle.Text | Should -Match 'Fixture Alpha Exchange'
    }

    It 'expands and collapses clustered exchanges with Enter without losing keyboard focus' {
        $second = $row | Select-Object *
        $second.Code = 'BBB'; $second.Symbol = 'BBB'; $second.DisplayName = 'Fixture Beta Exchange'
        $script:exchangeRows = @($row, $second)
        $script:marketMapExchangeLocations = @($row, $second)
        $result = @{ Expanded = $false; Collapsed = $false; Focused = $false; MemberFocused = $false; NextMember = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            $button = $script:mapClusters['AAA|BBB'].Button
            if ($null -eq $button) { return }
            & $enter -Control $button
            $result.Expanded = $script:mapMarkers.Count -eq 2 -and $script:expandedCluster -eq 'AAA|BBB'
            $first = $script:mapMarkers[$script:mapClusters['AAA|BBB'].Codes[0]].Button
            $result.MemberFocused = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $first)
            $null = $first.MoveFocus([System.Windows.Input.TraversalRequest]::new([System.Windows.Input.FocusNavigationDirection]::Next))
            $next = $script:mapMarkers[$script:mapClusters['AAA|BBB'].Codes[1]].Button
            $result.NextMember = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $next)
            $button = $script:mapClusters['AAA|BBB'].Button
            if ($null -eq $button) { return }
            & $enter -Control $button
            $result.Collapsed = $script:mapMarkers.Count -eq 0 -and $null -eq $script:expandedCluster
            $result.Focused = [object]::ReferenceEquals(
                [System.Windows.Input.Keyboard]::FocusedElement, $script:mapClusters['AAA|BBB'].Button)
        }
        $result.Expanded | Should -BeTrue
        $result.MemberFocused | Should -BeTrue
        $result.NextMember | Should -BeTrue
        $result.Collapsed | Should -BeTrue
        $result.Focused | Should -BeTrue
    }

    It 'opens exchange websites through the same native keyboard link boundary as news' {
        Mock Start-Process {}
        $script:exchangeDetails.AAA = [pscustomobject]@{
            PrimaryIndex = 'Fixture index'; MarketCapUSD = 'Unknown'; ListedCompanies = 1
            CurrencySymbol = '$'; Currency = 'USD'; Founded = 2000; Regulator = 'Fixture regulator'
            Website = 'https://fixture.invalid/exchange'; Description = 'Fixture description'
        }
        $show = Get-Command Show-ExchangeFlyout
        $fixtureFlyoutContent = $flyoutContent
        $result = @{ Native = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $show -ExchangeCode AAA
            $links = @($fixtureFlyoutContent.Children |
                Where-Object { $_ -is [System.Windows.Controls.Panel] } |
                ForEach-Object { $_.Children } |
                Where-Object { $_ -is [System.Windows.Controls.Button] })
            if (-not $links.Count) { return }
            $result.Native = $true
            & $enter -Control $links[0]
        }
        $result.Native | Should -BeTrue
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://fixture.invalid/exchange' }
    }

    It 'closes details with Escape and restores focus through the captured close command' {
        $result = @{ Handled = $false; Returned = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            & $enter -Control $script:mapMarkers.AAA.Button
            $key = [System.Windows.Input.KeyEventArgs]::new(
                [System.Windows.Input.Keyboard]::PrimaryDevice,
                [System.Windows.PresentationSource]::FromVisual($flyoutPanel), 0, [System.Windows.Input.Key]::Escape)
            $key.RoutedEvent = [System.Windows.Input.Keyboard]::PreviewKeyDownEvent
            $flyoutPanel.RaiseEvent($key)
            $result.Handled = $key.Handled
            $result.Returned = [object]::ReferenceEquals(
                [System.Windows.Input.Keyboard]::FocusedElement, $script:mapMarkers.AAA.Button)
        }
        $result.Handled | Should -BeTrue
        $result.Returned | Should -BeTrue
        $flyoutPanel.Visibility | Should -Be 'Collapsed'
    }

    It 'pauses globe rotation while a map control has keyboard focus and resumes outside the map' {
        $result = @{ Paused = $false; Resumed = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            $script:mapProjection = 'Globe'
            $null = $script:mapMarkers.AAA.Button.Focus()
            Invoke-FixtureGlobeSpin
            $result.Paused = $script:globeCenterLon -eq 0
            $null = $outside.Focus()
            Invoke-FixtureGlobeSpin
            $result.Resumed = $script:globeCenterLon -eq 0.5
        }
        $result.Paused | Should -BeTrue
        $result.Resumed | Should -BeTrue
    }

    It 'moves focus to a visible map toolbar control when the focused exchange disappears' {
        $result = @{ Fallback = $false }
        Show-FixtureExchangeWindow -Window $window -Action {
            & $initialize
            $null = $script:mapMarkers.AAA.Button.Focus()
            $script:fixtureHiddenLon = -60.0
            & $initialize
            $result.Fallback = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $outside)
        }
        $result.Fallback | Should -BeTrue
    }

    It 'shows a sanitized inline error for an exchange website instead of hiding browser failures' {
        Mock Start-Process { throw 'Fixture browser failed: https://fixture.invalid/?token=fixture-secret' }
        $metadata = [System.Windows.Controls.TextBlock]::new(); $metadata.Text = 'Website'
        $content = [System.Windows.Controls.TextBlock]::new(); $content.Text = 'Fixture website'
        $button = New-DashboardLinkButton -Content $content -Metadata $metadata -Uri 'https://fixture.invalid/exchange' `
            -Name 'Fixture exchange website' -Description 'Open fixture website.' -LinkType 'exchange website'
        $null = $root.Children.Add($button)
        Show-FixtureExchangeWindow -Window $window -Action { & $enter -Control $button }
        $metadata.Text | Should -Match 'Cannot open exchange website'
        $metadata.Text | Should -Not -Match 'fixture-secret'
        Should -Invoke Start-Process -Times 1 -Exactly
    }

    It 'captures dashboard-local exchange commands when the helper executes inside a real module' {
        $helper = Join-Path $moduleRoot 'Private\Presentation\DashboardAccessibility.ps1'
        $fixture = New-Module -ArgumentList $helper -ScriptBlock {
            param($Helper)
            . $Helper
            function Invoke-LocalExchangeFixture {
                param($State)
                function Show-ExchangeFlyout {
                    param($ExchangeCode, $Invoker)
                    $State.Code = $ExchangeCode
                }
                $button = New-DashboardExchangeButton -Content ([System.Windows.Shapes.Ellipse]::new()) `
                    -Code AAA -Name 'Fixture exchange'
                $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
            }
            Export-ModuleMember -Function Invoke-LocalExchangeFixture
        }
        $state = @{ Code = $null }
        & $fixture { param($State); Invoke-LocalExchangeFixture -State $State } $state
        $state.Code | Should -Be 'AAA'
    }
}
