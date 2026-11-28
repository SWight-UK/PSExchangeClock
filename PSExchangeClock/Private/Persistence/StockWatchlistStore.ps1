function ConvertTo-StockWatchSymbol {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Symbol)

    $normalized = $Symbol.Trim().ToUpperInvariant()
    if ($normalized -notmatch '^[A-Z0-9][A-Z0-9.\-_^=:/]{0,31}$') {
        throw 'Enter a valid stock symbol (up to 32 letters, numbers, or ticker punctuation).'
    }
    return $normalized
}

function New-StockWatchlistStore {
    [CmdletBinding()]
    param()

    [pscustomobject]@{
        Presets = @{}
        Default = $null
    }
}

function Read-StockWatchlistStore {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $store = New-StockWatchlistStore
    if (-not (Test-Path -LiteralPath $Path)) { return $store }

    $data = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    if ($null -eq $data -or $data.version -ne 1 -or $data.presets -isnot [array]) {
        throw 'The stock preset file has an unsupported or invalid format.'
    }
    foreach ($preset in $data.presets) {
        $name = [string]$preset.name
        if ([string]::IsNullOrWhiteSpace($name) -or $name.Trim().Length -gt 64 -or
            $name -ne $name.Trim() -or $store.Presets.ContainsKey($name) -or $preset.symbols -isnot [array]) {
            throw 'The stock preset file contains an invalid or duplicate preset.'
        }
        $symbols = [System.Collections.Generic.List[string]]::new()
        foreach ($symbol in $preset.symbols) {
            $normalized = ConvertTo-StockWatchSymbol -Symbol ([string]$symbol)
            if ($symbols.Contains($normalized)) {
                throw "Stock preset '$name' contains a duplicate symbol."
            }
            $symbols.Add($normalized)
        }
        $store.Presets[$name] = @($symbols.ToArray())
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$data.default)) {
        if (-not $store.Presets.ContainsKey([string]$data.default)) {
            throw 'The default stock preset does not exist.'
        }
        $store.Default = [string]$data.default
    }
    return $store
}

function Write-StockWatchlistStore {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$Store
    )

    $presets = @(
        foreach ($name in @($Store.Presets.Keys | Sort-Object)) {
            [pscustomobject]@{ name = $name; symbols = @($Store.Presets[$name]) }
        }
    )
    $data = [pscustomobject]@{ version = 1; default = $Store.Default; presets = $presets }
    $temporaryPath = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        ConvertTo-Json -InputObject $data -Depth 5 |
            Set-Content -LiteralPath $temporaryPath -Encoding UTF8 -ErrorAction Stop
        [void](Read-StockWatchlistStore -Path $temporaryPath)
        [System.IO.File]::Move($temporaryPath, $Path, $true)
    }
    finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction Stop
        }
    }
}
