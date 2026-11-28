[CmdletBinding()]
param()

if (-not $IsWindows) {
    throw 'The workspace DPI prototype requires Windows.'
}

Add-Type -AssemblyName System.Windows.Forms

$probeType = 'PSExchangeClockDpiProbe'
if (-not ([System.Management.Automation.PSTypeName]$probeType).Type) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class PSExchangeClockDpiProbe
{
    [DllImport("user32.dll")]
    private static extern IntPtr GetThreadDpiAwarenessContext();

    [DllImport("user32.dll")]
    private static extern int GetAwarenessFromDpiAwarenessContext(IntPtr value);

    [DllImport("user32.dll")]
    private static extern uint GetDpiForSystem();

    public static int GetThreadAwareness()
    {
        return GetAwarenessFromDpiAwarenessContext(GetThreadDpiAwarenessContext());
    }

    public static uint GetSystemDpi()
    {
        return GetDpiForSystem();
    }
}
'@
}

$awareness = switch ([PSExchangeClockDpiProbe]::GetThreadAwareness()) {
    0 { 'Unaware' }
    1 { 'SystemAware' }
    2 { 'PerMonitorAware' }
    default { 'Unknown' }
}

[pscustomobject]@{
    ProcessPath = (Get-Process -Id $PID).Path
    ThreadDpiAwareness = $awareness
    SystemDpi = [PSExchangeClockDpiProbe]::GetSystemDpi()
    Screens = @(
        [System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
            [pscustomobject]@{
                DeviceName = $_.DeviceName
                IsPrimary = $_.Primary
                Bounds = $_.Bounds
                WorkArea = $_.WorkingArea
            }
        }
    )
}
