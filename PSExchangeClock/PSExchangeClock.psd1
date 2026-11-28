@{
    # Module manifest for PSExchangeClock
    RootModule        = 'PSExchangeClock.psm1'
    ModuleVersion     = '1.2.0'
    GUID              = 'a3e4f8b2-7c1d-4e5a-9f2b-8d6c3a1e7f04'
    Author            = 'Steven Wight'
    CompanyName       = 'Steven Wight'
    Copyright         = '(c) 2026 Steven Wight. All rights reserved.'
    Description       = 'A WPF desktop dashboard for 20 global stock exchanges: countdowns, an infrastructure world map with open-data overlays, free market data (ECB, FRED, Alpha Vantage, CoinMarketCap), public financial news, and delayed historical charts. Informational hobby project for PowerShell 7 on Windows.'
    PowerShellVersion = '7.0'
    CLRVersion        = '4.0'

    # Functions and aliases exported from this module
    FunctionsToExport = @(
        'New-StockExchangeCountdownDashboard',
        'Get-StockExchangeData'
    )
    AliasesToExport   = @(
        'Start-PSExchangeClock'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()

    # Private data for PSGallery publishing
    PrivateData       = @{
        PSData = @{
            Tags         = @('Stock', 'Exchange', 'Dashboard', 'WPF', 'Finance', 'Market', 'Countdown', 'Forex', 'Crypto', 'Commodities', 'Map', 'Infrastructure', 'OpenData', 'FRED', 'News', 'Windows', 'PSEdition_Core')
            LicenseUri   = 'https://github.com/SWight-UK/PSExchangeClock/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/SWight-UK/PSExchangeClock'
            ReleaseNotes = 'v1.2.0 - Historical Data tab (8 ECB FX pairs and 9 FRED series with axes, legend and crosshair), FRED indices and commodities, CoinMarketCap crypto, once-a-day Alpha Vantage supplements, 15 public news feeds, financial-centre and datacentre overlays, globe fixes, a resizable Market Data panel, API key links, and a source-rights register that only displays approved sources. Full notes: https://github.com/SWight-UK/PSExchangeClock/blob/main/CHANGELOG.md'
        }
    }
}
