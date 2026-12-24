@{
    # Module manifest for PSExchangeClock
    RootModule        = 'PSExchangeClock.psm1'
    ModuleVersion     = '1.3.0'
    GUID              = 'a3e4f8b2-7c1d-4e5a-9f2b-8d6c3a1e7f04'
    Author            = 'Steven Wight'
    CompanyName       = 'Steven Wight'
    Copyright         = '(c) 2026 Steven Wight. All rights reserved.'
    Description       = 'A WPF desktop dashboard for 20 global stock exchanges: countdowns, an infrastructure world map with open-data overlays, free market data (ECB, FRED, Alpha Vantage, CoinMarketCap), public financial news, and delayed historical charts. Informational hobby project for PowerShell 7 on Windows.'
    PowerShellVersion = '7.0'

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
            ReleaseNotes = 'v1.3.0 - Provisional Christmas/New Year 2026/27 full-day holidays for 20 exchanges and date-specific early closes for XNYS, XNAS, XLON, XPAR and XTSE. Countdown and Market Overview use shortened sessions with estimate labels; full-day holidays take precedence. Calendar exceptions do not require source-rights approval. Confirm schedules with the exchange; this is not a complete annual calendar. Full notes: https://github.com/SWight-UK/PSExchangeClock/blob/main/CHANGELOG.md'
        }
    }
}
