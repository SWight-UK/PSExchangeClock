BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\DashboardMarketRefresh.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\MarketOverview.ps1')
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'), [ref]$tokens, [ref]$errors)
    $xamlAssignment = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$xaml'
        }, $true)
    $literal = $xamlAssignment.Right.Find({
            param($node)
            $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
        }, $true)
    if (-not $literal) { throw 'The dashboard XAML literal was not found.' }
    $dashboardXaml = $literal.Value
    $settingsXaml = Get-Content (Join-Path $moduleRoot 'Views\Settings.xaml') -Raw
    $shellXaml = Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw
    foreach ($name in @('New-ThemedComboBox', 'Get-StatusColor', 'New-CountdownCard', 'Show-ExchangeFlyout',
            'Render-FxPanel', 'Render-CryptoPanel', 'Render-IndicesPanel', 'Render-CommoditiesPanel',
            'Add-MarketDataRow', 'Add-MarketSeparator', 'Format-RelativeTime', 'Add-MarketRefreshStatus',
            'Get-ForexRates', 'Get-CryptoPrices', 'Get-StockIndices', 'Get-CommodityPrices')) {
        $definition = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    function Start-Process {
        param($FilePath, $ErrorAction)
        throw 'Live browser access is blocked in accessibility fixtures.'
    }
    function Get-DashboardApiKeyForRequest {
        param($CredentialName)
        if ($CredentialName -eq 'CoinMarketCap') { return $null }
        throw 'Real credential access is blocked in accessibility fixtures.'
    }
    function Get-FixtureTextContrastRatio {
        param([System.Windows.Media.Color]$Foreground, [System.Windows.Media.Color]$Background)
        if ($Foreground.A -ne 255 -or $Background.A -ne 255) {
            throw 'Contrast fixtures require opaque foreground and background colours.'
        }
        $luminance = foreach ($color in @($Foreground, $Background)) {
            $channels = foreach ($channel in @($color.R, $color.G, $color.B)) {
                $value = $channel / 255.0
                if ($value -le 0.04045) { $value / 12.92 }
                else { [math]::Pow(($value + 0.055) / 1.055, 2.4) }
            }
            0.2126 * $channels[0] + 0.7152 * $channels[1] + 0.0722 * $channels[2]
        }
        ([math]::Max($luminance[0], $luminance[1]) + 0.05) /
            ([math]::Min($luminance[0], $luminance[1]) + 0.05)
    }
    function Get-FixtureOpaqueBackground {
        param([System.Windows.FrameworkElement]$Control)
        $element = $Control
        while ($null -ne $element) {
            if ($element.PSObject.Properties['Background'] -and
                $element.Background -is [System.Windows.Media.SolidColorBrush] -and $element.Background.Color.A -eq 255) {
                return $element.Background.Color
            }
            $parent = [System.Windows.LogicalTreeHelper]::GetParent($element)
            if ($null -eq $parent) { $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($element) }
            $element = $parent
        }
        throw 'An opaque dashboard background was not found for the contrast fixture.'
    }
}

