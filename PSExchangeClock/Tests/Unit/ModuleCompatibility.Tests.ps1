BeforeAll {
    $manifestPath = Join-Path $PSScriptRoot '..\..\PSExchangeClock.psd1'
    Import-Module -Name $manifestPath -Force -ErrorAction Stop
}

AfterAll {
    Remove-Module -Name PSExchangeClock -Force -ErrorAction SilentlyContinue
}

Describe 'PSExchangeClock public compatibility' {
    It 'exports New-StockExchangeCountdownDashboard as a function' {
        $command = Get-Command -Name New-StockExchangeCountdownDashboard -ErrorAction Stop

        $command.CommandType | Should -Be 'Function'
        $command.Source | Should -Be 'PSExchangeClock'
    }

    It 'exports Get-StockExchangeData as a function' {
        $command = Get-Command -Name Get-StockExchangeData -ErrorAction Stop

        $command.CommandType | Should -Be 'Function'
        $command.Source | Should -Be 'PSExchangeClock'
    }

    It 'exports Start-PSExchangeClock as an alias to the dashboard function' {
        $command = Get-Command -Name Start-PSExchangeClock -ErrorAction Stop

        $command.CommandType | Should -Be 'Alias'
        $command.Definition | Should -Be 'New-StockExchangeCountdownDashboard'
        $command.Source | Should -Be 'PSExchangeClock'
    }
}
