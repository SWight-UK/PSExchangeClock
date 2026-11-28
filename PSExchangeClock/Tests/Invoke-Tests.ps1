[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string[]]$Path = @((Join-Path $PSScriptRoot '.'))
)

$ErrorActionPreference = 'Stop'

$pesterModule = Get-Module -ListAvailable -Name Pester |
    Where-Object { $_.Version.Major -eq 5 } |
    Sort-Object Version -Descending |
    Select-Object -First 1

if ($null -eq $pesterModule) {
    throw 'Pester 5.x is required. Install a supported Pester 5 release and retry.'
}

Import-Module -Name $pesterModule.Path -Force -ErrorAction Stop

$configuration = New-PesterConfiguration
$configuration.Run.Path = $Path
$configuration.Run.PassThru = $true

$result = Invoke-Pester -Configuration $configuration
if ($null -eq $result) {
    throw 'Pester did not return a result object.'
}

if ($result.TotalCount -eq 0) {
    throw "No Pester tests were discovered under: $($Path -join ', ')"
}

if ($result.FailedCount -gt 0) {
    exit 1
}

exit 0
