BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    $rendererPath = Join-Path $PSScriptRoot '..\..\Private\Presentation\HistoricalChart.ps1'
    if (Test-Path -LiteralPath $rendererPath) { . $rendererPath }
}

Describe 'Historical chart interaction' {
    BeforeEach {
        $script:chartSeries = [pscustomobject]@{
            instrumentId = 'eur-usd'
            symbol = 'EUR/USD'
            displayName = 'Euro / US Dollar'
            quoteCurrency = 'USD'
            unit = 'USD per EUR'
            interval = '1h'
            sourceName = 'Fixture Exchange Rates'
            attribution = 'Offline chart fixture; ECB statistics'
            range = '1d'
            startUtc = [DateTimeOffset]::Parse('2026-11-15T08:00:00Z')
            endUtc = [DateTimeOffset]::Parse('2026-11-15T10:00:00Z')
            status = 'cached'
            freshness = 'cached'
            reason = 'Using cached history; last updated 2026-11-15 10:00 UTC.'
            observations = @(
                [pscustomobject]@{
                    observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T08:00:00Z')
                    value = 1.0800
                }
                [pscustomobject]@{
                    observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T10:00:00Z')
                    value = 1.0850
                }
            )
            gaps = @()
            isProxy = $false
            proxyFor = $null
        }
    }

    It 'shows source, unit, interval, and cached status with visible timestamped values' {
        $view = New-HistoricalChartView -Series $chartSeries

        $view.Root | Should -BeOfType ([System.Windows.Controls.Grid])
        $view.PlotCanvas.Children.Count | Should -BeGreaterThan 0
        $view.IntervalText.Text | Should -Be 'Interval: 1h'
        $view.MeasurementText.Text | Should -Be 'Unit: USD per EUR'
        $view.RangeSelector.SelectedItem | Should -Be '1d'
        $view.RangeSelector.IsEnabled | Should -BeFalse
        $view.InstrumentSelector.IsEnabled | Should -BeFalse
        $view.SourceText.Text | Should -Match 'Fixture Exchange Rates'
        $view.SourceText.Text | Should -Match 'ECB statistics'
        $view.StatusText.Text | Should -Match 'Cached'
        $view.StatusText.Text | Should -Match 'last updated 2026-11-15 10:00 UTC'
    }

    It 'refreshes the selected range and submits custom UTC date bounds from the UI' {
        $requests = [System.Collections.Generic.List[object]]::new()
        $refresh = {
            param($range, $instrumentId, $startUtc, $endUtc)
            $requests.Add([pscustomobject]@{
                    Range = $range
                    InstrumentId = $instrumentId
                    StartUtc = $startUtc
                    EndUtc = $endUtc
                })
        }.GetNewClosure()
        $view = New-HistoricalChartView -Series $chartSeries -OnRefresh $refresh
        $view.RefreshButton.IsEnabled | Should -BeTrue
        $view.RangeSelector.SelectedItem = '1w'
        $view.RefreshButton.RaiseEvent([System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent
            ))

        $requests.Count | Should -Be 1
        $requests[0].Range | Should -Be '1w'
        $requests[0].InstrumentId | Should -Be 'eur-usd'
        $requests[0].StartUtc | Should -BeNullOrEmpty
        $requests[0].EndUtc | Should -BeNullOrEmpty

        $view.RangeSelector.SelectedItem = 'custom'
        $view.CustomRangePanel.Visibility | Should -Be ([System.Windows.Visibility]::Visible)
        $view.CustomStartDatePicker.SelectedDate = [datetime]::new(2026, 11, 9)
        $view.CustomEndDatePicker.SelectedDate = [datetime]::new(2026, 11, 13)
        $view.RefreshButton.RaiseEvent([System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent
            ))

        $requests.Count | Should -Be 2
        $requests[1].Range | Should -Be 'custom'
        $requests[1].StartUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-09T00:00:00Z'))
        $requests[1].EndUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z'))
    }

    It 'rejects invalid custom dates and exposes the new series status after refresh' {
        $requests = [System.Collections.Generic.List[object]]::new()
        $refresh = { param($range, $instrumentId, $startUtc, $endUtc) $requests.Add($range) }.GetNewClosure()
        $view = New-HistoricalChartView -Series $chartSeries -OnRefresh $refresh
        $view.RangeSelector.SelectedItem = 'custom'
        $view.CustomStartDatePicker.SelectedDate = [datetime]::new(2026, 11, 14)
        $view.CustomEndDatePicker.SelectedDate = [datetime]::new(2026, 11, 13)
        $view.RefreshButton.RaiseEvent([System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent
            ))

        $requests.Count | Should -Be 0
        $view.StatusText.Text | Should -Match 'start date earlier than its end date'

        $updatedSeries = $chartSeries.PSObject.Copy()
        $updatedSeries.sourceName = 'European Central Bank'
        $updatedSeries.attribution = 'ECB statistics'
        $updatedSeries.status = 'delayed'
        $updatedSeries.freshness = 'delayed'
        $updatedSeries.reason = 'Latest available through 2026-11-13.'
        $updatedSeries.interval = '1d'
        $updatedSeries.unit = 'USD per EUR'
        Set-HistoricalChartSeries -View $view -Series $updatedSeries

        $view.SourceText.Text | Should -Match 'European Central Bank'
        $view.SourceText.Text | Should -Match 'ECB statistics'
        $view.StatusText.Text | Should -Match 'Delayed'
        $view.StatusText.Text | Should -Match 'Latest available'
        $view.IntervalText.Text | Should -Be 'Interval: 1d'
    }

    It 'zooms, pans, and inspects a timestamped value through the WPF controls' {
        $view = New-HistoricalChartView -Series $chartSeries
        $clickArgs = [System.Windows.RoutedEventArgs]::new(
            [System.Windows.Controls.Button]::ClickEvent
        )

        $view.ZoomInButton.RaiseEvent($clickArgs)
        $view.ZoomFactor | Should -BeGreaterThan 1.0
        $view.PanRightButton.RaiseEvent($clickArgs)
        $view.PanOffset | Should -BeGreaterThan 0.0

        Set-HistoricalChartInspection -View $view `
            -TimestampUtc ([DateTimeOffset]::Parse('2026-11-15T10:00:00Z'))
        $view.InspectionText.Text | Should -Match '2026-11-15 10:00 UTC'
        $view.InspectionText.Text | Should -Match '1.085'
        $view.InspectionText.Text | Should -Match 'USD per EUR'
    }

    It 'renders discontinuous segments separately rather than connecting across gaps' {
        $chartSeries.observations = @(
            [pscustomobject]@{
                observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T08:00:00Z')
                value = 1.0800
            }
            [pscustomobject]@{
                observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T10:00:00Z')
                value = 1.0850
            }
        )
        $chartSeries.gaps = @(
            [pscustomobject]@{
                afterUtc = [DateTimeOffset]::Parse('2026-11-15T08:00:00Z')
                beforeUtc = [DateTimeOffset]::Parse('2026-11-15T10:00:00Z')
                missingIntervals = 1
            }
        )

        $view = New-HistoricalChartView -Series $chartSeries
        $segments = @($view.PlotCanvas.Children | Where-Object {
                $_ -is [System.Windows.Shapes.Polyline]
            })

        $segments.Count | Should -Be 2
        $segments[0].Points.Count | Should -Be 1
        $segments[1].Points.Count | Should -Be 1
    }

    It 'spaces points by their timestamps rather than their array positions' {
        $chartSeries.observations = @(
            [pscustomobject]@{
                observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T08:00:00Z')
                value = 1.0800
            }
            [pscustomobject]@{
                observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T10:00:00Z')
                value = 1.0850
            }
            [pscustomobject]@{
                observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T11:00:00Z')
                value = 1.0860
            }
        )

        $view = New-HistoricalChartView -Series $chartSeries
        $seriesLine = $view.PlotCanvas.Children | Where-Object {
            $_ -is [System.Windows.Shapes.Polyline]
        } | Select-Object -First 1

        $seriesLine.Points[1].X | Should -BeGreaterThan 430
        $seriesLine.Points[1].X | Should -BeLessThan 440
    }

    It 'labels date-only source timestamps without implying an exact publication time' {
        $chartSeries.observations[0] | Add-Member -NotePropertyName timestampPrecision `
            -NotePropertyValue 'date'

        $view = New-HistoricalChartView -Series $chartSeries
        Set-HistoricalChartInspection -View $view `
            -TimestampUtc ([DateTimeOffset]::Parse('2026-11-15T08:00:00Z'))

        $view.InspectionText.Text | Should -Match 'UTC date anchor'
        $view.InspectionText.Text | Should -Match 'publication time unavailable'
    }

    It 'labels the value and date axes and shows a series legend' {
        $view = New-HistoricalChartView -Series $chartSeries
        $labels = @($view.PlotCanvas.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] } |
            ForEach-Object Text)

        @($labels | Where-Object { $_ -match '^1\.0\d+$' }).Count | Should -Be 5
        @($labels | Where-Object { $_ -match '^15 Nov \d\d:\d\d$' }).Count | Should -BeGreaterThan 1
        $labels | Should -Contain 'Date (UTC)'
        $labels | Should -Contain 'USD per EUR'
        $legend = $view.PlotCanvas.Children | Where-Object { $_ -is [System.Windows.Controls.StackPanel] }
        $legend.Children[1].Text | Should -Be 'EUR/USD, 1h interval'
    }

    It 'draws a crosshair at the inspected observation only after the user inspects a point' {
        $view = New-HistoricalChartView -Series $chartSeries
        @($view.PlotCanvas.Children | Where-Object { $_.Tag -like 'inspection-*' }).Count | Should -Be 0

        $timestamp = [DateTimeOffset]::Parse([string]$chartSeries.observations[1].observedAtUtc,
            [System.Globalization.CultureInfo]::InvariantCulture)
        Set-HistoricalChartInspection -View $view -TimestampUtc $timestamp

        $point = @($view.PlotCanvas.Children | Where-Object { $_ -is [System.Windows.Shapes.Polyline] })[0].Points[1]
        $guides = @($view.PlotCanvas.Children | Where-Object { $_.Tag -eq 'inspection-crosshair' })
        $guides.Count | Should -Be 2
        $vertical = $guides | Where-Object { $_.X1 -eq $_.X2 }
        $horizontal = $guides | Where-Object { $_.Y1 -eq $_.Y2 }
        $vertical.X1 | Should -Be $point.X
        $horizontal.Y1 | Should -Be $point.Y
        $marker = $view.PlotCanvas.Children | Where-Object { $_.Tag -eq 'inspection-marker' }
        [System.Windows.Controls.Canvas]::GetLeft($marker) + 4 | Should -Be $point.X
        [System.Windows.Controls.Canvas]::GetTop($marker) + 4 | Should -Be $point.Y
    }

    It 'keeps the plot and controls within the minimum supported 800 by 500 layout' {
        $view = New-HistoricalChartView -Series $chartSeries
        $view.Root.Measure([System.Windows.Size]::new(800, 500))
        $view.Root.Arrange([System.Windows.Rect]::new(0, 0, 800, 500))
        $view.Root.UpdateLayout()

        $view.PlotCanvas.ActualWidth | Should -BeGreaterThan 320
        $view.PlotCanvas.ActualHeight | Should -BeGreaterThan 180
        $view.ZoomInButton.IsEnabled | Should -BeTrue
        $view.PanRightButton.IsEnabled | Should -BeTrue
    }

    It 'renders a representative 1000-point series within the interaction budget' {
        $chartSeries.observations = @(
            0..999 | ForEach-Object {
                [pscustomobject]@{
                    observedAtUtc = [DateTimeOffset]::Parse('2026-11-15T00:00:00Z').AddMinutes($_)
                    value = 1.08 + [math]::Sin($_ / 20) / 100
                }
            }
        )
        $view = New-HistoricalChartView -Series $chartSeries
        Update-HistoricalChartPlot -View $view
        $timer = [System.Diagnostics.Stopwatch]::StartNew()

        Update-HistoricalChartPlot -View $view

        $timer.Stop()
        $timer.Elapsed.TotalMilliseconds | Should -BeLessThan 250
    }
}
