#requires -Version 7.0
[CmdletBinding()]
param()

if (-not $IsWindows) {
    throw 'The chart-control prototype requires Windows and WPF.'
}
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    throw 'Run this prototype in an STA PowerShell process.'
}

$dotnet = Get-Command dotnet -ErrorAction Stop
$temporaryRoot = Join-Path ([System.IO.Path]::GetTempPath()) "PSExchangeClock.ChartSpike.$([guid]::NewGuid().ToString('N'))"
[void][System.IO.Directory]::CreateDirectory($temporaryRoot)

$projectPath = Join-Path $temporaryRoot 'ChartControlSpike.csproj'
$programPath = Join-Path $temporaryRoot 'Program.cs'
$project = @'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net8.0-windows</TargetFramework>
    <UseWPF>true</UseWPF>
    <EnableWindowsTargeting>true</EnableWindowsTargeting>
    <ImplicitUsings>enable</ImplicitUsings>
    <Nullable>enable</Nullable>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="OxyPlot.Wpf" Version="2.2.0" />
    <PackageReference Include="ScottPlot.WPF" Version="5.1.59" />
  </ItemGroup>
</Project>
'@

$program = @'
using System.Diagnostics;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using OxyPlot;
using OxyPlot.Axes;
using OxyPlot.Series;
using OxyPlot.Wpf;
using ScottPlot.WPF;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        const int pointCount = 1000;
        var startToRender = Stopwatch.StartNew();
        var values = Enumerable.Range(0, pointCount)
            .Select(i => 100 + Math.Sin(i / 12.0) * 4 + Math.Cos(i / 29.0) * 2)
            .ToArray();
        var timings = new Dictionary<string, object>();

        var timer = Stopwatch.StartNew();
        var oxyModel = new PlotModel { Title = "OxyPlot one-series fixture" };
        var oxyXAxis = new DateTimeAxis { Position = AxisPosition.Bottom, IsZoomEnabled = true, IsPanEnabled = true };
        var oxyYAxis = new LinearAxis { Position = AxisPosition.Left, IsZoomEnabled = true, IsPanEnabled = true };
        oxyModel.Axes.Add(oxyXAxis);
        oxyModel.Axes.Add(oxyYAxis);
        var oxySeries = new LineSeries { Title = "EUR/USD" };
        for (var i = 0; i < pointCount; i++)
            oxySeries.Points.Add(new DataPoint(DateTimeAxis.ToDouble(DateTime.UtcNow.AddMinutes(i - pointCount)), values[i]));
        oxyModel.Series.Add(oxySeries);
        var oxyView = new PlotView { Model = oxyModel };
        var oxyBuildMilliseconds = timer.Elapsed.TotalMilliseconds;

        timer.Restart();
        var scottView = new WpfPlot();
        scottView.Plot.Add.Signal(values);
        scottView.Plot.Title("ScottPlot one-series fixture");
        scottView.Plot.Axes.AutoScale();
        var scottBuildMilliseconds = timer.Elapsed.TotalMilliseconds;

        var oxyWidthBefore = oxyXAxis.ActualMaximum - oxyXAxis.ActualMinimum;
        oxyXAxis.Zoom(oxyXAxis.ActualMinimum + oxyWidthBefore * 0.1, oxyXAxis.ActualMaximum - oxyWidthBefore * 0.1);
        var oxyZoomChanged = oxyXAxis.ActualMaximum - oxyXAxis.ActualMinimum < oxyWidthBefore;
        oxyXAxis.Pan(oxyWidthBefore * 0.05);
        var oxyPanChanged = Math.Abs(oxyXAxis.ActualMinimum) > 0;

        var scottBefore = scottView.Plot.Axes.GetLimits();
        var scottWidthBefore = scottBefore.Right - scottBefore.Left;
        scottView.Plot.Axes.SetLimits(
            scottBefore.Left + scottWidthBefore * 0.1,
            scottBefore.Right - scottWidthBefore * 0.1,
            scottBefore.Bottom,
            scottBefore.Top);
        var scottZoomChanged = scottView.Plot.Axes.GetLimits().Right -
            scottView.Plot.Axes.GetLimits().Left < scottWidthBefore;
        var scottAfterZoom = scottView.Plot.Axes.GetLimits();
        scottView.Plot.Axes.SetLimits(
            scottAfterZoom.Left + scottWidthBefore * 0.05,
            scottAfterZoom.Right + scottWidthBefore * 0.05,
            scottAfterZoom.Bottom,
            scottAfterZoom.Top);
        var scottPanChanged = scottView.Plot.Axes.GetLimits().Left > scottAfterZoom.Left;

        var tabs = new TabControl();
        tabs.Items.Add(new TabItem { Header = "OxyPlot", Content = oxyView });
        tabs.Items.Add(new TabItem { Header = "ScottPlot", Content = scottView });
        var window = new Window
        {
            Title = "PSExchangeClock chart control spike",
            Width = 900,
            Height = 560,
            Content = tabs,
            ShowInTaskbar = false
        };
        var app = new Application();
        window.ContentRendered += (_, _) =>
        {
            var dpi = VisualTreeHelper.GetDpi(window);
            timings["renderedAtMs"] = startToRender.Elapsed.TotalMilliseconds;
            timings["dpiScaleX"] = dpi.DpiScaleX;
            timings["dpiScaleY"] = dpi.DpiScaleY;
        };
        var closeTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        closeTimer.Tick += (_, _) =>
        {
            closeTimer.Stop();
            app.Shutdown();
        };
        window.Loaded += (_, _) => closeTimer.Start();
        app.Run(window);

        var result = new
        {
            targetFramework = "net8.0-windows",
            pointCount,
            oxyPlot = new
            {
                package = "OxyPlot.Wpf 2.2.0",
                buildMilliseconds = oxyBuildMilliseconds,
                panEnabled = oxyXAxis.IsPanEnabled,
                zoomEnabled = oxyXAxis.IsZoomEnabled,
                zoomChangedLimits = oxyZoomChanged,
                panChangedLimits = oxyPanChanged,
                viewType = oxyView.GetType().FullName
            },
            scottPlot = new
            {
                package = "ScottPlot.WPF 5.1.59",
                buildMilliseconds = scottBuildMilliseconds,
                zoomChangedLimits = scottZoomChanged,
                panChangedLimits = scottPanChanged,
                viewType = scottView.GetType().FullName
            },
            renderAndDpi = timings,
            powershellVersion = Environment.GetEnvironmentVariable("PSCHARTSPIKE_PSVERSION")
        };
        Console.WriteLine("CHART_SPIKE_RESULT=" + JsonSerializer.Serialize(result));
    }
}
'@

