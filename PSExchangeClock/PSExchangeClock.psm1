# PSExchangeClock module loader
$PSModuleRoot = $PSScriptRoot

# Dot-source internal functions before public entry points.
$privatePath = Join-Path $PSModuleRoot 'Private'
$privateFunctions = Get-ChildItem -LiteralPath $privatePath -Filter '*.ps1' -File -Recurse |
    Sort-Object -Property FullName
foreach ($function in $privateFunctions) {
    . $function.FullName
}

# Dot-source all public functions
$publicFunctions = Get-ChildItem -Path "$PSModuleRoot\Public\*.ps1" -ErrorAction SilentlyContinue
foreach ($function in $publicFunctions) {
    try {
        . $function.FullName
    }
    catch {
        Write-Error "Failed to import function $($function.BaseName): $_"
    }
}

# Register alias
Set-Alias -Name 'Start-PSExchangeClock' -Value 'New-StockExchangeCountdownDashboard'

# Export public functions and alias
Export-ModuleMember -Function $publicFunctions.BaseName -Alias 'Start-PSExchangeClock'