Describe 'Dashboard accessibility foundations' {
    BeforeEach {
        $window = [System.Windows.Markup.XamlReader]::Parse($dashboardXaml)
        $window.Resources.MergedDictionaries.Add([System.Windows.Markup.XamlReader]::Parse($shellXaml))
        $settings = [System.Windows.Markup.XamlReader]::Parse($settingsXaml)
    }

    Context 'Rendered market overview table' {
        BeforeEach {
            $overview = [System.Windows.Markup.XamlReader]::Parse(
                (Get-Content (Join-Path $moduleRoot 'Views\MarketOverview.xaml') -Raw))
            $overview.Resources.MergedDictionaries.Add([System.Windows.Markup.XamlReader]::Parse($shellXaml))
            $sessions = @(
                foreach ($code in @('AAA', 'BBB')) {
                    [pscustomobject]@{
                        exchangeId = $code; name = "Fixture $code"; region = 'Fixture region'; state = 'closed'
                        localTime = [datetime]::Parse('2026-03-09T10:00:00')
                        timeZoneId = 'UTC'; sourceId = 'fixture-schedule'
                    }
                }
            )
            Set-MarketOverviewData -View $overview -Sessions $sessions
            $table = $overview.FindName('gridMarketOverview')
            $fixtureWindow = [System.Windows.Window]::new()
            $fixtureWindow.Width = 800; $fixtureWindow.Height = 500; $fixtureWindow.ShowInTaskbar = $false
            $fixtureWindow.Content = $overview
            $fixtureWindow.Show()
            $fixtureWindow.UpdateLayout()
        }

        AfterEach { $fixtureWindow.Close() }

        It 'meets unrounded 4.5 to 1 contrast for rendered unselected rows and headers on dark surfaces' {
            foreach ($item in $table.ItemsSource) {
                $row = $table.ItemContainerGenerator.ContainerFromItem($item)
                $row | Should -Not -BeNullOrEmpty
                foreach ($column in $table.Columns) {
                    $text = $column.GetCellContent($item)
                    $text | Should -Not -BeNullOrEmpty
                    $ratio = Get-FixtureTextContrastRatio -Foreground $text.Foreground.Color `
                        -Background (Get-FixtureOpaqueBackground -Control $text)
                    $ratio | Should -BeGreaterOrEqual 4.5 -Because "the $($column.Header) text needs readable contrast"
                }
                $row.Background.Color | Should -Be $overview.FindResource('DashboardSurfaceBrush').Color
            }
            $headers = [collections.generic.Queue[System.Windows.DependencyObject]]::new()
            $headers.Enqueue($table)
            $checkedHeaders = 0
            while ($headers.Count) {
                $element = $headers.Dequeue()
                if ($element -is [System.Windows.Controls.Primitives.DataGridColumnHeader] -and $element.Column) {
                    $ratio = Get-FixtureTextContrastRatio -Foreground $element.Foreground.Color `
                        -Background (Get-FixtureOpaqueBackground -Control $element)
                    $ratio | Should -BeGreaterOrEqual 4.5
                    $checkedHeaders++
                }
                for ($index = 0; $index -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($element); $index++) {
                    $headers.Enqueue([System.Windows.Media.VisualTreeHelper]::GetChild($element, $index))
                }
            }
            $checkedHeaders | Should -Be $table.Columns.Count
        }

        It 'keeps selected cell text readable with visible keyboard focus after selection and focus moves away' {
            $item = @($table.ItemsSource)[0]
            $table.SelectedItem = $item
            $table.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($item, $table.Columns[0])
            $text = $table.Columns[0].GetCellContent($item)
            $cell = [System.Windows.Media.VisualTreeHelper]::GetParent($text)
            while ($cell -isnot [System.Windows.Controls.DataGridCell]) {
                if ($null -eq $cell) { throw 'Rendered exchange cell was not found.' }
                $cell = [System.Windows.Media.VisualTreeHelper]::GetParent($cell)
            }
            [void]$cell.Focus()
            $fixtureWindow.UpdateLayout()
            $cell.IsKeyboardFocusWithin | Should -BeTrue
            $ratio = Get-FixtureTextContrastRatio -Foreground $text.Foreground.Color `
                -Background (Get-FixtureOpaqueBackground -Control $text)
            $ratio | Should -BeGreaterOrEqual 4.5
            $focusRatio = Get-FixtureTextContrastRatio -Foreground $cell.BorderBrush.Color `
                -Background (Get-FixtureOpaqueBackground -Control $cell)
            $focusRatio | Should -BeGreaterOrEqual 3
            [void]$overview.FindName('cmbMarketOverviewRegion').Focus()
            $fixtureWindow.UpdateLayout()
            $cell.IsSelected | Should -BeTrue
            $ratio = Get-FixtureTextContrastRatio -Foreground $text.Foreground.Color `
                -Background (Get-FixtureOpaqueBackground -Control $text)
            $ratio | Should -BeGreaterOrEqual 4.5
        }

        It 'keeps the state and activity legend visible and wraps enlarged table text at the minimum window size' {
            $overview.FontSize = 18
            $fixtureWindow.UpdateLayout()
            $legend = $overview.FindName('txtMarketOverviewLegend')
            $legend | Should -Not -BeNullOrEmpty
            $legend.Text | Should -Match 'open.*closed.*pre-market.*break.*holiday.*unknown'
            $legend.Text | Should -Match 'unit.*interval.*source'
            $legend.Text | Should -Match 'liquidity'
            [System.Windows.Automation.AutomationProperties]::GetName($legend) | Should -Not -BeNullOrEmpty
            $position = $legend.TranslatePoint([System.Windows.Point]::new(0, 0), $overview)
            $position.Y | Should -BeGreaterOrEqual 0
            ($position.Y + $legend.ActualHeight) | Should -BeLessOrEqual $overview.ActualHeight
            $legend.ActualHeight | Should -BeGreaterOrEqual (
                $legend.DesiredSize.Height - $legend.Margin.Top - $legend.Margin.Bottom)
            $ratio = Get-FixtureTextContrastRatio -Foreground $legend.Foreground.Color `
                -Background (Get-FixtureOpaqueBackground -Control $legend)
            $ratio | Should -BeGreaterOrEqual 4.5
            $text = $table.Columns[4].GetCellContent(@($table.ItemsSource)[0])
            $text.FontSize | Should -Be 18
            $text.TextWrapping | Should -Be ([System.Windows.TextWrapping]::Wrap)
            $row = $table.ItemContainerGenerator.ContainerFromItem(@($table.ItemsSource)[0])
            $row.ActualHeight | Should -BeGreaterOrEqual $text.DesiredSize.Height
        }
    }

    It 'labels every named primary control in the real dashboard and credential views without exposing entered secrets' {
        $password = $settings.FindName('txtFredKey')
        $password.Password = 'fixture-secret'
        Initialize-DashboardAccessibility -Window $window -SettingsView $settings
        foreach ($view in @(
                @{ Xml = [xml]$dashboardXaml; Root = $window },
                @{ Xml = [xml]$settingsXaml; Root = $settings }
            )) {
            foreach ($node in $view.Xml.SelectNodes('//*')) {
                if ($node.LocalName -notin @('Button', 'ToggleButton', 'CheckBox', 'ComboBox',
                        'PasswordBox', 'TextBox', 'DataGrid', 'GridSplitter', 'TabControl', 'TabItem')) { continue }
                $name = $node.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
                if (-not $name) { continue }
                $control = $view.Root.FindName($name)
                $control | Should -Not -BeNullOrEmpty
                [System.Windows.Automation.AutomationProperties]::GetName($control) |
                    Should -Not -BeNullOrEmpty -Because "$name needs a meaningful accessible name"
                [System.Windows.Automation.AutomationProperties]::GetHelpText($control) |
                    Should -Not -BeNullOrEmpty -Because "$name needs action guidance"
                $control.ToolTip | Should -Not -BeNullOrEmpty -Because "$name needs a tooltip"
            }
        }
        [System.Windows.Automation.AutomationProperties]::GetName($window.FindName('btnZoomIn')) |
            Should -Be 'Zoom in on map'
        [System.Windows.Automation.AutomationProperties]::GetName($password) | Should -Be 'FRED API key'
        $password.ToolTip | Should -Not -Match 'fixture-secret'
        $password.Password | Should -Be 'fixture-secret'
    }

    It 'preserves an existing rich tooltip when adding accessibility metadata' {
        $control = [System.Windows.Controls.Button]::new()
        $tooltip = [System.Windows.Controls.TextBlock]::new()
        $tooltip.Text = 'Fixture source details'
        $control.ToolTip = $tooltip
        Set-DashboardControlAccessibility -Control $control -Name 'Fixture action' -Description 'Perform fixture action.'
        [object]::ReferenceEquals($control.ToolTip, $tooltip) | Should -BeTrue
        [System.Windows.Automation.AutomationProperties]::GetHelpText($control) |
            Should -Be 'Perform fixture action.'
    }

    It 'gives dynamically created currency selectors explicit names and instructions' {
        $control = New-ThemedComboBox -AccessibleName 'FX base currency' -Description 'Choose the base currency for reference exchange rates.'
        [System.Windows.Automation.AutomationProperties]::GetName($control) | Should -Be 'FX base currency'
        $control.ToolTip | Should -Match 'base currency'
        $control.Focusable | Should -BeTrue
        $control.IsTabStop | Should -BeTrue
    }

    It 'opens the overlay controls with keyboard focus, cycles Tab, and returns focus on Escape' {
        $fixtureWindow = [System.Windows.Window]::new()
        $fixtureWindow.Width = 300; $fixtureWindow.Height = 150; $fixtureWindow.ShowInTaskbar = $false
        $button = [System.Windows.Controls.Primitives.ToggleButton]::new()
        $button.Content = 'Overlays'; $fixtureWindow.Content = $button
        $popup = [System.Windows.Controls.Primitives.Popup]::new()
        $popup.PlacementTarget = $button
        $panel = [System.Windows.Controls.StackPanel]::new()
        $first = [System.Windows.Controls.CheckBox]::new(); $first.Content = 'Day and night'
        $second = [System.Windows.Controls.CheckBox]::new(); $second.Content = 'Earthquakes'
        $null = $panel.Children.Add($first); $null = $panel.Children.Add($second)
        $popup.Child = $panel
        Initialize-DashboardOverlayKeyboard -Popup $popup -Button $button -InitialControl $first
        $result = @{ First = $false; Next = $false; Handled = $false; Returned = $false }
        $timer = [System.Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [timespan]::FromMilliseconds(50)
        $action = {
            try {
            $result.First = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $first)
            $null = $first.MoveFocus([System.Windows.Input.TraversalRequest]::new([System.Windows.Input.FocusNavigationDirection]::Next))
            $result.Next = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $second)
            $key = [System.Windows.Input.KeyEventArgs]::new(
                [System.Windows.Input.Keyboard]::PrimaryDevice,
                [System.Windows.PresentationSource]::FromVisual($panel), 0, [System.Windows.Input.Key]::Escape)
            $key.RoutedEvent = [System.Windows.Input.Keyboard]::PreviewKeyDownEvent
            $panel.RaiseEvent($key)
            $result.Handled = $key.Handled
            $result.Returned = [object]::ReferenceEquals([System.Windows.Input.Keyboard]::FocusedElement, $button)
            }
            finally { $fixtureWindow.Close() }
        }.GetNewClosure()
        try {
            $timer.Add_Tick($action)
            $fixtureWindow.Add_Loaded({ $popup.IsOpen = $true; $timer.Start() }.GetNewClosure())
            [void]$fixtureWindow.ShowDialog()
        }
        finally {
            $timer.Stop()
            $popup.IsOpen = $false
            if ($fixtureWindow.IsVisible) { $fixtureWindow.Close() }
        }
        $result.First | Should -BeTrue
        $result.Next | Should -BeTrue
        $result.Handled | Should -BeTrue
        $result.Returned | Should -BeTrue
    }

    It 'uses a native focusable news button and routes keyboard activation to the original article' {
        Mock Start-Process {}
        $panel = [System.Windows.Controls.StackPanel]::new()
        $metadata = [System.Windows.Controls.TextBlock]::new()
        $article = New-DashboardNewsArticleButton -Content $panel -Metadata $metadata `
            -Title 'Fixture headline' -Source 'Fixture news' -Uri 'https://fixture.invalid/article'
        $article | Should -BeOfType ([System.Windows.Controls.Button])
        $article.IsTabStop | Should -BeTrue
        [System.Windows.Automation.AutomationProperties]::GetName($article) | Should -Match 'Fixture headline'
        $fixtureWindow = [System.Windows.Window]::new()
        $fixtureWindow.Width = 300; $fixtureWindow.Height = 150; $fixtureWindow.ShowInTaskbar = $false
        $fixtureWindow.Resources.MergedDictionaries.Add([System.Windows.Markup.XamlReader]::Parse($shellXaml))
        $fixtureWindow.Content = $article
        $focus = @{ Color = $null }
        $fixtureWindow.Add_Loaded({
                try {
                $null = $article.Focus()
                $focus.Color = $article.BorderBrush.Color.ToString()
                $key = [System.Windows.Input.KeyEventArgs]::new(
                    [System.Windows.Input.Keyboard]::PrimaryDevice,
                    [System.Windows.PresentationSource]::FromVisual($article), 0, [System.Windows.Input.Key]::Enter)
                $key.RoutedEvent = [System.Windows.Input.Keyboard]::KeyDownEvent
                $article.RaiseEvent($key)
                }
                finally { $fixtureWindow.Close() }
            }.GetNewClosure())
        try { [void]$fixtureWindow.ShowDialog() }
        finally { if ($fixtureWindow.IsVisible) { $fixtureWindow.Close() } }
        $focus.Color | Should -Be '#FF00CC66'
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://fixture.invalid/article' }
    }

    It 'shows and sanitizes an article-opening error instead of silently swallowing it' {
        Mock Start-Process { throw 'Fixture browser failed: https://fixture.invalid/?token=fixture-secret' }
        $metadata = [System.Windows.Controls.TextBlock]::new()
        Open-DashboardArticle -Uri 'https://fixture.invalid/article' -Metadata $metadata
        $metadata.Text | Should -Match 'Cannot open article'
        $metadata.Text | Should -Not -Match 'fixture-secret'
    }

    It 'reports missing or unsupported article links without invoking a browser' -TestCases @(
        @{ Link = '' }, @{ Link = 'file:///C:/fixture.txt' }
    ) {
        param($Link)
        Mock Start-Process {}
        $metadata = [System.Windows.Controls.TextBlock]::new()
        Open-DashboardArticle -Uri $Link -Metadata $metadata
        $metadata.Text | Should -Match 'absolute HTTP or HTTPS'
        Should -Invoke Start-Process -Times 0 -Exactly
    }

    It 'shows a high-contrast focus outline on the real currency selector template' {
        $control = New-ThemedComboBox -AccessibleName 'FX base currency' -Description 'Choose a reference currency.'
        $control.Items.Add('USD') | Out-Null
        $control.SelectedIndex = 0
        $window.Content = $control
        $window.ShowInTaskbar = $false
        $result = @{ Focused = $false; Color = $null }
        $window.Add_Loaded({
                try {
                    $null = $control.Focus()
                    $control.ApplyTemplate() | Out-Null
                    $result.Focused = $control.IsKeyboardFocusWithin
                    $result.Color = $control.Template.FindName('focusBorder', $control).BorderBrush.Color.ToString()
                }
                finally { $window.Close() }
            }.GetNewClosure())
        try { [void]$window.ShowDialog() }
        finally { if ($window.IsVisible) { $window.Close() } }
        $result.Focused | Should -BeTrue
        $result.Color | Should -Be '#FF00CC66'
    }

    It 'keeps all session-state text at or above 4.5 to 1 on every standard dashboard surface' {
        $converter = [System.Windows.Media.BrushConverter]::new()
        foreach ($status in @('Open', 'ClosingSoon', 'ClosingImminent', 'Closed', 'PreMarket', 'LunchBreak', 'Holiday', 'Unknown')) {
            $foreground = $converter.ConvertFromString((Get-StatusColor -Status $status)).Color
            foreach ($key in @('DashboardBackgroundBrush', 'DashboardSurfaceBrush', 'DashboardBorderBrush')) {
                $background = $window.FindResource($key).Color
                Get-FixtureTextContrastRatio -Foreground $foreground -Background $background |
                    Should -BeGreaterOrEqual 4.5 -Because "$status text must remain readable on $key"
            }
        }
    }

    It 'renders readable countdown-card labels and hours against the actual card background' {
        $script:cardElements = @{}
        $row = [pscustomobject]@{
            Code = 'AAA'; Symbol = 'AAA'; City = 'Fixture city'; DisplayName = 'Fixture exchange'
            OpenTime = '09:00'; CloseTime = '17:00'
        }
        $button = New-CountdownCard -Row $row
        $border = $button.Content
        foreach ($text in $border.Child.Children) {
            Get-FixtureTextContrastRatio -Foreground $text.Foreground.Color -Background $border.Background.Color |
                Should -BeGreaterOrEqual 4.5 -Because "'$($text.Text)' must remain readable on the countdown card"
        }
    }

    It 'keeps the exit action and refresh timestamp readable against their actual inherited backgrounds' {
        foreach ($name in @('btnExit', 'txtLastUpdated')) {
            $control = $window.FindName($name)
            $background = Get-FixtureOpaqueBackground -Control $control
            Get-FixtureTextContrastRatio -Foreground $control.Foreground.Color -Background $background |
                Should -BeGreaterOrEqual 4.5 -Because "$name text must remain readable"
        }
    }

    It 'renders readable source and refresh-time footers in the <Renderer> panel' -TestCases @(
        @{ Renderer = 'Render-FxPanel' }, @{ Renderer = 'Render-CryptoPanel' }
        @{ Renderer = 'Render-IndicesPanel' }, @{ Renderer = 'Render-CommoditiesPanel' }
    ) {
        param($Renderer)
        Mock Get-DashboardApiKeyForRequest { 'fixture-key' }
        Mock Add-MarketRefreshStatus {}
        Mock Get-ForexRates {
            [pscustomobject]@{
                Base = 'USD'; Date = '2026-11-15'
                Rates = @([pscustomobject]@{ Currency = 'EUR'; Rate = 0.9; Source = 'Fixture reference rates' })
            }
        }
        Mock Get-CryptoPrices { @([pscustomobject]@{ Symbol = 'BTC'; Price = 100.0; Change24h = 2.0 }) }
        Mock Get-StockIndices { @([pscustomobject]@{ Name = 'Fixture index proxy'; Price = 100.0; Change = 2.0 }) }
        Mock Get-CommodityPrices { @([pscustomobject]@{ Name = 'Fixture commodity proxy'; Price = 100.0; Change = 2.0; Currency = 'USD' }) }
        $script:fxBaseCurrency = 'USD'; $script:cryptoCurrency = 'usd'; $script:commodityBaseCurrency = 'USD'
        $script:fxCache = @{ LastFetch = [datetime]::Now }
        $script:cryptoCache = @{ LastFetch = [datetime]::Now }
        $script:indicesCache = @{ LastFetch = [datetime]::Now }
        $script:commoditiesCache = @{ LastFetch = [datetime]::Now }
        $marketDataContent = [System.Windows.Controls.StackPanel]::new()
        $marketDataContent.Background = $window.FindResource('DashboardSurfaceBrush')
        & $Renderer -Converter ([System.Windows.Media.BrushConverter]::new())
        $footers = @($marketDataContent.Children | Where-Object {
                $_ -is [System.Windows.Controls.TextBlock] -and $_.Text -like 'Source:*'
            })
        $footers.Count | Should -Be 1
            if ($Renderer -eq 'Render-FxPanel') {
                $footers[0].Text | Should -Match 'Reference date: 2026-11-15'
                $footers[0].Text | Should -Match 'Retrieved:'
                $footers[0].Text | Should -Match 'not live quotes'
            }
            else {
                $footers[0].Text | Should -Match 'Updated:|Retrieved:'
            }
        Get-FixtureTextContrastRatio -Foreground $footers[0].Foreground.Color `
            -Background (Get-FixtureOpaqueBackground -Control $footers[0]) |
            Should -BeGreaterOrEqual 4.5
    }
}
