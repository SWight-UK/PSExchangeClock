Add-Type -AssemblyName PresentationFramework
if (-not ('PSExchangeClock.Tests.InteractionProbe' -as [type])) {
    $references = @(
        [System.Windows.Window].Assembly.Location
        [System.Windows.UIElement].Assembly.Location
        [System.Windows.Threading.Dispatcher].Assembly.Location
        'System.Runtime'
        'System.Collections'
        'System.Threading'
    )
    Add-Type -ReferencedAssemblies $references -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace PSExchangeClock.Tests {
    public sealed class InteractionProbe : IDisposable {
        private readonly Window window;
        private readonly Button[] buttons;
        private readonly TextBlock header;
        private readonly Timer timer;
        private readonly object gate = new object();
        private DispatcherOperation operation;
        private int pending;
        private int disposed;
        private long postedAt;
        private long lastCompleted;
        private bool waitingForRender;
        public readonly List<double> Samples = new List<double>();
        public readonly ManualResetEventSlim FirstQueued = new ManualResetEventSlim(false);
        public int Interactions { get; private set; }
        public double MaximumGapMilliseconds { get; private set; }

        public InteractionProbe(Window window, Button[] buttons, TextBlock header) {
            this.window = window;
            this.buttons = buttons;
            this.header = header;
            timer = new Timer(QueueInteraction, null, Timeout.Infinite, Timeout.Infinite);
        }
        public void Start() {
            lastCompleted = Stopwatch.GetTimestamp();
            CompositionTarget.Rendering += CompleteInteraction;
            timer.Change(0, 200);
        }
        private void QueueInteraction(object ignored) {
            lock (gate) {
            if (Volatile.Read(ref disposed) != 0 || Interlocked.CompareExchange(ref pending, 1, 0) != 0) return;
            long posted = Stopwatch.GetTimestamp();
            operation = window.Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(() => {
                if (Volatile.Read(ref disposed) != 0) return;
                Button button = buttons[Interactions % buttons.Length];
                button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                window.UpdateLayout();
                if (!header.Text.StartsWith(button.Tag.ToString() + " - ", StringComparison.Ordinal))
                    throw new InvalidOperationException("Native exchange activation did not update the visible details.");
                postedAt = posted;
                waitingForRender = true;
            }));
            FirstQueued.Set();
            }
        }
        private void CompleteInteraction(object sender, EventArgs args) {
            if (!waitingForRender || Volatile.Read(ref disposed) != 0) return;
            long now = Stopwatch.GetTimestamp();
            Samples.Add((now - postedAt) * 1000.0 / Stopwatch.Frequency);
            MaximumGapMilliseconds = Math.Max(MaximumGapMilliseconds, (now - lastCompleted) * 1000.0 / Stopwatch.Frequency);
            lastCompleted = now;
            Interactions++;
            waitingForRender = false;
            Interlocked.Exchange(ref pending, 0);
        }
        public void Dispose() {
            lock (gate) {
            Interlocked.Exchange(ref disposed, 1);
            timer.Dispose();
            if (operation != null) operation.Abort();
            FirstQueued.Dispose();
            }
            CompositionTarget.Rendering -= CompleteInteraction;
            if (lastCompleted != 0)
                MaximumGapMilliseconds = Math.Max(MaximumGapMilliseconds,
                    (Stopwatch.GetTimestamp() - lastCompleted) * 1000.0 / Stopwatch.Frequency);
        }
    }
}
'@
}

