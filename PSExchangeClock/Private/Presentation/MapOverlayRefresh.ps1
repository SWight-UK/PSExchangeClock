function New-MapOverlayRefreshAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Canvas,

        [Parameter(Mandatory)]
        [object]$RefreshCommand
    )

    $action = {
        if ($Canvas.ActualWidth -gt 50 -and $Canvas.ActualHeight -gt 50) {
            & $RefreshCommand
        }
    }.GetNewClosure()

    $action
}
