# WPF DPI and Work-Area Contract

## Coordinate spaces

Layout breakpoints and WPF control dimensions use device-independent pixels (DIPs).
When a size is supplied in physical pixels, convert each axis to DIPs using the
corresponding `PresentationSource.CompositionTarget.TransformToDevice` scale. Do not
compare raw Win32/WinForms monitor rectangles with WPF dimensions without applying
the same process/monitor DPI contract.

Monitor work areas are used only for window-placement validation. Store placements
with their coordinate-space and monitor metadata, then validate against current
work areas before showing a restored window. If the saved monitor is missing or the
placement is not visible, fall back to the primary work area. Never change process
DPI awareness after WPF has created a window.

## Host compatibility and fallback

Run `Tests/Prototypes/WorkspaceDpiSpike.ps1` in the supported `pwsh.exe` host before
claiming mixed-DPI support. It reports the thread DPI-awareness context and monitor
work areas without changing the process context. Record the observed PowerShell
version, host path, awareness, monitor scales, and Windows version when validating a
release.

WPF returns window sizes in DIPs. A per-monitor-aware host may use monitor-specific
`TransformToDevice` values for conversion. If the host is not per-monitor aware, do
not infer monitor-specific pixel scaling from its virtualized work-area rectangles;
keep placement on a visible primary work area and treat true mixed-DPI support as a
host/deployment gate. A separate host executable is an explicit deployment decision,
not an implicit runtime workaround.

The responsive-layout tests inject known work-area pixel sizes and scale factors to
verify breakpoint math at 150% and 200%. They do not replace a real mixed-monitor
validation on the supported host.

## Probe result in this development environment

The probe was run with PowerShell 7.7.0 from
`C:\Program Files\WindowsApps\Microsoft.PowerShell_7.7.0.0_x64__8wekyb3d8bbwe\pwsh.exe`.
It reported an `Unaware` thread DPI context and 96 system DPI. This environment
therefore does not establish mixed-DPI compatibility; treat it as unverified and do
not claim SC-012 is satisfied by the simulated-scale tests alone. Re-run the probe on
the release host. If that host is also not per-monitor aware, retain the safe visible
primary-work-area fallback and make any host change an explicit deployment decision.