function Invoke-RefreshResponsivenessFixture {
    [CmdletBinding()]
    param(
        [ValidateRange(3, 900)][int]$DurationSeconds = 900,
        [ValidateRange(1, 30)][int]$RefreshIntervalSeconds = 30,
        [Parameter(Mandatory)][string]$WorkDirectory,
        [scriptblock]$WorkerScript
    )
    if ([threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
        throw 'The responsiveness profile requires a Windows STA PowerShell process.'
    }
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    . (Join-Path $moduleRoot 'Private\Application\RefreshCoordinator.ps1')
    . (Join-Path $moduleRoot 'Private\Presentation\DashboardAccessibility.ps1')
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'), [ref]$tokens, [ref]$errors)
    foreach ($name in @('Draw-Earthquakes', 'Draw-NaturalEvents', 'New-CountdownCard', 'Show-ExchangeFlyout', 'Get-StatusColor')) {
        $definition = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        if (-not $definition) { throw "Profile renderer '$name' was not found." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    function Convert-LatLonToCanvas {
        param($Lat, $Lon, $Width, $Height)
        @{ X = (($Lon + 180) / 360) * $Width; Y = ((90 - $Lat) / 180) * $Height; Visible = $true }
    }
    function Get-ExchangeStatus { @{ Status = 'Closed'; Text = 'Closed (fixture)' } }
    function Update-DashboardResponsiveLayout {}

    $script:mapProjection = 'Flat'
    $script:cardElements = @{}
    $script:exchangeDetails = @{}
    $script:currentFlyoutCode = $null
    $script:exchangeRows = @(
        foreach ($code in @('AAA', 'BBB')) {
            [pscustomobject]@{
                Code = $code; Symbol = $code; DisplayName = "Fixture $code exchange"; City = 'Fixture city'
                Country = 'Fixture country'; TimeZoneId = 'UTC'; OpenTime = '09:00'; CloseTime = '17:00'
                CountdownText = '01:00:00'; CurrentLocalTime = '12:00:00'
                LunchBreakStart = $null; LunchBreakEnd = $null
            }
        }
    )
    $script:earthquakeData = @(
        foreach ($index in 0..99) {
            [pscustomobject]@{ Lat = -60 + ($index % 10) * 12; Lon = -150 + [math]::Floor($index / 10) * 30
                Mag = 3.0; Depth = 10.0; Place = "Fixture earthquake $index"; Time = [datetime]::UtcNow }
        }
    )
    $script:naturalEventData = @(
        foreach ($index in 0..99) {
            [pscustomobject]@{ Lat = -55 + ($index % 10) * 12; Lon = -140 + [math]::Floor($index / 10) * 30
                Title = "Fixture event $index"; Source = 'Fixture source'; Category = 'Fixture event'
                Severity = 'Orange'; Updated = [datetime]::UtcNow; RetrievedAtUtc = [datetime]::UtcNow; SourceCached = $false }
        }
    )
    $window = [System.Windows.Window]::new()
    $window.Title = 'PSExchangeClock fixture-only responsiveness profile'
    $window.Width = 1100; $window.Height = 650; $window.ShowInTaskbar = $false
    $window.Resources.MergedDictionaries.Add([System.Windows.Markup.XamlReader]::Parse(
        (Get-Content (Join-Path $moduleRoot 'Views\DashboardShell.xaml') -Raw)))
    $root = [System.Windows.Controls.Grid]::new()
    $root.Background = $window.FindResource('DashboardBackgroundBrush')
    $root.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]::new())
    $rightColumn = [System.Windows.Controls.ColumnDefinition]::new()
    $rightColumn.Width = [System.Windows.GridLength]::new(300)
    $root.ColumnDefinitions.Add($rightColumn)
    $canvasMap = [System.Windows.Controls.Canvas]::new()
    $canvasMap.ClipToBounds = $true
    [void]$root.Children.Add($canvasMap)
    $right = [System.Windows.Controls.StackPanel]::new()
    [System.Windows.Controls.Grid]::SetColumn($right, 1)
    [void]$root.Children.Add($right)
    $buttons = @($script:exchangeRows | ForEach-Object { New-CountdownCard -Row $_ })
    foreach ($button in $buttons) { [void]$right.Children.Add($button) }
    $flyoutTitle = [System.Windows.Controls.TextBlock]::new()
    $flyoutTitle.Foreground = $window.FindResource('DashboardForegroundBrush')
    $flyoutContent = [System.Windows.Controls.StackPanel]::new()
    $details = [System.Windows.Controls.StackPanel]::new()
    [void]$details.Children.Add($flyoutTitle); [void]$details.Children.Add($flyoutContent)
    $flyoutPanel = [System.Windows.Controls.Border]::new()
    $flyoutPanel.Child = $details; [void]$right.Children.Add($flyoutPanel)
    $marketDataPanel = [System.Windows.Controls.Border]::new()
    $btnCloseFlyout = [System.Windows.Controls.Button]::new()
    $window.Content = $root

    $state = @{ Clock = [diagnostics.Stopwatch]::new(); Cycle = 0; Completed = 0; Records = 0
        Redraws = 0; Frames = 0; Failure = $null; WorkerIntervals = [collections.generic.List[object]]::new()
        Pending = [collections.generic.List[object]]::new(); CycleStarts = [collections.generic.List[double]]::new() }
    function Render-ProfileOverlays {
        $canvasMap.Children.Clear()
        Draw-Earthquakes -Width $canvasMap.ActualWidth -Height $canvasMap.ActualHeight
        Draw-NaturalEvents -Width $canvasMap.ActualWidth -Height $canvasMap.ActualHeight
        if ($canvasMap.Children.Count -ne 300) { throw 'Profile must render 100 earthquake markers/glows and 100 natural-event markers.' }
        $state.Redraws++
    }
    $redraw = Get-Command Render-ProfileOverlays
    $startRequest = Get-Command Start-RefreshRequest
    $receiveRequest = Get-Command Receive-RefreshRequest
    $observationPath = Join-Path $moduleRoot 'Private\Domain\MarketObservation.ps1'
    if (-not $WorkerScript) {
        $WorkerScript = {
            param($cycle, $provider, $directory, $observationPath)
            $ErrorActionPreference = 'Stop'
            . $observationPath
            $started = [diagnostics.Stopwatch]::GetTimestamp()
            [IO.File]::WriteAllText((Join-Path $directory "cycle-$cycle-provider-$provider.ready"), 'ready')
            $deadline = [datetime]::UtcNow.AddSeconds(10)
            while ([IO.Directory]::GetFiles($directory, "cycle-$cycle-provider-*.ready").Count -lt 5) {
                if ([datetime]::UtcNow -ge $deadline) { throw 'Five-worker overlap barrier timed out.' }
                Start-Sleep -Milliseconds 10
            }
            $records = @(
                foreach ($index in 0..99) {
                    New-MarketObservation -InstrumentId "fixture-$provider-$index" -SourceId "fixture-$provider" `
                        -ObservedAtUtc ([DateTimeOffset]::UtcNow) -RetrievedAtUtc ([DateTimeOffset]::UtcNow) `
                        -Interval 'day' -Value ([decimal]($cycle + $index)) -Currency USD -Freshness delayed
                }
            )
            Start-Sleep -Milliseconds 500
            [pscustomobject]@{ records = $records; started = $started; finished = [diagnostics.Stopwatch]::GetTimestamp() }
        }
    }
    $coordinator = New-RefreshCoordinator -MaxConcurrency 5
    $probe = [PSExchangeClock.Tests.InteractionProbe]::new($window, $buttons, $flyoutTitle)
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(50)
    $frameAction = { $state.Frames++ }.GetNewClosure()
    $errorAction = {
        param($sender, $eventArgs)
        $state.Failure = $eventArgs.Exception
        $eventArgs.Handled = $true
        $window.Close()
    }.GetNewClosure()
    $tickAction = {
        try {
            $elapsed = $state.Clock.Elapsed.TotalSeconds
            if ($elapsed -ge $DurationSeconds -and -not $state.Pending.Count) { $window.Close(); return }
            if ($elapsed -ge $DurationSeconds + 10) { throw 'Profile workers did not drain within the bounded completion period.' }
            if ($elapsed -lt $DurationSeconds -and $elapsed -ge $state.Cycle * $RefreshIntervalSeconds) {
                $state.CycleStarts.Add($state.Clock.Elapsed.TotalMilliseconds)
                foreach ($provider in 0..4) {
                    $request = & $startRequest -Coordinator $coordinator -Key "cycle-$($state.Cycle)-provider-$provider" `
                        -SourceId "fixture-$provider" -WorkerScript $WorkerScript `
                        -ArgumentList @($state.Cycle, $provider, $WorkDirectory, $observationPath)
                    $state.Pending.Add($request)
                }
                $state.Cycle++
            }
            # Receive only completed work, one batch per tick to bound dispatcher application work.
            $completed = $state.Pending | Where-Object { $_.AsyncResult.IsCompleted } | Select-Object -First 1
            if ($completed) {
                $result = & $receiveRequest -Request $completed
                if ($result.status -ne 'completed' -or @($result.result.records).Count -ne 100) {
                    throw 'Profile worker must return 100 normalized observations.'
                }
                $state.WorkerIntervals.Add(@($result.result.started, $result.result.finished))
                $state.Records += @($result.result.records).Count
                $state.Completed++
                [void]$state.Pending.Remove($completed)
            }
            if ($state.Clock.Elapsed.TotalMilliseconds -ge $state.Redraws * 500) { & $redraw }
        }
        catch {
            $state.Failure = $_.Exception
            Write-Verbose "Responsiveness fixture failed: $($state.Failure.Message)"
            $window.Close()
        }
    }.GetNewClosure()
    $loadedAction = { & $redraw; $state.Clock.Start(); $probe.Start(); $timer.Start() }.GetNewClosure()
    try {
        $timer.Add_Tick($tickAction)
        $window.Dispatcher.Add_UnhandledException($errorAction)
        [System.Windows.Media.CompositionTarget]::Add_Rendering($frameAction)
        $window.Add_Loaded($loadedAction)
        [void]$window.ShowDialog()
    }
    finally {
        $state.Clock.Stop()
        $probe.Dispose()
        $timer.Stop(); $timer.Remove_Tick($tickAction)
        $window.Remove_Loaded($loadedAction)
        [System.Windows.Media.CompositionTarget]::Remove_Rendering($frameAction)
        $window.Dispatcher.Remove_UnhandledException($errorAction)
        if ($window.IsVisible) { $window.Close() }
        try { Close-RefreshCoordinator -Coordinator $coordinator }
        catch [System.AggregateException] {
            if (-not $state.Failure) { $state.Failure = $_.Exception }
            else { Write-Verbose "Additional fixture cleanup failure: $($_.Exception.Message)" }
        }
    }
    if ($state.Failure) { throw $state.Failure }
    $events = foreach ($interval in $state.WorkerIntervals) {
        [pscustomobject]@{ Tick = $interval[0]; Change = 1 }
        [pscustomobject]@{ Tick = $interval[1]; Change = -1 }
    }
    $active = 0; $concurrent = 0
    foreach ($event in ($events | Sort-Object Tick, Change)) {
        $active += $event.Change
        $concurrent = [math]::Max($concurrent, $active)
    }
    [pscustomobject]@{
        elapsedMilliseconds = $state.Clock.Elapsed.TotalMilliseconds
        refreshCycles = $state.Cycle; completedRequests = $state.Completed; normalizedRecords = $state.Records
        concurrentWorkers = $concurrent; earthquakeMarkers = $script:earthquakeData.Count
        naturalEventMarkers = $script:naturalEventData.Count; overlayRedraws = $state.Redraws
        interactions = $probe.Interactions; latencySamples = $probe.Samples.ToArray(); renderedFrames = $state.Frames
        maximumHeartbeatGapMilliseconds = $probe.MaximumGapMilliseconds
        cycleStartMilliseconds = $state.CycleStarts.ToArray()
        windowClosed = -not $window.IsVisible; coordinatorDisposed = $coordinator.IsDisposed
        powerShellVersion = $PSVersionTable.PSVersion.ToString()
        wpfVersion = [System.Windows.Window].Assembly.GetName().Version.ToString()
    }
}
