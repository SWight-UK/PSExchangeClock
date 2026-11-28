BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Persistence\StockWatchlistStore.ps1')
}

Describe 'Stock watchlist presets' {
    It 'round-trips named presets, empty lists, and the default selection' {
        $path = Join-Path $TestDrive 'stock-presets.json'
        $store = New-StockWatchlistStore
        $store.Presets['Technology'] = @('AAPL', 'MSFT')
        $store.Presets['Empty'] = @()
        $store.Default = 'Technology'

        Write-StockWatchlistStore -Path $path -Store $store
        $saved = Read-StockWatchlistStore -Path $path

        $saved.Default | Should -Be 'Technology'
        @($saved.Presets['Technology']) | Should -Be @('AAPL', 'MSFT')
        @($saved.Presets['Empty']).Count | Should -Be 0
    }

    It 'normalizes symbols and rejects invalid or duplicate persisted entries' {
        ConvertTo-StockWatchSymbol -Symbol ' lloy.l ' | Should -Be 'LLOY.L'
        { ConvertTo-StockWatchSymbol -Symbol 'AAPL&apikey=bad' } | Should -Throw
        $path = Join-Path $TestDrive 'invalid-presets.json'
        '{"version":1,"default":null,"presets":[{"name":"Bad","symbols":["AAPL","aapl"]}]}' |
            Set-Content -LiteralPath $path
        { Read-StockWatchlistStore -Path $path } | Should -Throw '*duplicate symbol*'
    }

    It 'does not overwrite existing presets when a new state is invalid' {
        $path = Join-Path $TestDrive 'protected-presets.json'
        $store = New-StockWatchlistStore
        $store.Presets['Saved'] = @('AAPL')
        Write-StockWatchlistStore -Path $path -Store $store
        $store.Default = 'Missing'

        { Write-StockWatchlistStore -Path $path -Store $store } | Should -Throw '*default stock preset*'
        (Read-StockWatchlistStore -Path $path).Presets['Saved'] | Should -Be 'AAPL'
    }
}
