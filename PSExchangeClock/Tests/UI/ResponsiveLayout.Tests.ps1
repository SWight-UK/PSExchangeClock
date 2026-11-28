BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName WindowsBase
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\ResponsiveLayout.ps1')

    function New-TestDashboardWindow {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $source = Get-Content (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1') -Raw
        $markerStart = '$xaml = @' + [char]39
        $start = $source.IndexOf($markerStart)
        if ($start -lt 0) {
            throw 'Embedded dashboard XAML start marker was not found.'
        }

        $bodyStart = $source.IndexOf("`n", $start) + 1
        $markerEnd = [char]39 + '@'
        $end = $source.IndexOf($markerEnd, $bodyStart)
        if ($end -lt 0) {
            throw 'Embedded dashboard XAML end marker was not found.'
        }

        [xml]$dashboardXml = $source.Substring($bodyStart, $end - $bodyStart).TrimEnd()
        $reader = [System.Xml.XmlNodeReader]::new($dashboardXml)
        $window = [Windows.Markup.XamlReader]::Load($reader)

        [xml]$resourcesXml = Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw
        $resourcesReader = [System.Xml.XmlNodeReader]::new($resourcesXml)
        $window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load($resourcesReader))
        $window
    }
}

Describe 'Responsive dashboard layout' {
    It 'keeps the compact, typical, and widescreen work areas usable at both scaling levels' {
        $workAreas = @(
            @{ Width = 800; Height = 500; ExpectedMode = 'Compact' }
            @{ Width = 1366; Height = 768; ExpectedMode = 'Standard' }
            @{ Width = 3440; Height = 1440; ExpectedMode = 'Wide' }
        )

        foreach ($scale in @(1.5, 2.0)) {
            foreach ($workArea in $workAreas) {
                $plan = Get-ResponsiveLayoutPlan `
                    -WorkAreaWidthPixels ($workArea.Width * $scale) `
                    -WorkAreaHeightPixels ($workArea.Height * $scale) `
                    -DpiScaleX $scale -DpiScaleY $scale

                $plan.LayoutMode | Should -Be $workArea.ExpectedMode
                $plan.WorkAreaWidthDip | Should -Be $workArea.Width
                $plan.WorkAreaHeightDip | Should -Be $workArea.Height
                $plan.PrimaryControlsReachable | Should -BeTrue
                $plan.SidePanelMode | Should -Be $(if ($workArea.ExpectedMode -eq 'Compact') { 'collapsed' } else { 'docked' })
            }
        }
    }

    It 'collapses side panels without hiding primary content and permits explicit access' {
        $plan = Get-ResponsiveLayoutPlan -WorkAreaWidthPixels 800 -WorkAreaHeightPixels 500
        $dashboard = [System.Windows.Controls.Grid]::new()
        $dashboard.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]::new())
        $dashboard.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]::new())
        $dashboard.ColumnDefinitions[0].Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $dashboard.ColumnDefinitions[1].Width = [System.Windows.GridLength]::new(200)
        $dashboard.RowDefinitions.Add([System.Windows.Controls.RowDefinition]::new())
        $dashboard.RowDefinitions.Add([System.Windows.Controls.RowDefinition]::new())
        $dashboard.RowDefinitions.Add([System.Windows.Controls.RowDefinition]::new())
        $dashboard.RowDefinitions[0].MinHeight = 200
        $dashboard.RowDefinitions[2].MinHeight = 200
        $primaryContent = [System.Windows.Controls.Border]::new()
        $primaryContent.Visibility = 'Visible'
        [System.Windows.Controls.Grid]::SetColumn($primaryContent, 0)
        $dashboard.Children.Add($primaryContent) | Out-Null
        $marketPanel = [System.Windows.Controls.Border]::new()
        $clockPanel = [System.Windows.Controls.Border]::new()

        Set-ResponsiveDashboardLayout -LayoutPlan $plan -DashboardGrid $dashboard `
            -MarketDataPanel $marketPanel -WorldClocksPanel $clockPanel

        $dashboard.ColumnDefinitions[1].Width.Value | Should -Be 0
        $marketPanel.Visibility | Should -Be 'Collapsed'
        $clockPanel.Visibility | Should -Be 'Collapsed'
        $primaryContent.Visibility | Should -Be 'Visible'
        $primaryContent.IsEnabled | Should -BeTrue
        $dashboard.RowDefinitions[0].MinHeight | Should -BeLessThan 200
        $dashboard.RowDefinitions[2].MinHeight | Should -BeLessThan 200

        Set-ResponsiveDashboardLayout -LayoutPlan $plan -DashboardGrid $dashboard `
            -MarketDataPanel $marketPanel -WorldClocksPanel $clockPanel `
            -ShowMarketData -ShowWorldClocks

        $dashboard.ColumnDefinitions[1].Width.Value | Should -Be 200
        $marketPanel.Visibility | Should -Be 'Visible'
        $clockPanel.Visibility | Should -Be 'Visible'
    }

    It 'clamps market data panel resizing between a readable minimum and most of the map width' {
        Get-MarketDataPanelWidth -CurrentWidth 300 -HorizontalChange 150 -AvailableWidth 1000 | Should -Be 450
        Get-MarketDataPanelWidth -CurrentWidth 300 -HorizontalChange -200 -AvailableWidth 1000 | Should -Be 260
        Get-MarketDataPanelWidth -CurrentWidth 700 -HorizontalChange 400 -AvailableWidth 1000 | Should -Be 800
    }

    It 'identifies work areas below the initial support boundary' {
        $plan = Get-ResponsiveLayoutPlan -WorkAreaWidthPixels 799 -WorkAreaHeightPixels 499

        $plan.IsBelowSupportedWorkArea | Should -BeTrue
        $plan.PrimaryControlsReachable | Should -BeFalse
    }

    It 'keeps the actual dashboard map, cards, and panel toggles available in compact mode' {
        $window = New-TestDashboardWindow
        $dashboard = $window.FindName('dashboardLayoutGrid')
        $plan = Get-ResponsiveLayoutPlan -WorkAreaWidthPixels 800 -WorkAreaHeightPixels 500

        Set-ResponsiveDashboardLayout -LayoutPlan $plan -DashboardGrid $dashboard `
            -MarketDataPanel $window.FindName('marketDataPanel') `
            -WorldClocksPanel $window.FindName('worldClocksPanel') | Out-Null

        foreach ($name in @('canvasMap', 'panelCards', 'btnToggleMarketData', 'btnToggleWorldClocks')) {
            $control = $window.FindName($name)
            $control | Should -Not -BeNullOrEmpty
            $control.Visibility | Should -Be 'Visible'
            $control.IsEnabled | Should -BeTrue
        }

        $window.Close()
    }
}