try {
    Set-Content -LiteralPath $projectPath -Value $project -Encoding utf8
    Set-Content -LiteralPath $programPath -Value $program -Encoding utf8
    $previousPsVersion = $env:PSCHARTSPIKE_PSVERSION
    $env:PSCHARTSPIKE_PSVERSION = $PSVersionTable.PSVersion.ToString()
    & $dotnet.Source restore $projectPath --source 'https://api.nuget.org/v3/index.json'
    if ($LASTEXITCODE -ne 0) {
        throw "The chart-control package restore failed with exit code $LASTEXITCODE."
    }
    & $dotnet.Source run --project $projectPath --configuration Release --no-restore
    if ($LASTEXITCODE -ne 0) {
        throw "The chart-control prototype failed with exit code $LASTEXITCODE."
    }

    $nugetRoot = Join-Path $env:USERPROFILE '.nuget\packages'
    $oxyPlotAssemblies = @(
        (Join-Path $nugetRoot 'oxyplot.core\2.2.0\lib\net6.0\OxyPlot.dll')
        (Join-Path $nugetRoot 'oxyplot.wpf.shared\2.2.0\lib\net6.0-windows7.0\OxyPlot.Wpf.Shared.dll')
        (Join-Path $nugetRoot 'oxyplot.wpf\2.2.0\lib\net6.0-windows7.0\OxyPlot.Wpf.dll')
    )
    foreach ($assembly in $oxyPlotAssemblies) {
        if (-not (Test-Path -LiteralPath $assembly -PathType Leaf)) {
            throw "Expected OxyPlot assembly was not restored: $assembly"
        }
        Add-Type -Path $assembly
    }

    $script:oxyPlotHostResult = [ordered]@{
        powerShellVersion = $PSVersionTable.PSVersion.ToString()
        frameworkDescription = [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription
        pointCount = 1000
        rendered = $false
        dpiScaleX = $null
        dpiScaleY = $null
    }
    $hostModel = [OxyPlot.PlotModel]::new()
    $hostSeries = [OxyPlot.Series.LineSeries]::new()
    for ($index = 0; $index -lt 1000; $index++) {
        $hostSeries.Points.Add([OxyPlot.DataPoint]::new($index, [math]::Sin($index / 20))) | Out-Null
    }
    $hostModel.Series.Add($hostSeries)
    $hostPlot = [OxyPlot.Wpf.PlotView]::new()
    $hostPlot.Model = $hostModel
    $hostWindow = [System.Windows.Window]::new()
    $hostWindow.Title = 'PowerShell-hosted OxyPlot smoke test'
    $hostWindow.Width = 640
    $hostWindow.Height = 400
    $hostWindow.ShowInTaskbar = $false
    $hostWindow.Content = $hostPlot
    $hostWindow.Add_ContentRendered({
            $dpi = [System.Windows.Media.VisualTreeHelper]::GetDpi($hostWindow)
            $script:oxyPlotHostResult.rendered = $true
            $script:oxyPlotHostResult.dpiScaleX = $dpi.DpiScaleX
            $script:oxyPlotHostResult.dpiScaleY = $dpi.DpiScaleY
        })
    $hostTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $hostTimer.Interval = [timespan]::FromSeconds(1)
    $hostTimer.Add_Tick({
            $hostTimer.Stop()
            $hostWindow.Close()
        })
    $hostWindow.Add_Loaded({ $hostTimer.Start() })
    $hostWindow.ShowDialog() | Out-Null
    if (-not $script:oxyPlotHostResult.rendered) {
        throw 'OxyPlot did not render inside the PowerShell WPF host.'
    }
    Write-Output ("POWERSHELL_HOST_RESULT=" + (ConvertTo-Json -InputObject $script:oxyPlotHostResult -Compress))
}
finally {
    if ($null -eq $previousPsVersion) {
        Remove-Item Env:\PSCHARTSPIKE_PSVERSION -ErrorAction SilentlyContinue
    }
    else {
        $env:PSCHARTSPIKE_PSVERSION = $previousPsVersion
    }
    if (Test-Path -LiteralPath $temporaryRoot -PathType Container) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
