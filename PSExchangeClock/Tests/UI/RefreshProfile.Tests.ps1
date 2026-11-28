BeforeAll {
    $fixturePath = Join-Path $PSScriptRoot '..\Performance\RefreshProfileFixture.ps1'
    if (Test-Path $fixturePath) { . $fixturePath }
}

Describe 'Real responsiveness profile fixture' {
    It 'measures native interactions while five workers and both production overlay renderers run' {
        $result = Invoke-RefreshResponsivenessFixture -DurationSeconds 3 -RefreshIntervalSeconds 2 -WorkDirectory $TestDrive
        $result.elapsedMilliseconds | Should -BeGreaterOrEqual 3000
        $result.refreshCycles | Should -Be 2
        $result.completedRequests | Should -Be 10
        $result.normalizedRecords | Should -Be 1000
        $result.concurrentWorkers | Should -Be 5
        $result.earthquakeMarkers | Should -Be 100
        $result.naturalEventMarkers | Should -Be 100
        $result.overlayRedraws | Should -BeGreaterThan 1
        $result.interactions | Should -BeGreaterThan 5
        $result.renderedFrames | Should -BeGreaterThan 0
        $result.latencySamples.Count | Should -Be $result.interactions
        $result.windowClosed | Should -BeTrue
        $result.coordinatorDisposed | Should -BeTrue
    }

    It 'reports worker failure and exits the WPF fixture rather than returning passing metrics' {
        {
            Invoke-RefreshResponsivenessFixture -DurationSeconds 3 -RefreshIntervalSeconds 2 `
                -WorkDirectory $TestDrive -WorkerScript { throw 'Fixture provider failure' }
        } | Should -Throw '*Fixture provider failure*'
    }

    It 'includes dispatcher queue delay and the next rendered frame in interaction timing' {
        $window = [System.Windows.Window]::new()
        $window.Width = 300; $window.Height = 150; $window.ShowInTaskbar = $false
        $panel = [System.Windows.Controls.StackPanel]::new()
        $button = [System.Windows.Controls.Button]::new(); $button.Content = 'Fixture exchange'; $button.Tag = 'AAA'
        $header = [System.Windows.Controls.TextBlock]::new()
        $button.Add_Click({ $header.Text = 'AAA - Fixture exchange' }.GetNewClosure())
        [void]$panel.Children.Add($button); [void]$panel.Children.Add($header)
        $window.Content = $panel
        $probe = [PSExchangeClock.Tests.InteractionProbe]::new($window, @($button), $header)
        $timer = [System.Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [timespan]::FromSeconds(1)
        $timer.Add_Tick({ $window.Close() }.GetNewClosure())
        $result = @{ Queued = $false }
        $window.Add_Loaded({
                $probe.Start()
                $result.Queued = $probe.FirstQueued.Wait([timespan]::FromSeconds(2))
                [threading.Thread]::Sleep(350)
                $timer.Start()
            }.GetNewClosure())
        try { [void]$window.ShowDialog() }
        finally {
            $probe.Dispose(); $timer.Stop()
            if ($window.IsVisible) { $window.Close() }
        }
        $result.Queued | Should -BeTrue
        $probe.Samples.Count | Should -BeGreaterThan 0
        $probe.Samples[0] | Should -BeGreaterOrEqual 350
        $probe.MaximumGapMilliseconds | Should -BeGreaterOrEqual 350
    }
}
