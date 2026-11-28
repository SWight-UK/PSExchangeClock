# Chart Control Decision

**Status: No external chart package selected.** Keep the renderer behind the
`HistoricalChart` presentation boundary and use WPF primitives for the initial
fixture-backed chart view. Revisit OxyPlot only after the supported PowerShell and
mixed-DPI matrix is verified. This does not approve any market-data provider or
change the source-rights gate.

## Prototype comparison

The reproducible one-series prototype is
[`Tests/Prototypes/ChartControlSpike.ps1`](../../Tests/Prototypes/ChartControlSpike.ps1).
It builds a temporary `net8.0-windows` WPF application, plots 1,000 points in each
control, changes axis limits programmatically to verify pan/zoom, and smoke-tests
OxyPlot inside the current PowerShell WPF host.

| Candidate | Version and license | Observed result | Remaining gate |
|---|---|---|---|
| OxyPlot.Wpf | 2.2.0; MIT | 1,000-point series construction took about 103 ms in the recorded run; 1,000-point PowerShell-hosted view rendered. Programmatic pan and zoom changed axis limits. The temporary app's first-render measurement was about 914 ms. | PowerShell 7.0 and actual 150%/200% DPI displays were not tested. Current host was PowerShell 7.7.0, .NET 11.0 WPF, at 100% scale. |
| ScottPlot.WPF | 5.1.59; MIT | 1,000-point series construction took about 48 ms in the recorded run. Programmatic pan and zoom changed plot limits; the temporary WPF app rendered. | Prototype restore/build emitted NU1701 for `SkiaSharp.Views.WPF` using .NET Framework assets while targeting .NET 8. This package version requires .NET 8 or later, above the module's PowerShell 7.0 floor. |

These are single-machine prototype timings, not release performance claims. The
OxyPlot package declares .NET 6 WPF compatibility, but successful rendering on the
current host does not verify its load/binding behavior on the minimum supported host.
Neither candidate has been validated at scaled DPI, with text scaling, or against the
release's dispatcher responsiveness criteria. The machine was at 100% DPI; no
150%/200% measurement is claimed.

The native WPF renderer's 1,000-point plot update took about 4 ms in one warm run and
is covered by a 250 ms regression budget. Creating the first chart view in a fresh
PowerShell STA process took about 535 ms; two subsequent constructions took about
19 ms each. The cold number includes WPF/XAML/JIT startup and is not an in-dashboard
first-open measurement, so chart-open responsiveness remains to be verified during
dashboard integration.

## Rationale

The plan explicitly forbids shipping an unverified chart dependency. ScottPlot's
minimum target exceeds the PowerShell 7.0 runtime floor and its WPF dependency emitted
a compatibility warning in the prototype. OxyPlot is the stronger candidate, but
minimum-runtime and mixed-DPI checks are still absent. Therefore neither library is
selected or added to the module. The current view uses built-in WPF shapes and keeps
rendering replaceable so a later verified choice does not affect the data service.

## License sources

- [OxyPlot LICENSE](https://github.com/oxyplot/oxyplot/blob/develop/LICENSE)
- [OxyPlot.Wpf 2.2.0 package target frameworks](https://www.nuget.org/packages/OxyPlot.Wpf/2.2.0)
- [ScottPlot LICENSE](https://github.com/ScottPlot/ScottPlot/blob/main/LICENSE)
- [ScottPlot.WPF 5.1.59 package target frameworks](https://www.nuget.org/packages/ScottPlot.WPF/5.1.59)
