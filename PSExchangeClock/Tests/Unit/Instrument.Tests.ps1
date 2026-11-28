BeforeAll {
    $domainPath = Join-Path $PSScriptRoot '..\..\Private\Domain\Instrument.ps1'
    . $domainPath
}

Describe 'Instrument identity' {
    It 'preserves normalized identity, provider symbol, units, and source references' {
        $instrument = New-Instrument -InstrumentId 'eur-usd' -Symbol 'EUR/USD' `
            -ProviderSymbol 'EURUSD' -DisplayName 'Euro / US Dollar' -AssetClass forex `
            -QuoteCurrency USD -SourceIds @('fixture-fx')

        $instrument.instrumentId | Should -Be 'eur-usd'
        $instrument.providerSymbol | Should -Be 'EURUSD'
        $instrument.quoteCurrency | Should -Be 'USD'
        $instrument.sourceIds | Should -Contain 'fixture-fx'
    }

    It 'requires a non-currency unit for commodities and indices' {
        {
            New-Instrument -InstrumentId 'gold' -Symbol 'XAU' -DisplayName 'Gold' `
                -AssetClass commodity -SourceIds @('fixture')
        } | Should -Throw

        $index = New-Instrument -InstrumentId 'index-a' -Symbol 'IDX' -DisplayName 'Index A' `
            -AssetClass index -Unit 'index points' -SourceIds @('fixture')

        $index.unit | Should -Be 'index points'
    }

    It 'requires explicit proxy identity and eligible source references' {
        {
            New-Instrument -InstrumentId 'proxy' -Symbol 'ETF' -DisplayName 'Proxy' `
                -AssetClass commodity -Unit 'shares' -IsProxy -SourceIds @('fixture')
        } | Should -Throw

        {
            New-Instrument -InstrumentId 'empty-sources' -Symbol 'BTC/USD' `
                -DisplayName 'Bitcoin' -AssetClass crypto -QuoteCurrency USD
        } | Should -Throw
    }
}
