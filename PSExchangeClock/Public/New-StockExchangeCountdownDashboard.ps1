#requires -Version 7.0

function New-StockExchangeCountdownDashboard {
    <#
.SYNOPSIS
    PSExchangeClock: a desktop dashboard for global market hours, free market data, and an infrastructure map.
.DESCRIPTION
    Opens a dark-themed WPF dashboard that shows when the world's major stock
    exchanges open and close, alongside free or free-tier market data, financial
    news, delayed daily history, and an interactive map of exchanges and the
    infrastructure around them. It is an informational, hobby tool rather than a
    trading platform.

    Tabs:
    - Dashboard: countdown cards for 20 exchanges, world clocks, the map, and a
      resizable Market Data panel (drag its left edge; 260 px to 80% of the window).
    - All Exchanges: sortable table of sessions, status, and local times.
    - Market Overview: open/closed session state by region with source notes.
    - Historical Data: delayed daily charts with axes, legend, crosshair, zoom,
      and pan. Choose from 8 ECB euro reference pairs or 9 FRED series (S&P 500,
      NASDAQ, Dow Jones, Nikkei 225, VIX, US 10-year yield, WTI, Brent, Henry Hub).
    - Settings: notifications, display options, API keys (each with a "Get a free
      key" link), and the key storage backend.

    Map: flat or globe projection, zoom and pan, four map styles, and overlays for
    exchange locations, financial centres, day/night, approximate UTC bands, time
    zone boundaries, borders, earthquakes, volcanoes, natural events, conflict
    zones, submarine cables, power plants, and U.S. datacentres.

    Market Data panel:
    - News: 15 approved feeds (central banks, regulators, statistics agencies,
      NPR, DW, PBS) with collapsible source and category filters.
    - Forex: ECB reference rates, plus AED, SAR, and TWD from Alpha Vantage.
    - Crypto: CoinMarketCap top 10 (free Basic key).
    - Indices: 8 FRED series, plus 8 regional ETF proxies from Alpha Vantage.
    - Commodities: 10 FRED energy and agricultural series.
    - Stocks: Alpha Vantage quotes for your own watchlists and presets.

    External provider sources are listed in Data\data-source-register.json and shown only
    once their terms have been reviewed. Panels with missing keys, rate limits, or
    failed requests show cached values and a clear status instead of failing.
    Alpha Vantage supplements are fetched at most once per UTC day to protect the
    free 25-requests-per-day allowance shared with the Stocks tab.

    Listed full-day holidays and date-specific early closes apply as provisional
    calendar exceptions without source-rights approval. Confirm schedules with
    the exchange; the bundled dates are not a complete annual calendar.

    Optional free API keys, entered in Settings:
    - FRED: indices, commodities, and FRED history
    - Alpha Vantage: stocks, ETF proxies, and extra FX pairs
    - CoinMarketCap: cryptocurrency prices
    Without keys, exchange hours, the map and overlays, news, ECB forex, and ECB
    history all still work.

    See about_PSExchangeClock for configuration files and data locations.
.PARAMETER UseFixtureData
    Starts an offline demo that uses synthetic market, news, and history data.
    Fixture market, news, and history refresh actions stay disabled. Map feeds and
    imagery remain subject to their normal source checks and may use the network.
    Useful for screenshots, demos, and testing the layout.
.EXAMPLE
    Start-PSExchangeClock

    Launches the dashboard through the convenience alias.
.EXAMPLE
    New-StockExchangeCountdownDashboard

    Launches the dashboard. Add free FRED, Alpha Vantage, or CoinMarketCap keys in
    Settings to enable the panels that need them.
.EXAMPLE
    New-StockExchangeCountdownDashboard -UseFixtureData

    Launches an offline demo with synthetic data.
.INPUTS
    None.
.OUTPUTS
    None. The command blocks until the dashboard window is closed.
.NOTES
    Author  : Steven Wight
    Version : 1.3.0
    Requires PowerShell 7+ on Windows (WPF).
    Market data is delayed or reference data for information only; it is not
    investment advice and is not suitable for trading decisions.
.LINK
    https://github.com/SWight-UK/PSExchangeClock
.LINK
    https://github.com/SWight-UK/PSExchangeClock/blob/main/docs/index.md
.LINK
    Get-StockExchangeData
.LINK
    about_PSExchangeClock
#>
    [CmdletBinding()]
    param(
        [switch]$UseFixtureData
    )

    # ── Assemblies ────────────────────────────────────────────────
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    Add-Type -AssemblyName System.Windows.Forms

    # ── Load Exchange Data ────────────────────────────────────────
    # Resolve module root (Public/ is one level below the module directory)
    $moduleRoot = Split-Path $PSScriptRoot -Parent
    $dataDir = Join-Path $moduleRoot 'Data'
    $script:useFixtureData = $UseFixtureData.IsPresent

    $holidaysPath = Join-Path $dataDir 'holidays.json'
    $earlyClosesPath = Join-Path $dataDir 'early-closes.json'
    $detailsPath = Join-Path $dataDir 'exchange-details.json'
    $sourceRegisterPath = Join-Path $dataDir 'data-source-register.json'
    $script:sourceRightsRegister = Import-SourceRightsRegister -Path $sourceRegisterPath
    function Get-DashboardEligibleSourceIds {
        param([string[]]$SourceIds)

        @(
            foreach ($sourceId in $SourceIds) {
                $displayDecision = Get-SourcePolicyDecision -Sources $script:sourceRightsRegister.sources `
                    -SourceId $sourceId -Use display
                $persistenceDecision = Get-SourcePolicyDecision -Sources $script:sourceRightsRegister.sources `
                    -SourceId $sourceId -Use persistence
                if ($displayDecision.allowed -and $persistenceDecision.allowed) {
                    $sourceId
                }
            }
        )
    }
    $script:newsAllowedSourceIds = @(Get-DashboardEligibleSourceIds -SourceIds @(
            'bbc-business', 'cnbc-markets', 'eia-today-in-energy',
            'federal-reserve-press-releases', 'ecb-press-news', 'sec-press-releases',
            'nist-news', 'nasa-news-releases', 'census-press-releases',
            'boe-news', 'bea-news-releases', 'npr-business', 'npr-technology', 'npr-news',
            'dw-news', 'dw-business', 'pbs-newshour'
        ))

    # User preferences stored in AppData (module dir may be read-only when installed)
    $appDataDir = Join-Path $env:APPDATA 'PSExchangeClock'
    if (-not (Test-Path $appDataDir)) {
        New-Item -Path $appDataDir -ItemType Directory -Force | Out-Null
    }
    $prefsPath = Join-Path $appDataDir 'user-preferences.json'
    # Seed from example if no user prefs exist yet
    if (-not (Test-Path $prefsPath)) {
        $examplePrefs = Join-Path $dataDir 'user-preferences.example.json'
        if (Test-Path $examplePrefs) {
            Copy-Item $examplePrefs $prefsPath -Force
        }
    }
    $mapImagePath = Join-Path $appDataDir 'worldmap.jpg'

    # Get-StockExchangeData is loaded as a module function
    try {
        $allExchanges = Get-StockExchangeData
    }
    catch {
        Write-Warning "Failed to load exchange data: $($_.Exception.Message). Using empty set."
        $allExchanges = @()
    }

    # Apply listed calendar exceptions as provisional reference data; qualify uncertain schedules as estimates.
    $script:scheduleDisplayDecision = Get-SourcePolicyDecision -Sources $script:sourceRightsRegister.sources `
        -SourceId 'exchange-data-catalog' -Use display
    $script:holidayCoverageVerified = $false
    $script:earlyCloseCoverageVerified = $false
    $script:earlyCloseOverridesByExchange = @{}
    $holidays = @{}
    if (Test-Path $holidaysPath) {
        try {
            $holidayJson = Get-Content $holidaysPath -Raw | ConvertFrom-Json
            $script:holidayCoverageVerified = (Get-CalendarCoverageStatus `
                    -CalendarMetadata $holidayJson.PSObject.Properties['_metadata'].Value) -eq 'verified'
            foreach ($prop in $holidayJson.PSObject.Properties) {
                if ($prop.Name -notin @('_metadata', '_comment')) {
                    $holidays[$prop.Name] = @($prop.Value)
                }
            }
        }
        catch {
            Write-Warning "Failed to load holidays.json: $($_.Exception.Message)"
        }
    }
    if (Test-Path $earlyClosesPath) {
        try {
            $earlyCloseJson = Get-Content $earlyClosesPath -Raw | ConvertFrom-Json -AsHashtable
            if ($earlyCloseJson -isnot [System.Collections.IDictionary]) {
                throw 'Early-close reference data must be an object keyed by exchange ID.'
            }
            $script:earlyCloseCoverageVerified = (Get-CalendarCoverageStatus `
                    -CalendarMetadata $earlyCloseJson['_metadata']) -eq 'verified'
            $exchangeCodes = @($allExchanges | ForEach-Object { [string]$_.Code })
            foreach ($earlyCloseExchangeId in $earlyCloseJson.Keys) {
                if ($earlyCloseExchangeId -notin @('_metadata', '_comment') -and
                    $earlyCloseExchangeId -notin $exchangeCodes) {
                    throw "Early-close reference data contains unknown exchange ID '$earlyCloseExchangeId'."
                }
            }
            foreach ($exchange in $allExchanges) {
                $exchangeEarlyCloseOverrides = Get-EarlyCloseOverridesForExchange `
                    -EarlyCloseCalendar $earlyCloseJson -ExchangeId ([string]$exchange.Code) `
                    -OpenTimeLocal ([string]$exchange.OpenTimeLocal) `
                    -CloseTimeLocal ([string]$exchange.CloseTimeLocal)
                $script:earlyCloseOverridesByExchange[[string]$exchange.Code] = $exchangeEarlyCloseOverrides
            }
        }
        catch {
            Write-Warning "Failed to load early-closes.json: $($_.Exception.Message)"
            $script:earlyCloseOverridesByExchange = @{}
        }
    }
    else {
        Write-Warning "Required early-close reference data is missing: $earlyClosesPath"
    }
    $script:scheduleNote = if (-not $script:scheduleDisplayDecision.allowed) {
        "Exchange schedules unavailable: source is not approved for display ($($script:scheduleDisplayDecision.reason))."
    }
    elseif ($script:holidayCoverageVerified -and $script:earlyCloseCoverageVerified) {
        "Schedules: $($script:scheduleDisplayDecision.attribution)"
    }
    else {
        'Status from regular hours (est.): holidays, early closes, half days, and auctions may be incomplete. Check the exchange website before relying on a time.'
    }

    # Load exchange details
    $script:exchangeDetails = @{}
    if (Test-Path $detailsPath) {
        try {
            $detailJson = Get-Content $detailsPath -Raw | ConvertFrom-Json
            foreach ($prop in $detailJson.PSObject.Properties) {
                $script:exchangeDetails[$prop.Name] = $prop.Value
            }
        }
        catch {
            Write-Warning "Failed to load exchange-details.json: $($_.Exception.Message)"
        }
    }

    # Load user preferences
    $script:userPrefs = $null
    if (Test-Path $prefsPath) {
        try {
            $script:userPrefs = Get-Content $prefsPath -Raw | ConvertFrom-Json
        }
        catch {
            Write-Warning "Failed to load user-preferences.json: $($_.Exception.Message)"
        }
    }

    function Save-UserPreferences {
        $activeExchanges = @($script:exchangeRows | Where-Object { $_.IsActive } | ForEach-Object { $_.Code })
        $prefs = @{
            ActiveExchanges       = $activeExchanges
            NotifyThresholds      = @(30, 15, 5)
            AlwaysOnTop           = $false
            CommodityBaseCurrency = $script:commodityBaseCurrency
            SecretsBackend        = $script:secretsBackend
        }
        try {
            if ($chkNotify30) { $prefs.NotifyThresholds = @() }
            if ($chkNotify30 -and $chkNotify30.IsChecked) { $prefs.NotifyThresholds += 30 }
            if ($chkNotify15 -and $chkNotify15.IsChecked) { $prefs.NotifyThresholds += 15 }
            if ($chkNotify5 -and $chkNotify5.IsChecked) { $prefs.NotifyThresholds += 5 }
            if ($chkAlwaysOnTop) { $prefs.AlwaysOnTop = [bool]$chkAlwaysOnTop.IsChecked }
        }
        catch { Write-Verbose "Settings controls were unavailable; keeping saved values. $_" }
        $pendingLegacyKeys = Get-PendingLegacyApiKeyPreferences -Preferences $script:userPrefs
        foreach ($legacyField in $pendingLegacyKeys.Keys) {
            $prefs[$legacyField] = $pendingLegacyKeys[$legacyField]
        }

        $temporaryPrefsPath = "$prefsPath.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            $prefsJson = $prefs | ConvertTo-Json -Depth 3
            Set-Content -LiteralPath $temporaryPrefsPath -Value $prefsJson -Encoding UTF8 -ErrorAction Stop
            $verifiedPrefs = Get-Content -LiteralPath $temporaryPrefsPath -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
            foreach ($legacyField in @('TwelveDataApiKey', 'AlphaVantageApiKey')) {
                $writtenProperty = $verifiedPrefs.PSObject.Properties[$legacyField]
                if ($pendingLegacyKeys.ContainsKey($legacyField)) {
                    if ($null -eq $writtenProperty -or
                        [string]$writtenProperty.Value -ne [string]$pendingLegacyKeys[$legacyField]) {
                        throw 'An unverified legacy API key preference was not preserved.'
                    }
                }
                elseif ($null -ne $writtenProperty) {
                    throw 'A non-pending API key preference must not be written.'
                }
            }

            Move-Item -LiteralPath $temporaryPrefsPath -Destination $prefsPath -Force -ErrorAction Stop
        }
        finally {
            if (Test-Path -LiteralPath $temporaryPrefsPath) {
                Remove-Item -LiteralPath $temporaryPrefsPath -Force -ErrorAction Stop
            }
        }
    }

    # ── Countdown Engine Functions ────────────────────────────────

    function Get-ExchangeLocalTime {
        param([PSCustomObject]$Exchange)
        try {
            $tz = [System.TimeZoneInfo]::FindSystemTimeZoneById($Exchange.TimeZoneId)
            return [System.TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $tz)
        }
        catch {
            return [DateTime]::UtcNow
        }
    }

    function Get-ExchangeStatus {
        param([PSCustomObject]$Exchange)

        if (-not $script:scheduleDisplayDecision.allowed) {
            return @{ Status = 'Unavailable'; Text = 'Schedule unavailable'; TimeRemaining = $null
                CountdownTarget = $null; IsEstimate = $true }
        }
        $isEstimate = -not $script:holidayCoverageVerified
        $suffix = if ($isEstimate) { ' (est.)' } else { '' }

        $localNow = Get-ExchangeLocalTime -Exchange $Exchange
        $dayOfWeek = $localNow.DayOfWeek

        # Weekend check
        if ($dayOfWeek -eq 'Saturday' -or $dayOfWeek -eq 'Sunday') {
            return @{ Status = 'Closed'; Text = 'Weekend'; TimeRemaining = $null; CountdownTarget = $null; IsEstimate = $isEstimate }
        }

        # Holiday check
        $todayStr = $localNow.ToString('yyyy-MM-dd')
        if ($holidays.ContainsKey($Exchange.Code) -and $holidays[$Exchange.Code] -contains $todayStr) {
            $holidaySuffix = if ($isEstimate) { ' (est.)' } else { '' }
            return @{ Status = 'Holiday'; Text = "Holiday - Closed$holidaySuffix"; TimeRemaining = $null; CountdownTarget = $null; IsEstimate = $isEstimate }
        }

        $earlyCloseTimeLocal = $null
        $exchangeEarlyCloses = $script:earlyCloseOverridesByExchange[[string]$Exchange.Code]
        if ($null -ne $exchangeEarlyCloses -and $exchangeEarlyCloses.Contains($todayStr)) {
            $earlyCloseTimeLocal = [string]$exchangeEarlyCloses[$todayStr]
        }
        $isEarlyClose = $null -ne $earlyCloseTimeLocal
        if ($isEarlyClose) {
            $isEstimate = $isEstimate -or -not $script:earlyCloseCoverageVerified
            $suffix = if ($isEstimate) { ' (early close, est.)' } else { ' (early close)' }
        }

        # Parse times
        $openParts = $Exchange.OpenTimeLocal -split ':'
        $effectiveCloseTimeLocal = if ($isEarlyClose) { $earlyCloseTimeLocal } else { $Exchange.CloseTimeLocal }
        $closeParts = $effectiveCloseTimeLocal -split ':'
        $openTime = $localNow.Date.AddHours([int]$openParts[0]).AddMinutes([int]$openParts[1])
        $closeTime = $localNow.Date.AddHours([int]$closeParts[0]).AddMinutes([int]$closeParts[1])

        # Lunch break
        $lunchStart = $null
        $lunchEnd = $null
        if ($Exchange.LunchBreakStart -and $Exchange.LunchBreakEnd) {
            $lsParts = $Exchange.LunchBreakStart -split ':'
            $leParts = $Exchange.LunchBreakEnd -split ':'
            $lunchStart = $localNow.Date.AddHours([int]$lsParts[0]).AddMinutes([int]$lsParts[1])
            $lunchEnd = $localNow.Date.AddHours([int]$leParts[0]).AddMinutes([int]$leParts[1])
        }

        # Pre-market
        if ($localNow -lt $openTime) {
            $remaining = $openTime - $localNow
            return @{ Status = 'PreMarket'; Text = "Opens in $("{0:D2}:{1:D2}:{2:D2}" -f [int]$remaining.TotalHours, $remaining.Minutes, $remaining.Seconds)$suffix"; TimeRemaining = $remaining; CountdownTarget = 'Open'; IsEstimate = $isEstimate }
        }

        # Post-close
        if ($localNow -ge $closeTime) {
            return @{ Status = 'Closed'; Text = "Closed$suffix"; TimeRemaining = $null; CountdownTarget = $null; IsEstimate = $isEstimate }
        }

        # Lunch break
        if ($lunchStart -and $lunchEnd -and $localNow -ge $lunchStart -and $localNow -lt $lunchEnd) {
            $remaining = $lunchEnd - $localNow
            return @{ Status = 'LunchBreak'; Text = "Lunch - Reopens in $("{0:D2}:{1:D2}:{2:D2}" -f [int]$remaining.TotalHours, $remaining.Minutes, $remaining.Seconds)$suffix"; TimeRemaining = $remaining; CountdownTarget = 'Reopen'; IsEstimate = $isEstimate }
        }

        # Open — countdown to close (skip lunch if applicable)
        $remaining = $closeTime - $localNow
        $countdownStr = "{0:D2}:{1:D2}:{2:D2}" -f [int]$remaining.TotalHours, $remaining.Minutes, $remaining.Seconds

        if ($remaining.TotalMinutes -le 5) {
            return @{ Status = 'ClosingImminent'; Text = "Closes in $countdownStr$suffix"; TimeRemaining = $remaining; CountdownTarget = 'Close'; IsEstimate = $isEstimate }
        }
        elseif ($remaining.TotalMinutes -le 30) {
            return @{ Status = 'ClosingSoon'; Text = "Closes in $countdownStr$suffix"; TimeRemaining = $remaining; CountdownTarget = 'Close'; IsEstimate = $isEstimate }
        }
        else {
            return @{ Status = 'Open'; Text = "Closes in $countdownStr$suffix"; TimeRemaining = $remaining; CountdownTarget = 'Close'; IsEstimate = $isEstimate }
        }
    }

    function Get-StatusColor {
        param([string]$Status)
        switch ($Status) {
            'Open' { '#00CC66' }  # Green
            'ClosingSoon' { '#FFD700' }  # Yellow/Gold
            'ClosingImminent' { '#FF7777' }  # Red
            'Closed' { '#AAAAAA' }  # Gray
            'PreMarket' { '#77AAFF' }  # Blue
            'LunchBreak' { '#FF8800' }  # Orange
            'Holiday' { '#CC88FF' }  # Purple
            default { '#AAAAAA' }
        }
    }

    # ── XAML Definition ───────────────────────────────────────────

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PSExchangeClock — Global Market Dashboard"
        Height="750" Width="1100"
        MinHeight="500" MinWidth="800"
        Background="#1A1A2E"
        WindowStartupLocation="CenterScreen">
    <Window.Resources>
        <Style x:Key="TabStyle" TargetType="TabItem">
            <Setter Property="Foreground" Value="#CCCCCC"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Padding" Value="12,6"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TabItem">
                        <Border x:Name="tabBorder" Background="#16213E" BorderBrush="#0F3460" BorderThickness="1,1,1,0" CornerRadius="4,4,0,0" Margin="2,0">
                            <ContentPresenter x:Name="contentPresenter" ContentSource="Header" Margin="{TemplateBinding Padding}" HorizontalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsKeyboardFocusWithin" Value="True">
                                <Setter TargetName="tabBorder" Property="BorderBrush" Value="#00CC66"/>
                            </Trigger>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="tabBorder" Property="Background" Value="#0F3460"/>
                                <Setter Property="Foreground" Value="#00CC66"/>
                            </Trigger>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="tabBorder" Property="Background" Value="#1A3A6E"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Dark-themed ComboBox ControlTemplate -->
        <ControlTemplate x:Key="DarkComboBoxToggleButton" TargetType="ToggleButton">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition/>
                    <ColumnDefinition Width="20"/>
                </Grid.ColumnDefinitions>
                <Border x:Name="Border" Grid.ColumnSpan="2" Background="#16213E" BorderBrush="#0F3460" BorderThickness="1" CornerRadius="3"/>
                <Border Grid.Column="0" Background="#16213E" BorderBrush="#0F3460" BorderThickness="0" CornerRadius="3,0,0,3" Margin="1"/>
                <Path x:Name="Arrow" Grid.Column="1" Fill="#E0E0E0" HorizontalAlignment="Center" VerticalAlignment="Center" Data="M 0 0 L 4 4 L 8 0 Z"/>
            </Grid>
            <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="Border" Property="Background" Value="#1A3A6E"/>
                </Trigger>
            </ControlTemplate.Triggers>
        </ControlTemplate>

        <Style x:Key="DarkComboBoxStyle" TargetType="ComboBox">
            <Setter Property="Foreground" Value="#E0E0E0"/>
            <Setter Property="Background" Value="#16213E"/>
            <Setter Property="BorderBrush" Value="#0F3460"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="Padding" Value="4,2"/>
            <Setter Property="MinWidth" Value="80"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton Name="ToggleButton" Template="{StaticResource DarkComboBoxToggleButton}"
                                          Focusable="False" IsChecked="{Binding Path=IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}" ClickMode="Press"/>
                            <ContentPresenter Name="ContentSite" IsHitTestVisible="False"
                                              Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                              Margin="6,3,23,3" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                            <Popup Name="Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Slide">
                                <Grid Name="DropDown" SnapsToDevicePixels="True" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="300">
                                    <Border x:Name="DropDownBorder" Background="#16213E" BorderBrush="#0F3460" BorderThickness="1" CornerRadius="0,0,3,3"/>
                                    <ScrollViewer Margin="2" SnapsToDevicePixels="True">
                                        <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/>
                                    </ScrollViewer>
                                </Grid>
                            </Popup>
                            <Border x:Name="focusBorder" BorderBrush="Transparent" BorderThickness="2" CornerRadius="3" IsHitTestVisible="False"/>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsKeyboardFocusWithin" Value="True">
                                <Setter TargetName="focusBorder" Property="BorderBrush" Value="#00CC66"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="DarkComboBoxItemStyle" TargetType="ComboBoxItem">
            <Setter Property="Foreground" Value="#E0E0E0"/>
            <Setter Property="Background" Value="#16213E"/>
            <Setter Property="Padding" Value="6,4"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}" SnapsToDevicePixels="True">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#1A3A6E"/>
                                <Setter Property="Foreground" Value="#00CC66"/>
                            </Trigger>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#1A3A6E"/>
                                <Setter Property="Foreground" Value="#00CC66"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.RowDefinitions>
            <RowDefinition Height="50"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="28"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <Border Grid.Row="0" Background="#16213E" BorderBrush="#0F3460" BorderThickness="0,0,0,1">
            <Grid Margin="15,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0" Text="&#x1F4C8; Stock Exchange Countdown Dashboard" FontSize="20" FontWeight="Bold" Foreground="#E0E0E0" VerticalAlignment="Center"/>
                <TextBlock Grid.Column="1" x:Name="txtHeaderClock" Text="UTC: --:--:--" FontSize="14" Foreground="#00CC66" VerticalAlignment="Center" FontFamily="Consolas"/>
                <Button Grid.Column="2" x:Name="btnExit" Content="✕ Exit" Background="Transparent" Foreground="#FF7777" BorderThickness="0" FontSize="12" Cursor="Hand" Padding="10,4" Margin="12,0,0,0" VerticalAlignment="Center" ToolTip="Exit dashboard"/>
            </Grid>
        </Border>

        <!-- Tab Control -->
        <TabControl Grid.Row="1" x:Name="tabMain" Background="#1A1A2E" BorderBrush="#0F3460" Margin="5">

            <!-- ═══ Tab 1: Dashboard ═══ -->
            <TabItem Header="  Dashboard  " Style="{StaticResource TabStyle}">
                <Grid x:Name="dashboardLayoutGrid" Background="#1A1A2E">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="200"/>
                    </Grid.ColumnDefinitions>
                    <Grid.RowDefinitions>
                        <RowDefinition Height="2*" MinHeight="200"/>
                        <RowDefinition Height="3"/>
                        <RowDefinition Height="3*" MinHeight="200"/>
                    </Grid.RowDefinitions>

                    <!-- World Map Area -->
                    <Border Grid.Row="0" Grid.Column="0" Background="#0D1B2A" CornerRadius="6" Margin="5" BorderBrush="#0F3460" BorderThickness="1">
                        <Grid>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="*"/>
                            </Grid.RowDefinitions>
                            <!-- Map Toolbar -->
                            <Border Grid.Row="0" Panel.ZIndex="20" Background="#16213E" CornerRadius="6,6,0,0" Padding="4,2" BorderBrush="#0F3460" BorderThickness="0,0,0,1">
                                <DockPanel>
                                    <StackPanel DockPanel.Dock="Left" Orientation="Horizontal" VerticalAlignment="Center">
                                        <TextBlock Text="Map:" Foreground="#AAAAAA" FontSize="10" VerticalAlignment="Center" Margin="4,0,4,0"/>
                                        <ComboBox x:Name="cmbMapStyle" Width="120" FontSize="10" Style="{StaticResource DarkComboBoxStyle}" ItemContainerStyle="{StaticResource DarkComboBoxItemStyle}" VerticalAlignment="Center"/>
                                        <TextBlock Text="  View:" Foreground="#AAAAAA" FontSize="10" VerticalAlignment="Center" Margin="8,0,4,0"/>
                                        <ComboBox x:Name="cmbMapProjection" Width="100" FontSize="10" Style="{StaticResource DarkComboBoxStyle}" ItemContainerStyle="{StaticResource DarkComboBoxItemStyle}" VerticalAlignment="Center"/>
                                    </StackPanel>
                                    <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                                        <Button x:Name="btnToggleMarketData" Content="Market" Style="{DynamicResource DashboardToolbarButtonStyle}" ToolTip="Show or hide the market data panel" AutomationProperties.Name="Toggle market data panel"/>
                                        <Button x:Name="btnToggleWorldClocks" Content="Clocks" Style="{DynamicResource DashboardToolbarButtonStyle}" ToolTip="Show or hide world clocks" AutomationProperties.Name="Toggle world clocks panel"/>
                                        <ToggleButton x:Name="btnOverlays" Content=" Overlays ▾ " Background="#0F3460" Foreground="#E0E0E0" BorderThickness="0" FontSize="10" Cursor="Hand" Padding="6,2" Margin="4,0" VerticalAlignment="Center" ToolTip="Toggle map overlays"/>
                                        <Rectangle Width="1" Height="16" Fill="#0F3460" Margin="6,0"/>
                                        <Button x:Name="btnZoomIn" Content=" + " Background="#0F3460" Foreground="#E0E0E0" BorderThickness="0" FontSize="12" FontWeight="Bold" Cursor="Hand" Padding="4,0" Margin="2,0" VerticalAlignment="Center"/>
                                        <Button x:Name="btnZoomOut" Content=" − " Background="#0F3460" Foreground="#E0E0E0" BorderThickness="0" FontSize="12" FontWeight="Bold" Cursor="Hand" Padding="4,0" Margin="2,0" VerticalAlignment="Center"/>
                                        <Button x:Name="btnZoomReset" Content=" ↺ " Background="#0F3460" Foreground="#E0E0E0" BorderThickness="0" FontSize="12" Cursor="Hand" Padding="4,0" Margin="2,0" VerticalAlignment="Center" ToolTip="Reset zoom"/>
                                        <ToggleButton x:Name="btnGlobeSpin" Content=" ⟳ " Background="#0F3460" Foreground="#E0E0E0" BorderThickness="0" FontSize="12" Cursor="Hand" Padding="4,0" Margin="2,0" VerticalAlignment="Center" ToolTip="Auto-rotate globe"/>
                                    </StackPanel>
                                </DockPanel>
                            </Border>
                            <!-- Overlay selector popup -->
                            <Popup x:Name="popOverlays" Placement="Bottom" StaysOpen="False" AllowsTransparency="True">
                                <Border Background="#1A1A2E" BorderBrush="#0F3460" BorderThickness="1" CornerRadius="4" Padding="8,6">
                                    <StackPanel>
                                        <TextBlock Text="── Markets &amp; Geo ──" Foreground="#5588AA" FontSize="9" FontWeight="Bold" Margin="0,0,0,3"/>
                                        <CheckBox x:Name="chkExchangeLocations" Content="Exchange Locations" Foreground="#CCCCCC" FontSize="10" Margin="2,2" IsChecked="True"
                                                  ToolTip="Toggle exchange markers; source rights must be reviewed."
                                                  AutomationProperties.Name="Toggle exchange locations layer"/>
                                        <CheckBox x:Name="chkFinancialCentres" Content="Financial Centres" Foreground="#CCCCCC" FontSize="10" Margin="2,2"
                                                  ToolTip="Toggle selected financial-centre markers; source rights must be reviewed."
                                                  AutomationProperties.Name="Toggle financial centres layer"/>
                                        <CheckBox x:Name="chkTerminator" Content="Day / Night" Foreground="#CCCCCC" FontSize="10" Margin="2,2" IsChecked="True"/>
                                        <CheckBox x:Name="chkTimeZoneBands" Content="Approx. UTC Bands" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkPoliticalBounds" Content="Borders" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkTZBoundaries" Content="TZ Boundaries" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <TextBlock Text="── Live Data ──" Foreground="#55AA88" FontSize="9" FontWeight="Bold" Margin="0,6,0,3"/>
                                        <CheckBox x:Name="chkEarthquakes" Content="Earthquakes" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkVolcanoes" Content="Volcanoes" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkNaturalEvents" Content="Natural Events" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkConflictZones" Content="Conflict Zones" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <TextBlock Text="── Infrastructure ──" Foreground="#AA8855" FontSize="9" FontWeight="Bold" Margin="0,6,0,3"/>
                                        <CheckBox x:Name="chkSubmarineCables" Content="Submarine Cables" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkPowerPlants" Content="Power Plants" Foreground="#CCCCCC" FontSize="10" Margin="2,2"/>
                                        <CheckBox x:Name="chkDatacenters" Content="Datacentres (U.S.)" Foreground="#CCCCCC" FontSize="10" Margin="2,2"
                                                  ToolTip="Bundled U.S.-only IM3 Atlas points and campuses; incomplete OpenStreetMap-derived coverage."
                                                  AutomationProperties.Name="Toggle U.S. datacentres layer"/>
                                        <TextBlock x:Name="txtMapLayerStatus" Foreground="#AAAAAA" FontSize="9"
                                                   TextWrapping="Wrap" Margin="2,8,2,2"
                                                   AutomationProperties.Name="Map layer source and coverage status"/>
                                    </StackPanel>
                                </Border>
                            </Popup>
                            <!-- Clip container so zoomed canvas cannot overflow into toolbar -->
                            <Border Grid.Row="1" ClipToBounds="True">
                                <Canvas x:Name="canvasMap" Background="Transparent" ClipToBounds="True"/>
                            </Border>

                            <!-- Market Data Panel (shown when no exchange flyout is open) -->
                            <Border Grid.Row="1" Panel.ZIndex="10" x:Name="marketDataPanel" Background="#CC1A1A2E" BorderBrush="#0F3460" BorderThickness="1" CornerRadius="6"
                                    Width="300" HorizontalAlignment="Left" VerticalAlignment="Stretch" Margin="5,5,0,5"
                                    Visibility="Collapsed">
                                <Grid>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="*"/>
                                    </Grid.RowDefinitions>
                                    <!-- Market Data Header -->
                                    <Border Grid.Row="0" Background="#0F3460" CornerRadius="6,6,0,0" Padding="8,6">
                                        <TextBlock x:Name="marketDataTitle" Text="Market Data" FontSize="13" FontWeight="Bold" Foreground="#E0E0E0" HorizontalAlignment="Center"/>
                                    </Border>
                                    <!-- Tab Buttons -->
                                    <WrapPanel Grid.Row="1" x:Name="marketTabBar" HorizontalAlignment="Center" Margin="4,6,4,2">
                                        <Button x:Name="btnTabNews" Content=" News " Background="#0F3460" Foreground="#00CC66" BorderBrush="#00CC66" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand"/>
                                        <Button x:Name="btnTabFx" Content=" FX Rates " Background="#16213E" Foreground="#AAAAAA" BorderBrush="#0F3460" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand"/>
                                        <Button x:Name="btnTabCrypto" Content=" Crypto " Background="#16213E" Foreground="#AAAAAA" BorderBrush="#0F3460" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand"/>
                                        <Button x:Name="btnTabIndices" Content=" Indices " Background="#16213E" Foreground="#AAAAAA" BorderBrush="#0F3460" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand" Visibility="Collapsed"/>
                                        <Button x:Name="btnTabCommodities" Content=" Commodities " Background="#16213E" Foreground="#AAAAAA" BorderBrush="#0F3460" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand" Visibility="Collapsed"/>
                                        <Button x:Name="btnTabStocks" Content=" Stocks " Background="#16213E" Foreground="#AAAAAA" BorderBrush="#0F3460" BorderThickness="1" Margin="2" Padding="8,3" FontSize="10" Cursor="Hand" Visibility="Collapsed"/>
                                    </WrapPanel>
                                    <!-- Tab Content Area -->
                                    <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto" Margin="0">
                                        <StackPanel x:Name="marketDataContent" Margin="10,6"/>
                                    </ScrollViewer>
                                    <!-- Drag the right edge to widen or narrow the market data panel -->
                                    <Thumb Grid.Row="0" Grid.RowSpan="3" x:Name="marketDataResizeThumb" Width="6" HorizontalAlignment="Right"
                                           Cursor="SizeWE" Background="#550F3460" ToolTip="Drag to resize the market data panel"/>
                                </Grid>
                            </Border>

                            <!-- Detail Flyout Panel (hidden by default, LEFT aligned to not cover Far East) -->
                            <Border Grid.Row="1" Panel.ZIndex="10" x:Name="flyoutPanel" Background="#1A1A2E" BorderBrush="#0F3460" BorderThickness="1" CornerRadius="6"
                                    Width="280" HorizontalAlignment="Left" VerticalAlignment="Stretch" Margin="5,5,0,5"
                                    Visibility="Collapsed">
                                <Grid>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="*"/>
                                    </Grid.RowDefinitions>
                                    <!-- Flyout Header -->
                                    <Border Grid.Row="0" Background="#0F3460" CornerRadius="6,6,0,0" Padding="10,8">
                                        <Grid>
                                            <Grid.ColumnDefinitions>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="Auto"/>
                                            </Grid.ColumnDefinitions>
                                            <TextBlock Grid.Column="0" x:Name="flyoutTitle" Text="Exchange Details" FontSize="14" FontWeight="Bold" Foreground="#E0E0E0" VerticalAlignment="Center"/>
                                            <Button Grid.Column="1" x:Name="btnCloseFlyout" Content="  X  " Background="Transparent" Foreground="#AAAAAA" BorderThickness="0" FontSize="14" FontWeight="Bold" Cursor="Hand" VerticalAlignment="Center"/>
                                        </Grid>
                                    </Border>
                                    <!-- Flyout Content -->
                                    <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" Margin="0">
                                        <StackPanel x:Name="flyoutContent" Margin="12,10"/>
                                    </ScrollViewer>
                                </Grid>
                            </Border>
                        </Grid>
                    </Border>

                    <!-- World Clocks Sidebar -->
                    <Border x:Name="worldClocksPanel" Grid.Row="0" Grid.RowSpan="3" Grid.Column="1" Background="#16213E" CornerRadius="6" Margin="5" BorderBrush="#0F3460" BorderThickness="1">
                        <ScrollViewer VerticalScrollBarVisibility="Auto">
                            <StackPanel x:Name="panelWorldClocks" Margin="10,10">
                                <TextBlock Text="World Clocks" FontSize="14" FontWeight="Bold" Foreground="#E0E0E0" Margin="0,0,0,10"/>
                            </StackPanel>
                        </ScrollViewer>
                    </Border>

                    <!-- Splitter -->
                    <GridSplitter x:Name="mapAreaSplitter" Grid.Row="1" Grid.Column="0" Height="3" HorizontalAlignment="Stretch" Background="#0F3460"/>

                    <!-- Countdown Cards -->
                    <Border Grid.Row="2" Grid.Column="0" Background="#0D1B2A" CornerRadius="6" Margin="5" BorderBrush="#0F3460" BorderThickness="1">
                        <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="5">
                            <WrapPanel x:Name="panelCards" Margin="5"/>
                        </ScrollViewer>
                    </Border>
                </Grid>
            </TabItem>

            <!-- ═══ Tab 2: All Exchanges ═══ -->
            <TabItem Header="  All Exchanges  " Style="{StaticResource TabStyle}">
                <Grid Background="#1A1A2E" Margin="5">
                    <Grid.RowDefinitions>
                        <RowDefinition Height="40"/>
                        <RowDefinition Height="*"/>
                    </Grid.RowDefinitions>

                    <!-- Filter Bar -->
                    <Grid Grid.Row="0" Margin="5,5,5,0">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="250"/>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <TextBlock Grid.Column="0" Text="Filter: " Foreground="#E0E0E0" VerticalAlignment="Center" Margin="5,0" FontSize="13"/>
                        <TextBox Grid.Column="1" x:Name="txtFilter" Background="#16213E" Foreground="#E0E0E0" BorderBrush="#0F3460" Padding="5,3" FontSize="13" VerticalAlignment="Center"/>
                        <Button Grid.Column="2" x:Name="btnSelectAll" Content="  Select All  " Background="#0F3460" Foreground="#E0E0E0" Padding="8,3" BorderBrush="#00CC66" Margin="10,0,5,0" FontSize="11" Cursor="Hand" VerticalAlignment="Center"/>
                        <Button Grid.Column="3" x:Name="btnDeselectAll" Content="  Deselect All  " Background="#0F3460" Foreground="#E0E0E0" Padding="8,3" BorderBrush="#FFD700" Margin="0,0,5,0" FontSize="11" Cursor="Hand" VerticalAlignment="Center"/>
                    </Grid>

                    <!-- DataGrid -->
                    <DataGrid Grid.Row="1" x:Name="gridExchanges"
                              AutoGenerateColumns="False"
                              CanUserAddRows="False" CanUserDeleteRows="False"
                              IsReadOnly="False"
                              Background="#16213E" Foreground="#E0E0E0"
                              RowBackground="#16213E" AlternatingRowBackground="#1A2744"
                              BorderBrush="#0F3460" GridLinesVisibility="Horizontal"
                              HorizontalGridLinesBrush="#0F3460"
                              HeadersVisibility="Column"
                              SelectionMode="Single"
                              ColumnHeaderHeight="32"
                              RowHeight="28"
                              Margin="5"
                              FontSize="12">
                        <DataGrid.ColumnHeaderStyle>
                            <Style TargetType="DataGridColumnHeader">
                                <Setter Property="Background" Value="#0F3460"/>
                                <Setter Property="Foreground" Value="#E0E0E0"/>
                                <Setter Property="Padding" Value="8,4"/>
                                <Setter Property="BorderBrush" Value="#0A2A50"/>
                                <Setter Property="BorderThickness" Value="0,0,1,1"/>
                                <Setter Property="FontWeight" Value="SemiBold"/>
                            </Style>
                        </DataGrid.ColumnHeaderStyle>
                        <DataGrid.Columns>
                            <DataGridCheckBoxColumn Header="Active" Binding="{Binding IsActive, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" Width="55"/>
                            <DataGridTextColumn Header="Exchange" Binding="{Binding DisplayName}" Width="200" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Code" Binding="{Binding Code}" Width="65" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Country" Binding="{Binding Country}" Width="110" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Open" Binding="{Binding OpenTime}" Width="60" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Close" Binding="{Binding CloseTime}" Width="60" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Status" Binding="{Binding StatusText}" Width="120" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Countdown" Binding="{Binding CountdownText}" Width="100" IsReadOnly="True"/>
                            <DataGridTextColumn Header="Local Time" Binding="{Binding CurrentLocalTime}" Width="90" IsReadOnly="True"/>
                        </DataGrid.Columns>
                    </DataGrid>
                </Grid>
            </TabItem>

            <TabItem x:Name="tabMarketOverview" Header="  Market Overview  " Style="{StaticResource TabStyle}">
                <ContentControl x:Name="marketOverviewHost"/>
            </TabItem>

            <TabItem x:Name="tabHistoricalChart" Header="  Historical Data  " Style="{StaticResource TabStyle}">
                <ContentControl x:Name="historicalChartHost"/>
            </TabItem>

            <!-- ═══ Tab 3: Settings ═══ -->
            <TabItem Header="  Settings  " Style="{StaticResource TabStyle}">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Background="#1A1A2E">
                    <StackPanel Margin="20">
                        <TextBlock Text="Notification Settings" FontSize="16" FontWeight="Bold" Foreground="#E0E0E0" Margin="0,0,0,10"/>

                        <CheckBox x:Name="chkNotify30" Content="Notify 30 minutes before close" Foreground="#E0E0E0" IsChecked="True" Margin="10,5" FontSize="13"/>
                        <CheckBox x:Name="chkNotify15" Content="Notify 15 minutes before close" Foreground="#E0E0E0" IsChecked="True" Margin="10,5" FontSize="13"/>
                        <CheckBox x:Name="chkNotify5" Content="Notify 5 minutes before close" Foreground="#E0E0E0" IsChecked="True" Margin="10,5" FontSize="13"/>

                        <TextBlock Text="Display Settings" FontSize="16" FontWeight="Bold" Foreground="#E0E0E0" Margin="0,20,0,10"/>

                        <CheckBox x:Name="chkAlwaysOnTop" Content="Always on top" Foreground="#E0E0E0" Margin="10,5" FontSize="13"/>
                        <CheckBox x:Name="chkShowGridLines" Content="Show grid lines on map" Foreground="#E0E0E0" Margin="10,5" FontSize="13"/>

                        <TextBlock Text="Data Management" FontSize="16" FontWeight="Bold" Foreground="#E0E0E0" Margin="0,20,0,10"/>

                        <StackPanel Orientation="Horizontal" Margin="10,5">
                            <Button x:Name="btnRefresh" Content="  Refresh Exchange Data  " Background="#0F3460" Foreground="#E0E0E0" Padding="10,5" BorderBrush="#00CC66" Margin="0,0,10,0" FontSize="13" Cursor="Hand"/>
                            <Button x:Name="btnResetDefaults" Content="  Reset to Defaults  " Background="#0F3460" Foreground="#E0E0E0" Padding="10,5" BorderBrush="#FFD700" Margin="0,0,10,0" FontSize="13" Cursor="Hand"/>
                        </StackPanel>

                        <ContentControl x:Name="credentialSettingsHost" Margin="0,10,0,0"/>

                        <TextBlock x:Name="txtLastUpdated" Text="Last updated: --" Foreground="#AAAAAA" Margin="10,15,0,0" FontSize="12" TextWrapping="Wrap"/>
                    </StackPanel>
                </ScrollViewer>
            </TabItem>
        </TabControl>

        <!-- Status Bar -->
        <Border Grid.Row="2" Background="#16213E" BorderBrush="#0F3460" BorderThickness="0,1,0,0">
            <Grid Margin="10,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0" x:Name="txtStatus" Text="Ready" Foreground="#AAAAAA" VerticalAlignment="Center" FontSize="11"/>
                <TextBlock Grid.Column="1" x:Name="txtNextClose" Text="" Foreground="#FFD700" VerticalAlignment="Center" FontSize="11" FontWeight="SemiBold"/>
            </Grid>
        </Border>
    </Grid>
</Window>
'@

    # ── Build Window ──────────────────────────────────────────────
    [xml]$xamlXml = $xaml
    $reader = New-Object System.Xml.XmlNodeReader $xamlXml
    $window = [Windows.Markup.XamlReader]::Load($reader)

    $dashboardShellPath = Join-Path $moduleRoot 'Views\DashboardShell.xaml'
    if (-not (Test-Path -LiteralPath $dashboardShellPath -PathType Leaf)) {
        throw "The shared dashboard shell resources are missing: $dashboardShellPath"
    }
    [xml]$dashboardShellXml = Get-Content -LiteralPath $dashboardShellPath -Raw
    $dashboardShellReader = New-Object System.Xml.XmlNodeReader $dashboardShellXml
    $window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load($dashboardShellReader))

    $marketOverviewPath = Join-Path $moduleRoot 'Views\MarketOverview.xaml'
    if (-not (Test-Path -LiteralPath $marketOverviewPath -PathType Leaf)) {
        throw "The market overview view is missing: $marketOverviewPath"
    }
    [xml]$marketOverviewXml = Get-Content -LiteralPath $marketOverviewPath -Raw
    $marketOverviewReader = New-Object System.Xml.XmlNodeReader $marketOverviewXml
    $marketOverviewView = [Windows.Markup.XamlReader]::Load($marketOverviewReader)
    $window.FindName('marketOverviewHost').Content = $marketOverviewView

    $historicalInstrument = New-HistoricalDashboardInstrument
    $historicalKeyResolver = [pscustomobject]@{ Command = $null }
    $historicalChartSeries = if ($UseFixtureData.IsPresent) {
        New-HistoricalDashboardFixtureSeries -Instrument $historicalInstrument `
            -NowUtc ([DateTimeOffset]::UtcNow)
    }
    else {
        New-HistoricalDashboardInitialSeries -Instrument $historicalInstrument `
            -SourceRegister $script:sourceRightsRegister -NowUtc ([DateTimeOffset]::UtcNow)
    }
    $historicalChartState = if ($UseFixtureData.IsPresent) {
        $null
    }
    else {
        New-HistoricalDashboardRefreshState -ModuleRoot $moduleRoot `
            -SourceRegisterPath $sourceRegisterPath `
            -CacheDirectory (Join-Path $appDataDir 'historical-cache') `
            -SourceRegister $script:sourceRightsRegister -View $null
    }
    $historicalRefreshCallback = if ($null -ne $historicalChartState) {
        $startHistoricalDashboardRefreshCommand = Get-Command Start-HistoricalDashboardRefresh `
            -CommandType Function -ErrorAction Stop
        {
            param($range, $instrumentId, $customStartUtc, $customEndUtc)
            if ($instrumentId -ne $historicalChartState.InstrumentId) {
                $historicalChartState.View.StatusText.Text = 'Refresh unavailable | Select the instrument again and retry.'
                return
            }
            $refreshArguments = @{
                State = $historicalChartState
                Range = $range
            }
            if ($historicalChartState.SourceId -eq 'fred' -and $null -ne $historicalKeyResolver.Command) {
                try { $refreshArguments.FredApiKey = & $historicalKeyResolver.Command -CredentialName 'Fred' } catch { $refreshArguments.FredApiKey = $null }
            }
            if ($range -eq 'custom') {
                $refreshArguments.CustomStartUtc = $customStartUtc
                $refreshArguments.CustomEndUtc = $customEndUtc
            }
            [void](& $startHistoricalDashboardRefreshCommand @refreshArguments)
        }.GetNewClosure()
    }
    else {
        $null
    }
    $historicalCancelCallback = if ($null -ne $historicalChartState) {
        $cancelHistoricalDashboardRefreshCommand = Get-Command Cancel-HistoricalDashboardRefresh `
            -CommandType Function -ErrorAction Stop
        {
            & $cancelHistoricalDashboardRefreshCommand -State $historicalChartState
        }.GetNewClosure()
    }
    else {
        $null
    }
    $historicalInstrumentCallback = if ($null -ne $historicalChartState) {
        $setHistoricalDashboardInstrumentCommand = Get-Command Set-HistoricalDashboardInstrument `
            -CommandType Function -ErrorAction Stop
        {
            param($instrumentId)
            [void](& $setHistoricalDashboardInstrumentCommand -State $historicalChartState -InstrumentId $instrumentId)
        }.GetNewClosure()
    }
    else {
        $null
    }
    $historicalChartView = New-HistoricalChartView -Series $historicalChartSeries `
        -OnRefresh $historicalRefreshCallback -OnCancel $historicalCancelCallback `
        -Instruments (Get-HistoricalDashboardInstruments) -OnInstrumentChanged $historicalInstrumentCallback
    $window.FindName('historicalChartHost').Content = $historicalChartView.Root
    if ($null -ne $historicalChartState) {
        $historicalChartState.View = $historicalChartView
        $historicalChartView.RefreshButton.IsEnabled = $historicalChartState.SourceEligible
        if (-not $historicalChartState.SourceEligible) {
            $historicalChartView.StatusText.Text = "Unavailable | $(Get-HistoricalDashboardSourceLabel -SourceId $historicalChartState.SourceId) display/persistence rights are not approved."
            $historicalChartView.StatusText.ToolTip = $historicalChartView.StatusText.Text
        }
    }

    $settingsPath = Join-Path $moduleRoot 'Views\Settings.xaml'
    if (-not (Test-Path -LiteralPath $settingsPath -PathType Leaf)) {
        throw "The credential settings view is missing: $settingsPath"
    }
    [xml]$settingsXml = Get-Content -LiteralPath $settingsPath -Raw
    $settingsReader = New-Object System.Xml.XmlNodeReader $settingsXml
    $credentialSettingsView = [Windows.Markup.XamlReader]::Load($settingsReader)
    [xml]$settingsShellXml = Get-Content -LiteralPath $dashboardShellPath -Raw
    $settingsShellReader = New-Object System.Xml.XmlNodeReader $settingsShellXml
    $credentialSettingsView.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load($settingsShellReader))
    $window.FindName('credentialSettingsHost').Content = $credentialSettingsView
    Initialize-DashboardAccessibility -Window $window -SettingsView $credentialSettingsView

    # Find named controls
    $txtHeaderClock = $window.FindName('txtHeaderClock')
    $dashboardLayoutGrid = $window.FindName('dashboardLayoutGrid')
    $worldClocksPanel = $window.FindName('worldClocksPanel')
    $canvasMap = $window.FindName('canvasMap')
    $panelWorldClocks = $window.FindName('panelWorldClocks')
    $panelCards = $window.FindName('panelCards')
    $gridExchanges = $window.FindName('gridExchanges')
    $txtFilter = $window.FindName('txtFilter')
    $chkNotify30 = $window.FindName('chkNotify30')
    $chkNotify15 = $window.FindName('chkNotify15')
    $chkNotify5 = $window.FindName('chkNotify5')
    $chkAlwaysOnTop = $window.FindName('chkAlwaysOnTop')
    $btnRefresh = $window.FindName('btnRefresh')
    $btnResetDefaults = $window.FindName('btnResetDefaults')
    $txtLastUpdated = $window.FindName('txtLastUpdated')
    $txtStatus = $window.FindName('txtStatus')
    $txtNextClose = $window.FindName('txtNextClose')
    $tabMain = $window.FindName('tabMain')
    $btnSelectAll = $window.FindName('btnSelectAll')
    $btnDeselectAll = $window.FindName('btnDeselectAll')
    $chkShowGridLines = $window.FindName('chkShowGridLines')
    $tabMarketOverview = $window.FindName('tabMarketOverview')

    $updateMarketOverview = New-MarketOverviewRefreshAction -View $marketOverviewView `
        -ExchangeDataPath (Join-Path $dataDir 'exchange-data.json') `
        -HolidayDataPath $holidaysPath -SourceRegisterPath $sourceRegisterPath
    & $updateMarketOverview

    # Map toolbar controls
    $cmbMapStyle = $window.FindName('cmbMapStyle')
    $cmbMapProjection = $window.FindName('cmbMapProjection')
    $chkExchangeLocations = $window.FindName('chkExchangeLocations')
    $chkFinancialCentres = $window.FindName('chkFinancialCentres')
    $chkTerminator = $window.FindName('chkTerminator')
    $chkTimeZoneBands = $window.FindName('chkTimeZoneBands')
    $chkPoliticalBounds = $window.FindName('chkPoliticalBounds')
    $chkEarthquakes = $window.FindName('chkEarthquakes')
    $chkVolcanoes = $window.FindName('chkVolcanoes')
    $chkNaturalEvents = $window.FindName('chkNaturalEvents')
    $chkSubmarineCables = $window.FindName('chkSubmarineCables')
    $chkPowerPlants = $window.FindName('chkPowerPlants')
    $chkDatacenters = $window.FindName('chkDatacenters')
    $chkTZBoundaries = $window.FindName('chkTZBoundaries')
    $chkConflictZones = $window.FindName('chkConflictZones')
    $txtMapLayerStatus = $window.FindName('txtMapLayerStatus')
    $btnOverlays = $window.FindName('btnOverlays')
    $popOverlays = $window.FindName('popOverlays')
    $btnZoomIn = $window.FindName('btnZoomIn')
    $btnZoomOut = $window.FindName('btnZoomOut')
    $btnZoomReset = $window.FindName('btnZoomReset')
    $btnGlobeSpin = $window.FindName('btnGlobeSpin')
    $btnExit = $window.FindName('btnExit')
    $flyoutPanel = $window.FindName('flyoutPanel')
    $flyoutTitle = $window.FindName('flyoutTitle')
    $flyoutContent = $window.FindName('flyoutContent')
    $btnCloseFlyout = $window.FindName('btnCloseFlyout')
    $btnToggleMarketData = $window.FindName('btnToggleMarketData')
    $btnToggleWorldClocks = $window.FindName('btnToggleWorldClocks')

    $exchangeLocationsAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'project-map-locations'
    $financialCentresAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'project-map-locations'
    $timeZoneBoundariesAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'timezone-boundaries'
    $politicalBoundariesAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'natural-earth-data'
    $powerPlantsAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'wri-global-power-plants'
    $dataCentersAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'im3-data-center-atlas'
    $conflictZonesAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'conflict-zones-snapshot'
    $submarineCablesAvailability = Get-MarketMapLayerAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'submarine-cable-routes'
    $earthquakeAvailability = Get-MarketMapPersistentSourceAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'usgs-earthquakes'
    $volcanoAvailability = Get-MarketMapPersistentSourceAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'smithsonian-volcanoes'
    $naturalEventSourceAvailability = @(
        foreach ($sourceId in @('gdacs', 'nasa-eonet')) {
            Get-MarketMapPersistentSourceAvailability `
                -Sources $script:sourceRightsRegister.sources -SourceId $sourceId
        }
    )
    $naturalEventDeniedSource = @($naturalEventSourceAvailability |
        Where-Object { -not $_.allowed } | Select-Object -First 1)
    $naturalEventsAllowed = $naturalEventSourceAvailability.Count -gt 0 -and
        -not $naturalEventDeniedSource.Count
    $nightImageAvailability = Get-MarketMapPersistentSourceAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'nasa-earth-at-night'
    $blueMarbleAvailability = Get-MarketMapPersistentSourceAvailability `
        -Sources $script:sourceRightsRegister.sources -SourceId 'nasa-blue-marble'
    $chkExchangeLocations.IsEnabled = $exchangeLocationsAvailability.allowed
    $chkExchangeLocations.IsChecked = [bool]$exchangeLocationsAvailability.allowed
    $chkFinancialCentres.IsEnabled = $financialCentresAvailability.allowed
    $chkTZBoundaries.IsEnabled = $timeZoneBoundariesAvailability.allowed
    $chkPoliticalBounds.IsEnabled = $politicalBoundariesAvailability.allowed
    $chkPowerPlants.IsEnabled = $powerPlantsAvailability.allowed
    $chkDatacenters.IsEnabled = $dataCentersAvailability.allowed
    $chkSubmarineCables.IsEnabled = $submarineCablesAvailability.allowed
    $chkEarthquakes.IsEnabled = $earthquakeAvailability.allowed
    $chkVolcanoes.IsEnabled = $volcanoAvailability.allowed
    $chkNaturalEvents.IsEnabled = $naturalEventsAllowed
    $chkConflictZones.IsEnabled = $conflictZonesAvailability.allowed
    if (-not $conflictZonesAvailability.allowed) { $chkConflictZones.IsChecked = $false }
    $chkConflictZones.ToolTip = Get-MarketMapLayerDescription -Availability $conflictZonesAvailability `
        -Coverage 'worldwide organised-violence events, 1989 to 2024' -Timing 'static UCDP GED v25.1 snapshot' -Accuracy 'events grouped into 1-degree cells; not a live conflict map'
    $chkPoliticalBounds.ToolTip = Get-MarketMapLayerDescription -Availability $politicalBoundariesAvailability `
        -Coverage 'country borders at 1:110m scale' -Timing 'static Natural Earth 5.1.2 snapshot' -Accuracy 'generalised outlines; disputed borders are simplified'
    $chkPowerPlants.ToolTip = Get-MarketMapLayerDescription -Availability $powerPlantsAvailability `
        -Coverage 'selected plants of at least 500 MW worldwide, not comprehensive' -Timing 'static v1.3.0 snapshot with no planned updates' -Accuracy 'reported plant coordinates; capacity and status may be outdated'
    $chkDatacenters.ToolTip = Get-MarketMapLayerDescription -Availability $dataCentersAvailability `
        -Coverage 'United States only; crowdsourced and incomplete' -Timing 'static bundled IM3 Atlas snapshot' -Accuracy 'point or campus centroid; hover a marker for its record'
    $chkSubmarineCables.ToolTip = Get-MarketMapLayerDescription -Availability $submarineCablesAvailability `
        -Coverage 'worldwide active and planned systems' -Timing 'static 2026-04-02 snapshot' -Accuracy 'simplified routes; non-commercial use only'
    $chkEarthquakes.ToolTip = if ($earthquakeAvailability.allowed) {
        $earthquakeAvailability.attribution
    }
    else {
        "Unavailable: source rights are not approved ($($earthquakeAvailability.reason))."
    }
    $chkVolcanoes.ToolTip = if ($volcanoAvailability.allowed) {
        $volcanoAvailability.attribution
    }
    else {
        "Unavailable: source rights are not approved ($($volcanoAvailability.reason))."
    }
    $chkNaturalEvents.ToolTip = if ($naturalEventsAllowed) {
        'Global event feeds; source and coverage information appears with each marker.'
    }
    else {
        "Unavailable: source rights are not approved ($($naturalEventDeniedSource[0].reason))."
    }
    $chkExchangeLocations.ToolTip = Get-MarketMapLayerDescription -Availability $exchangeLocationsAvailability `
        -Coverage '20 supported exchanges' -Timing 'static bundled coordinates; open status recalculated every second from regular hours' -Accuracy 'city-level points; schedules are estimates that exclude holidays'
    $chkFinancialCentres.ToolTip = Get-MarketMapLayerDescription -Availability $financialCentresAvailability `
        -Coverage 'selected curated financial centres linked to supported exchanges' -Timing 'static bundled list' -Accuracy 'city-level points; hover a marker for details'
    $chkTZBoundaries.ToolTip = Get-MarketMapLayerDescription -Availability $timeZoneBoundariesAvailability `
        -Coverage 'global time-zone boundaries' -Timing 'static bundled snapshot' -Accuracy 'simplified outlines; local rules and daylight saving may differ'
    foreach ($layerControl in @(
            $chkExchangeLocations, $chkFinancialCentres, $chkTZBoundaries, $chkPoliticalBounds,
            $chkPowerPlants, $chkDatacenters, $chkSubmarineCables, $chkEarthquakes, $chkVolcanoes,
            $chkNaturalEvents, $chkConflictZones
        )) {
        if ($layerControl.ToolTip) {
            [System.Windows.Automation.AutomationProperties]::SetHelpText($layerControl, [string]$layerControl.ToolTip)
            [System.Windows.Controls.ToolTipService]::SetShowOnDisabled($layerControl, $true)
        }
    }
    $unavailableLayerReasons = @(
        @{ Control = $chkExchangeLocations; Availability = $exchangeLocationsAvailability }
        @{ Control = $chkFinancialCentres; Availability = $financialCentresAvailability }
        @{ Control = $chkTZBoundaries; Availability = $timeZoneBoundariesAvailability }
        @{ Control = $chkPoliticalBounds; Availability = $politicalBoundariesAvailability }
        @{ Control = $chkPowerPlants; Availability = $powerPlantsAvailability }
        @{ Control = $chkDatacenters; Availability = $dataCentersAvailability }
        @{ Control = $chkSubmarineCables; Availability = $submarineCablesAvailability }
        @{ Control = $chkEarthquakes; Availability = $earthquakeAvailability }
        @{ Control = $chkVolcanoes; Availability = $volcanoAvailability }
        @{ Control = $chkNaturalEvents; Availability = [pscustomobject]@{
                allowed = $naturalEventsAllowed
                reason = if ($naturalEventDeniedSource.Count) { $naturalEventDeniedSource[0].reason } else { $null }
            }
        }
        @{ Control = $chkConflictZones; Availability = $conflictZonesAvailability }
    )
    foreach ($layerReason in $unavailableLayerReasons) {
        if (-not $layerReason.Availability.allowed) {
            $layerReason.Control.Content = '{0} ({1})' -f $layerReason.Control.Content,
                (ConvertTo-SourceRightsPlainReason -Reason $layerReason.Availability.reason)
        }
    }
    $unavailableMapLayers = @(
        if (-not $exchangeLocationsAvailability.allowed) { 'exchange locations' }
        if (-not $financialCentresAvailability.allowed) { 'financial centres' }
        if (-not $timeZoneBoundariesAvailability.allowed) { 'time-zone boundaries' }
        if (-not $politicalBoundariesAvailability.allowed) { 'political boundaries' }
        if (-not $powerPlantsAvailability.allowed) { 'power plants' }
        if (-not $dataCentersAvailability.allowed) { 'datacentres' }
        if (-not $submarineCablesAvailability.allowed) { 'submarine cables' }
        if (-not $earthquakeAvailability.allowed) { 'earthquakes' }
        if (-not $volcanoAvailability.allowed) { 'volcanoes' }
        if (-not $naturalEventsAllowed) { 'natural events' }
        if (-not $conflictZonesAvailability.allowed) { 'conflict zones' }
        if (-not $nightImageAvailability.allowed) { 'Earth at Night imagery' }
        if (-not $blueMarbleAvailability.allowed) { 'Blue Marble imagery' }
    )
    $script:mapUnavailableLayers = @($unavailableMapLayers)
    $script:mapLayerFailures = @{}
    $txtMapLayerStatus.Text = Get-MarketMapLayerStatusText -UnavailableLayers $script:mapUnavailableLayers `
        -Failures $script:mapLayerFailures

    # Market Data Panel controls
    $marketDataPanel = $window.FindName('marketDataPanel')
    $marketDataTitle = $window.FindName('marketDataTitle')
    $marketTabBar = $window.FindName('marketTabBar')
    $marketDataContent = $window.FindName('marketDataContent')
    $marketDataResizeThumb = $window.FindName('marketDataResizeThumb')
    $getMarketDataPanelWidthCommand = Get-Command Get-MarketDataPanelWidth -CommandType Function -ErrorAction Stop
    $marketDataResizeThumb.Add_DragDelta({
            param($thumbSender, $dragArgs)
            $hostWidth = if ($marketDataPanel.Parent) { $marketDataPanel.Parent.ActualWidth } else { 0 }
            $marketDataPanel.Width = & $getMarketDataPanelWidthCommand -CurrentWidth $marketDataPanel.ActualWidth `
                -HorizontalChange $dragArgs.HorizontalChange -AvailableWidth $hostWidth
        }.GetNewClosure())
    $btnTabNews = $window.FindName('btnTabNews')
    $btnTabFx = $window.FindName('btnTabFx')
    $btnTabCrypto = $window.FindName('btnTabCrypto')
    $btnTabIndices = $window.FindName('btnTabIndices')
    $btnTabCommodities = $window.FindName('btnTabCommodities')
    $btnTabStocks = $window.FindName('btnTabStocks')

    $script:responsiveLayoutMode = $null
    $script:responsiveShowMarketData = $false
    $script:responsiveShowWorldClocks = $false
    function Update-DashboardResponsiveLayout {
        if ($dashboardLayoutGrid.ActualWidth -le 0 -or $dashboardLayoutGrid.ActualHeight -le 0) {
            return
        }

        $layoutPlan = Get-ResponsiveLayoutPlan `
            -WorkAreaWidthPixels $dashboardLayoutGrid.ActualWidth `
            -WorkAreaHeightPixels $dashboardLayoutGrid.ActualHeight
        if ($script:responsiveLayoutMode -ne $layoutPlan.LayoutMode) {
            $script:responsiveLayoutMode = $layoutPlan.LayoutMode
            $script:responsiveShowMarketData = -not $layoutPlan.IsBelowSupportedWorkArea -and $layoutPlan.SidePanelMode -eq 'docked'
            $script:responsiveShowWorldClocks = $script:responsiveShowMarketData
        }

        Set-ResponsiveDashboardLayout -LayoutPlan $layoutPlan -DashboardGrid $dashboardLayoutGrid `
            -MarketDataPanel $marketDataPanel -WorldClocksPanel $worldClocksPanel `
            -ShowMarketData:$script:responsiveShowMarketData `
            -ShowWorldClocks:$script:responsiveShowWorldClocks | Out-Null
        $btnToggleMarketData.Content = if ($script:responsiveShowMarketData) { 'Market On' } else { 'Market' }
        $btnToggleWorldClocks.Content = if ($script:responsiveShowWorldClocks) { 'Clocks On' } else { 'Clocks' }
    }

    # API key controls
    $txtFredKey = $credentialSettingsView.FindName('txtFredKey')
    $txtAlphaVantageKey = $credentialSettingsView.FindName('txtAlphaVantageKey')
    $txtCoinMarketCapKey = $credentialSettingsView.FindName('txtCoinMarketCapKey')
    $txtFredStatus = $credentialSettingsView.FindName('txtFredStatus')
    $txtAlphaVantageStatus = $credentialSettingsView.FindName('txtAlphaVantageStatus')
    $txtCoinMarketCapStatus = $credentialSettingsView.FindName('txtCoinMarketCapStatus')
    $btnSaveApiKeys = $credentialSettingsView.FindName('btnSaveApiKeys')
    $cmbSecretsBackend = $credentialSettingsView.FindName('cmbSecretsBackend')
    $txtSecretsBackendNote = $credentialSettingsView.FindName('txtSecretsBackendNote')
    Register-CredentialProviderLinks -View $credentialSettingsView -StatusText $txtStatus

    # Populate secrets backend ComboBox
    $secretsBackendOptions = @(
        @{ Label = 'Windows Credential Manager'; Value = 'CredentialManager'; Note = 'Default. Uses Windows Credential Manager (DPAPI-encrypted, per-user).' },
        @{ Label = 'SecretManagement Module'; Value = 'SecretManagement'; Note = 'Requires Microsoft.PowerShell.SecretManagement module and a registered vault.' },
        @{ Label = 'Encrypted XML (DPAPI)'; Value = 'CliXml'; Note = 'Export-Clixml with DPAPI. Stored in %APPDATA%\CountdownDashboard\api-keys.clixml.' }
    )
    foreach ($opt in $secretsBackendOptions) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $opt.Label; $item.Tag = $opt.Value
        $cmbSecretsBackend.Items.Add($item) | Out-Null
    }

    $script:secretsBackend = 'CredentialManager'
    $script:credentialStore = $null
    $script:credentialConfigured = @{ Fred = $false; AlphaVantage = $false; CoinMarketCap = $false }
    $script:credentialBackendSelectionInitializing = $false
    $cmbSecretsBackend.SelectedIndex = 0
    $txtSecretsBackendNote.Text = $secretsBackendOptions[0].Note

    function Set-CredentialBackendUnavailable {
        param([string]$Message = 'Selected credential backend is unavailable. Select or configure a backend.')

        $script:credentialStore = $null
        $script:credentialConfigured = @{ Fred = $false; AlphaVantage = $false; CoinMarketCap = $false }
        $txtFredStatus.Text = $Message
        $txtAlphaVantageStatus.Text = $Message
        $txtCoinMarketCapStatus.Text = $Message
        $txtSecretsBackendNote.Text = $Message
        $txtStatus.Text = 'Credential backend unavailable. API data is disabled until it is repaired.'
    }

    function Set-DashboardCredentialBackend {
        param([Parameter(Mandatory)][string]$Backend)

        $script:secretsBackend = $Backend
        try {
            $store = New-CredentialStore -Backend $Backend
            $fredConfigured = Test-CredentialConfigured -CredentialStore $store -CredentialName 'Fred'
            $alphaVantageConfigured = Test-CredentialConfigured -CredentialStore $store -CredentialName 'AlphaVantage'
            $coinMarketCapConfigured = Test-CredentialConfigured -CredentialStore $store -CredentialName 'CoinMarketCap'
        }
        catch [System.Management.Automation.RuntimeException] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.ComponentModel.Win32Exception] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.IO.IOException] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.UnauthorizedAccessException] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.Security.SecurityException] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.InvalidOperationException] {
            Set-CredentialBackendUnavailable
            return $false
        }
        catch [System.Xml.XmlException] {
            Set-CredentialBackendUnavailable
            return $false
        }

        $script:credentialStore = $store
        $script:credentialConfigured = @{
            Fred = $fredConfigured
            AlphaVantage = $alphaVantageConfigured
            CoinMarketCap = $coinMarketCapConfigured
        }
        Set-CredentialControlState -PasswordBox $txtFredKey -StatusText $txtFredStatus `
            -IsConfigured:$fredConfigured
        Set-CredentialControlState -PasswordBox $txtAlphaVantageKey -StatusText $txtAlphaVantageStatus `
            -IsConfigured:$alphaVantageConfigured
        Set-CredentialControlState -PasswordBox $txtCoinMarketCapKey -StatusText $txtCoinMarketCapStatus `
            -IsConfigured:$coinMarketCapConfigured
        return $true
    }

    function Get-DashboardApiKeyForRequest {
        param([Parameter(Mandatory)][string]$CredentialName)

        if ($null -eq $script:credentialStore) {
            return $null
        }

        try {
            return Get-PlainTextCredentialForRequest -CredentialStore $script:credentialStore `
                -CredentialName $CredentialName
        }
        catch [System.Management.Automation.RuntimeException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.ComponentModel.Win32Exception] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.IO.IOException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.UnauthorizedAccessException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.Security.SecurityException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.InvalidOperationException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }
        catch [System.Xml.XmlException] {
            $txtStatus.Text = 'Saved API credential is unavailable. Check the selected backend in Settings.'
        }

        return $null
    }
    $historicalKeyResolver.Command = Get-Command Get-DashboardApiKeyForRequest -CommandType Function -ErrorAction SilentlyContinue

    $cmbSecretsBackend.Add_SelectionChanged({
            if ($script:credentialBackendSelectionInitializing) {
                return
            }
            $selected = $cmbSecretsBackend.SelectedItem
            if ($selected -and $selected.Tag) {
                $note = ($secretsBackendOptions | Where-Object { $_.Value -eq $selected.Tag }).Note
                $txtSecretsBackendNote.Text = $note
                [void](Set-DashboardCredentialBackend -Backend $selected.Tag)
            }
            else {
                Set-CredentialBackendUnavailable -Message 'Select a credential backend before saving API keys.'
            }
            Update-ApiKeyTabVisibility
        })

    $script:currentFlyoutCode = $null
    $script:flyoutReturnControl = $null
    $script:activeMarketTab = 'News'
    $script:fxBaseCurrency = 'USD'
    $script:cryptoCurrency = 'usd'
    $script:commodityBaseCurrency = 'USD'

    # ── Map State ─────────────────────────────────────────────────

    $script:mapMarkers = @{}
    $script:mapClusters = @{}
    $script:expandedCluster = $null
    $script:mapZoom = 1.0
    $script:mapRenderedZoom = 1.0
    $script:mapPanX = 0.0
    $script:mapPanY = 0.0
    $script:mapDragging = $false
    $script:mapDragStart = $null
    $script:mapPanStart = $null
    $script:mapProjection = 'Flat'  # 'Flat' or 'Globe'
    $script:globeCenterLat = 20.0
    $script:globeCenterLon = 0.0
    $script:globeSpinning = $false
    $script:earthquakeData = $null
    $script:volcanoData = $null
    $script:naturalEventData = $null
    $script:submarineCableData = $null
    $script:powerPlantData = $null
    $script:dataCenterData = $null
    $script:tzBoundaryData = $null
    $script:conflictZoneData = $null
    $script:marketMapFinancialCentres = $null
    $script:marketMapExchangeLocations = $null

    # Populate Map Style ComboBox
    $mapStyleOptions = @(
        @{ Label = 'Earth at Night'; Value = 'NightSatellite' },
        @{ Label = 'Blue Marble'; Value = 'BlueMarble' },
        @{ Label = 'Vector Dark'; Value = 'VectorDark' },
        @{ Label = 'Minimal'; Value = 'Minimal' }
    )
    foreach ($opt in $mapStyleOptions) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $opt.Label; $item.Tag = $opt.Value
        if ($opt.Value -eq 'NightSatellite') {
            $item.IsEnabled = $nightImageAvailability.allowed
            $item.ToolTip = if ($nightImageAvailability.allowed) {
                "$($nightImageAvailability.attribution); historical 2012 background image."
            }
            else {
                "Unavailable: source rights are not approved ($($nightImageAvailability.reason))."
            }
        }
        elseif ($opt.Value -eq 'BlueMarble') {
            $item.IsEnabled = $blueMarbleAvailability.allowed
            $item.ToolTip = if ($blueMarbleAvailability.allowed) {
                $blueMarbleAvailability.attribution
            }
            else {
                "Unavailable: source rights are not approved ($($blueMarbleAvailability.reason))."
            }
        }
        $cmbMapStyle.Items.Add($item) | Out-Null
    }
    $script:preferredFlatMapStyle = if ($nightImageAvailability.allowed) { 'NightSatellite' } else { 'VectorDark' }
    $cmbMapStyle.SelectedItem = @($cmbMapStyle.Items |
        Where-Object { $_.Tag -eq $script:preferredFlatMapStyle })[0]

    # Populate Map Projection ComboBox
    $projOptions = @(
        @{ Label = 'Flat Map'; Value = 'Flat' },
        @{ Label = 'Globe'; Value = 'Globe' }
    )
    foreach ($opt in $projOptions) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $opt.Label; $item.Tag = $opt.Value
        $cmbMapProjection.Items.Add($item) | Out-Null
    }
    $cmbMapProjection.SelectedIndex = 0

    # ── Market Data Cache ─────────────────────────────────────────

    $script:newsCache = @{
        Data         = $null
        LastFetch    = [datetime]::MinValue
        LastAttempt  = [datetime]::MinValue
        Failures     = @()
        FailureDetails = @()
        Status       = 'Unavailable'
        IsRefreshing = $false
        Error        = $null
    }
    if ($script:useFixtureData) {
        $fixtureTime = [datetime]::Now
        $script:newsCache.Data = @(
            [pscustomobject]@{
                Title = 'Fixture: markets open across major regions'
                Source = 'Offline demo'
                SourceId = 'fixture-local'
                Category = 'Markets'
                Tier = 1
                Published = $fixtureTime.AddMinutes(-8)
                Link = 'https://example.invalid/fixture-news'
            }
            [pscustomobject]@{
                Title = 'Fixture: sample economic release moves currency pairs'
                Source = 'Offline demo'
                SourceId = 'fixture-local'
                Category = 'Economy'
                Tier = 1
                Published = $fixtureTime.AddMinutes(-24)
                Link = 'https://example.invalid/fixture-news'
            }
        )
        $script:newsCache.LastFetch = $fixtureTime
        $script:newsCache.Status = 'Fixture'
        $script:newsCache.Error = $null
    }
    $script:newsRefreshCoordinator = $null
    $script:newsRefreshRequest = $null
    $script:newsFilters = @{ Sources = @(); Categories = @(); Initialized = $false; Expanded = $false }
    $script:fxCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
    $script:cryptoCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
    $script:indicesCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
    $script:commoditiesCache = @{ Data = $null; LastFetch = [datetime]::MinValue }
    $script:stockQuoteCache = @{}

    # ── Market Data Fetch Functions ───────────────────────────────

    function Get-MarketNewsFeedDefinitions {
        $feedPath = Join-Path $dataDir 'market-news-feeds.json'
        if (-not (Test-Path $feedPath)) {
            Write-Verbose "Market news feed catalog not found: $feedPath"
            return @()
        }

        try {
            $catalog = Get-Content -Path $feedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            return @($catalog.Feeds | Where-Object {
                    $_.Enabled -and $_.Url -and $_.Name -and
                    $_.SourceId -in $script:newsAllowedSourceIds
                })
        }
        catch {
            Write-Verbose "Failed to load market news feed catalog: $($_.Exception.Message)"
            return @()
        }
    }

    function ConvertTo-MarketNewsItems {
        param($Feed, [string]$XmlContent)

        [xml]$feedXml = $XmlContent.TrimStart([char]0xFEFF)
        $items = if ($Feed.Format -eq 'Atom') { @($feedXml.feed.entry) } else { @($feedXml.rss.channel.item) }
        $itemLimit = if ($Feed.ItemLimit) { [int]$Feed.ItemLimit } else { 5 }

        foreach ($item in ($items | Select-Object -First $itemLimit)) {
            $rawTitle = if ($item.title -is [System.Xml.XmlNode]) { $item.title.InnerText } else { [string]$item.title }
            $title = [System.Net.WebUtility]::HtmlDecode(($rawTitle -replace '<[^>]+>', '').Trim())
            $link = if ($Feed.Format -eq 'Atom') {
                [string](($item.link | Select-Object -First 1).href)
            }
            else {
                [string]$item.link
            }
            $dateText = if ($Feed.Format -eq 'Atom') { [string]$item.updated } else { [string]$item.pubDate }
            if ([string]::IsNullOrWhiteSpace($dateText) -and $Feed.Format -eq 'Atom') { $dateText = [string]$item.published }
            $published = $null
            if (-not [string]::IsNullOrWhiteSpace($dateText)) {
                try { $published = [datetime]::Parse($dateText) } catch { Write-Verbose "Unparseable feed date '$dateText'." }
            }

            if (-not [string]::IsNullOrWhiteSpace($title) -and -not [string]::IsNullOrWhiteSpace($link)) {
                [PSCustomObject]@{
                    Title     = $title
                    Source    = [string]$Feed.Name
                    SourceId  = [string]$Feed.SourceId
                    Category  = [string]$Feed.Category
                    Tier      = [int]$Feed.Tier
                    Published = $published
                    RetrievedAt = [datetime]::UtcNow
                    Link      = $link
                }
            }
        }
    }

    function Get-MarketNewsFailureCategory {
        param([Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$ErrorRecord)

        $exception = $ErrorRecord.Exception
        while ($exception) {
            $statusCodeProperty = $exception.PSObject.Properties['StatusCode']
            if ($statusCodeProperty -and $statusCodeProperty.Value) {
                return "HTTP $([int]$statusCodeProperty.Value)"
            }
            $responseProperty = $exception.PSObject.Properties['Response']
            if ($responseProperty -and $responseProperty.Value) {
                $responseStatusCode = $responseProperty.Value.PSObject.Properties['StatusCode']
                if ($responseStatusCode -and $responseStatusCode.Value) {
                    return "HTTP $([int]$responseStatusCode.Value)"
                }
            }
            if ($exception -is [System.TimeoutException] -or
                ($exception -is [System.Net.WebException] -and
                    $exception.Status -eq [System.Net.WebExceptionStatus]::Timeout)) {
                return 'request timed out'
            }
            if ($exception -is [System.Xml.XmlException]) {
                return 'invalid XML feed'
            }
            $exception = $exception.InnerException
        }

        'request failed'
    }

    function Invoke-FinancialNewsFetch {
        param([switch]$ForceRefresh)

        $cacheMinutes = 5
        if (-not $ForceRefresh -and $script:newsCache.Data -and ([datetime]::Now - $script:newsCache.LastFetch).TotalMinutes -lt $cacheMinutes) {
            return $script:newsCache.Data
        }

        $script:newsCache.IsRefreshing = $true
        $script:newsCache.LastAttempt = [datetime]::Now
        $allItems = @()
        $failures = @()
        $failureDetails = @()
        try {
            foreach ($feed in Get-MarketNewsFeedDefinitions) {
                $timeoutSeconds = if ($feed.TimeoutSeconds) { [int]$feed.TimeoutSeconds } else { 10 }
                try {
                    $requestParameters = @{
                        Uri = $feed.Url
                        UseBasicParsing = $true
                        TimeoutSec = $timeoutSeconds
                        ErrorAction = 'Stop'
                    }
                    if ($feed.UserAgent) {
                        $requestParameters.Headers = @{ 'User-Agent' = [string]$feed.UserAgent }
                    }
                    $response = Invoke-WebRequest @requestParameters
                    $allItems += @(ConvertTo-MarketNewsItems -Feed $feed -XmlContent $response.Content)
                }
                catch {
                    $failures += $feed.Name
                    $failureDetails += "$($feed.Name) ($(Get-MarketNewsFailureCategory -ErrorRecord $_))"
                    Write-Verbose "Failed to fetch $($feed.Name) feed: $($_.Exception.Message)"
                }
            }

            $script:newsCache.Failures = $failures
            $script:newsCache.FailureDetails = $failureDetails
            if ($allItems.Count -eq 0) {
                $script:newsCache.Status = if ($script:newsCache.Data) { 'Cached' } else { 'Unavailable' }
                return $script:newsCache.Data
            }

            # Deduplicate by normalized title, retaining the most recently published source.
            $seen = @{}
            $deduped = @()
            foreach ($item in ($allItems | Sort-Object Published -Descending)) {
                $key = ($item.Title.ToLowerInvariant().Trim() -replace '[^a-z0-9 ]', '')
                if (-not [string]::IsNullOrWhiteSpace($key) -and -not $seen.ContainsKey($key)) {
                    $seen[$key] = $true
                    $deduped += $item
                }
            }

            $script:newsCache.Data = $deduped | Select-Object -First 15
            $script:newsCache.LastFetch = [datetime]::Now
            $script:newsCache.Status = if ($failures.Count -gt 0) { 'Partial' } else { 'Live' }
            return $script:newsCache.Data
        }
        finally {
            $script:newsCache.IsRefreshing = $false
        }
    }

    $script:newsWorkerDefinitions = @(
        foreach ($name in @('Get-MarketNewsFeedDefinitions', 'ConvertTo-MarketNewsItems',
                'Get-MarketNewsFailureCategory', 'Invoke-FinancialNewsFetch')) {
            $definition = (Get-Command -Name $name -CommandType Function -ErrorAction Stop).Definition
            "function $name {`n$definition`n}"
        }
    ) -join "`n"
    $script:newsWorker = {
        param($definitions, $dataDir, $cache, $allowedSourceIds)
        . ([scriptblock]::Create($definitions))
        $script:newsCache = $cache
        $script:newsAllowedSourceIds = @($allowedSourceIds)
        $null = Invoke-FinancialNewsFetch -ForceRefresh
        [pscustomobject]@{
            Data = $script:newsCache.Data
            LastFetch = $script:newsCache.LastFetch
            Status = $script:newsCache.Status
            Failures = @($script:newsCache.Failures)
            FailureDetails = @($script:newsCache.FailureDetails)
        }
    }

    function Set-NewsRefreshFailure {
        param([string]$Message)

        $script:newsCache.Error = ConvertTo-SanitizedDiagnosticText -Text $Message
        $script:newsCache.Status = if ($script:newsCache.Data) { 'Cached' } else { 'Unavailable' }
        $txtStatus.Text = 'Financial news refresh failed'
        Write-Verbose "Financial news refresh failed: $($script:newsCache.Error)"
    }

    function Get-FinancialNews {
        param([switch]$ForceRefresh)

        if ($script:useFixtureData) {
            return @($script:newsCache.Data)
        }

        if ($script:newsAllowedSourceIds.Count -eq 0) {
            $script:newsCache.Data = @()
            $script:newsCache.LastFetch = [datetime]::MinValue
            $script:newsCache.Status = 'Unavailable'
            $script:newsCache.Error = 'No news source is approved for display, cache, and retention.'
            $script:newsCache.Failures = @()
            $script:newsCache.FailureDetails = @()
            $script:newsCache.IsRefreshing = $false
            return @()
        }

        if ($script:newsCache.IsRefreshing -or
            (-not $ForceRefresh -and
                ([datetime]::Now - $script:newsCache.LastAttempt).TotalMinutes -lt 5)) {
            return $script:newsCache.Data
        }
        if (-not $ForceRefresh -and $script:newsCache.Data -and
            ([datetime]::Now - $script:newsCache.LastFetch).TotalMinutes -lt 5) {
            return $script:newsCache.Data
        }

        $script:newsCache.LastAttempt = [datetime]::Now
        $script:newsCache.IsRefreshing = $true
        $script:newsCache.Error = $null
        $script:newsCache.Status = if ($script:newsCache.Data) { 'Cached' } else { 'Unavailable' }
        try {
            if (-not $script:newsRefreshCoordinator) {
                $script:newsRefreshCoordinator = New-RefreshCoordinator -MaxConcurrency 1
            }
            $script:newsRefreshRequest = Start-RefreshRequest -Coordinator $script:newsRefreshCoordinator `
                -Key 'financial-news' -SourceId 'financial-news' -WorkerScript $script:newsWorker `
                -ArgumentList @($script:newsWorkerDefinitions, $dataDir, $script:newsCache.Clone(),
                    $script:newsAllowedSourceIds)
        }
        catch {
            $script:newsCache.IsRefreshing = $false
            Set-NewsRefreshFailure -Message $_.Exception.Message
        }
        return $script:newsCache.Data
    }

    function Complete-NewsRefresh {
        if (-not $script:newsRefreshRequest -or
            -not $script:newsRefreshRequest.AsyncResult.IsCompleted) {
            return
        }

        try {
            $completed = Receive-RefreshRequest -Request $script:newsRefreshRequest
            if ($completed.status -ne 'completed') {
                throw "News refresh ended with status '$($completed.status)'."
            }
            $result = $completed.result
            if (-not $result -or $result.Status -notin @('Live', 'Partial', 'Cached', 'Unavailable') -or
                $result.LastFetch -isnot [datetime] -or
                ($result.Status -in @('Live', 'Partial') -and -not $result.Data)) {
                throw 'News refresh returned an invalid result.'
            }
            $script:newsCache.Data = @($result.Data | Where-Object {
                    $_.SourceId -in $script:newsAllowedSourceIds
                })
            $script:newsCache.LastFetch = $result.LastFetch
            $script:newsCache.Failures = @($result.Failures)
            $script:newsCache.FailureDetails = @($result.FailureDetails)
            $script:newsCache.Status = $result.Status
            $script:newsCache.Error = $null
            $txtStatus.Text = "Financial news: $($result.Status.ToLowerInvariant())"
        }
        catch {
            Set-NewsRefreshFailure -Message $_.Exception.Message
        }
        finally {
            $script:newsRefreshRequest = $null
            $script:newsCache.IsRefreshing = $false
        }
        if ($script:activeMarketTab -eq 'News') {
            Update-MarketDataContent
        }
    }

    function Refresh-NewsPanel {
        $txtStatus.Text = 'Refreshing financial news...'
        $null = Get-FinancialNews -ForceRefresh
        if ($script:activeMarketTab -eq 'News') {
            Update-MarketDataContent
        }
    }

    function Invoke-ForexFetch {
        param(
            [string]$BaseCurrency = 'USD',
            [string]$AlphaVantageKey,
            [string]$SupplementCachePath,
            [string[]]$AllowedSourceIds = @('frankfurter', 'ecb-reference-rates')
        )
        $result = Invoke-ForexReferenceFetch -BaseCurrency $BaseCurrency -AllowedSourceIds $AllowedSourceIds
        if (-not $result -or 'alpha-vantage' -notin $AllowedSourceIds -or
            [string]::IsNullOrWhiteSpace($AlphaVantageKey) -or -not $SupplementCachePath) {
            return $result
        }

        # Pairs without ECB reference rates are fetched once per day against USD, then cross-converted.
        $usdPerBase = if ($BaseCurrency -eq 'USD') { 1.0 } else {
            [double](@($result.Rates | Where-Object Currency -eq 'USD')[0].Rate)
        }
        if ($usdPerBase -le 0) { return $result }
        $extraPairs = @(
            @{ Id = 'AED'; Name = 'UAE dirham' },
            @{ Id = 'SAR'; Name = 'Saudi riyal' },
            @{ Id = 'TWD'; Name = 'New Taiwan dollar' }
        )
        $supplement = @(Invoke-AlphaVantageDailySupplement -ApiKey $AlphaVantageKey -CachePath $SupplementCachePath `
                -Function CURRENCY_EXCHANGE_RATE -Items $extraPairs)
        $rates = @($result.Rates | Where-Object Source -ne 'Alpha Vantage')
        foreach ($pair in $supplement) {
            $rates += [PSCustomObject]@{
                Currency = $pair.Symbol
                Rate     = [math]::Round([double]$pair.Price * $usdPerBase, 4)
                Source   = 'Alpha Vantage'
            }
        }
        $result = [PSCustomObject]@{ Base = $result.Base; Date = $result.Date; Rates = $rates }
        $script:fxCache.Data = $result
        return $result
    }

    function Invoke-ForexReferenceFetch {
        param(
            [string]$BaseCurrency = 'USD',
            [string[]]$AllowedSourceIds = @('frankfurter', 'ecb-reference-rates')
        )
        # Check cache (10 minute TTL, invalidate if base changed)
        if ($script:fxCache.Data -and $script:fxCache.Data.Base -eq $BaseCurrency -and ([datetime]::Now - $script:fxCache.LastFetch).TotalMinutes -lt 10) {
            return $script:fxCache.Data
        }

        $allCurrencies = @('USD', 'EUR', 'GBP', 'JPY', 'CHF', 'CAD', 'AUD', 'CNY', 'HKD', 'SGD', 'KRW', 'INR', 'BRL', 'ZAR', 'MXN')
        $currencies = ($allCurrencies | Where-Object { $_ -ne $BaseCurrency }) -join ','

        if ('frankfurter' -in $AllowedSourceIds) {
            try {
                $url = "https://api.frankfurter.dev/v1/latest?base=$BaseCurrency&symbols=$currencies"
                $response = Invoke-RestMethod -Uri $url -TimeoutSec 10
                $rates = @()
                foreach ($prop in $response.rates.PSObject.Properties) {
                    $rates += [PSCustomObject]@{
                        Currency = $prop.Name
                        Rate     = [math]::Round([double]$prop.Value, 4)
                        Source   = 'Frankfurter'
                    }
                }
                $result = [PSCustomObject]@{ Base = $BaseCurrency; Date = $response.date; Rates = $rates }
                $script:fxCache.Data = $result
                $script:fxCache.LastFetch = [datetime]::Now
                return $result
            }
            catch {
                Write-Verbose "Frankfurter API failed: $($_.Exception.Message)"
            }
        }

        if ('ecb-reference-rates' -in $AllowedSourceIds) {
            try {
                $ecbResponse = Invoke-WebRequest -Uri 'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml' -UseBasicParsing -TimeoutSec 10
                [xml]$ecbXml = $ecbResponse.Content
                $ns = New-Object System.Xml.XmlNamespaceManager $ecbXml.NameTable
                $ns.AddNamespace('gesmes', 'http://www.gesmes.org/xml/2002-08-01')
                $ns.AddNamespace('ecb', 'http://www.ecb.int/vocabulary/2002-08-01/eurofxref')
                $cubeNodes = $ecbXml.SelectNodes('//ecb:Cube[@currency]', $ns)
                $publicationDateNode = $ecbXml.SelectSingleNode('//ecb:Cube[@time]', $ns)
                $publicationDate = if ($publicationDateNode) {
                    [string]$publicationDateNode.GetAttribute('time')
                }
                if ($publicationDate -notmatch '^\d{4}-\d{2}-\d{2}$') {
                    throw 'ECB reference rates did not include a valid publication date.'
                }
                $publicationDate = [datetime]::ParseExact(
                    $publicationDate,
                    'yyyy-MM-dd',
                    [System.Globalization.CultureInfo]::InvariantCulture
                ).ToString('yyyy-MM-dd')
                $eurRates = @{}
                foreach ($node in $cubeNodes) {
                    $eurRates[$node.currency] = [double]$node.rate
                }
                $rates = @()
                if ($BaseCurrency -eq 'EUR') {
                    foreach ($cur in ($currencies -split ',')) {
                        if ($eurRates.ContainsKey($cur)) {
                            $rates += [PSCustomObject]@{ Currency = $cur; Rate = [math]::Round($eurRates[$cur], 4); Source = 'ECB' }
                        }
                    }
                }
                elseif ($eurRates.ContainsKey($BaseCurrency)) {
                    $baseRate = $eurRates[$BaseCurrency]
                    foreach ($cur in ($currencies -split ',')) {
                        if ($cur -eq $BaseCurrency) { continue }
                        if ($cur -eq 'EUR') {
                            $rates += [PSCustomObject]@{ Currency = 'EUR'; Rate = [math]::Round(1 / $baseRate, 4); Source = 'ECB' }
                        }
                        elseif ($eurRates.ContainsKey($cur)) {
                            $converted = [math]::Round($eurRates[$cur] / $baseRate, 4)
                            $rates += [PSCustomObject]@{ Currency = $cur; Rate = $converted; Source = 'ECB' }
                        }
                    }
                }
                $result = [PSCustomObject]@{ Base = $BaseCurrency; Date = $publicationDate; Rates = $rates }
                $script:fxCache.Data = $result
                $script:fxCache.LastFetch = [datetime]::Now
                return $result
            }
            catch {
                Write-Verbose "ECB fallback failed: $($_.Exception.Message)"
            }
        }

        return $null
    }

    function Invoke-CryptoFetch {
        param(
            [string]$VsCurrency = 'usd',
            [string]$ApiKey
        )
        if ([string]::IsNullOrWhiteSpace($ApiKey)) { return $null }

        if ($script:cryptoCache.Data -and $script:cryptoCache.Currency -eq $VsCurrency -and
            ([datetime]::Now - $script:cryptoCache.LastFetch).TotalMinutes -lt 15) {
            return $script:cryptoCache.Data
        }

        try {
            $currencyCode = $VsCurrency.ToUpperInvariant()
            $escapedCurrency = [uri]::EscapeDataString($currencyCode)
            $url = "https://pro-api.coinmarketcap.com/v3/cryptocurrency/listings/latest?start=1&limit=10&convert=$escapedCurrency"
            $response = Invoke-RestMethod -Uri $url -Headers @{
                Accept = 'application/json'
                'X-CMC_PRO_API_KEY' = $ApiKey
            } -TimeoutSec 10 -ErrorAction Stop
            if ($null -eq $response -or
                ($response.status -and [int]$response.status.error_code -ne 0)) {
                throw 'CoinMarketCap returned an unsuccessful response.'
            }

            $result = @(
                foreach ($coin in $response.data) {
                    $quote = @($coin.quote)[0]
                    if ($null -eq $quote -or $null -eq $quote.price -or
                        $null -eq $quote.percent_change_24h -or $null -eq $quote.market_cap) {
                        throw 'CoinMarketCap omitted required quote fields.'
                    }
                    $observedAtUtc = $null
                    $observedText = @($quote.last_updated, $coin.last_updated) |
                        Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                        Select-Object -First 1
                    if ($observedText -is [datetime]) {
                        $observedAtUtc = [datetimeoffset]::new($observedText.ToUniversalTime())
                    }
                    elseif ($observedText) {
                        $parsedObservedAt = [datetimeoffset]::MinValue
                        if ([datetimeoffset]::TryParse([string]$observedText,
                                [System.Globalization.CultureInfo]::InvariantCulture,
                                [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsedObservedAt)) {
                            $observedAtUtc = $parsedObservedAt.ToUniversalTime()
                        }
                    }
                    [PSCustomObject]@{
                        Symbol = ([string]$coin.symbol).ToUpperInvariant()
                        Name = [string]$coin.name
                        Price = [double]$quote.price
                        Change24h = [math]::Round([double]$quote.percent_change_24h, 2)
                        MarketCap = [double]$quote.market_cap
                        ObservedAtUtc = $observedAtUtc
                    }
                }
            )
            if ($result.Count -eq 0) { throw 'CoinMarketCap returned no current listings.' }
            $script:cryptoCache.Data = $result
            $script:cryptoCache.Currency = $VsCurrency
            $script:cryptoCache.LastFetch = [datetime]::Now
            return $result
        }
        catch {
            Write-Verbose "CoinMarketCap API failed: $($_.Exception.Message)"
            return $null
        }
    }

    function Invoke-FredLatestObservations {
        param(
            [Parameter(Mandatory)][string]$ApiKey,
            [Parameter(Mandatory)][object[]]$Series
        )

        $result = @()
        foreach ($item in $Series) {
            $escapedId = [uri]::EscapeDataString($item.Id)
            $escapedKey = [uri]::EscapeDataString($ApiKey)
            $url = "https://api.stlouisfed.org/fred/series/observations?series_id=$escapedId&api_key=$escapedKey&file_type=json&sort_order=desc&limit=10"
            try {
                $response = Invoke-RestMethod -Uri $url -TimeoutSec 15 -UserAgent 'PSExchangeClock (personal desktop dashboard)'
            }
            catch {
                Write-Verbose "FRED series $($item.Id) failed: $(ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message -SensitiveValues @($ApiKey))"
                continue
            }
            $values = @(
                foreach ($observation in @($response.observations)) {
                    $value = 0.0
                    if ([double]::TryParse([string]$observation.value, [System.Globalization.NumberStyles]::Float,
                            [System.Globalization.CultureInfo]::InvariantCulture, [ref]$value)) {
                        [pscustomobject]@{ Date = [string]$observation.date; Value = $value }
                    }
                }
            )
            if ($values.Count -eq 0) { continue }
            $change = 0
            if ($values.Count -gt 1 -and $values[1].Value -ne 0) {
                $change = [math]::Round((($values[0].Value - $values[1].Value) / $values[1].Value) * 100, 2)
            }
            $result += [pscustomobject]@{
                Symbol = $item.Id
                Name   = $item.Name
                Price  = [math]::Round($values[0].Value, 2)
                Change = $change
                AsOf   = $values[0].Date
            }
        }
        $result
    }

    function Invoke-AlphaVantageDailySupplement {
        <#
        .SYNOPSIS
            Fetches supplementary Alpha Vantage quotes at most once per UTC day, keeping previous values when the
            shared free-tier allowance (25 requests/day) is exhausted.
        #>
        param(
            [Parameter(Mandatory)][string]$ApiKey,
            [Parameter(Mandatory)][string]$CachePath,
            [Parameter(Mandatory)][ValidateSet('GLOBAL_QUOTE', 'CURRENCY_EXCHANGE_RATE')][string]$Function,
            [Parameter(Mandatory)][object[]]$Items
        )

        $today = [datetime]::UtcNow.ToString('yyyy-MM-dd')
        $cached = @{}
        $attemptedToday = @{}
        if (Test-Path -LiteralPath $CachePath) {
            try {
                $stored = Get-Content -LiteralPath $CachePath -Raw | ConvertFrom-Json
                foreach ($row in @($stored.Items)) { $cached[[string]$row.Symbol] = $row }
                if ([string]$stored.FetchedUtcDate -eq $today) {
                    foreach ($symbol in @($stored.Attempted)) { $attemptedToday[[string]$symbol] = $true }
                }
            }
            catch {
                Write-Verbose "Alpha Vantage supplement cache unreadable: $($_.Exception.Message)"
            }
        }

        $quotaReached = $false
        $requested = 0
        foreach ($item in $Items) {
            if ($attemptedToday.ContainsKey($item.Id)) { continue }
            # Failed, rate-limited, and skipped items wait for the next UTC day to protect the shared allowance.
            $attemptedToday[$item.Id] = $true
            if ($quotaReached) { continue }
            if ($requested -gt 0) { Start-Sleep -Milliseconds 1200 }
            $requested++
            $escapedKey = [uri]::EscapeDataString($ApiKey)
            $url = if ($Function -eq 'GLOBAL_QUOTE') {
                "https://www.alphavantage.co/query?function=GLOBAL_QUOTE&symbol=$([uri]::EscapeDataString($item.Id))&apikey=$escapedKey"
            }
            else {
                "https://www.alphavantage.co/query?function=CURRENCY_EXCHANGE_RATE&from_currency=USD&to_currency=$([uri]::EscapeDataString($item.Id))&apikey=$escapedKey"
            }
            try {
                $response = Invoke-RestMethod -Uri $url -TimeoutSec 15 -UserAgent 'PSExchangeClock (personal desktop dashboard)'
            }
            catch {
                Write-Verbose "Alpha Vantage $($item.Id) failed: $(ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message -SensitiveValues @($ApiKey))"
                continue
            }
            if ($response.PSObject.Properties['Note'] -or $response.PSObject.Properties['Information']) {
                $quotaReached = $true
                continue
            }
            $row = $null
            if ($Function -eq 'GLOBAL_QUOTE') {
                $quote = $response.'Global Quote'
                $price = 0.0
                if ($quote -and [double]::TryParse([string]$quote.'05. price', [System.Globalization.NumberStyles]::Float,
                        [System.Globalization.CultureInfo]::InvariantCulture, [ref]$price)) {
                    $change = 0.0
                    [void][double]::TryParse(([string]$quote.'10. change percent').TrimEnd('%'),
                        [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$change)
                    $row = [pscustomobject]@{
                        Symbol = $item.Id; Name = $item.Name; Price = [math]::Round($price, 2)
                        Change = [math]::Round($change, 2); AsOf = [string]$quote.'07. latest trading day'; Source = 'Alpha Vantage'
                    }
                }
            }
            else {
                $rate = $response.'Realtime Currency Exchange Rate'
                $value = 0.0
                if ($rate -and [double]::TryParse([string]$rate.'5. Exchange Rate', [System.Globalization.NumberStyles]::Float,
                        [System.Globalization.CultureInfo]::InvariantCulture, [ref]$value) -and $value -gt 0) {
                    $row = [pscustomobject]@{
                        Symbol = $item.Id; Name = $item.Name; Price = $value; Change = 0
                        AsOf = ([string]$rate.'6. Last Refreshed').Split(' ')[0]; Source = 'Alpha Vantage'
                    }
                }
            }
            if ($row) {
                $cached[$item.Id] = $row
            }
        }

        if ($requested -gt 0) {
            try {
                $directory = Split-Path -Parent $CachePath
                if ($directory -and -not (Test-Path -LiteralPath $directory)) {
                    New-Item -ItemType Directory -Path $directory -Force | Out-Null
                }
                [pscustomobject]@{ FetchedUtcDate = $today; Attempted = @($attemptedToday.Keys); Items = @($cached.Values) } |
                    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $CachePath -Encoding utf8
            }
            catch {
                Write-Verbose "Alpha Vantage supplement cache not saved: $($_.Exception.Message)"
            }
        }

        @(foreach ($item in $Items) { if ($cached.ContainsKey($item.Id)) { $cached[$item.Id] } })
    }

    function Invoke-IndicesFetch {
        param(
            [string]$ApiKey,
            [string]$AlphaVantageKey,
            [string]$SupplementCachePath,
            [string[]]$AllowedSourceIds = @('fred')
        )
        if ([string]::IsNullOrWhiteSpace($ApiKey)) { return $null }

        if ($script:indicesCache.Data -and ([datetime]::Now - $script:indicesCache.LastFetch).TotalMinutes -lt 60) {
            return $script:indicesCache.Data
        }

        # Daily closes published on FRED; index values are copyrighted and licensed for personal use only.
        $series = @(
            @{ Id = 'SP500'; Name = 'S&P 500' },
            @{ Id = 'DJIA'; Name = 'Dow Jones Industrial Average' },
            @{ Id = 'NASDAQCOM'; Name = 'NASDAQ Composite' },
            @{ Id = 'NASDAQ100'; Name = 'NASDAQ-100' },
            @{ Id = 'DJTA'; Name = 'Dow Jones Transportation Average' },
            @{ Id = 'DJUA'; Name = 'Dow Jones Utility Average' },
            @{ Id = 'NIKKEI225'; Name = 'Nikkei 225' },
            @{ Id = 'VIXCLS'; Name = 'CBOE Volatility Index (VIX)' }
        )
        $result = @(Invoke-FredLatestObservations -ApiKey $ApiKey -Series $series)
        if ($result.Count -gt 0 -and 'alpha-vantage' -in $AllowedSourceIds -and
            -not [string]::IsNullOrWhiteSpace($AlphaVantageKey) -and $SupplementCachePath) {
            # Exchange-traded fund prices stand in for international indices that have no free index feed.
            $etfs = @(
                @{ Id = 'IWM'; Name = 'US small caps (IWM ETF proxy)' },
                @{ Id = 'EFA'; Name = 'Developed markets ex-US (EFA ETF proxy)' },
                @{ Id = 'EEM'; Name = 'Emerging markets (EEM ETF proxy)' },
                @{ Id = 'EWU'; Name = 'United Kingdom (EWU ETF proxy)' },
                @{ Id = 'EWG'; Name = 'Germany (EWG ETF proxy)' },
                @{ Id = 'EWJ'; Name = 'Japan (EWJ ETF proxy)' },
                @{ Id = 'FXI'; Name = 'China large caps (FXI ETF proxy)' },
                @{ Id = 'INDA'; Name = 'India (INDA ETF proxy)' }
            )
            $result += @(Invoke-AlphaVantageDailySupplement -ApiKey $AlphaVantageKey -CachePath $SupplementCachePath `
                    -Function GLOBAL_QUOTE -Items $etfs)
        }
        if ($result.Count -gt 0) {
            $script:indicesCache.Data = $result
            $script:indicesCache.LastFetch = [datetime]::Now
        }
        return $result
    }

    function Invoke-CommoditiesFetch {
        param(
            [string]$ApiKey,
            [string]$BaseCurrency = 'USD',
            [string[]]$AllowedSourceIds = @('fred', 'ecb-reference-rates')
        )
        if ([string]::IsNullOrWhiteSpace($ApiKey)) { return $null }

        if ($script:commoditiesCache.Data -and $script:commoditiesCache.Currency -eq $BaseCurrency -and ([datetime]::Now - $script:commoditiesCache.LastFetch).TotalMinutes -lt 60) {
            return $script:commoditiesCache.Data
        }

        # Public-domain EIA spot prices (daily) and IMF primary commodity prices (monthly), via FRED.
        $series = @(
            @{ Id = 'DCOILWTICO'; Name = 'Crude Oil WTI (daily, per barrel)' },
            @{ Id = 'DCOILBRENTEU'; Name = 'Crude Oil Brent (daily, per barrel)' },
            @{ Id = 'DHHNGSP'; Name = 'Natural Gas Henry Hub (daily, per MMBtu)' },
            @{ Id = 'PCOPPUSDM'; Name = 'Copper (monthly, per tonne)' },
            @{ Id = 'PALUMUSDM'; Name = 'Aluminium (monthly, per tonne)' },
            @{ Id = 'PWHEAMTUSDM'; Name = 'Wheat (monthly, per tonne)' },
            @{ Id = 'PMAIZMTUSDM'; Name = 'Maize/Corn (monthly, per tonne)' },
            @{ Id = 'PSUGAISAUSDM'; Name = 'Sugar (monthly, cents per pound)' },
            @{ Id = 'PCOFFOTMUSDM'; Name = 'Coffee Arabica (monthly, cents per pound)' },
            @{ Id = 'PCOTTINDUSDM'; Name = 'Cotton (monthly, cents per pound)' }
        )
        $result = @(Invoke-FredLatestObservations -ApiKey $ApiKey -Series $series)
        if ($result.Count -eq 0) { return $result }

        $fxRate = 1.0
        if ($BaseCurrency -ne 'USD') {
            $converted = $false
            if ('ecb-reference-rates' -in $AllowedSourceIds) {
                try {
                    $ecbResponse = Invoke-WebRequest -Uri 'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml' -UseBasicParsing -TimeoutSec 10
                    [xml]$ecbXml = $ecbResponse.Content
                    $perEuro = @{ EUR = 1.0 }
                    foreach ($node in $ecbXml.SelectNodes("//*[local-name()='Cube'][@currency]")) {
                        $perEuro[[string]$node.currency] = [double]::Parse([string]$node.rate, [System.Globalization.CultureInfo]::InvariantCulture)
                    }
                    if ($perEuro.ContainsKey('USD') -and $perEuro.ContainsKey($BaseCurrency) -and $perEuro.USD -gt 0) {
                        $fxRate = $perEuro[$BaseCurrency] / $perEuro.USD
                        $converted = $fxRate -gt 0 -and -not [double]::IsInfinity($fxRate)
                    }
                }
                catch {
                    Write-Verbose "ECB conversion failed, showing USD prices: $($_.Exception.Message)"
                }
            }
            if (-not $converted) {
                $fxRate = 1.0
                $BaseCurrency = 'USD'
            }
        }

        $result = @(
            foreach ($item in $result) {
                [pscustomobject]@{
                    Symbol   = $item.Symbol
                    Name     = $item.Name
                    Price    = [math]::Round($item.Price * $fxRate, 2)
                    Change   = $item.Change
                    AsOf     = $item.AsOf
                    Currency = $BaseCurrency
                }
            }
        )
        $script:commoditiesCache.Data = $result
        $script:commoditiesCache.Currency = $BaseCurrency
        $script:commoditiesCache.LastFetch = [datetime]::Now
        return $result
    }

    $script:marketWorkerDefinitions = @(
        foreach ($name in @('ConvertTo-SanitizedDiagnosticText', 'Invoke-ForexReferenceFetch', 'Invoke-ForexFetch',
                'Invoke-FredLatestObservations', 'Invoke-AlphaVantageDailySupplement',
                'Invoke-CryptoFetch', 'Invoke-IndicesFetch', 'Invoke-CommoditiesFetch')) {
            $definition = (Get-Command -Name $name -CommandType Function -ErrorAction Stop).Definition
            "function $name {`n$definition`n}"
        }
    ) -join "`n"
    $script:marketRefreshState = New-DashboardMarketRefreshState -Definitions $script:marketWorkerDefinitions `
        -Caches @{ FX = $script:fxCache; Crypto = $script:cryptoCache; Indices = $script:indicesCache; Commodities = $script:commoditiesCache } `
        -SourceRegister $script:sourceRightsRegister -UseFixtureData:$UseFixtureData
    if ($script:useFixtureData) {
        Initialize-DashboardMarketFixtureData -State $script:marketRefreshState
    }

    function Get-AlphaVantageSupplementKey {
        if ($script:useFixtureData -or -not $script:marketRefreshState.SourceRegister) { return $null }
        $decision = Get-SourcePolicyDecision -Sources $script:marketRefreshState.SourceRegister.sources `
            -SourceId 'alpha-vantage' -Use display
        if (-not $decision.allowed) { return $null }
        Get-DashboardApiKeyForRequest -CredentialName 'AlphaVantage'
    }

    function Get-ForexRates {
        param([string]$BaseCurrency = 'USD')
        Get-DashboardMarketData -State $script:marketRefreshState -Kind FX `
            -Key $BaseCurrency -ArgumentList @($BaseCurrency, (Get-AlphaVantageSupplementKey),
                (Join-Path $appDataDir 'alphavantage-fx-supplement.json'))
    }

    function Get-CryptoPrices {
        param([string]$VsCurrency = 'usd')
        if ($script:useFixtureData) {
            return Get-DashboardMarketData -State $script:marketRefreshState -Kind Crypto `
                -Key $VsCurrency -ArgumentList @($VsCurrency)
        }
        $apiKey = Get-DashboardApiKeyForRequest -CredentialName 'CoinMarketCap'
        if ([string]::IsNullOrWhiteSpace($apiKey)) {
            $script:cryptoCache.Data = $null
            $script:cryptoCache.LastFetch = [datetime]::MinValue
            $script:cryptoCache.Status = 'Unavailable'
            $script:cryptoCache.Error = 'CoinMarketCap API key is not configured.'
            $script:cryptoCache.IsRefreshing = $false
            return $null
        }
        Get-DashboardMarketData -State $script:marketRefreshState -Kind Crypto `
            -Key $VsCurrency -ArgumentList @($VsCurrency, $apiKey)
    }

    function Get-StockIndices {
        param([string]$ApiKey)
        if ([string]::IsNullOrWhiteSpace($ApiKey)) { return $null }
        Get-DashboardMarketData -State $script:marketRefreshState -Kind Indices `
            -Key 'indices' -ArgumentList @($ApiKey, (Get-AlphaVantageSupplementKey),
                (Join-Path $appDataDir 'alphavantage-index-etf-supplement.json'))
    }

    function Get-CommodityPrices {
        param([string]$ApiKey, [string]$BaseCurrency = 'USD')
        if ([string]::IsNullOrWhiteSpace($ApiKey)) { return $null }
        Get-DashboardMarketData -State $script:marketRefreshState -Kind Commodities `
            -Key $BaseCurrency -ArgumentList @($ApiKey, $BaseCurrency)
    }

    function Complete-MarketRefresh {
        $changed = @(Receive-DashboardMarketRefresh -State $script:marketRefreshState)
        if ($script:activeMarketTab -in $changed) {
            Update-MarketDataContent
        }
    }

    function Get-StockQuote {
        param([string]$ApiKey, [string]$Ticker)
        if ([string]::IsNullOrWhiteSpace($ApiKey) -or [string]::IsNullOrWhiteSpace($Ticker)) {
            return [pscustomobject]@{ Status = 'request-error'; Quote = $null; Error = 'An API key and stock symbol are required.' }
        }

        $Ticker = $Ticker.Trim().ToUpper()

        # Check cache (30 minute TTL per ticker)
        if ($script:stockQuoteCache.ContainsKey($Ticker)) {
            $cached = $script:stockQuoteCache[$Ticker]
            if ($cached.Data -and ([datetime]::Now - $cached.LastFetch).TotalMinutes -lt 30) {
                return [pscustomobject]@{ Status = 'ok'; Quote = $cached.Data; Error = $null }
            }
        }

        try {
            $encodedTicker = [uri]::EscapeDataString($Ticker)
            $url = "https://www.alphavantage.co/query?function=GLOBAL_QUOTE&symbol=$encodedTicker&apikey=$ApiKey"
            $response = Invoke-RestMethod -Uri $url -TimeoutSec 10 -ErrorAction Stop
            $providerMessage = $null
            $providerStatus = 'provider-notice'
            if ($response.'Error Message') {
                $providerMessage = [string]$response.'Error Message'
                $providerStatus = 'provider-error'
            }
            elseif ($response.Note) { $providerMessage = [string]$response.Note }
            elseif ($response.Information) { $providerMessage = [string]$response.Information }
            if ($providerMessage) {
                if ($providerMessage -match '(?i)(rate[\s-]*limit|call frequency|(?:calls?|requests?)\s+(?:per|a)\s+(?:second|minute|day)|(?:per|a)\s+(?:second|minute|day).{0,30}(?:calls?|requests?))') {
                    $providerStatus = 'quota'
                }
                $safeMessage = ConvertTo-SanitizedDiagnosticText -Text $providerMessage -SensitiveValues @($ApiKey)
                return [pscustomobject]@{ Status = $providerStatus; Quote = $null; Error = "Alpha Vantage: $safeMessage" }
            }
            $quote = $response.'Global Quote'
            if ($quote -and $quote.'05. price') {
                $result = [PSCustomObject]@{
                    Symbol    = $quote.'01. symbol'
                    Price     = [math]::Round([double]$quote.'05. price', 2)
                    Change    = [math]::Round([double]$quote.'09. change', 2)
                    ChangePct = $quote.'10. change percent' -replace '%', ''
                    Open      = [math]::Round([double]$quote.'02. open', 2)
                    High      = [math]::Round([double]$quote.'03. high', 2)
                    Low       = [math]::Round([double]$quote.'04. low', 2)
                    Volume    = $quote.'06. volume'
                }
                $script:stockQuoteCache[$Ticker] = @{ Data = $result; LastFetch = [datetime]::Now }
                return [pscustomobject]@{ Status = 'ok'; Quote = $result; Error = $null }
            }
            return [pscustomobject]@{
                Status = 'unavailable'
                Quote = $null
                Error = 'No quote returned by Alpha Vantage. Check the symbol and exchange coverage.'
            }
        }
        catch {
            $safeMessage = ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message -SensitiveValues @($ApiKey)
            Write-Verbose "Alpha Vantage API failed: $safeMessage"
            return [pscustomobject]@{ Status = 'request-error'; Quote = $null; Error = "Alpha Vantage request failed: $safeMessage" }
        }
    }

    # ── Major Stocks Quick-Pick Data ──────────────────────────────

    $script:majorStocks = [ordered]@{
        'US'           = @(
            @{ Symbol = 'AAPL'; Name = 'Apple' }, @{ Symbol = 'MSFT'; Name = 'Microsoft' },
            @{ Symbol = 'AMZN'; Name = 'Amazon' }, @{ Symbol = 'GOOGL'; Name = 'Alphabet' },
            @{ Symbol = 'META'; Name = 'Meta' }, @{ Symbol = 'TSLA'; Name = 'Tesla' },
            @{ Symbol = 'NVDA'; Name = 'NVIDIA' }, @{ Symbol = 'JPM'; Name = 'JPMorgan' },
            @{ Symbol = 'V'; Name = 'Visa' }, @{ Symbol = 'JNJ'; Name = 'J&J' }
        )
        'UK'           = @(
            @{ Symbol = 'LLOY.L'; Name = 'Lloyds' }, @{ Symbol = 'BARC.L'; Name = 'Barclays' },
            @{ Symbol = 'BP.L'; Name = 'BP' }, @{ Symbol = 'SHEL.L'; Name = 'Shell' },
            @{ Symbol = 'HSBA.L'; Name = 'HSBC' }, @{ Symbol = 'AZN.L'; Name = 'AstraZeneca' },
            @{ Symbol = 'GSK.L'; Name = 'GSK' }, @{ Symbol = 'RIO.L'; Name = 'Rio Tinto' },
            @{ Symbol = 'VOD.L'; Name = 'Vodafone' }, @{ Symbol = 'ULVR.L'; Name = 'Unilever' }
        )
        'Europe'       = @(
            @{ Symbol = 'SAP.DE'; Name = 'SAP' }, @{ Symbol = 'SIE.DE'; Name = 'Siemens' },
            @{ Symbol = 'MC.PA'; Name = 'LVMH' }, @{ Symbol = 'OR.PA'; Name = "L'Or" + [char]0x00E9 + "al" },
            @{ Symbol = 'ASML.AS'; Name = 'ASML' }, @{ Symbol = 'NESN.SW'; Name = 'Nestl' + [char]0x00E9 }
        )
        'Asia-Pacific' = @(
            @{ Symbol = '9984.T'; Name = 'SoftBank' }, @{ Symbol = '7203.T'; Name = 'Toyota' },
            @{ Symbol = '0005.HK'; Name = 'HSBC HK' }, @{ Symbol = '0700.HK'; Name = 'Tencent' },
            @{ Symbol = 'BHP.AX'; Name = 'BHP' }, @{ Symbol = 'CBA.AX'; Name = 'CommBank' }
        )
    }
    $script:selectedStockRegion = 'US'
    $script:stockWatchlistPath = Join-Path $appDataDir 'stock-watchlists.json'
    $script:stockWatchlistError = $null
    try {
        $script:stockWatchlistStore = Read-StockWatchlistStore -Path $script:stockWatchlistPath
    }
    catch {
        $script:stockWatchlistStore = New-StockWatchlistStore
        $script:stockWatchlistError = "Stock presets could not be loaded. The file was not changed: $($_.Exception.Message)"
        Write-Warning $script:stockWatchlistError
    }
    $script:stockWatchSymbols = [System.Collections.Generic.List[string]]::new()
    if ($script:stockWatchlistStore.Default) {
        foreach ($symbol in $script:stockWatchlistStore.Presets[$script:stockWatchlistStore.Default]) {
            $script:stockWatchSymbols.Add($symbol)
        }
    }
    $script:stockQuoteErrors = @{}
    $script:stockQuoteCoordinator = $null
    $script:stockQuoteRequest = $null
    $script:stockQuoteRequestTicker = $null
    $script:stockQuoteNextStartUtc = [datetimeoffset]::MinValue
    $script:stockQuoteQuotaMessage = $null
    $script:stockPresetName = $null
    $script:stockPresetSelector = $null
    $script:stockResultPanel = $null

    # ── Stock Profile & Statistics (Twelve Data) ──────────────────

    $script:stockProfileCache = @{}
    $script:stockStatsCache = @{}

    function Get-StockProfile {
        param([string]$ApiKey, [string]$Ticker)
        if ([string]::IsNullOrWhiteSpace($ApiKey) -or [string]::IsNullOrWhiteSpace($Ticker)) { return $null }
        $Ticker = $Ticker.Trim().ToUpper()

        # Check cache (24hr TTL)
        if ($script:stockProfileCache.ContainsKey($Ticker)) {
            $cached = $script:stockProfileCache[$Ticker]
            if ($cached.Data -and ([datetime]::Now - $cached.LastFetch).TotalHours -lt 24) {
                return $cached.Data
            }
        }

        try {
            $url = "https://api.twelvedata.com/profile?symbol=$Ticker&apikey=$ApiKey"
            $response = Invoke-RestMethod -Uri $url -TimeoutSec 10
            if ($response -and $response.name -and -not $response.code) {
                $result = [PSCustomObject]@{
                    Name        = $response.name
                    Sector      = $response.sector
                    Industry    = $response.industry
                    Exchange    = $response.exchange
                    Country     = $response.country
                    Employees   = $response.employees
                    Website     = $response.website
                    CEO         = $response.CEO
                    Description = $response.description
                }
                $script:stockProfileCache[$Ticker] = @{ Data = $result; LastFetch = [datetime]::Now }
                return $result
            }
            return $null
        }
        catch {
            Write-Verbose "Twelve Data profile failed for $Ticker`: $(ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message -SensitiveValues @($ApiKey))"
            return $null
        }
    }

    function Get-StockStatistics {
        param([string]$ApiKey, [string]$Ticker)
        if ([string]::IsNullOrWhiteSpace($ApiKey) -or [string]::IsNullOrWhiteSpace($Ticker)) { return $null }
        $Ticker = $Ticker.Trim().ToUpper()

        # Check cache (1hr TTL)
        if ($script:stockStatsCache.ContainsKey($Ticker)) {
            $cached = $script:stockStatsCache[$Ticker]
            if ($cached.Data -and ([datetime]::Now - $cached.LastFetch).TotalHours -lt 1) {
                return $cached.Data
            }
        }

        try {
            $url = "https://api.twelvedata.com/statistics?symbol=$Ticker&apikey=$ApiKey"
            $response = Invoke-RestMethod -Uri $url -TimeoutSec 10
            if ($response -and $response.statistics -and -not $response.code) {
                $stats = $response.statistics
                $result = [PSCustomObject]@{
                    MarketCap         = if ($stats.valuations_metrics.market_capitalization) { [double]$stats.valuations_metrics.market_capitalization } else { $null }
                    TrailingPE        = if ($stats.valuations_metrics.trailing_pe) { [math]::Round([double]$stats.valuations_metrics.trailing_pe, 2) } else { $null }
                    ForwardPE         = if ($stats.valuations_metrics.forward_pe) { [math]::Round([double]$stats.valuations_metrics.forward_pe, 2) } else { $null }
                    Week52High        = if ($stats.stock_price_summary.fifty_two_week_high) { [math]::Round([double]$stats.stock_price_summary.fifty_two_week_high, 2) } else { $null }
                    Week52Low         = if ($stats.stock_price_summary.fifty_two_week_low) { [math]::Round([double]$stats.stock_price_summary.fifty_two_week_low, 2) } else { $null }
                    Beta              = if ($stats.stock_price_summary.beta) { [math]::Round([double]$stats.stock_price_summary.beta, 3) } else { $null }
                    DividendYield     = if ($stats.dividends_and_splits.forward_annual_dividend_yield) { [math]::Round([double]$stats.dividends_and_splits.forward_annual_dividend_yield * 100, 2) } else { $null }
                    DividendFreq      = $stats.dividends_and_splits.dividend_frequency
                    SharesOutstanding = if ($stats.stock_statistics.shares_outstanding) { [double]$stats.stock_statistics.shares_outstanding } else { $null }
                    ProfitMargin      = if ($stats.financials.profit_margin) { [math]::Round([double]$stats.financials.profit_margin * 100, 2) } else { $null }
                }
                $script:stockStatsCache[$Ticker] = @{ Data = $result; LastFetch = [datetime]::Now }
                return $result
            }
            return $null
        }
        catch {
            Write-Verbose "Twelve Data statistics failed for $Ticker`: $(ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message -SensitiveValues @($ApiKey))"
            return $null
        }
    }

    $script:stockWorkerDefinitions = @(
        foreach ($name in @('ConvertTo-SanitizedDiagnosticText', 'Get-StockQuote', 'Get-StockProfile', 'Get-StockStatistics')) {
            $definition = (Get-Command -Name $name -CommandType Function -ErrorAction Stop).Definition
            "function $name {`n$definition`n}"
        }
    ) -join "`n"
    $script:stockWorker = {
        param($definitions, $ticker, $alphaKey, $twelveKey, $profileCache, $statsCache)
        . ([scriptblock]::Create($definitions))
        $script:stockQuoteCache = @{}
        $script:stockProfileCache = $profileCache
        $script:stockStatsCache = $statsCache
        $quoteResult = Get-StockQuote -ApiKey $alphaKey -Ticker $ticker
        $quote = $quoteResult.Quote
        $profile = $null
        $statistics = $null
        if ($quote -and -not [string]::IsNullOrWhiteSpace($twelveKey)) {
            $profile = Get-StockProfile -ApiKey $twelveKey -Ticker $ticker
            $statistics = Get-StockStatistics -ApiKey $twelveKey -Ticker $ticker
        }
        [pscustomobject]@{
            Quote = $quote
            QuoteStatus = $quoteResult.Status
            QuoteError = $quoteResult.Error
            Profile = $profile
            Statistics = $statistics
            ProfileCache = $script:stockProfileCache
            StatsCache = $script:stockStatsCache
        }
    }

    function Set-FixtureStockQuote {
        param([Parameter(Mandatory)][string]$Ticker)

        if (-not $script:stockQuoteCache.ContainsKey($Ticker)) {
            $script:stockQuoteCache[$Ticker] = @{
                Data = [pscustomobject]@{
                    Symbol = $Ticker; Price = 100.00; Change = 1.25; ChangePct = 1.28
                    Open = 98.75; High = 101.50; Low = 98.25; Volume = 1000000
                }
                LastFetch = [datetime]::Now
            }
        }
        if (-not $script:stockProfileCache.ContainsKey($Ticker)) {
            $script:stockProfileCache[$Ticker] = @{
                Data = [pscustomobject]@{
                    Name = 'Demo Company'; Sector = 'Fixture'; Industry = 'Synthetic'
                    Exchange = 'Offline'; Country = ''; Employees = $null; Website = $null
                    CEO = $null; Description = 'Synthetic test fixture; not a real quote.'
                }
                LastFetch = [datetime]::Now
            }
        }
    }

    if ($script:useFixtureData) {
        foreach ($ticker in $script:stockWatchSymbols) {
            Set-FixtureStockQuote -Ticker $ticker
        }
    }

    # ── Market Data Panel Rendering ───────────────────────────────

    function Format-RelativeTime {
        param([datetime]$Time)
        $diff = [datetime]::Now - $Time
        if ($diff.TotalMinutes -lt 1) { return 'just now' }
        if ($diff.TotalMinutes -lt 60) { return "$([int]$diff.TotalMinutes)m ago" }
        if ($diff.TotalHours -lt 24) { return "$([int]$diff.TotalHours)h ago" }
        return $Time.ToString('MMM dd')
    }

    function Format-LargeNumber {
        param([double]$Number)
        if ($Number -ge 1e12) { return "$([math]::Round($Number / 1e12, 2))T" }
        if ($Number -ge 1e9) { return "$([math]::Round($Number / 1e9, 2))B" }
        if ($Number -ge 1e6) { return "$([math]::Round($Number / 1e6, 2))M" }
        return $Number.ToString('N0')
    }

    function New-ThemedComboBox {
        param([Parameter(Mandatory)][string]$AccessibleName, [Parameter(Mandatory)][string]$Description)
        $cmb = New-Object System.Windows.Controls.ComboBox
        $cmb.Style = $window.FindResource('DarkComboBoxStyle')
        $cmb.ItemContainerStyle = $window.FindResource('DarkComboBoxItemStyle')
        $cmb.HorizontalAlignment = 'Left'
        Set-DashboardControlAccessibility -Control $cmb -Name $AccessibleName -Description $Description
        return $cmb
    }

    function Set-ActiveMarketTab {
        param([string]$TabName)
        $script:activeMarketTab = $TabName
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Reset all tab buttons
        foreach ($btn in @($btnTabNews, $btnTabFx, $btnTabCrypto, $btnTabIndices, $btnTabCommodities, $btnTabStocks)) {
            if ($btn -and $btn.Visibility -eq 'Visible') {
                $btn.Background = $converter.ConvertFromString('#16213E')
                $btn.Foreground = $converter.ConvertFromString('#AAAAAA')
                $btn.BorderBrush = $converter.ConvertFromString('#0F3460')
            }
        }

        # Highlight active tab
        $activeBtn = switch ($TabName) {
            'News' { $btnTabNews }
            'FX' { $btnTabFx }
            'Crypto' { $btnTabCrypto }
            'Indices' { $btnTabIndices }
            'Commodities' { $btnTabCommodities }
            'Stocks' { $btnTabStocks }
        }
        if ($activeBtn) {
            $activeBtn.Background = $converter.ConvertFromString('#0F3460')
            $activeBtn.Foreground = $converter.ConvertFromString('#00CC66')
            $activeBtn.BorderBrush = $converter.ConvertFromString('#00CC66')
        }

        Update-MarketDataContent
    }

    function Update-MarketDataContent {
        $marketDataContent.Children.Clear()
        $converter = [System.Windows.Media.BrushConverter]::new()
        if ($script:useFixtureData) {
            $fixtureBanner = [System.Windows.Controls.TextBlock]::new()
            $fixtureBanner.Text = 'OFFLINE DEMO — synthetic fixture data, not live market information'
            $fixtureBanner.Foreground = $converter.ConvertFromString('#FFCC66')
            $fixtureBanner.TextWrapping = 'Wrap'
            $fixtureBanner.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
            $fixtureBanner.ToolTip = 'Fixture mode makes no external provider requests.'
            $marketDataContent.Children.Add($fixtureBanner) | Out-Null
        }

        switch ($script:activeMarketTab) {
            'News' { Render-NewsPanel -Converter $converter }
            'FX' { Render-FxPanel -Converter $converter }
            'Crypto' { Render-CryptoPanel -Converter $converter }
            'Indices' { Render-IndicesPanel -Converter $converter }
            'Commodities' { Render-CommoditiesPanel -Converter $converter }
            'Stocks' { Render-StocksPanel -Converter $converter }
        }
    }

    function Add-MarketDataRow {
        param($Converter, [string]$Left, [string]$Right, [string]$RightColor = '#E0E0E0', [string]$LeftColor = '#AAAAAA', [double]$LeftFontSize = 11, [double]$RightFontSize = 12)
        $grid = New-Object System.Windows.Controls.Grid
        $col1 = New-Object System.Windows.Controls.ColumnDefinition; $col1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $col2 = New-Object System.Windows.Controls.ColumnDefinition; $col2.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
        $grid.ColumnDefinitions.Add($col1); $grid.ColumnDefinitions.Add($col2)
        $grid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)

        $lblLeft = New-Object System.Windows.Controls.TextBlock
        $lblLeft.Text = $Left; $lblLeft.FontSize = $LeftFontSize; $lblLeft.Foreground = $Converter.ConvertFromString($LeftColor)
        $lblLeft.TextTrimming = 'CharacterEllipsis'; $lblLeft.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($lblLeft, 0)
        $grid.Children.Add($lblLeft) | Out-Null

        $lblRight = New-Object System.Windows.Controls.TextBlock
        $lblRight.Text = $Right; $lblRight.FontSize = $RightFontSize; $lblRight.Foreground = $Converter.ConvertFromString($RightColor)
        $lblRight.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas'); $lblRight.VerticalAlignment = 'Center'
        $lblRight.HorizontalAlignment = 'Right'
        [System.Windows.Controls.Grid]::SetColumn($lblRight, 1)
        $grid.Children.Add($lblRight) | Out-Null

        $marketDataContent.Children.Add($grid) | Out-Null
    }

    function Add-MarketSeparator {
        param($Converter)
        $sep = New-Object System.Windows.Shapes.Rectangle
        $sep.Height = 1; $sep.Fill = $Converter.ConvertFromString('#0F3460')
        $sep.Margin = [System.Windows.Thickness]::new(0, 4, 0, 4)
        $marketDataContent.Children.Add($sep) | Out-Null
    }

    function Get-NewsFilterOptions {
        if ($script:useFixtureData) {
            return [PSCustomObject]@{
                Sources = @($script:newsCache.Data | ForEach-Object Source | Sort-Object -Unique)
                Categories = @($script:newsCache.Data | ForEach-Object Category | Sort-Object -Unique)
            }
        }

        $definitions = @(Get-MarketNewsFeedDefinitions)
        return [PSCustomObject]@{
            Sources    = @($definitions | ForEach-Object { [string]$_.Name } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
            Categories = @($definitions | ForEach-Object { [string]$_.Category } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
        }
    }

    function Initialize-NewsFilters {
        $options = Get-NewsFilterOptions
        if (-not $script:newsFilters.Initialized) {
            $script:newsFilters.Sources = @($options.Sources)
            $script:newsFilters.Categories = @($options.Categories)
            $script:newsFilters.Initialized = $true
        }
        else {
            # Drop selections for sources/categories no longer present in the catalog.
            $script:newsFilters.Sources = @($script:newsFilters.Sources | Where-Object { $_ -in $options.Sources })
            $script:newsFilters.Categories = @($script:newsFilters.Categories | Where-Object { $_ -in $options.Categories })
        }
        return $options
    }

    function Add-NewsStatus {
        param($Converter)

        $status = New-Object System.Windows.Controls.TextBlock
        $lastSuccess = if ($script:newsCache.LastFetch -gt [datetime]::MinValue) {
            "$($script:newsCache.LastFetch.ToString('yyyy-MM-dd HH:mm:ss')) ($(Format-RelativeTime -Time $script:newsCache.LastFetch))"
        }
        else {
            'never'
        }
        $lastAttempt = if ($script:newsCache.LastAttempt -gt [datetime]::MinValue) { $script:newsCache.LastAttempt.ToString('yyyy-MM-dd HH:mm:ss') } else { 'never' }
        $failureDetails = @($script:newsCache.FailureDetails)
        $failures = @($script:newsCache.Failures)
        $failureSummary = if ($failureDetails.Count -gt 0) {
            $failureDetails -join ', '
        }
        elseif ($failures.Count -gt 0) {
            $failures -join ', '
        }
        else {
            ''
        }
        $unavailable = if ($failureSummary) { " | Unavailable: $failureSummary" } else { '' }

        switch ($script:newsCache.Status) {
            'Fixture' {
                $status.Text = 'TEST FIXTURE | Synthetic data; not live'
                $status.Foreground = $Converter.ConvertFromString('#FFCC66')
            }
            'Live' {
                $status.Text = "Live | Updated: $lastSuccess"
                $status.Foreground = $Converter.ConvertFromString('#00CC66')
            }
            'Partial' {
                $status.Text = "Partial | Updated: $lastSuccess$unavailable"
                $status.Foreground = $Converter.ConvertFromString('#FFCC00')
            }
            'Cached' {
                $status.Text = "Cached | Last successful: $lastSuccess | Last attempted: $lastAttempt$unavailable"
                $status.Foreground = $Converter.ConvertFromString('#FF9900')
            }
            default {
                $status.Text = "Unavailable | Last attempted: $lastAttempt$unavailable"
                $status.Foreground = $Converter.ConvertFromString('#FF6666')
            }
        }

        if ($script:newsCache.IsRefreshing) {
            $status.Text = "Refreshing | $($status.Text)"
        }
        if ($script:newsCache.Error) {
            $status.Text += " | Refresh failed: $($script:newsCache.Error)"
        }
        $status.FontSize = 9; $status.HorizontalAlignment = 'Right'; $status.TextWrapping = 'Wrap'
        $marketDataContent.Children.Add($status) | Out-Null
    }

    function Render-NewsPanel {
        param($Converter)

        $news = @(Get-FinancialNews)
        $filterOptions = Initialize-NewsFilters

        $refreshButton = New-Object System.Windows.Controls.Button
        $refreshButton.Content = 'Refresh news'; $refreshButton.FontSize = 10; $refreshButton.Padding = [System.Windows.Thickness]::new(6, 3, 6, 3)
        $refreshButton.Foreground = $Converter.ConvertFromString('#E0E0E0'); $refreshButton.Background = $Converter.ConvertFromString('#0F3460')
        $refreshButton.BorderBrush = $Converter.ConvertFromString('#00CC66'); $refreshButton.Cursor = [System.Windows.Input.Cursors]::Hand
        $refreshButton.IsEnabled = -not $script:newsCache.IsRefreshing -and -not $script:useFixtureData
        $refreshButton.ToolTip = if ($script:useFixtureData) {
            'Unavailable in offline fixture mode; no live provider requests are made.'
        }
        else {
            'Refresh financial news now'
        }
        Set-DashboardControlAccessibility -Control $refreshButton -Name 'Refresh financial news' `
            -Description 'Refresh the configured news sources without changing the selected filters.'
        $refreshButton.HorizontalAlignment = 'Stretch'; $refreshButton.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
        $refreshNewsCommand = Get-Command Refresh-NewsPanel -CommandType Function -ErrorAction Stop
        $refreshButton.Add_Click({ & $refreshNewsCommand }.GetNewClosure())
        $marketDataContent.Children.Add($refreshButton) | Out-Null

        $filterExpander = New-Object System.Windows.Controls.Expander
        $filterExpander.Header = "Filters: $(@($script:newsFilters.Sources).Count)/$(@($filterOptions.Sources).Count) sources, $(@($script:newsFilters.Categories).Count)/$(@($filterOptions.Categories).Count) categories"
        $filterExpander.FontSize = 10
        $filterExpander.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $filterExpander.IsExpanded = [bool]$script:newsFilters.Expanded
        $filterExpander.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
        Set-DashboardControlAccessibility -Control $filterExpander -Name 'News filters' `
            -Description 'Show or hide the news source and category filters.'
        $filterExpander.Add_Expanded({ $script:newsFilters.Expanded = $true })
        $filterExpander.Add_Collapsed({ $script:newsFilters.Expanded = $false })
        $filterHost = New-Object System.Windows.Controls.StackPanel
        $filterHost.Margin = [System.Windows.Thickness]::new(4, 2, 0, 0)
        $filterExpander.Content = $filterHost
        $marketDataContent.Children.Add($filterExpander) | Out-Null

        foreach ($filterGroup in @(
                @{ Label = 'Sources'; Values = @($filterOptions.Sources); Selected = 'Sources' },
                @{ Label = 'Categories'; Values = @($filterOptions.Categories); Selected = 'Categories' }
            )) {
            $filterPanel = New-Object System.Windows.Controls.WrapPanel
            $filterPanel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 3)
            $filterLabel = New-Object System.Windows.Controls.TextBlock
            $filterLabel.Text = "$($filterGroup.Label): "; $filterLabel.FontSize = 9; $filterLabel.Foreground = $Converter.ConvertFromString('#AAAAAA')
            $filterLabel.VerticalAlignment = 'Center'
            $filterPanel.Children.Add($filterLabel) | Out-Null
            foreach ($filterValue in $filterGroup.Values) {
                $checkBox = New-Object System.Windows.Controls.CheckBox
                $checkBox.Content = $filterValue; $checkBox.Tag = $filterGroup.Selected; $checkBox.FontSize = 9
                $checkBox.Foreground = $Converter.ConvertFromString('#AAAAAA'); $checkBox.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
                $checkBox.IsChecked = $script:newsFilters[$filterGroup.Selected] -contains $filterValue
                Set-DashboardControlAccessibility -Control $checkBox -Name "News $($filterGroup.Label) filter: $filterValue" `
                    -Description "Include or exclude $filterValue in the displayed news."
                $checkBox.Add_Checked({
                        param($controlSender, $eventArgs)
                        $selected = $script:newsFilters[$controlSender.Tag]
                        if ($selected -notcontains [string]$controlSender.Content) {
                            $script:newsFilters[$controlSender.Tag] = @($selected) + [string]$controlSender.Content
                        }
                        Update-MarketDataContent
                    })
                $checkBox.Add_Unchecked({
                        param($controlSender, $eventArgs)
                        $script:newsFilters[$controlSender.Tag] = @($script:newsFilters[$controlSender.Tag] | Where-Object { $_ -ne [string]$controlSender.Content })
                        Update-MarketDataContent
                    })
                $filterPanel.Children.Add($checkBox) | Out-Null
            }
            $filterHost.Children.Add($filterPanel) | Out-Null
        }

        Add-MarketSeparator -Converter $Converter
        if (-not $news) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($script:newsCache.IsRefreshing) { 'Loading financial news...' } else { 'News unavailable — check internet connection' }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            Add-MarketSeparator -Converter $Converter
            Add-NewsStatus -Converter $Converter
            return
        }

        $filteredNews = @($news | Where-Object {
                @($script:newsFilters.Sources) -contains [string]$_.Source -and
                @($script:newsFilters.Categories) -contains [string]$_.Category
            })
        if (-not $filteredNews) {
            $emptyFilter = New-Object System.Windows.Controls.TextBlock
            $emptyFilter.Text = 'No stories match the selected filters'
            $emptyFilter.Foreground = $Converter.ConvertFromString('#AAAAAA'); $emptyFilter.FontSize = 11
            $emptyFilter.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($emptyFilter) | Out-Null
        }

        foreach ($item in $filteredNews) {
            $panel = New-Object System.Windows.Controls.StackPanel
            $panel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)
            $panel.Cursor = [System.Windows.Input.Cursors]::Hand

            $title = New-Object System.Windows.Controls.TextBlock
            $title.Text = $item.Title
            $title.FontSize = 11; $title.Foreground = $Converter.ConvertFromString('#E0E0E0')
            $title.TextWrapping = 'Wrap'; $title.MaxHeight = 36
            $panel.Children.Add($title) | Out-Null

            $meta = New-Object System.Windows.Controls.TextBlock
            $publishedAt = if ($null -ne $item.PSObject.Properties['Published']) {
                $item.Published
            }
            $retrievedAt = if ($null -ne $item.PSObject.Properties['RetrievedAt']) {
                $item.RetrievedAt
            }
            $publishedText = if ($null -ne $publishedAt) {
                "Published $(Format-RelativeTime -Time $publishedAt)"
            }
            else {
                'Publication time unknown'
            }
            $retrievedText = if ($null -ne $retrievedAt) {
                "Retrieved $(Format-RelativeTime -Time $retrievedAt)"
            }
            else {
                'Retrieval time unavailable'
            }
            $category = if ($item.Category) { " | $($item.Category)" } else { '' }
            $meta.Text = "$($item.Source)$category | $publishedText | $retrievedText"
            $meta.FontSize = 9; $meta.Foreground = $Converter.ConvertFromString('#AAAAAA')
            $meta.Margin = [System.Windows.Thickness]::new(0, 2, 0, 0)
            $panel.Children.Add($meta) | Out-Null

            $articleButton = New-DashboardNewsArticleButton -Content $panel -Metadata $meta `
                -Title $item.Title -Source $item.Source -Uri $item.Link
            if ($script:useFixtureData) {
                $articleButton.IsEnabled = $false
                $articleButton.ToolTip = 'Fixture news links are not available in offline demo mode.'
            }
            $marketDataContent.Children.Add($articleButton) | Out-Null
        }

        Add-MarketSeparator -Converter $Converter
        Add-NewsStatus -Converter $Converter
    }

    function Add-MarketRefreshStatus {
        param($Converter, [string]$Kind)

        $entry = $script:marketRefreshState.Entries[$Kind]
        $cache = $entry.Cache
        $lastSuccess = if ($cache.LastFetch -gt [datetime]::MinValue) {
            "$($cache.LastFetch.ToString('yyyy-MM-dd HH:mm:ss')) ($(Format-RelativeTime -Time $cache.LastFetch))"
        } else { 'never' }
        $status = New-Object System.Windows.Controls.TextBlock
        $status.Tag = 'MarketRefreshStatus'
        $status.Text = if ($script:useFixtureData) {
            'TEST FIXTURE | Synthetic offline data; no provider request was made.'
        }
        else {
            "$($cache.Status) | Source: $($entry.Profile.Source) | Last successful: $lastSuccess"
        }
        if ($cache.IsRefreshing) { $status.Text = "Refreshing | $($status.Text)" }
        if ($cache.RetryAtUtc) { $status.Text = "Waiting until $($cache.RetryAtUtc.ToLocalTime().ToString('HH:mm:ss')) | $($status.Text)" }
        if ($cache.Error) {
            $label = if ($cache.Status -eq 'Partial') { 'Limitation' } else { 'Refresh failed' }
            $status.Text += " | $label`: $($cache.Error)"
        }
        $status.FontSize = 9
        $status.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $status.TextWrapping = 'Wrap'
        $status.Margin = [System.Windows.Thickness]::new(0, 6, 0, 0)
        $marketDataContent.Children.Add($status) | Out-Null
    }

    function Render-FxPanel {
        param($Converter)

        # Base currency selector row
        $selectorGrid = New-Object System.Windows.Controls.Grid
        $sc1 = New-Object System.Windows.Controls.ColumnDefinition; $sc1.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
        $sc2 = New-Object System.Windows.Controls.ColumnDefinition; $sc2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $selectorGrid.ColumnDefinitions.Add($sc1); $selectorGrid.ColumnDefinitions.Add($sc2)
        $selectorGrid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

        $lblBase = New-Object System.Windows.Controls.TextBlock
        $lblBase.Text = 'Base Currency: '; $lblBase.FontSize = 11; $lblBase.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $lblBase.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($lblBase, 0)
        $selectorGrid.Children.Add($lblBase) | Out-Null

        $cmbFxBase = New-ThemedComboBox -AccessibleName 'FX base currency' `
            -Description 'Choose the base currency for reference exchange rates.'
        $fxCurrencies = @('USD', 'EUR', 'GBP', 'JPY', 'CHF', 'CAD', 'AUD', 'CNY', 'HKD', 'SGD', 'INR', 'BRL', 'ZAR', 'MXN')
        foreach ($cur in $fxCurrencies) { $cmbFxBase.Items.Add($cur) | Out-Null }
        $cmbFxBase.SelectedItem = $script:fxBaseCurrency
        $cmbFxBase.IsEnabled = -not $script:useFixtureData
        $cmbFxBase.Add_SelectionChanged({
                param($sender, $e)
                $script:fxBaseCurrency = $sender.SelectedItem.ToString()
                $script:fxCache.Data = $null  # Invalidate cache
                Update-MarketDataContent
            })
        [System.Windows.Controls.Grid]::SetColumn($cmbFxBase, 1)
        $selectorGrid.Children.Add($cmbFxBase) | Out-Null
        $marketDataContent.Children.Add($selectorGrid) | Out-Null

        $fx = Get-ForexRates -BaseCurrency $script:fxBaseCurrency
        if (-not $fx) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($script:fxCache.IsRefreshing) { 'Loading FX data...' } else { 'FX data unavailable — see source status below' }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            Add-MarketRefreshStatus -Converter $Converter -Kind FX
            return
        }

        # Header
        $hdr = New-Object System.Windows.Controls.TextBlock
        $hdr.Text = "Base: $($fx.Base) | Reference date: $($fx.Date)"
        $hdr.FontSize = 10; $hdr.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $hdr.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
        $marketDataContent.Children.Add($hdr) | Out-Null

        foreach ($rate in $fx.Rates) {
            Add-MarketDataRow -Converter $Converter -Left "$($fx.Base)/$($rate.Currency)" -Right "$($rate.Rate)"
        }

        Add-MarketSeparator -Converter $Converter
        $footer = New-Object System.Windows.Controls.TextBlock
        $footer.Text = if ($script:useFixtureData) {
            'Source: TEST FIXTURE | Synthetic offline data'
        }
        else {
            $fxSources = @($fx.Rates | ForEach-Object Source | Where-Object { $_ } | Select-Object -Unique)
            $primarySource = @($fxSources | Where-Object { $_ -ne 'Alpha Vantage' })[0]
            if (-not $primarySource) { $primarySource = $fxSources[0] }
            $avNote = if ('Alpha Vantage' -in $fxSources -and $primarySource -ne 'Alpha Vantage') {
                ' | Extra pairs: Alpha Vantage (refreshed once a day)'
            } else { '' }
            "Source: $primarySource | Reference date: $($fx.Date) | Retrieved: $(Format-RelativeTime -Time $script:fxCache.LastFetch) | Daily reference rates, not live quotes$avNote"
        }
        $footer.FontSize = 9; $footer.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $footer.TextWrapping = 'Wrap'
        $marketDataContent.Children.Add($footer) | Out-Null
        Add-MarketRefreshStatus -Converter $Converter -Kind FX
    }

    function Render-CryptoPanel {
        param($Converter)

        # Currency selector row
        $selectorGrid = New-Object System.Windows.Controls.Grid
        $sc1 = New-Object System.Windows.Controls.ColumnDefinition; $sc1.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
        $sc2 = New-Object System.Windows.Controls.ColumnDefinition; $sc2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $selectorGrid.ColumnDefinitions.Add($sc1); $selectorGrid.ColumnDefinitions.Add($sc2)
        $selectorGrid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

        $lblCur = New-Object System.Windows.Controls.TextBlock
        $lblCur.Text = 'Display Currency: '; $lblCur.FontSize = 11; $lblCur.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $lblCur.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($lblCur, 0)
        $selectorGrid.Children.Add($lblCur) | Out-Null

        $cmbCryptoCur = New-ThemedComboBox -AccessibleName 'Cryptocurrency display currency' `
            -Description 'Choose the currency used to display cryptocurrency prices.'
        $cryptoCurrencies = @(
            @{ Display = 'USD ($)'; Value = 'usd' },
            @{ Display = 'EUR (€)'; Value = 'eur' },
            @{ Display = 'GBP (£)'; Value = 'gbp' },
            @{ Display = 'JPY (¥)'; Value = 'jpy' },
            @{ Display = 'CHF'; Value = 'chf' },
            @{ Display = 'CAD (C$)'; Value = 'cad' },
            @{ Display = 'AUD (A$)'; Value = 'aud' },
            @{ Display = 'CNY (¥)'; Value = 'cny' },
            @{ Display = 'BTC'; Value = 'btc' }
        )
        $selectedIdx = 0
        for ($i = 0; $i -lt $cryptoCurrencies.Count; $i++) {
            $cmbCryptoCur.Items.Add($cryptoCurrencies[$i].Display) | Out-Null
            if ($cryptoCurrencies[$i].Value -eq $script:cryptoCurrency) { $selectedIdx = $i }
        }
        $cmbCryptoCur.SelectedIndex = $selectedIdx
        $cmbCryptoCur.IsEnabled = -not $script:useFixtureData
        $cmbCryptoCur.Tag = $cryptoCurrencies
        $cmbCryptoCur.Add_SelectionChanged({
                param($sender, $e)
                $currencies = $sender.Tag
                $script:cryptoCurrency = $currencies[$sender.SelectedIndex].Value
                $script:cryptoCache.Data = $null  # Invalidate cache
                Update-MarketDataContent
            })
        [System.Windows.Controls.Grid]::SetColumn($cmbCryptoCur, 1)
        $selectorGrid.Children.Add($cmbCryptoCur) | Out-Null
        $marketDataContent.Children.Add($selectorGrid) | Out-Null

        $crypto = Get-CryptoPrices -VsCurrency $script:cryptoCurrency
        if (-not $crypto) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($script:cryptoCache.IsRefreshing) {
                'Loading crypto data...'
            }
            elseif (-not $script:credentialConfigured.CoinMarketCap) {
                'Enter a CoinMarketCap API key in Settings to view crypto data.'
            }
            else {
                'Crypto data unavailable — see source status below'
            }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            Add-MarketRefreshStatus -Converter $Converter -Kind Crypto
            return
        }

        # Currency symbol for display
        $curSymbol = switch ($script:cryptoCurrency) {
            'usd' { '$' }
            'eur' { [char]0x20AC }
            'gbp' { [char]0x00A3 }
            'jpy' { [char]0x00A5 }
            'cny' { [char]0x00A5 }
            'cad' { 'C$' }
            'aud' { 'A$' }
            'btc' { [char]0x20BF }
            default { '' }
        }

        $observation = if ($script:useFixtureData) { $null } else {
            Get-MarketQuoteObservationSummary -Quotes @($crypto)
        }
        $coinIndex = -1
        foreach ($coin in $crypto) {
            $coinIndex++
            $changeColor = if ($coin.Change24h -ge 0) { '#00CC66' } else { '#FF4444' }
            $arrow = if ($coin.Change24h -ge 0) { [char]0x25B2 } else { [char]0x25BC }
            $priceStr = if ($coin.Price -ge 1) { "$curSymbol$($coin.Price.ToString('N2'))" } else { "$curSymbol$($coin.Price.ToString('N6'))" }

            $grid = New-Object System.Windows.Controls.Grid
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(50, [System.Windows.GridUnitType]::Pixel)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
            $c3 = New-Object System.Windows.Controls.ColumnDefinition; $c3.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
            $grid.ColumnDefinitions.Add($c1); $grid.ColumnDefinitions.Add($c2); $grid.ColumnDefinitions.Add($c3)
            $grid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)

            $lblSym = New-Object System.Windows.Controls.TextBlock
            $lblSym.Text = $coin.Symbol; $lblSym.FontSize = 11; $lblSym.FontWeight = [System.Windows.FontWeights]::Bold
            $lblSym.Foreground = $Converter.ConvertFromString('#E0E0E0'); $lblSym.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblSym, 0)
            $grid.Children.Add($lblSym) | Out-Null

            $lblPrice = New-Object System.Windows.Controls.TextBlock
            $lblPrice.Text = $priceStr; $lblPrice.FontSize = 11
            $lblPrice.Foreground = $Converter.ConvertFromString('#E0E0E0')
            $lblPrice.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas'); $lblPrice.HorizontalAlignment = 'Right'
            $lblPrice.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblPrice, 1)
            $grid.Children.Add($lblPrice) | Out-Null

            $lblChange = New-Object System.Windows.Controls.TextBlock
            $lblChange.Text = " $arrow $($coin.Change24h)%"; $lblChange.FontSize = 10
            $lblChange.Foreground = $Converter.ConvertFromString($changeColor)
            $lblChange.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
            $lblChange.VerticalAlignment = 'Center'; $lblChange.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($lblChange, 2)
            $grid.Children.Add($lblChange) | Out-Null

            if ($observation) {
                $label = $observation.Labels[$coinIndex]
                $grid.ToolTip = $label.Text
                [System.Windows.Automation.AutomationProperties]::SetHelpText($grid, $label.Text)
                if ($label.State -ne 'fresh') {
                    $lblChange.Text += if ($label.State -eq 'stale') { ' (stale)' } else { ' (no time)' }
                    $lblPrice.Foreground = $Converter.ConvertFromString('#AAAAAA')
                }
            }

            $marketDataContent.Children.Add($grid) | Out-Null
        }

        Add-MarketSeparator -Converter $Converter
        $footer = New-Object System.Windows.Controls.TextBlock
        $footer.Text = if ($script:useFixtureData) {
            'Source: TEST FIXTURE | Synthetic offline data'
        }
        else {
            "Source: CoinMarketCap | $($observation.Text) | Retrieved: $(Format-RelativeTime -Time $script:cryptoCache.LastFetch)"
        }
        $footer.FontSize = 9; $footer.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $footer.TextWrapping = 'Wrap'
        $marketDataContent.Children.Add($footer) | Out-Null
        Add-MarketRefreshStatus -Converter $Converter -Kind Crypto
    }

    function Render-IndicesPanel {
        param($Converter)
        $fredDisplay = if (-not $script:useFixtureData -and $script:marketRefreshState.SourceRegister) {
            Get-SourcePolicyDecision -Sources $script:marketRefreshState.SourceRegister.sources -SourceId 'fred' -Use display
        }
        $apiKey = if ($fredDisplay -and -not $fredDisplay.allowed) { $null } else { Get-DashboardApiKeyForRequest -CredentialName 'Fred' }
        if (-not $script:useFixtureData -and [string]::IsNullOrWhiteSpace($apiKey)) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($fredDisplay -and -not $fredDisplay.allowed) {
                'Index data is unavailable because the FRED source is not approved in the data-source register.'
            } else {
                'Enter a free FRED API key in Settings to view index data.'
            }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            return
        }

        $indices = Get-StockIndices -ApiKey $apiKey
        if (-not $indices -or $indices.Count -eq 0) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($script:indicesCache.IsRefreshing) {
                'Loading index data...'
            } elseif ($script:indicesCache.RetryAtUtc) {
                'Waiting for provider allowance before loading index data...'
            } else {
                'Index data unavailable — see source status below'
            }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            Add-MarketRefreshStatus -Converter $Converter -Kind Indices
            return
        }

        foreach ($idx in $indices) {
            $changeColor = if ($idx.Change -ge 0) { '#00CC66' } else { '#FF4444' }
            $arrow = if ($idx.Change -ge 0) { [char]0x25B2 } else { [char]0x25BC }

            $grid = New-Object System.Windows.Controls.Grid
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
            $c3 = New-Object System.Windows.Controls.ColumnDefinition; $c3.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
            $grid.ColumnDefinitions.Add($c1); $grid.ColumnDefinitions.Add($c2); $grid.ColumnDefinitions.Add($c3)
            $grid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)

            $lblName = New-Object System.Windows.Controls.TextBlock
            $lblName.Text = if ($idx.AsOf) { "$($idx.Name) ($($idx.AsOf))" } else { $idx.Name }; $lblName.FontSize = 11
            $lblName.Foreground = $Converter.ConvertFromString('#E0E0E0'); $lblName.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblName, 0)
            $grid.Children.Add($lblName) | Out-Null

            $lblPrice = New-Object System.Windows.Controls.TextBlock
            $lblPrice.Text = $idx.Price.ToString('N2'); $lblPrice.FontSize = 11
            $lblPrice.Foreground = $Converter.ConvertFromString('#E0E0E0')
            $lblPrice.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas'); $lblPrice.HorizontalAlignment = 'Right'
            $lblPrice.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblPrice, 1)
            $grid.Children.Add($lblPrice) | Out-Null

            $lblChange = New-Object System.Windows.Controls.TextBlock
            $lblChange.Text = " $arrow $($idx.Change)%"; $lblChange.FontSize = 10
            $lblChange.Foreground = $Converter.ConvertFromString($changeColor)
            $lblChange.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
            $lblChange.VerticalAlignment = 'Center'; $lblChange.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($lblChange, 2)
            $grid.Children.Add($lblChange) | Out-Null

            $marketDataContent.Children.Add($grid) | Out-Null
        }

        Add-MarketSeparator -Converter $Converter
        $footer = New-Object System.Windows.Controls.TextBlock
        $footer.Text = if ($script:useFixtureData) {
            'Source: TEST FIXTURE | Synthetic offline data'
        }
        else {
            $etfNote = if (@($indices | Where-Object Source -eq 'Alpha Vantage').Count) {
                ' | ETF proxies: Alpha Vantage (fund prices that track regional markets, not index levels; free tier, refreshed once a day)'
            } else { '' }
            "Source: FRED, Federal Reserve Bank of St. Louis (daily closes; index values are copyrighted, personal use only) | Latest close: $(@($indices)[0].AsOf) | Retrieved: $(Format-RelativeTime -Time $script:indicesCache.LastFetch)$etfNote"
        }
        $footer.FontSize = 9; $footer.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $footer.TextWrapping = 'Wrap'
        $marketDataContent.Children.Add($footer) | Out-Null
        Add-MarketRefreshStatus -Converter $Converter -Kind Indices
    }

    function Render-CommoditiesPanel {
        param($Converter)
        $fredDisplay = if (-not $script:useFixtureData -and $script:marketRefreshState.SourceRegister) {
            Get-SourcePolicyDecision -Sources $script:marketRefreshState.SourceRegister.sources -SourceId 'fred' -Use display
        }
        $apiKey = if ($fredDisplay -and -not $fredDisplay.allowed) { $null } else { Get-DashboardApiKeyForRequest -CredentialName 'Fred' }
        if (-not $script:useFixtureData -and [string]::IsNullOrWhiteSpace($apiKey)) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($fredDisplay -and -not $fredDisplay.allowed) {
                'Commodity data is unavailable because the FRED source is not approved in the data-source register.'
            } else {
                'Enter a free FRED API key in Settings to view commodity data.'
            }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            return
        }

        # Currency selector row
        $selectorGrid = New-Object System.Windows.Controls.Grid
        $sc1 = New-Object System.Windows.Controls.ColumnDefinition; $sc1.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
        $sc2 = New-Object System.Windows.Controls.ColumnDefinition; $sc2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $selectorGrid.ColumnDefinitions.Add($sc1); $selectorGrid.ColumnDefinitions.Add($sc2)
        $selectorGrid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

        $lblCur = New-Object System.Windows.Controls.TextBlock
        $lblCur.Text = 'Display Currency: '; $lblCur.FontSize = 11; $lblCur.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $lblCur.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($lblCur, 0)
        $selectorGrid.Children.Add($lblCur) | Out-Null

        $cmbCommodityCur = New-ThemedComboBox -AccessibleName 'Commodity display currency' `
            -Description 'Choose the requested currency for commodity prices. Conversion failures remain labelled in USD.'
        $commodityCurrencies = @(
            @{ Display = 'USD ($)'; Value = 'USD'; Symbol = '$' },
            @{ Display = 'EUR (€)'; Value = 'EUR'; Symbol = [string][char]0x20AC },
            @{ Display = 'GBP (£)'; Value = 'GBP'; Symbol = [string][char]0x00A3 },
            @{ Display = 'JPY (¥)'; Value = 'JPY'; Symbol = [string][char]0x00A5 },
            @{ Display = 'CHF'; Value = 'CHF'; Symbol = 'CHF ' },
            @{ Display = 'CAD (C$)'; Value = 'CAD'; Symbol = 'C$' },
            @{ Display = 'AUD (A$)'; Value = 'AUD'; Symbol = 'A$' },
            @{ Display = 'CNY (¥)'; Value = 'CNY'; Symbol = [string][char]0x00A5 }
        )
        $selectedIdx = 0
        for ($i = 0; $i -lt $commodityCurrencies.Count; $i++) {
            $cmbCommodityCur.Items.Add($commodityCurrencies[$i].Display) | Out-Null
            if ($commodityCurrencies[$i].Value -eq $script:commodityBaseCurrency) { $selectedIdx = $i }
        }
        $cmbCommodityCur.SelectedIndex = $selectedIdx
        $cmbCommodityCur.IsEnabled = -not $script:useFixtureData
        $cmbCommodityCur.Tag = $commodityCurrencies
        $cmbCommodityCur.Add_SelectionChanged({
                param($sender, $e)
                $currencies = $sender.Tag
                $script:commodityBaseCurrency = $currencies[$sender.SelectedIndex].Value
                $script:commoditiesCache.Data = $null  # Invalidate cache
                Update-MarketDataContent
            })
        [System.Windows.Controls.Grid]::SetColumn($cmbCommodityCur, 1)
        $selectorGrid.Children.Add($cmbCommodityCur) | Out-Null
        $marketDataContent.Children.Add($selectorGrid) | Out-Null

        $commodities = Get-CommodityPrices -ApiKey $apiKey -BaseCurrency $script:commodityBaseCurrency
        if (-not $commodities -or $commodities.Count -eq 0) {
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($script:commoditiesCache.IsRefreshing) {
                'Loading commodity data...'
            } elseif ($script:commoditiesCache.RetryAtUtc) {
                'Waiting for provider allowance before loading commodity data...'
            } else {
                'Commodity data unavailable — see source status below'
            }
            $lbl.Foreground = $Converter.ConvertFromString('#AAAAAA'); $lbl.FontSize = 11; $lbl.TextWrapping = 'Wrap'
            $lbl.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
            $marketDataContent.Children.Add($lbl) | Out-Null
            Add-MarketRefreshStatus -Converter $Converter -Kind Commodities
            return
        }

        # Resolve currency symbol for display
        $displayCurrency = @($commodities)[0].Currency
        $curSymbol = ($commodityCurrencies | Where-Object { $_.Value -eq $displayCurrency } | Select-Object -First 1).Symbol
        if (-not $curSymbol) { $curSymbol = '$' }

        foreach ($cmd in $commodities) {
            $changeColor = if ($cmd.Change -ge 0) { '#00CC66' } else { '#FF4444' }
            $arrow = if ($cmd.Change -ge 0) { [char]0x25B2 } else { [char]0x25BC }

            $grid = New-Object System.Windows.Controls.Grid
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
            $c3 = New-Object System.Windows.Controls.ColumnDefinition; $c3.Width = [System.Windows.GridLength]::new(0, [System.Windows.GridUnitType]::Auto)
            $grid.ColumnDefinitions.Add($c1); $grid.ColumnDefinitions.Add($c2); $grid.ColumnDefinitions.Add($c3)
            $grid.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)

            $lblName = New-Object System.Windows.Controls.TextBlock
            $lblName.Text = if ($cmd.AsOf) { "$($cmd.Name) ($($cmd.AsOf))" } else { $cmd.Name }; $lblName.FontSize = 11
            $lblName.Foreground = $Converter.ConvertFromString('#E0E0E0'); $lblName.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblName, 0)
            $grid.Children.Add($lblName) | Out-Null

            $lblPrice = New-Object System.Windows.Controls.TextBlock
            $lblPrice.Text = "$curSymbol$($cmd.Price.ToString('N2'))"; $lblPrice.FontSize = 11
            $lblPrice.Foreground = $Converter.ConvertFromString('#E0E0E0')
            $lblPrice.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas'); $lblPrice.HorizontalAlignment = 'Right'
            $lblPrice.VerticalAlignment = 'Center'
            [System.Windows.Controls.Grid]::SetColumn($lblPrice, 1)
            $grid.Children.Add($lblPrice) | Out-Null

            $lblChange = New-Object System.Windows.Controls.TextBlock
            $lblChange.Text = " $arrow $($cmd.Change)%"; $lblChange.FontSize = 10
            $lblChange.Foreground = $Converter.ConvertFromString($changeColor)
            $lblChange.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
            $lblChange.VerticalAlignment = 'Center'; $lblChange.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($lblChange, 2)
            $grid.Children.Add($lblChange) | Out-Null

            $marketDataContent.Children.Add($grid) | Out-Null
        }

        Add-MarketSeparator -Converter $Converter
        $note = New-Object System.Windows.Controls.TextBlock
        $note.Text = if ($script:useFixtureData) {
            'Synthetic examples; not live or converted market prices.'
        }
        elseif ($displayCurrency -ne 'USD') {
            "Published in USD and converted to $displayCurrency with ECB euro reference rates. Spot prices are end-of-day; copper and wheat are monthly averages."
        }
        else {
            'Prices in USD. Spot prices are end-of-day; copper and wheat are monthly averages.'
        }
        $note.FontSize = 9; $note.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $note.TextWrapping = 'Wrap'; $note.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
        $marketDataContent.Children.Add($note) | Out-Null

        $footer = New-Object System.Windows.Controls.TextBlock
        $footer.Text = if ($script:useFixtureData) {
            'Source: TEST FIXTURE | Synthetic offline data'
        }
        else {
            "Source: FRED, Federal Reserve Bank of St. Louis (EIA and IMF data) | Retrieved: $(Format-RelativeTime -Time $script:commoditiesCache.LastFetch)"
        }
        $footer.FontSize = 9; $footer.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $footer.TextWrapping = 'Wrap'
        $marketDataContent.Children.Add($footer) | Out-Null
        Add-MarketRefreshStatus -Converter $Converter -Kind Commodities
    }

    function Update-StockResultPanel {
        if ($script:activeMarketTab -ne 'Stocks' -or -not $script:stockResultPanel) { return }
        $script:stockResultPanel.Children.Clear()
        $eligibleStockSources = if ($script:useFixtureData) { @('fixture-local') }
        else { Get-DashboardEligibleSourceIds -SourceIds @('alpha-vantage') }
        $hasEligibleSources = $script:useFixtureData -or 'alpha-vantage' -in $eligibleStockSources
        if ($script:stockWatchSymbols.Count -eq 0) {
            $empty = [System.Windows.Controls.TextBlock]::new()
            $empty.Text = 'Add a stock symbol or load a saved preset.'
            $empty.Foreground = $script:stockConverter.ConvertFromString('#AAAAAA')
            $empty.TextWrapping = 'Wrap'
            $script:stockResultPanel.Children.Add($empty) | Out-Null
            return
        }

        $hasKey = $script:useFixtureData -or ($hasEligibleSources -and
            -not [string]::IsNullOrWhiteSpace((Get-DashboardApiKeyForRequest -CredentialName 'AlphaVantage'))
        )
        foreach ($ticker in $script:stockWatchSymbols) {
            $cached = $script:stockQuoteCache[$ticker]
            if ($hasEligibleSources -and $cached -and $cached.Data) {
                $profile = $script:stockProfileCache[$ticker]
                $statistics = $script:stockStatsCache[$ticker]
                Render-SingleStockQuote -Quote $cached.Data -Profile $profile.Data -Statistics $statistics.Data `
                    -Panel $script:stockResultPanel -Converter $script:stockConverter
                $source = [System.Windows.Controls.TextBlock]::new()
                $source.Text = if ($script:useFixtureData) {
                    'Source: TEST FIXTURE | Synthetic offline quote; not live'
                }
                else {
                    "Source: Alpha Vantage | Fetched: $($cached.LastFetch.ToString('g')) (provider timing may vary)"
                }
                $source.Foreground = $script:stockConverter.ConvertFromString('#AAAAAA')
                $source.FontSize = 10
                $source.TextWrapping = 'Wrap'
                $source.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
                $script:stockResultPanel.Children.Add($source) | Out-Null
            }
            $message = if ($script:stockQuoteErrors.ContainsKey($ticker)) {
                "$ticker`: $($script:stockQuoteErrors[$ticker])"
            }
            elseif ($script:stockQuoteQuotaMessage) {
                "$ticker`: quote requests paused after a provider limit. Cached data is retained."
            }
            elseif (-not $hasKey) {
                if (-not $hasEligibleSources) {
                    "$ticker`: stock data is disabled until source display, cache, and retention rights are approved."
                }
                else {
                    "$ticker`: configure an Alpha Vantage key in Settings to retrieve a quote."
                }
            }
            elseif ($script:stockQuoteRequestTicker -eq $ticker) {
                "$ticker`: updating..."
            }
            elseif (-not $cached) {
                "$ticker`: waiting for quote..."
            }
            elseif (([datetime]::Now - $cached.LastFetch).TotalMinutes -ge 30) {
                "$ticker`: cached quote from $($cached.LastFetch.ToString('g')); refresh pending."
            }
            else { $null }
            if ($message) {
                $status = [System.Windows.Controls.TextBlock]::new()
                $status.Text = $message
                $status.Foreground = $script:stockConverter.ConvertFromString('#FFCC88')
                $status.FontSize = 10
                $status.TextWrapping = 'Wrap'
                $status.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
                $script:stockResultPanel.Children.Add($status) | Out-Null
            }
        }
    }

    function Start-NextStockQuote {
        if ($script:useFixtureData) {
            foreach ($ticker in $script:stockWatchSymbols) {
                Set-FixtureStockQuote -Ticker $ticker
            }
            return
        }
        if ($script:activeMarketTab -ne 'Stocks' -or $script:stockQuoteRequest -or
            $script:stockQuoteQuotaMessage -or [datetimeoffset]::UtcNow -lt $script:stockQuoteNextStartUtc) { return }
        $eligibleStockSources = @(Get-DashboardEligibleSourceIds -SourceIds @('alpha-vantage', 'twelve-data'))
        if ('alpha-vantage' -notin $eligibleStockSources) {
            $script:stockQuoteCache.Clear()
            $script:stockProfileCache.Clear()
            $script:stockStatsCache.Clear()
            $decision = Get-SourcePolicyDecision -Sources $script:sourceRightsRegister.sources -SourceId 'alpha-vantage' -Use display
            $plain = if ($decision.allowed) { "licence doesn't allow local caching" } else { ConvertTo-SourceRightsPlainReason -Reason $decision.reason }
            foreach ($ticker in $script:stockWatchSymbols) {
                $script:stockQuoteErrors[$ticker] = "Stock quotes are unavailable until Alpha Vantage display, cache, and retention rights are approved (Alpha Vantage: $plain). Adding an API key will not enable them."
            }
            return
        }
        $alphaKey = Get-DashboardApiKeyForRequest -CredentialName 'AlphaVantage'
        if ([string]::IsNullOrWhiteSpace($alphaKey)) { return }
        foreach ($ticker in $script:stockWatchSymbols) {
            $cached = $script:stockQuoteCache[$ticker]
            if ($script:stockQuoteErrors.ContainsKey($ticker) -or
                ($cached -and $cached.Data -and ([datetime]::Now - $cached.LastFetch).TotalMinutes -lt 30)) {
                continue
            }
            try {
                if (-not $script:stockQuoteCoordinator) {
                    $script:stockQuoteCoordinator = New-RefreshCoordinator -MaxConcurrency 1
                }
                $profileCache = @{}
                $statsCache = @{}
                if ($script:stockProfileCache.ContainsKey($ticker)) { $profileCache[$ticker] = $script:stockProfileCache[$ticker] }
                if ($script:stockStatsCache.ContainsKey($ticker)) { $statsCache[$ticker] = $script:stockStatsCache[$ticker] }
                $twelveKey = if ('twelve-data' -in $eligibleStockSources) { Get-DashboardApiKeyForRequest -CredentialName 'TwelveData' }
                $script:stockQuoteRequest = Start-RefreshRequest -Coordinator $script:stockQuoteCoordinator `
                    -Key "stock|$ticker" -SourceId 'AlphaVantage' -WorkerScript $script:stockWorker `
                    -ArgumentList @($script:stockWorkerDefinitions, $ticker, $alphaKey, $twelveKey, $profileCache, $statsCache)
                $script:stockQuoteRequestTicker = $ticker
                $script:stockQuoteNextStartUtc = [datetimeoffset]::UtcNow.AddMilliseconds(1100)
            }
            catch {
                $script:stockQuoteErrors[$ticker] = 'Could not start quote refresh. Try adding the symbol again.'
                Write-Warning "Stock quote refresh could not start ($($_.Exception.GetType().Name))."
                continue
            }
            break
        }
    }

    function Complete-StockQuote {
        if (-not $script:stockQuoteRequest) {
            Start-NextStockQuote
            if ($script:stockQuoteRequest) { Update-StockResultPanel }
            return
        }
        if (-not $script:stockQuoteRequest.AsyncResult.IsCompleted) { return }
        $ticker = $script:stockQuoteRequestTicker
        try {
            $response = Receive-RefreshRequest -Request $script:stockQuoteRequest -TimeoutSeconds 1
            if ($response.status -eq 'completed' -and $response.result.QuoteStatus -eq 'quota') {
                $script:stockQuoteQuotaMessage = $response.result.QuoteError
                $script:stockWatchStatus.Text = 'Provider limit reached; further quote requests are paused. Wait for your allowance to reset, then add a symbol again to retry.'
            }
            if ($response.status -eq 'completed' -and $response.result.Quote) {
                $script:stockQuoteCache[$ticker] = @{ Data = $response.result.Quote; LastFetch = [datetime]::Now }
                if ($response.result.ProfileCache.ContainsKey($ticker)) {
                    $script:stockProfileCache[$ticker] = $response.result.ProfileCache[$ticker]
                }
                if ($response.result.StatsCache.ContainsKey($ticker)) {
                    $script:stockStatsCache[$ticker] = $response.result.StatsCache[$ticker]
                }
                $script:stockQuoteErrors.Remove($ticker)
            }
            elseif ($script:stockWatchSymbols.Contains($ticker)) {
                if ($response.status -eq 'completed' -and $response.result.QuoteError) {
                    $script:stockQuoteErrors[$ticker] = if ($response.result.QuoteStatus -eq 'quota') {
                        "$($response.result.QuoteError) Requests paused; wait for your allowance to reset before retrying."
                    }
                    else { "$($response.result.QuoteError) Add it again to retry." }
                }
                else {
                    $script:stockQuoteErrors[$ticker] = "Quote refresh $($response.status). Add it again to retry."
                }
            }
        }
        catch {
            if ($script:stockWatchSymbols.Contains($ticker)) {
                $script:stockQuoteErrors[$ticker] = 'Quote refresh failed. Add the symbol again to retry.'
            }
            Write-Warning "Stock quote refresh failed ($($_.Exception.GetType().Name))."
        }
        finally {
            $script:stockQuoteRequest = $null
            $script:stockQuoteRequestTicker = $null
        }
        Start-NextStockQuote
        Update-StockResultPanel
    }

    function Add-StockWatchSymbol {
        param([string]$Symbol)
        try {
            $ticker = ConvertTo-StockWatchSymbol -Symbol $Symbol
        }
        catch {
            $script:stockWatchStatus.Text = $_.Exception.Message
            return
        }
        if (-not $script:stockWatchSymbols.Contains($ticker)) {
            $script:stockWatchSymbols.Add($ticker)
        }
        if ($script:useFixtureData) {
            Set-FixtureStockQuote -Ticker $ticker
        }
        $script:stockQuoteErrors.Remove($ticker)
        $script:stockQuoteQuotaMessage = $null
        $script:stockWatchStatus.Text = "$ticker added to the current list."
        Start-NextStockQuote
        Update-StockResultPanel
    }

    function Render-StocksPanel {
        param($Converter)
        $previousPreset = if ($script:stockPresetSelector) { $script:stockPresetSelector.SelectedItem }
        else { $script:stockWatchlistStore.Default }
        $previousPresetName = if ($script:stockPresetName) { $script:stockPresetName.Text } else { '' }

        # Search box
        $searchPanel = New-Object System.Windows.Controls.StackPanel
        $searchPanel.Orientation = 'Horizontal'; $searchPanel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

        $txtTicker = New-Object System.Windows.Controls.TextBox
        $txtTicker.Width = 120; $txtTicker.Background = $Converter.ConvertFromString('#16213E')
        $txtTicker.Foreground = $Converter.ConvertFromString('#E0E0E0'); $txtTicker.BorderBrush = $Converter.ConvertFromString('#0F3460')
        $txtTicker.Padding = [System.Windows.Thickness]::new(5, 3, 5, 3); $txtTicker.FontSize = 12
        $txtTicker.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
        $txtTicker.ToolTip = 'Enter ticker symbol (e.g. AAPL, MSFT)'
        Set-DashboardControlAccessibility -Control $txtTicker -Name 'Stock ticker symbol' `
            -Description 'Enter a stock symbol and press Enter or choose Add.'
        $searchPanel.Children.Add($txtTicker) | Out-Null

        $btnSearch = New-Object System.Windows.Controls.Button
        $btnSearch.Content = ' Add '; $btnSearch.Background = $Converter.ConvertFromString('#0F3460')
        $btnSearch.Foreground = $Converter.ConvertFromString('#E0E0E0'); $btnSearch.BorderBrush = $Converter.ConvertFromString('#00CC66')
        $btnSearch.Padding = [System.Windows.Thickness]::new(8, 3, 8, 3); $btnSearch.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
        $btnSearch.FontSize = 11; $btnSearch.Cursor = [System.Windows.Input.Cursors]::Hand
        $btnSearch.ToolTip = 'Add this symbol to the current stock list.'
        Set-DashboardControlAccessibility -Control $btnSearch -Name 'Add stock to watchlist' `
            -Description 'Add the entered symbol without clearing stocks already in the watchlist.'
        $searchPanel.Children.Add($btnSearch) | Out-Null

        $marketDataContent.Children.Add($searchPanel) | Out-Null

        $presetRow = [System.Windows.Controls.WrapPanel]::new()
        $presetRow.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
        $presetName = [System.Windows.Controls.TextBox]::new()
        $presetName.Width = 110
        $presetName.Background = $Converter.ConvertFromString('#16213E')
        $presetName.Foreground = $Converter.ConvertFromString('#E0E0E0')
        $presetName.BorderBrush = $Converter.ConvertFromString('#0F3460')
        $presetName.Padding = [System.Windows.Thickness]::new(5, 3, 5, 3)
        $presetName.ToolTip = 'Enter a name to save the current stock list as a preset.'
        $presetName.Text = $previousPresetName
        Set-DashboardControlAccessibility -Control $presetName -Name 'Stock preset name' `
            -Description 'Enter a name for the saved stock watchlist preset.'
        $presetRow.Children.Add($presetName) | Out-Null

        $presetSelector = New-ThemedComboBox -AccessibleName 'Saved stock presets' `
            -Description 'Choose a saved stock watchlist preset.'
        $presetSelector.Width = 130
        $presetSelector.Margin = [System.Windows.Thickness]::new(4, 0, 0, 4)
        $presetSelector.ToolTip = 'Choose a saved stock preset.'
        [System.Windows.Automation.AutomationProperties]::SetName($presetSelector, 'Saved stock presets')
        foreach ($name in @($script:stockWatchlistStore.Presets.Keys | Sort-Object)) {
            $presetSelector.Items.Add($name) | Out-Null
        }
        if ($previousPreset) { $presetSelector.SelectedItem = $previousPreset }
        $presetRow.Children.Add($presetSelector) | Out-Null
        $marketDataContent.Children.Add($presetRow) | Out-Null
        $script:stockPresetName = $presetName
        $script:stockPresetSelector = $presetSelector

        $actionRow = [System.Windows.Controls.WrapPanel]::new()
        $actionRow.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
        foreach ($action in @(
                @{ Name = 'Clear'; Tip = 'Clear the current stock list without deleting saved presets.' },
                @{ Name = 'Save'; Tip = 'Save the current stock list under the entered preset name.' },
                @{ Name = 'Load'; Tip = 'Replace the current list with the selected preset.' },
                @{ Name = 'Set default'; Tip = 'Load the selected preset automatically on dashboard startup.' }
            )) {
            $button = [System.Windows.Controls.Button]::new()
            $button.Content = $action.Name
            $button.Tag = $action.Name
            $button.ToolTip = $action.Tip
            Set-DashboardControlAccessibility -Control $button -Name "Stock watchlist: $($action.Name)" -Description $action.Tip
            $button.Background = $Converter.ConvertFromString('#0F3460')
            $button.Foreground = $Converter.ConvertFromString('#E0E0E0')
            $button.BorderBrush = $Converter.ConvertFromString('#00CC66')
            $button.Padding = [System.Windows.Thickness]::new(6, 3, 6, 3)
            $button.Margin = [System.Windows.Thickness]::new(0, 0, 4, 4)
            $button.Add_Click({
                    switch ($this.Tag) {
                        'Clear' {
                            $script:stockWatchSymbols.Clear()
                            $script:stockQuoteErrors.Clear()
                            $script:stockWatchStatus.Text = 'Current stock list cleared. Saved presets were kept.'
                            Update-StockResultPanel
                        }
                        'Save' {
                            if ($script:stockWatchlistError) {
                                $script:stockWatchStatus.Text = $script:stockWatchlistError
                                break
                            }
                            $name = $script:stockPresetName.Text.Trim()
                            if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 64) {
                                $script:stockWatchStatus.Text = 'Enter a preset name of up to 64 characters.'
                                break
                            }
                            if ($script:stockWatchlistStore.Presets.ContainsKey($name)) {
                                $name = @($script:stockWatchlistStore.Presets.Keys | Where-Object { $_ -ieq $name })[0]
                                $answer = [System.Windows.MessageBox]::Show(
                                    "Replace saved preset '$name'?", 'Stock preset',
                                    [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Question)
                                if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { break }
                            }
                            $updated = New-StockWatchlistStore
                            foreach ($key in $script:stockWatchlistStore.Presets.Keys) {
                                $updated.Presets[$key] = @($script:stockWatchlistStore.Presets[$key])
                            }
                            $updated.Default = $script:stockWatchlistStore.Default
                            $updated.Presets[$name] = @($script:stockWatchSymbols.ToArray())
                            try {
                                Write-StockWatchlistStore -Path $script:stockWatchlistPath -Store $updated
                                $script:stockWatchlistStore = $updated
                                $script:stockPresetSelector.Items.Clear()
                                foreach ($key in @($updated.Presets.Keys | Sort-Object)) {
                                    $script:stockPresetSelector.Items.Add($key) | Out-Null
                                }
                                $script:stockPresetSelector.SelectedItem = $name
                                $script:stockWatchStatus.Text = "Saved preset '$name'."
                            }
                            catch {
                                $script:stockWatchStatus.Text = "Preset was not saved: $($_.Exception.Message)"
                                Write-Warning $script:stockWatchStatus.Text
                            }
                        }
                        'Load' {
                            $name = [string]$script:stockPresetSelector.SelectedItem
                            if ([string]::IsNullOrWhiteSpace($name)) {
                                $script:stockWatchStatus.Text = 'Select a saved preset first.'
                                break
                            }
                            $script:stockWatchSymbols.Clear()
                            $script:stockQuoteErrors.Clear()
                            foreach ($symbol in $script:stockWatchlistStore.Presets[$name]) {
                                $script:stockWatchSymbols.Add($symbol)
                            }
                            $script:stockPresetName.Text = $name
                            $script:stockWatchStatus.Text = "Loaded preset '$name'."
                            Start-NextStockQuote
                            Update-StockResultPanel
                        }
                        'Set default' {
                            if ($script:stockWatchlistError) {
                                $script:stockWatchStatus.Text = $script:stockWatchlistError
                                break
                            }
                            $name = [string]$script:stockPresetSelector.SelectedItem
                            if ([string]::IsNullOrWhiteSpace($name)) {
                                $script:stockWatchStatus.Text = 'Select a saved preset first.'
                                break
                            }
                            $updated = New-StockWatchlistStore
                            foreach ($key in $script:stockWatchlistStore.Presets.Keys) {
                                $updated.Presets[$key] = @($script:stockWatchlistStore.Presets[$key])
                            }
                            $updated.Default = $name
                            try {
                                Write-StockWatchlistStore -Path $script:stockWatchlistPath -Store $updated
                                $script:stockWatchlistStore = $updated
                                $script:stockWatchStatus.Text = "Default preset: $name."
                            }
                            catch {
                                $script:stockWatchStatus.Text = "Default was not saved: $($_.Exception.Message)"
                                Write-Warning $script:stockWatchStatus.Text
                            }
                        }
                    }
                })
            $actionRow.Children.Add($button) | Out-Null
        }
        $marketDataContent.Children.Add($actionRow) | Out-Null
        $script:stockWatchStatus = [System.Windows.Controls.TextBlock]::new()
        $script:stockWatchStatus.Foreground = $Converter.ConvertFromString('#FFCC88')
        $script:stockWatchStatus.FontSize = 10
        $script:stockWatchStatus.TextWrapping = 'Wrap'
        $script:stockWatchStatus.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
        $script:stockWatchStatus.Text = if ($script:stockQuoteQuotaMessage) {
            'Provider limit reached; requests paused. Wait for your allowance to reset, then add a symbol again to retry.'
        }
        elseif ($script:stockWatchlistError) { $script:stockWatchlistError }
        elseif ($script:stockWatchlistStore.Default) { "Default preset: $($script:stockWatchlistStore.Default)." }
        else { 'Save a named preset and select Set default to load it at startup.' }
        $marketDataContent.Children.Add($script:stockWatchStatus) | Out-Null

        # ── Quick-Pick Region Selector ──
        $quickPickHeader = New-Object System.Windows.Controls.TextBlock
        $quickPickHeader.Text = 'Quick Pick — Major Stocks'
        $quickPickHeader.Foreground = $Converter.ConvertFromString('#AAAAAA'); $quickPickHeader.FontSize = 10
        $quickPickHeader.Margin = [System.Windows.Thickness]::new(0, 2, 0, 4)
        $marketDataContent.Children.Add($quickPickHeader) | Out-Null

        $regionRow = New-Object System.Windows.Controls.StackPanel
        $regionRow.Orientation = 'Horizontal'; $regionRow.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)

        $stockButtonsPanel = New-Object System.Windows.Controls.WrapPanel
        $stockButtonsPanel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

        # Result area (created early so event handlers can reference it)
        $resultPanel = New-Object System.Windows.Controls.StackPanel
        $resultPanel.Name = 'stockResultPanel'

        # Store references in script scope so nested Click handlers can access them
        $script:stockTxtTicker = $txtTicker
        $script:stockResultPanel = $resultPanel
        $script:stockConverter = $Converter
        $script:stockButtonsPanel = $stockButtonsPanel

        # Helper: populate stock buttons for a region
        $script:stockPopulateButtons = $null
        $populateStockButtons = {
            param([string]$Region)
            $script:stockButtonsPanel.Children.Clear()
            $stocks = $script:majorStocks[$Region]
            foreach ($s in $stocks) {
                $sym = $s.Symbol
                $nam = $s.Name
                $btn = New-Object System.Windows.Controls.Button
                $btn.Content = $sym; $btn.ToolTip = $nam
                Set-DashboardControlAccessibility -Control $btn -Name "Add stock $sym" `
                    -Description "Add $nam ($sym) to the current stock watchlist."
                $btn.Background = $script:stockConverter.ConvertFromString('#16213E')
                $btn.Foreground = $script:stockConverter.ConvertFromString('#E0E0E0')
                $btn.BorderBrush = $script:stockConverter.ConvertFromString('#0F3460')
                $btn.Padding = [System.Windows.Thickness]::new(6, 2, 6, 2)
                $btn.Margin = [System.Windows.Thickness]::new(0, 0, 4, 4)
                $btn.FontSize = 10; $btn.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
                $btn.Cursor = [System.Windows.Input.Cursors]::Hand
                $btn.Tag = $sym
                $btn.Add_Click({
                        $script:stockTxtTicker.Text = $this.Tag
                        Add-StockWatchSymbol -Symbol $this.Tag
                    })
                $script:stockButtonsPanel.Children.Add($btn) | Out-Null
            }
        }
        $script:stockPopulateButtons = $populateStockButtons

        # Region tab buttons
        $script:stockRegionRow = $null
        foreach ($region in $script:majorStocks.Keys) {
            $thisRegion = $region  # local copy for closure capture
            $rbtn = New-Object System.Windows.Controls.Button
            $rbtn.Content = " $thisRegion "; $rbtn.Tag = $thisRegion
            $isActive = ($thisRegion -eq $script:selectedStockRegion)
            $rbtn.Background = $Converter.ConvertFromString($(if ($isActive) { '#0F3460' } else { '#16213E' }))
            $rbtn.Foreground = $Converter.ConvertFromString($(if ($isActive) { '#00CC66' } else { '#AAAAAA' }))
            $rbtn.BorderBrush = $Converter.ConvertFromString($(if ($isActive) { '#00CC66' } else { '#0F3460' }))
            $rbtn.Padding = [System.Windows.Thickness]::new(6, 2, 6, 2)
            $rbtn.Margin = [System.Windows.Thickness]::new(0, 0, 4, 0)
            $rbtn.FontSize = 10; $rbtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $rbtn.Add_Click({
                    $selectedRegion = $this.Tag
                    $script:selectedStockRegion = $selectedRegion
                    foreach ($child in $script:stockRegionRow.Children) {
                        $isActive = ($child.Tag -eq $selectedRegion)
                        $child.Background = $script:stockConverter.ConvertFromString($(if ($isActive) { '#0F3460' } else { '#16213E' }))
                        $child.Foreground = $script:stockConverter.ConvertFromString($(if ($isActive) { '#00CC66' } else { '#AAAAAA' }))
                        $child.BorderBrush = $script:stockConverter.ConvertFromString($(if ($isActive) { '#00CC66' } else { '#0F3460' }))
                    }
                    & $script:stockPopulateButtons $selectedRegion
                })
            $regionRow.Children.Add($rbtn) | Out-Null
        }
        $script:stockRegionRow = $regionRow

        $marketDataContent.Children.Add($regionRow) | Out-Null
        & $populateStockButtons $script:selectedStockRegion
        $marketDataContent.Children.Add($stockButtonsPanel) | Out-Null

        # Add result panel to layout
        $marketDataContent.Children.Add($resultPanel) | Out-Null

        Start-NextStockQuote
        Update-StockResultPanel

        # Search button click
        $btnSearch.Add_Click({
                Add-StockWatchSymbol -Symbol $script:stockTxtTicker.Text
            })

        # Enter key in ticker textbox triggers search
        $script:stockTxtTicker.Add_KeyDown({
                if ($_.Key -eq [System.Windows.Input.Key]::Return) {
                    Add-StockWatchSymbol -Symbol $script:stockTxtTicker.Text
                    $_.Handled = $true
                }
            })
    }

    function Render-SingleStockQuote {
        param($Quote, $Profile, $Statistics, $Panel, $Converter)
        $changeColor = if ([double]$Quote.Change -ge 0) { '#00CC66' } else { '#FF4444' }
        $arrow = if ([double]$Quote.Change -ge 0) { [char]0x25B2 } else { [char]0x25BC }

        $border = New-Object System.Windows.Controls.Border
        $border.Background = $Converter.ConvertFromString('#16213E')
        $border.CornerRadius = [System.Windows.CornerRadius]::new(4)
        $border.Padding = [System.Windows.Thickness]::new(10, 8, 10, 8)
        $border.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)

        $stack = New-Object System.Windows.Controls.StackPanel

        # ── Header: Company name + symbol + price + change ──
        $headerText = "$($Quote.Symbol)  `$$($Quote.Price)  $arrow $($Quote.Change) ($($Quote.ChangePct)%)"
        if ($Profile -and $Profile.Name) {
            $headerText = "$($Profile.Name) ($($Quote.Symbol))  `$$($Quote.Price)  $arrow $($Quote.Change) ($($Quote.ChangePct)%)"
        }
        $header = New-Object System.Windows.Controls.TextBlock
        $header.Text = $headerText
        $header.FontSize = 12; $header.FontWeight = [System.Windows.FontWeights]::Bold
        $header.Foreground = $Converter.ConvertFromString($changeColor)
        $header.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
        $header.TextWrapping = 'Wrap'
        $stack.Children.Add($header) | Out-Null

        # ── Profile line: sector, industry, exchange ──
        if ($Profile) {
            $profileParts = @()
            if ($Profile.Sector) { $profileParts += $Profile.Sector }
            if ($Profile.Industry) { $profileParts += $Profile.Industry }
            if ($Profile.Exchange) { $profileParts += $Profile.Exchange }
            if ($profileParts.Count -gt 0) {
                $profLine = New-Object System.Windows.Controls.TextBlock
                $profLine.Text = ($profileParts -join '  |  ')
                $profLine.FontSize = 10; $profLine.Foreground = $Converter.ConvertFromString('#7799BB')
                $profLine.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
                $profLine.Margin = [System.Windows.Thickness]::new(0, 2, 0, 0)
                $profLine.TextWrapping = 'Wrap'
                $stack.Children.Add($profLine) | Out-Null
            }
        }

        # ── OHLCV line ──
        $details = New-Object System.Windows.Controls.TextBlock
        $details.Text = "O: $($Quote.Open)  H: $($Quote.High)  L: $($Quote.Low)  Vol: $($Quote.Volume)"
        $details.FontSize = 10; $details.Foreground = $Converter.ConvertFromString('#AAAAAA')
        $details.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
        $details.Margin = [System.Windows.Thickness]::new(0, 3, 0, 0)
        $stack.Children.Add($details) | Out-Null

        # ── Statistics line: Market Cap, P/E, 52-week range, Beta, Dividend ──
        if ($Statistics) {
            $statParts = @()
            if ($null -ne $Statistics.MarketCap) { $statParts += "MCap: $(Format-LargeNumber $Statistics.MarketCap)" }
            if ($null -ne $Statistics.TrailingPE) { $statParts += "P/E: $($Statistics.TrailingPE)" }
            if ($null -ne $Statistics.Week52High -and $null -ne $Statistics.Week52Low) {
                $statParts += "52w: $($Statistics.Week52Low)-$($Statistics.Week52High)"
            }
            if ($null -ne $Statistics.Beta) { $statParts += [string][char]0x03B2 + ": $($Statistics.Beta)" }
            if ($null -ne $Statistics.DividendYield) { $statParts += "Div: $($Statistics.DividendYield)%" }
            if ($null -ne $Statistics.ProfitMargin) { $statParts += "Margin: $($Statistics.ProfitMargin)%" }

            if ($statParts.Count -gt 0) {
                $statLine = New-Object System.Windows.Controls.TextBlock
                $statLine.Text = ($statParts -join '  |  ')
                $statLine.FontSize = 10; $statLine.Foreground = $Converter.ConvertFromString('#AAAAAA')
                $statLine.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
                $statLine.Margin = [System.Windows.Thickness]::new(0, 2, 0, 0)
                $statLine.TextWrapping = 'Wrap'
                $stack.Children.Add($statLine) | Out-Null
            }
        }

        $border.Child = $stack
        $Panel.Children.Add($border) | Out-Null
    }

    # ── Data Model ────────────────────────────────────────────────

    # Create observable wrapper objects
    $script:exchangeRows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
    $script:notificationsFired = @{}

    foreach ($ex in $allExchanges) {
        $isActive = $ex.IsDefault
        # Apply saved preferences if available
        if ($script:userPrefs -and $script:userPrefs.ActiveExchanges) {
            $isActive = $script:userPrefs.ActiveExchanges -contains $ex.Code
        }
        $row = [PSCustomObject]@{
            DisplayName      = $ex.Name
            Code             = $ex.Code
            Symbol           = $ex.Symbol
            Country          = $ex.Country
            City             = $ex.City
            TimeZoneId       = $ex.TimeZoneId
            OpenTime         = $ex.OpenTimeLocal
            CloseTime        = $ex.CloseTimeLocal
            LunchBreakStart  = $ex.LunchBreakStart
            LunchBreakEnd    = $ex.LunchBreakEnd
            Latitude         = $ex.Latitude
            Longitude        = $ex.Longitude
            IsActive         = $isActive
            IsDefault        = $ex.IsDefault
            StatusText       = ''
            CountdownText    = ''
            CurrentLocalTime = ''
            StatusColor      = '#AAAAAA'
        }
        $script:exchangeRows.Add($row)
    }

    $gridExchanges.ItemsSource = $script:exchangeRows

    # ── World Clock Data ──────────────────────────────────────────

    # Base world clock zones (always shown)
    $script:baseClockZones = @(
        @{ Label = 'New York'; TzId = 'Eastern Standard Time'; Abbrev = 'ET' },
        @{ Label = 'London'; TzId = 'GMT Standard Time'; Abbrev = 'GMT' },
        @{ Label = 'Frankfurt'; TzId = 'W. Europe Standard Time'; Abbrev = 'CET' },
        @{ Label = 'Tokyo'; TzId = 'Tokyo Standard Time'; Abbrev = 'JST' },
        @{ Label = 'Hong Kong'; TzId = 'China Standard Time'; Abbrev = 'HKT' },
        @{ Label = 'Sydney'; TzId = 'AUS Eastern Standard Time'; Abbrev = 'AEST' }
    )

    $script:clockLabels = @{}

    function Rebuild-WorldClocks {
        # Keep the header TextBlock (first child)
        while ($panelWorldClocks.Children.Count -gt 1) {
            $panelWorldClocks.Children.RemoveAt($panelWorldClocks.Children.Count - 1)
        }
        $script:clockLabels = @{}

        $converter = [System.Windows.Media.BrushConverter]::new()
        $coveredTzIds = @{}

        # Helper: add a clock entry
        function Add-ClockEntry {
            param([string]$Label, [string]$TzId, [string]$Abbrev, [bool]$IsDynamic = $false)

            $panel = New-Object System.Windows.Controls.StackPanel
            $panel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)

            $lblCity = New-Object System.Windows.Controls.TextBlock
            $lblCity.Text = $Label
            $lblCity.Foreground = $converter.ConvertFromString($(if ($IsDynamic) { '#7799BB' } else { '#AAAAAA' }))
            $lblCity.FontSize = 11

            $lblTime = New-Object System.Windows.Controls.TextBlock
            $lblTime.Text = '--:--:--'
            $lblTime.Foreground = $converter.ConvertFromString($(if ($IsDynamic) { '#44BB88' } else { '#00CC66' }))
            $lblTime.FontSize = 16
            $lblTime.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
            $lblTime.FontWeight = [System.Windows.FontWeights]::Bold

            $panel.Children.Add($lblCity) | Out-Null
            $panel.Children.Add($lblTime) | Out-Null
            $panelWorldClocks.Children.Add($panel) | Out-Null

            $script:clockLabels[$Label] = @{ TimeLabel = $lblTime; CityLabel = $lblCity; TzId = $TzId; Abbrev = $Abbrev }
        }

        # Add base clocks
        foreach ($tz in $script:baseClockZones) {
            Add-ClockEntry -Label $tz.Label -TzId $tz.TzId -Abbrev $tz.Abbrev
            $coveredTzIds[$tz.TzId] = $true
        }

        # Add separator if there will be dynamic clocks
        $dynamicExchanges = @($script:exchangeRows | Where-Object { $_.IsActive -and -not $coveredTzIds.ContainsKey($_.TimeZoneId) })
        if ($dynamicExchanges.Count -gt 0) {
            $sep = New-Object System.Windows.Shapes.Rectangle
            $sep.Height = 1
            $sep.Margin = [System.Windows.Thickness]::new(0, 4, 0, 8)
            $sep.Fill = $converter.ConvertFromString('#0F3460')
            $panelWorldClocks.Children.Add($sep) | Out-Null

            foreach ($ex in $dynamicExchanges) {
                if ($coveredTzIds.ContainsKey($ex.TimeZoneId)) { continue }
                $coveredTzIds[$ex.TimeZoneId] = $true
                # Derive abbreviation from timezone ID
                $abbrev = ($ex.TimeZoneId -replace ' Standard Time$', '' -replace ' ', '' -split '(?=[A-Z])' | ForEach-Object { $_[0] }) -join ''
                Add-ClockEntry -Label $ex.City -TzId $ex.TimeZoneId -Abbrev $abbrev -IsDynamic $true
            }
        }
    }

    # ── World Map Drawing ────────────────────────────────────────

    function Convert-LatLonToCanvas {
        param([double]$Lat, [double]$Lon, [double]$Width, [double]$Height)
        if ($script:mapProjection -eq 'Globe') {
            return Convert-LatLonToGlobe -Lat $Lat -Lon $Lon -Width $Width -Height $Height
        }
        # Equirectangular projection
        $x = (($Lon + 180) / 360) * $Width
        $y = ((90 - $Lat) / 180) * $Height
        return @{ X = $x; Y = $y; Visible = $true }
    }

    function Convert-LatLonToGlobe {
        param([double]$Lat, [double]$Lon, [double]$Width, [double]$Height, [switch]$ClampToLimb)
        $R = [Math]::Min($Width, $Height) / 2 * 0.92
        $cx = $Width / 2; $cy = $Height / 2
        $latR = $Lat * [Math]::PI / 180
        $lonR = $Lon * [Math]::PI / 180
        $cLatR = $script:globeCenterLat * [Math]::PI / 180
        $cLonR = $script:globeCenterLon * [Math]::PI / 180
        $cosC = [Math]::Sin($cLatR) * [Math]::Sin($latR) + [Math]::Cos($cLatR) * [Math]::Cos($latR) * [Math]::Cos($lonR - $cLonR)
        if ($cosC -lt 0 -and -not $ClampToLimb) { return @{ X = -1000; Y = -1000; Visible = $false } }
        $x = $R * [Math]::Cos($latR) * [Math]::Sin($lonR - $cLonR)
        $y = $R * ([Math]::Cos($cLatR) * [Math]::Sin($latR) - [Math]::Sin($cLatR) * [Math]::Cos($latR) * [Math]::Cos($lonR - $cLonR))
        if ($cosC -lt 0) {
            # Back-side point: push it onto the globe edge so polygons are clipped at the horizon.
            $length = [Math]::Sqrt($x * $x + $y * $y)
            if ($length -lt 1e-9) { return @{ X = -1000; Y = -1000; Visible = $false } }
            return @{ X = $cx + $x / $length * $R; Y = $cy - $y / $length * $R; Visible = $false; OnLimb = $true }
        }
        return @{ X = $cx + $x; Y = $cy - $y; Visible = $true }
    }

    function Get-SolarTerminator {
        param([double]$Width, [double]$Height)
        $now = [DateTime]::UtcNow
        $dayOfYear = $now.DayOfYear
        $hour = $now.Hour + $now.Minute / 60.0
        # Solar declination (approximate)
        $declination = -23.44 * [Math]::Cos(2 * [Math]::PI / 365 * ($dayOfYear + 10))
        $declRad = $declination * [Math]::PI / 180
        # Sub-solar longitude
        $subSolarLon = - ($hour / 24.0 * 360 - 180)
        if ($subSolarLon -lt -180) { $subSolarLon += 360 }
        if ($subSolarLon -gt 180) { $subSolarLon -= 360 }
        $points = [System.Collections.Generic.List[object]]::new()
        for ($lon = -180; $lon -le 180; $lon += 2) {
            $lonRad = ($lon - $subSolarLon) * [Math]::PI / 180
            $latRad = [Math]::Atan( - [Math]::Cos($lonRad) / [Math]::Tan($declRad))
            $lat = $latRad * 180 / [Math]::PI
            $pos = Convert-LatLonToCanvas -Lat $lat -Lon $lon -Width $Width -Height $Height
            if ($pos.Visible) { $points.Add($pos) }
        }
        return @{ Points = $points; SubSolarLon = $subSolarLon; Declination = $declination }
    }

    function Get-ClusterPriorityColor {
        param([string[]]$Codes)
        $priority = @('Open', 'ClosingImminent', 'ClosingSoon', 'PreMarket', 'LunchBreak', 'Holiday', 'Closed')
        $bestStatus = 'Closed'
        $bestRank = 99
        foreach ($code in $Codes) {
            $row = $script:exchangeRows | Where-Object { $_.Code -eq $code } | Select-Object -First 1
            if (-not $row) { continue }
            $exObj = [PSCustomObject]@{
                TimeZoneId = $row.TimeZoneId; OpenTimeLocal = $row.OpenTime; CloseTimeLocal = $row.CloseTime
                LunchBreakStart = $row.LunchBreakStart; LunchBreakEnd = $row.LunchBreakEnd; Code = $row.Code
            }
            $si = Get-ExchangeStatus -Exchange $exObj
            $rank = $priority.IndexOf($si.Status)
            if ($rank -ge 0 -and $rank -lt $bestRank) { $bestRank = $rank; $bestStatus = $si.Status }
        }
        return Get-StatusColor -Status $bestStatus
    }

    function Add-MapMarker {
        param([PSCustomObject]$Row, [double]$CanvasWidth, [double]$CanvasHeight, [double]$OffsetX = 0, [double]$OffsetY = 0, [bool]$IsExpanded = $false)

        $pos = Convert-LatLonToCanvas -Lat $Row.Latitude -Lon $Row.Longitude -Width $CanvasWidth -Height $CanvasHeight
        if (-not $pos.Visible) { return }
        $px = $pos.X + $OffsetX
        $py = $pos.Y + $OffsetY
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Outer glow circle
        $glow = New-Object System.Windows.Shapes.Ellipse
        $glow.Width = 18; $glow.Height = 18
        $glow.Fill = $converter.ConvertFromString('#3300CC66')
        $glow.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($glow, $px - 9)
        [System.Windows.Controls.Canvas]::SetTop($glow, $py - 9)
        $canvasMap.Children.Add($glow) | Out-Null

        # Main marker dot
        $marker = New-Object System.Windows.Shapes.Ellipse
        $marker.Width = 10; $marker.Height = 10
        $statusColor = Get-StatusColor -Status 'Closed'
        $marker.Fill = $converter.ConvertFromString($statusColor)
        $marker.Stroke = $converter.ConvertFromString('#FFFFFF')
        $marker.StrokeThickness = 1
        $marker.Cursor = [System.Windows.Input.Cursors]::Hand

        # Tooltip
        $tp = New-Object System.Windows.Controls.ToolTip
        $tp.Content = "$($Row.DisplayName) ($($Row.Symbol))"
        [System.Windows.Controls.ToolTipService]::SetToolTip($marker, $tp)

        $marker.Tag = $Row.Code
        $button = New-DashboardExchangeButton -Content $marker -Code $Row.Code -Name "$($Row.DisplayName) ($($Row.Symbol))"
        $button.ToolTip = $tp
        [System.Windows.Controls.Canvas]::SetLeft($button, $px - 5)
        [System.Windows.Controls.Canvas]::SetTop($button, $py - 5)
        $canvasMap.Children.Add($button) | Out-Null

        # Label — position alternates for expanded cluster members
        $lblOffsetX = 7; $lblOffsetY = -7
        if ($IsExpanded -and $OffsetY -gt 0) { $lblOffsetY = 8 }
        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = $Row.Symbol
        $lbl.FontSize = 9
        $lbl.Foreground = $converter.ConvertFromString('#CCCCCC')
        $lbl.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($lbl, $px + $lblOffsetX)
        [System.Windows.Controls.Canvas]::SetTop($lbl, $py + $lblOffsetY)
        $canvasMap.Children.Add($lbl) | Out-Null

        $script:mapMarkers[$Row.Code] = @{ Marker = $marker; Button = $button; Glow = $glow; Tooltip = $tp; Label = $lbl }
    }

    function Add-ClusterMarker {
        param([hashtable]$Cluster, [double]$CanvasWidth, [double]$CanvasHeight)
        $codes = $Cluster.Codes
        $clusterKey = ($codes | Sort-Object) -join '|'
        $isExpanded = $script:expandedCluster -eq $clusterKey
        $centerLat = ($Cluster.Rows | Measure-Object -Property Latitude -Average).Average
        $centerLon = ($Cluster.Rows | Measure-Object -Property Longitude -Average).Average
        $pos = Convert-LatLonToCanvas -Lat $centerLat -Lon $centerLon -Width $CanvasWidth -Height $CanvasHeight
        if (-not $pos.Visible) { return }
        $converter = [System.Windows.Media.BrushConverter]::new()
        $clusterColor = Get-ClusterPriorityColor -Codes $codes

        # Outer glow
        $glow = New-Object System.Windows.Shapes.Ellipse
        $glow.Width = 26; $glow.Height = 26
        $glow.Fill = $converter.ConvertFromString(($clusterColor -replace '^#', '#33'))
        $glow.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($glow, $pos.X - 13)
        [System.Windows.Controls.Canvas]::SetTop($glow, $pos.Y - 13)
        $canvasMap.Children.Add($glow) | Out-Null

        # Main circle (larger than single marker)
        $dot = New-Object System.Windows.Shapes.Ellipse
        $dot.Width = 18; $dot.Height = 18
        $dot.Fill = $converter.ConvertFromString($clusterColor)
        $dot.Stroke = $converter.ConvertFromString('#FFFFFF')
        $dot.StrokeThickness = 1.5
        $dot.Cursor = [System.Windows.Input.Cursors]::Hand
        $button = [System.Windows.Controls.Button]::new()
        $button.Content = $dot
        $button.Tag = $clusterKey
        $button.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'DashboardExchangeButtonStyle')
        $names = ($Cluster.Rows | ForEach-Object { "$($_.DisplayName) ($($_.Symbol))" }) -join ', '
        $action = if ($isExpanded) { 'Collapse' } else { 'Expand' }
        Set-DashboardControlAccessibility -Control $button -Name "$action exchange cluster: $names" `
            -Description 'Press Enter or Space to expand or collapse this cluster. Tab reaches individual expanded exchanges.'
        $toggleCommand = Get-Command Toggle-ExchangeCluster -CommandType Function -ErrorAction Stop
        $button.Add_Click({
                param($sender, $eventArgs)
                & $toggleCommand -Key ([string]$sender.Tag)
                $eventArgs.Handled = $true
            }.GetNewClosure())
        [System.Windows.Controls.Canvas]::SetLeft($button, $pos.X - 9)
        [System.Windows.Controls.Canvas]::SetTop($button, $pos.Y - 9)
        $canvasMap.Children.Add($button) | Out-Null

        # Count badge
        $badge = New-Object System.Windows.Controls.TextBlock
        $badge.Text = "$($codes.Count)"
        $badge.FontSize = 10
        $badge.FontWeight = [System.Windows.FontWeights]::Bold
        $badge.Foreground = $converter.ConvertFromString('#FFFFFF')
        $badge.IsHitTestVisible = $false
        $badge.TextAlignment = 'Center'
        [System.Windows.Controls.Canvas]::SetLeft($badge, $pos.X - 4)
        [System.Windows.Controls.Canvas]::SetTop($badge, $pos.Y - 7)
        $canvasMap.Children.Add($badge) | Out-Null

        # Cluster label (comma-separated symbols)
        $symbols = ($Cluster.Rows | ForEach-Object { $_.Symbol }) -join ', '
        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = if ($isExpanded) { 'Collapse' } else { $symbols }
        $lbl.FontSize = 9
        $lbl.Foreground = $converter.ConvertFromString('#CCCCCC')
        $lbl.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($lbl, $pos.X + 12)
        [System.Windows.Controls.Canvas]::SetTop($lbl, $pos.Y - 7)
        $canvasMap.Children.Add($lbl) | Out-Null

        # Tooltip
        $names = ($Cluster.Rows | ForEach-Object { "$($_.DisplayName) ($($_.Symbol))" }) -join "`n"
        $tp = New-Object System.Windows.Controls.ToolTip
        $tp.Content = $names
        [System.Windows.Controls.ToolTipService]::SetToolTip($dot, $tp)
        $button.ToolTip = $tp
        $dot.Tag = $clusterKey

        # Store cluster elements for dynamic color updates
        $script:mapClusters[$clusterKey] = @{ Dot = $dot; Button = $button; Glow = $glow; Badge = $badge; Label = $lbl; Tooltip = $tp; Codes = $codes }
    }

    function Toggle-ExchangeCluster {
        param([string]$Key)
        $script:expandedCluster = if ($script:expandedCluster -eq $Key) { $null } else { $Key }
        Initialize-WorldMap
        if ($script:expandedCluster -eq $Key -and $script:mapClusters.ContainsKey($Key)) {
            $firstCode = $script:mapClusters[$Key].Codes[0]
            [void]$script:mapMarkers[$firstCode].Button.Focus()
        }
    }

    function Draw-SolarTerminator {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        if ($script:mapProjection -eq 'Globe') {
            $solarPosition = Get-SolarBoundaryPosition -AtUtc ([DateTimeOffset]::UtcNow)
            Add-GlobeNightOverlay -Canvas $canvasMap -Width $Width -Height $Height `
                -CenterLat $script:globeCenterLat -CenterLon $script:globeCenterLon `
                -Declination $solarPosition.declinationDegrees `
                -SubSolarLon $solarPosition.subSolarLongitudeDegrees
            return
        }

        # Flat mode: original implementation
        $solar = Get-SolarTerminator -Width $Width -Height $Height
        if ($solar.Points.Count -lt 2) { return }

        $imageryStyle = $cmbMapStyle.SelectedItem -and
            $cmbMapStyle.SelectedItem.Tag -in @('BlueMarble', 'NightSatellite')
        $poly = New-Object System.Windows.Shapes.Polygon
        $poly.Fill = $converter.ConvertFromString($(if ($imageryStyle) { '#80000000' } else { '#40000000' }))
        $poly.IsHitTestVisible = $false
        $pointCollection = New-Object System.Windows.Media.PointCollection

        $sunNorth = $solar.Declination -gt 0

        if ($sunNorth) {
            foreach ($pt in $solar.Points) {
                $pointCollection.Add([System.Windows.Point]::new($pt.X, $pt.Y))
            }
            $pointCollection.Add([System.Windows.Point]::new($Width, $Height))
            $pointCollection.Add([System.Windows.Point]::new(0, $Height))
        }
        else {
            foreach ($pt in $solar.Points) {
                $pointCollection.Add([System.Windows.Point]::new($pt.X, $pt.Y))
            }
            $pointCollection.Add([System.Windows.Point]::new($Width, 0))
            $pointCollection.Add([System.Windows.Point]::new(0, 0))
        }
        $poly.Points = $pointCollection
        $canvasMap.Children.Add($poly) | Out-Null
        if ($imageryStyle) {
            $line = [System.Windows.Shapes.Polyline]::new()
            $line.Stroke = $converter.ConvertFromString('#DDFFC247')
            $line.StrokeThickness = 1.5
            $line.IsHitTestVisible = $false
            $line.Points = [System.Windows.Media.PointCollection]::new()
            foreach ($pt in $solar.Points) {
                $line.Points.Add([System.Windows.Point]::new($pt.X, $pt.Y))
            }
            $canvasMap.Children.Add($line) | Out-Null
        }
    }

    function Draw-TimeZoneBands {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()
        $bandColors = @('#10FF6600', '#100066FF')

        if ($script:mapProjection -eq 'Globe') {
            # Globe mode: draw TZ bands as curved polygon strips
            for ($utcOffset = -12; $utcOffset -le 12; $utcOffset++) {
                $lonLeft = $utcOffset * 15 - 7.5
                $lonRight = $utcOffset * 15 + 7.5
                $colorIdx = if ($utcOffset % 2 -eq 0) { 0 } else { 1 }

                # Build left edge (top to bottom) and right edge (bottom to top)
                $leftEdge = [System.Collections.Generic.List[object]]::new()
                $rightEdge = [System.Collections.Generic.List[object]]::new()
                $leftVisible = $false; $rightVisible = $false
                for ($lat = 85; $lat -ge -85; $lat -= 5) {
                    $pL = Convert-LatLonToGlobe -Lat $lat -Lon $lonLeft -Width $Width -Height $Height -ClampToLimb
                    $pR = Convert-LatLonToGlobe -Lat $lat -Lon $lonRight -Width $Width -Height $Height -ClampToLimb
                    if ($pL.Visible -or $pL.OnLimb) { $leftEdge.Add([System.Windows.Point]::new($pL.X, $pL.Y)) }
                    if ($pR.Visible -or $pR.OnLimb) { $rightEdge.Add([System.Windows.Point]::new($pR.X, $pR.Y)) }
                    if ($pL.Visible) { $leftVisible = $true }
                    if ($pR.Visible) { $rightVisible = $true }
                }
                if (-not ($leftVisible -or $rightVisible) -or $leftEdge.Count -lt 3 -or $rightEdge.Count -lt 3) { continue }

                $poly = New-Object System.Windows.Shapes.Polygon
                $poly.Fill = $converter.ConvertFromString($bandColors[$colorIdx])
                $poly.IsHitTestVisible = $false
                $pts = New-Object System.Windows.Media.PointCollection
                foreach ($pt in $leftEdge) { $pts.Add($pt) }
                $rightEdge.Reverse()
                foreach ($pt in $rightEdge) { $pts.Add($pt) }
                $poly.Points = $pts
                $canvasMap.Children.Add($poly) | Out-Null

                # Label at top of band if visible
                $midLon = $utcOffset * 15
                $pMid = Convert-LatLonToGlobe -Lat 80 -Lon $midLon -Width $Width -Height $Height
                if ($pMid.Visible) {
                    $lbl = New-Object System.Windows.Controls.TextBlock
                    $lbl.Text = if ($utcOffset -ge 0) { "+$utcOffset" } else { "$utcOffset" }
                    $lbl.FontSize = 7
                    $lbl.Foreground = $converter.ConvertFromString('#55FFFFFF')
                    $lbl.IsHitTestVisible = $false
                    [System.Windows.Controls.Canvas]::SetLeft($lbl, $pMid.X - 5)
                    [System.Windows.Controls.Canvas]::SetTop($lbl, $pMid.Y - 10)
                    $canvasMap.Children.Add($lbl) | Out-Null
                }
            }
            return
        }

        # Flat mode: original implementation
        for ($utcOffset = -12; $utcOffset -le 12; $utcOffset++) {
            $lonLeft = $utcOffset * 15 - 7.5
            $lonRight = $utcOffset * 15 + 7.5
            $xLeft = (($lonLeft + 180) / 360) * $Width
            $xRight = (($lonRight + 180) / 360) * $Width
            $bandWidth = $xRight - $xLeft
            if ($bandWidth -le 0) { continue }
            $colorIdx = if ($utcOffset % 2 -eq 0) { 0 } else { 1 }
            $rect = New-Object System.Windows.Shapes.Rectangle
            $rect.Width = $bandWidth; $rect.Height = $Height
            $rect.Fill = $converter.ConvertFromString($bandColors[$colorIdx])
            $rect.IsHitTestVisible = $false
            [System.Windows.Controls.Canvas]::SetLeft($rect, $xLeft)
            [System.Windows.Controls.Canvas]::SetTop($rect, 0)
            $canvasMap.Children.Add($rect) | Out-Null
            # UTC offset label at top
            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = if ($utcOffset -ge 0) { "+$utcOffset" } else { "$utcOffset" }
            $lbl.FontSize = 7
            $lbl.Foreground = $converter.ConvertFromString('#55FFFFFF')
            $lbl.IsHitTestVisible = $false
            [System.Windows.Controls.Canvas]::SetLeft($lbl, $xLeft + 2)
            [System.Windows.Controls.Canvas]::SetTop($lbl, 1)
            $canvasMap.Children.Add($lbl) | Out-Null
        }
    }

    function Draw-PoliticalBoundaries {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Load boundary data
        $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\political-boundaries.json'
        if (-not (Test-Path $dataPath)) { return }
        $data = Get-Content $dataPath -Raw | ConvertFrom-Json

        $strokeBrush = $converter.ConvertFromString('#33AAAAAA')
        $da = New-Object System.Windows.Media.DoubleCollection; $da.Add(4.0); $da.Add(2.0)

        foreach ($boundary in $data.boundaries) {
            $coords = $boundary.Coords
            if ($coords.Count -lt 2) { continue }

            if ($script:mapProjection -eq 'Globe') {
                $polyLine = New-Object System.Windows.Shapes.Polyline
                $polyLine.Stroke = $strokeBrush
                $polyLine.StrokeThickness = 0.5
                $polyLine.StrokeDashArray = $da
                $polyLine.IsHitTestVisible = $false
                $pts = New-Object System.Windows.Media.PointCollection
                $prevVisible = $false
                foreach ($c in $coords) {
                    $lat = [double]$c[0]; $lon = [double]$c[1]
                    $p = Convert-LatLonToGlobe -Lat $lat -Lon $lon -Width $Width -Height $Height
                    if ($p.Visible) {
                        $pts.Add([System.Windows.Point]::new($p.X, $p.Y))
                        $prevVisible = $true
                    }
                    elseif ($prevVisible -and $pts.Count -ge 2) {
                        # Segment break — draw what we have and start new
                        $polyLine.Points = $pts
                        $canvasMap.Children.Add($polyLine) | Out-Null
                        $polyLine = New-Object System.Windows.Shapes.Polyline
                        $polyLine.Stroke = $strokeBrush
                        $polyLine.StrokeThickness = 0.5
                        $polyLine.StrokeDashArray = $da
                        $polyLine.IsHitTestVisible = $false
                        $pts = New-Object System.Windows.Media.PointCollection
                        $prevVisible = $false
                    }
                }
                if ($pts.Count -ge 2) {
                    $polyLine.Points = $pts
                    $canvasMap.Children.Add($polyLine) | Out-Null
                }
            }
            else {
                $polyLine = New-Object System.Windows.Shapes.Polyline
                $polyLine.Stroke = $strokeBrush
                $polyLine.StrokeThickness = 0.5
                $polyLine.StrokeDashArray = $da
                $polyLine.IsHitTestVisible = $false
                $pts = New-Object System.Windows.Media.PointCollection
                foreach ($c in $coords) {
                    $lat = [double]$c[0]; $lon = [double]$c[1]
                    $x = (($lon + 180) / 360) * $Width
                    $y = ((90 - $lat) / 180) * $Height
                    $pts.Add([System.Windows.Point]::new($x, $y))
                }
                $polyLine.Points = $pts
                $canvasMap.Children.Add($polyLine) | Out-Null
            }
        }
    }

    # ── Live Data Feed Functions ──

    function Invoke-LiveFeedFetch {
        param([ValidateSet('Earthquakes', 'Volcanoes', 'NaturalEvents')][string]$Layer)

        # Earthquake data from USGS
        if ($Layer -eq 'Earthquakes') { try {
            $eqUrl = 'https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/2.5_day.geojson'
            $response = Invoke-RestMethod -Uri $eqUrl -TimeoutSec 10 -ErrorAction Stop
            if (-not $response.PSObject.Properties['features']) { throw 'The earthquake source returned no GeoJSON features field.' }
            $script:earthquakeData = @()
            foreach ($f in $response.features) {
                $script:earthquakeData += @{
                    Lon   = [double]$f.geometry.coordinates[0]
                    Lat   = [double]$f.geometry.coordinates[1]
                    Depth = [double]$f.geometry.coordinates[2]
                    Mag   = [double]$f.properties.mag
                    Place = [string]$f.properties.place
                    Time  = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$f.properties.time).UtcDateTime
                }
            }
            $script:mapFeedSuccesses++
        }
        catch {
            $script:mapFeedFailures += 'USGS'
            $script:mapFeedErrors += "USGS: $($_.Exception.Message)"
        } }

        # Ongoing eruptions from the Smithsonian GVP GeoServer (the weekly CAP/RSS feeds reject scripted requests)
        if ($Layer -eq 'Volcanoes') { try {
            $volUrl = 'https://webservices.volcano.si.edu/geoserver/GVP-VOTW/ows?service=WFS&version=2.0.0' +
                '&request=GetFeature&typeName=GVP-VOTW:E3WebApp_Eruptions1960&outputFormat=application/json' +
                '&cql_filter=ContinuingEruption=true'
            $response = Invoke-RestMethod -Uri $volUrl -TimeoutSec 20 -ErrorAction Stop `
                -UserAgent 'PSExchangeClock/1.0 (https://github.com/SWight-UK/PSExchangeClock)'
            if (-not $response.PSObject.Properties['features']) { throw 'The volcano source returned no GeoJSON features field.' }
            $script:volcanoData = @()
            foreach ($feature in @($response.features)) {
                $properties = $feature.properties
                $coordinates = @($feature.geometry.coordinates)
                if ($coordinates.Count -lt 2) { continue }
                $lon = [double]$coordinates[0]; $lat = [double]$coordinates[1]
                if ($lat -lt -90 -or $lat -gt 90 -or $lon -lt -180 -or $lon -gt 180) { continue }
                $since = [string]$properties.StartDate
                if ($since -match '^(\d{4})(\d{2})(\d{2})$') { $since = "$($Matches[1])-$($Matches[2])-$($Matches[3])" }
                $vei = if ($null -ne $properties.ExplosivityIndexMax) { ", VEI $($properties.ExplosivityIndexMax)" } else { '' }
                $script:volcanoData += @{
                    Lat = $lat; Lon = $lon
                    Name = "$([string]$properties.VolcanoName) (erupting since $since$vei)"
                    AlertLevel = 'Ongoing eruption'
                }
            }
            $script:mapFeedSuccesses++
        }
        catch {
            $script:mapFeedFailures += 'Smithsonian GVP'
            $script:mapFeedErrors += "Smithsonian GVP: $($_.Exception.Message)"
        } }
        if ($Layer -eq 'NaturalEvents') {
            $script:naturalEventData = Get-NaturalEvents
        }
    }

    function Get-NaturalEventFeedDefinitions {
        $feedPath = Join-Path $dataDir 'map-event-feeds.json'
        $catalog = Get-Content -Path $feedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        return @($catalog.Feeds | Where-Object { $_.Enabled -and $_.Url -and $_.Name })
    }

    function Get-NaturalEvents {
        $events = @()
        $maximumEvents = 75
        $catalogPath = Join-Path $dataDir 'map-event-feeds.json'
        $catalog = Get-Content -Path $catalogPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($catalog.MaximumEvents) { $maximumEvents = [int]$catalog.MaximumEvents }
        if ($maximumEvents -lt 1) { throw 'The map event limit must be positive.' }
        $script:mapMaximumEvents = $maximumEvents

        $feedUserAgent = 'PSExchangeClock/1.0 (https://github.com/SWight-UK/PSExchangeClock)'
        foreach ($feed in Get-NaturalEventFeedDefinitions) {
            try {
                if ($feed.Format -eq 'Json') {
                    $response = Invoke-RestMethod -Uri $feed.Url -TimeoutSec 10 -ErrorAction Stop -UserAgent $feedUserAgent
                    foreach ($event in @($response.events)) {
                        $geometry = @($event.geometry | Select-Object -Last 1)[0]
                        $coordinates = @($geometry.coordinates)
                        if ($coordinates.Count -lt 2) { continue }
                        $lon = [double]$coordinates[0]
                        $lat = [double]$coordinates[1]
                        if ($lat -lt -90 -or $lat -gt 90 -or $lon -lt -180 -or $lon -gt 180) { continue }
                        $category = [string](@($event.categories | Select-Object -First 1)[0].title)
                        $events += [PSCustomObject]@{
                            Id = "EONET:$($event.id)"; Source = $feed.Name; Title = [string]$event.title
                            Category = $category; Severity = 'Info'; Lat = $lat; Lon = $lon
                            Updated = [datetime]$geometry.date; Link = [string]$event.link
                            RetrievedAtUtc = [datetime]::UtcNow; SourceCached = $false
                        }
                    }
                }
                else {
                    $response = Invoke-WebRequest -Uri $feed.Url -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop `
                        -UserAgent $feedUserAgent
                    $feedDocument = New-Object System.Xml.XmlDocument
                    $feedDocument.LoadXml(([string]$response.Content).TrimStart([char]0xFEFF))
                    foreach ($item in @($feedDocument.SelectNodes('//*[local-name()="item"]'))) {
                        $point = [string]$item.SelectSingleNode('./*[local-name()="point"]').InnerText
                        if ($point -notmatch '^\s*(-?\d+(?:\.\d+)?)\s+(-?\d+(?:\.\d+)?)\s*$') { continue }
                        $lat = [double]$Matches[1]; $lon = [double]$Matches[2]
                        if ($lat -lt -90 -or $lat -gt 90 -or $lon -lt -180 -or $lon -gt 180) { continue }
                        $updated = [datetime]::MinValue
                        $modified = [string]$item.SelectSingleNode('./*[local-name()="datemodified"]').InnerText
                        $published = [string]$item.SelectSingleNode('./*[local-name()="pubDate"]').InnerText
                        if (-not [datetime]::TryParse($modified, [ref]$updated) -and
                            -not [datetime]::TryParse($published, [ref]$updated)) { $updated = $null }
                        $events += [PSCustomObject]@{
                            Id = "GDACS:$([string]$item.SelectSingleNode('./*[local-name()="guid"]').InnerText)"; Source = $feed.Name
                            Title = [string]$item.SelectSingleNode('./*[local-name()="title"]').InnerText
                            Category = [string]$item.SelectSingleNode('./*[local-name()="eventtype"]').InnerText
                            Severity = [string]$item.SelectSingleNode('./*[local-name()="alertlevel"]').InnerText
                            Lat = $lat; Lon = $lon; Updated = $updated
                            Link = [string]$item.SelectSingleNode('./*[local-name()="link"]').InnerText
                            RetrievedAtUtc = [datetime]::UtcNow; SourceCached = $false
                        }
                    }
                }
                $script:mapFeedSuccesses++
            }
            catch {
                $script:mapFeedFailures += [string]$feed.Name
                $script:mapFeedErrors += "$($feed.Name): $($_.Exception.Message)"
            }
        }

        $seen = @{}
        return @($events | Sort-Object Updated -Descending | Where-Object { $_.Id -and -not $seen.ContainsKey($_.Id) -and ($seen[$_.Id] = $true) } | Select-Object -First $maximumEvents)
    }

    $script:mapWorkerDefinitions = @(
        foreach ($name in @('Invoke-LiveFeedFetch', 'Get-NaturalEventFeedDefinitions',
                'Get-NaturalEvents', 'Save-MapImageFile', 'ConvertTo-SanitizedDiagnosticText')) {
            $definition = Get-Command $name -CommandType Function -ErrorAction Stop
            "function $name { $($definition.Definition) }"
        }
    ) -join "`n"
    $script:mapRefreshState = New-LiveMapRefreshState -Definitions $script:mapWorkerDefinitions `
        -DataDirectory $dataDir -ImageDirectory $appDataDir -SourceRegister $script:sourceRightsRegister

    function Fetch-LiveFeedData {
        $enabled = @(
            if ($earthquakeAvailability.allowed -and $chkEarthquakes -and $chkEarthquakes.IsChecked) { 'Earthquakes' }
            if ($volcanoAvailability.allowed -and $chkVolcanoes -and $chkVolcanoes.IsChecked) { 'Volcanoes' }
            if ($naturalEventsAllowed -and $chkNaturalEvents -and $chkNaturalEvents.IsChecked) { 'NaturalEvents' }
            if ($script:mapProjection -eq 'Flat') {
                $style = if ($cmbMapStyle.SelectedItem) { [string]$cmbMapStyle.SelectedItem.Tag } else { 'NightSatellite' }
                if ($style -in @('NightSatellite', 'BlueMarble')) { $style }
            }
        )
        Request-LiveMapRefresh -State $script:mapRefreshState -EnabledLayers $enabled
    }

    function Complete-MapRefresh {
        $completed = @(Receive-LiveMapRefresh -State $script:mapRefreshState)
        if (-not $completed.Count) { return }
        $script:earthquakeData = $script:mapRefreshState.Entries.Earthquakes.Cache.Data
        $script:volcanoData = $script:mapRefreshState.Entries.Volcanoes.Cache.Data
        $script:naturalEventData = $script:mapRefreshState.Entries.NaturalEvents.Cache.Data
        Initialize-WorldMap
    }

    function Draw-MapFeedStatus {
        param([double]$Width)
        $lines = @(
            foreach ($kind in @('Earthquakes', 'Volcanoes', 'NaturalEvents', 'NightSatellite', 'BlueMarble')) {
                $entry = $script:mapRefreshState.Entries[$kind]
                if (-not $entry.Enabled) { continue }
                $cache = $entry.Cache
                if ($entry.Profile.Path -and -not $cache.IsRefreshing -and -not $cache.Error) { continue }
                $stateText = if ($cache.IsRefreshing) { 'Refreshing' } else { $cache.Status }
                $age = if ($cache.LastFetch -eq [datetime]::MinValue) { 'No successful fetch' }
                    else { "Last fetch $($cache.LastFetch.ToLocalTime().ToString('HH:mm:ss')); age $([int]([datetime]::UtcNow - $cache.LastFetch).TotalSeconds)s" }
                "$($entry.Profile.Source): $stateText; $age$(if ($cache.Error) { "; $($cache.Error)" })"
            }
        )
        if (-not $lines.Count) { return }
        $text = New-Object System.Windows.Controls.TextBlock
        $text.Text = $lines -join "`n"
        $text.ToolTip = $text.Text
        $text.TextWrapping = 'Wrap'
        $text.FontSize = 10
        $text.Foreground = [System.Windows.Media.Brushes]::White
        $text.Background = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString('#DD111122')
        $text.Padding = '6'
        $text.MaxWidth = [math]::Max(1, [math]::Min(420, $Width - 16))
        $text.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($text, 8)
        [System.Windows.Controls.Canvas]::SetTop($text, 8)
        [System.Windows.Controls.Panel]::SetZIndex($text, 1000)
        $canvasMap.Children.Add($text) | Out-Null
    }

    function Draw-NaturalEvents {
        param([double]$Width, [double]$Height)
        if (-not $script:naturalEventData -or $script:naturalEventData.Count -eq 0) { return }
        $converter = [System.Windows.Media.BrushConverter]::new()

        foreach ($event in $script:naturalEventData) {
            $pos = Convert-LatLonToCanvas -Lat $event.Lat -Lon $event.Lon -Width $Width -Height $Height
            if (-not $pos.Visible) { continue }
            $color = switch ($event.Severity) {
                'Red' { '#DFFF3333' }
                'Orange' { '#DFFF8800' }
                default { '#CC44BBDD' }
            }
            $marker = New-Object System.Windows.Shapes.Rectangle
            $marker.Width = 6; $marker.Height = 6
            $marker.Fill = $converter.ConvertFromString($color)
            $marker.Stroke = $converter.ConvertFromString('#88FFFFFF')
            $marker.StrokeThickness = 0.5
            $marker.Cursor = [System.Windows.Input.Cursors]::Help
            $updatedText = if ($event.Updated) { "$($event.Updated.ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC" }
                else { 'Event time unknown' }
            $sourceText = if ($event.SourceCached) { 'Cached' } else { 'Fetched' }
            $cacheAge = if ($event.RetrievedAtUtc) { "; cache age $([int]([datetime]::UtcNow - $event.RetrievedAtUtc).TotalSeconds)s" }
                else { '' }
            $marker.ToolTip = "$($event.Title)`n$($event.Source) | $($event.Category) | $($event.Severity)`n$updatedText`n$sourceText$cacheAge"
            [System.Windows.Controls.Canvas]::SetLeft($marker, $pos.X - 3)
            [System.Windows.Controls.Canvas]::SetTop($marker, $pos.Y - 3)
            $canvasMap.Children.Add($marker) | Out-Null
        }
    }

    function Draw-Earthquakes {
        param([double]$Width, [double]$Height)
        if (-not $script:earthquakeData -or $script:earthquakeData.Count -eq 0) { return }
        $converter = [System.Windows.Media.BrushConverter]::new()

        foreach ($eq in $script:earthquakeData) {
            # Size based on magnitude (2.5-9+)
            $radius = [Math]::Max(3, [Math]::Min(16, ($eq.Mag - 1) * 3))

            # Color by depth: shallow (<70km) = red, intermediate (70-300) = orange, deep (>300) = yellow
            $color = if ($eq.Depth -lt 70) { '#CCFF4444' }
            elseif ($eq.Depth -lt 300) { '#CCFF8844' }
            else { '#CCFFCC44' }

            if ($script:mapProjection -eq 'Globe') {
                $p = Convert-LatLonToGlobe -Lat $eq.Lat -Lon $eq.Lon -Width $Width -Height $Height
                if (-not $p.Visible) { continue }
                $x = $p.X; $y = $p.Y
            }
            else {
                $x = (($eq.Lon + 180) / 360) * $Width
                $y = ((90 - $eq.Lat) / 180) * $Height
            }

            # Outer glow ring
            $glow = New-Object System.Windows.Shapes.Ellipse
            $glow.Width = $radius * 3; $glow.Height = $radius * 3
            $glow.Fill = $converter.ConvertFromString(($color -replace '#CC', '#22'))
            $glow.IsHitTestVisible = $false
            [System.Windows.Controls.Canvas]::SetLeft($glow, $x - $radius * 1.5)
            [System.Windows.Controls.Canvas]::SetTop($glow, $y - $radius * 1.5)
            $canvasMap.Children.Add($glow) | Out-Null

            # Inner circle
            $dot = New-Object System.Windows.Shapes.Ellipse
            $dot.Width = $radius; $dot.Height = $radius
            $dot.Fill = $converter.ConvertFromString($color)
            $dot.Stroke = $converter.ConvertFromString('#88FFFFFF')
            $dot.StrokeThickness = 0.5
            $dot.IsHitTestVisible = $false
            $dot.ToolTip = "M$($eq.Mag) — $($eq.Place)`nDepth: $($eq.Depth)km`n$($eq.Time.ToString('yyyy-MM-dd HH:mm')) UTC"
            [System.Windows.Controls.Canvas]::SetLeft($dot, $x - $radius / 2)
            [System.Windows.Controls.Canvas]::SetTop($dot, $y - $radius / 2)
            $canvasMap.Children.Add($dot) | Out-Null
        }
    }

    function Draw-Volcanoes {
        param([double]$Width, [double]$Height)
        if (-not $script:volcanoData -or $script:volcanoData.Count -eq 0) { return }
        $converter = [System.Windows.Media.BrushConverter]::new()

        foreach ($vol in $script:volcanoData) {
            # Color by alert level
            $color = switch ($vol.AlertLevel) {
                'Warning' { '#CCFF2222' }
                'Watch' { '#CCFF8800' }
                'Advisory' { '#CCFFCC00' }
                default { '#CC44AA44' }
            }

            if ($script:mapProjection -eq 'Globe') {
                $p = Convert-LatLonToGlobe -Lat $vol.Lat -Lon $vol.Lon -Width $Width -Height $Height
                if (-not $p.Visible) { continue }
                $x = $p.X; $y = $p.Y
            }
            else {
                $x = (($vol.Lon + 180) / 360) * $Width
                $y = ((90 - $vol.Lat) / 180) * $Height
            }

            # Triangle marker
            $tri = New-Object System.Windows.Shapes.Polygon
            $tri.Tag = 'map-point-marker'
            $tri.Fill = $converter.ConvertFromString($color)
            $tri.Stroke = $converter.ConvertFromString('#88FFFFFF')
            $tri.StrokeThickness = 0.5
            $tri.IsHitTestVisible = $false
            $tri.ToolTip = "$($vol.Name)`nStatus: $($vol.AlertLevel)`nGlobal Volcanism Program, Smithsonian Institution"
            $s = 6 # half-size
            $pts = New-Object System.Windows.Media.PointCollection
            $pts.Add([System.Windows.Point]::new($x, $y - $s * 1.3))       # top
            $pts.Add([System.Windows.Point]::new($x - $s, $y + $s * 0.7))  # bottom-left
            $pts.Add([System.Windows.Point]::new($x + $s, $y + $s * 0.7))  # bottom-right
            $tri.Points = $pts
            $canvasMap.Children.Add($tri) | Out-Null
        }
    }

    function Draw-SubmarineCables {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Load cable data on first use
        if (-not $script:submarineCableData) {
            $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\submarine-cables.json'
            if (-not (Test-Path $dataPath)) { return }
            $script:submarineCableData = Get-Content $dataPath -Raw | ConvertFrom-Json
        }
        if (-not $script:submarineCableData.cables) { return }

        foreach ($cable in $script:submarineCableData.cables) {
            $cableColor = if ($cable.Color) { $cable.Color } else { '#00BCD4' }
            # Reduce alpha for subtlety
            try { $strokeBrush = $converter.ConvertFromString($cableColor) } catch { $strokeBrush = $converter.ConvertFromString('#00BCD4') }
            $strokeBrush = $strokeBrush.Clone()
            $strokeBrush.Opacity = 0.45

            foreach ($segment in $cable.Segments) {
                if ($segment.Count -lt 2) { continue }

                if ($script:mapProjection -eq 'Globe') {
                    $polyLine = New-Object System.Windows.Shapes.Polyline
                    $polyLine.Stroke = $strokeBrush
                    $polyLine.StrokeThickness = 1.0
                    $polyLine.IsHitTestVisible = $false
                    $polyLine.ToolTip = $cable.Name
                    $pts = New-Object System.Windows.Media.PointCollection
                    $prevVisible = $false
                    foreach ($c in $segment) {
                        $lat = [double]$c[0]; $lon = [double]$c[1]
                        $p = Convert-LatLonToGlobe -Lat $lat -Lon $lon -Width $Width -Height $Height
                        if ($p.Visible) {
                            $pts.Add([System.Windows.Point]::new($p.X, $p.Y))
                            $prevVisible = $true
                        }
                        elseif ($prevVisible -and $pts.Count -ge 2) {
                            $polyLine.Points = $pts
                            $canvasMap.Children.Add($polyLine) | Out-Null
                            $polyLine = New-Object System.Windows.Shapes.Polyline
                            $polyLine.Stroke = $strokeBrush
                            $polyLine.StrokeThickness = 1.0
                            $polyLine.IsHitTestVisible = $false
                            $polyLine.ToolTip = $cable.Name
                            $pts = New-Object System.Windows.Media.PointCollection
                            $prevVisible = $false
                        }
                    }
                    if ($pts.Count -ge 2) {
                        $polyLine.Points = $pts
                        $canvasMap.Children.Add($polyLine) | Out-Null
                    }
                }
                else {
                    $polyLine = New-Object System.Windows.Shapes.Polyline
                    $polyLine.Stroke = $strokeBrush
                    $polyLine.StrokeThickness = 1.0
                    $polyLine.IsHitTestVisible = $false
                    $polyLine.ToolTip = $cable.Name
                    $pts = New-Object System.Windows.Media.PointCollection
                    foreach ($c in $segment) {
                        $lat = [double]$c[0]; $lon = [double]$c[1]
                        $x = (($lon + 180) / 360) * $Width
                        $y = ((90 - $lat) / 180) * $Height
                        $pts.Add([System.Windows.Point]::new($x, $y))
                    }
                    $polyLine.Points = $pts
                    $canvasMap.Children.Add($polyLine) | Out-Null
                }
            }
        }
    }

    function Draw-TZBoundaries {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Load TZ boundary data on first use
        if (-not $script:tzBoundaryData) {
            $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\tz-boundaries.json'
            if (-not (Test-Path $dataPath)) { return }
            $script:tzBoundaryData = Get-Content $dataPath -Raw | ConvertFrom-Json
        }
        if (-not $script:tzBoundaryData.zones) { return }

        # UTC-offset → hue mapping: spread -12..+14 across a colour wheel
        $da = New-Object System.Windows.Media.DoubleCollection; $da.Add(3.0); $da.Add(1.5)

        foreach ($zone in $script:tzBoundaryData.zones) {
            # Parse offset hours for colour
            $hue = 180  # default cyan
            if ($zone.UtcOffset -match '^([+-])(\d{2}):(\d{2})$') {
                $hrs = [int]$Matches[2] + [int]$Matches[3] / 60
                if ($Matches[1] -eq '-') { $hrs = - $hrs }
                $hue = (($hrs + 12) / 26) * 360  # -12..+14 → 0..360
            }
            # HSL→RGB (saturation 0.7, lightness 0.55)
            $s = 0.7; $l = 0.55
            $c2 = (1 - [Math]::Abs(2 * $l - 1)) * $s
            $hp = $hue / 60
            $x2 = $c2 * (1 - [Math]::Abs($hp % 2 - 1))
            $m = $l - $c2 / 2
            switch ([Math]::Floor($hp) % 6) {
                0 { $r = $c2; $g = $x2; $b = 0 }
                1 { $r = $x2; $g = $c2; $b = 0 }
                2 { $r = 0; $g = $c2; $b = $x2 }
                3 { $r = 0; $g = $x2; $b = $c2 }
                4 { $r = $x2; $g = 0; $b = $c2 }
                5 { $r = $c2; $g = 0; $b = $x2 }
            }
            $hexR = [int](($r + $m) * 255); $hexG = [int](($g + $m) * 255); $hexB = [int](($b + $m) * 255)
            $colorHex = '#{0:X2}{1:X2}{2:X2}' -f $hexR, $hexG, $hexB
            try { $strokeBrush = $converter.ConvertFromString($colorHex) } catch { $strokeBrush = $converter.ConvertFromString('#55BBDD') }
            $strokeBrush = $strokeBrush.Clone()
            $strokeBrush.Opacity = 0.5
            $tip = "$($zone.TzId)  (UTC $($zone.UtcOffset))"

            foreach ($ring in $zone.Rings) {
                if ($ring.Count -lt 3) { continue }

                if ($script:mapProjection -eq 'Globe') {
                    $polyLine = New-Object System.Windows.Shapes.Polyline
                    $polyLine.Stroke = $strokeBrush
                    $polyLine.StrokeThickness = 0.7
                    $polyLine.StrokeDashArray = $da
                    $polyLine.IsHitTestVisible = $false
                    $polyLine.ToolTip = $tip
                    $pts = New-Object System.Windows.Media.PointCollection
                    $prevVisible = $false
                    foreach ($c in $ring) {
                        $lat = [double]$c[0]; $lon = [double]$c[1]
                        $p = Convert-LatLonToGlobe -Lat $lat -Lon $lon -Width $Width -Height $Height
                        if ($p.Visible) {
                            $pts.Add([System.Windows.Point]::new($p.X, $p.Y))
                            $prevVisible = $true
                        }
                        elseif ($prevVisible -and $pts.Count -ge 2) {
                            $polyLine.Points = $pts
                            $canvasMap.Children.Add($polyLine) | Out-Null
                            $polyLine = New-Object System.Windows.Shapes.Polyline
                            $polyLine.Stroke = $strokeBrush
                            $polyLine.StrokeThickness = 0.7
                            $polyLine.StrokeDashArray = $da
                            $polyLine.IsHitTestVisible = $false
                            $polyLine.ToolTip = $tip
                            $pts = New-Object System.Windows.Media.PointCollection
                            $prevVisible = $false
                        }
                    }
                    if ($pts.Count -ge 2) {
                        $polyLine.Points = $pts
                        $canvasMap.Children.Add($polyLine) | Out-Null
                    }
                }
                else {
                    $polyLine = New-Object System.Windows.Shapes.Polyline
                    $polyLine.Stroke = $strokeBrush
                    $polyLine.StrokeThickness = 0.7
                    $polyLine.StrokeDashArray = $da
                    $polyLine.IsHitTestVisible = $false
                    $polyLine.ToolTip = $tip
                    $pts = New-Object System.Windows.Media.PointCollection
                    foreach ($c in $ring) {
                        $lat = [double]$c[0]; $lon = [double]$c[1]
                        $x = (($lon + 180) / 360) * $Width
                        $y = ((90 - $lat) / 180) * $Height
                        $pts.Add([System.Windows.Point]::new($x, $y))
                    }
                    $polyLine.Points = $pts
                    $canvasMap.Children.Add($polyLine) | Out-Null
                }
            }
        }
    }

    function Draw-PowerPlants {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Load power plant data on first use
        if (-not $script:powerPlantData) {
            $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\power-plants.json'
            if (-not (Test-Path $dataPath)) { return }
            $script:powerPlantData = Get-Content $dataPath -Raw | ConvertFrom-Json
        }
        if (-not $script:powerPlantData.plants) { return }

        foreach ($plant in $script:powerPlantData.plants) {
            $pos = Convert-LatLonToCanvas -Lat $plant.Lat -Lon $plant.Lon -Width $Width -Height $Height
            if (-not $pos.Visible) { continue }

            # Size based on capacity (MW)
            $mw = [double]$plant.MW
            $size = if ($mw -ge 5000) { 5.0 } elseif ($mw -ge 2000) { 3.5 } else { 2.5 }

            $dot = New-Object System.Windows.Shapes.Ellipse
            $dot.Width = $size; $dot.Height = $size
            try { $dot.Fill = $converter.ConvertFromString($plant.Color) } catch { $dot.Fill = $converter.ConvertFromString('#AAAAAA') }
            $dot.Opacity = 0.7
            $dot.IsHitTestVisible = $false
            $dot.ToolTip = "$($plant.Name) ($($plant.Country))`n$($plant.Fuel) — $($plant.MW) MW"
            [System.Windows.Controls.Canvas]::SetLeft($dot, $pos.X - $size / 2)
            [System.Windows.Controls.Canvas]::SetTop($dot, $pos.Y - $size / 2)
            $canvasMap.Children.Add($dot) | Out-Null
        }
    }

    function Draw-DataCenters {
        param([double]$Width, [double]$Height)

        if (-not $script:dataCenterData) {
            $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\datacenters.json'
            $catalog = Get-Content -LiteralPath $dataPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($catalog._metadata.sourceId -ne 'im3-data-center-atlas') {
                throw 'The datacenter catalog has an unexpected source identifier.'
            }
            $script:dataCenterData = @(
                Get-MarketMapValidatedDataCenters -DataCenters $catalog.dataCenters
            )
        }

        $converter = [System.Windows.Media.BrushConverter]::new()
        foreach ($dataCenter in $script:dataCenterData) {
            $pos = Convert-LatLonToCanvas -Lat $dataCenter.Latitude -Lon $dataCenter.Longitude `
                -Width $Width -Height $Height
            if (-not $pos.Visible) { continue }

            $size = if ($dataCenter.Type -eq 'campus') { 4.5 } else { 3.0 }
            $dot = [System.Windows.Shapes.Ellipse]::new()
            $dot.Width = $size
            $dot.Height = $size
            $dot.Fill = $converter.ConvertFromString(
                $(if ($dataCenter.Type -eq 'campus') { '#FFFF8C42' } else { '#FFFFC857' })
            )
            $dot.Opacity = 0.82
            $dot.IsHitTestVisible = $true
            $dot.Cursor = [System.Windows.Input.Cursors]::Help
            $location = @($dataCenter.County, $dataCenter.State) |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            $operator = if ($dataCenter.Operator) { "`nOperator: $($dataCenter.Operator)" } else { '' }
            $dot.ToolTip = "$($dataCenter.Name)`n$($dataCenter.Type) record — $($location -join ', ')$operator`nIM3 Atlas / OpenStreetMap contributors (ODbL 1.0); coverage is incomplete."
            [System.Windows.Controls.Canvas]::SetLeft($dot, $pos.X - $size / 2)
            [System.Windows.Controls.Canvas]::SetTop($dot, $pos.Y - $size / 2)
            $canvasMap.Children.Add($dot) | Out-Null
        }
    }

    function Draw-FinancialCentres {
        param(
            [double]$Width,
            [double]$Height,
            [Parameter(Mandatory)]
            [object[]]$Centres
        )

        $converter = [System.Windows.Media.BrushConverter]::new()
        foreach ($centre in $Centres) {
            $pos = Convert-LatLonToCanvas -Lat $centre.Latitude -Lon $centre.Longitude `
                -Width $Width -Height $Height
            if (-not $pos.Visible) { continue }

            $marker = [System.Windows.Shapes.Polygon]::new()
            $marker.Tag = 'map-point-marker'
            $marker.Fill = $converter.ConvertFromString('#FFFFC857')
            $marker.Stroke = $converter.ConvertFromString('#FF1A1A2E')
            $marker.StrokeThickness = 1
            $marker.IsHitTestVisible = $true
            $marker.Cursor = [System.Windows.Input.Cursors]::Help
            $marker.ToolTip = "$($centre.Name) (curated financial centre)`nExchanges: $($centre.ExchangeIds -join ', ')`n$($centre.Attribution)"
            $points = [System.Windows.Media.PointCollection]::new()
            $points.Add([System.Windows.Point]::new($pos.X, $pos.Y - 6))
            $points.Add([System.Windows.Point]::new($pos.X + 6, $pos.Y))
            $points.Add([System.Windows.Point]::new($pos.X, $pos.Y + 6))
            $points.Add([System.Windows.Point]::new($pos.X - 6, $pos.Y))
            $marker.Points = $points
            $canvasMap.Children.Add($marker) | Out-Null
        }
    }

    function Draw-ConflictZones {
        param([double]$Width, [double]$Height)
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Load conflict zone data on first use
        if (-not $script:conflictZoneData) {
            $dataPath = Join-Path $PSScriptRoot '..\Data\overlays\conflict-zones.json'
            if (-not (Test-Path $dataPath)) { return }
            $script:conflictZoneData = Get-Content $dataPath -Raw | ConvertFrom-Json
        }
        if (-not $script:conflictZoneData.zones) { return }

        foreach ($zone in $script:conflictZoneData.zones) {
            $pos = Convert-LatLonToCanvas -Lat $zone.Lat -Lon $zone.Lon -Width $Width -Height $Height
            if (-not $pos.Visible) { continue }

            # Size and intensity based on event count
            $events = [int]$zone.Events
            $size = if ($events -ge 500) { 8.0 } elseif ($events -ge 100) { 5.5 } elseif ($events -ge 20) { 3.5 } else { 2.0 }
            $alpha = if ($events -ge 500) { 180 } elseif ($events -ge 100) { 140 } elseif ($events -ge 20) { 100 } else { 60 }

            $dot = New-Object System.Windows.Shapes.Ellipse
            $dot.Width = $size; $dot.Height = $size
            $dot.Fill = New-Object System.Windows.Media.SolidColorBrush(
                [System.Windows.Media.Color]::FromArgb($alpha, 255, 50, 50))
            $dot.IsHitTestVisible = $false
            $dot.ToolTip = "$($zone.Country)`nEvents: $($zone.Events), Deaths: $($zone.Deaths)`nMost recent: $($zone.LastYear)"
            [System.Windows.Controls.Canvas]::SetLeft($dot, $pos.X - $size / 2)
            [System.Windows.Controls.Canvas]::SetTop($dot, $pos.Y - $size / 2)
            $canvasMap.Children.Add($dot) | Out-Null
        }
    }

    function Draw-OverlayLegend {
        param(
            [double]$Width,
            [double]$Height,
            [bool]$ShowConflict,
            [bool]$ShowPower,
            [bool]$ShowVolcano
        )
        if (-not $ShowConflict -and -not $ShowPower -and -not $ShowVolcano) { return }

        $converter = [System.Windows.Media.BrushConverter]::new()
        $panel = New-Object System.Windows.Controls.StackPanel
        $panel.Orientation = 'Vertical'

        $border = New-Object System.Windows.Controls.Border
        $border.Background = $converter.ConvertFromString('#CC1A1A2E')
        $border.BorderBrush = $converter.ConvertFromString('#440F3460')
        $border.BorderThickness = [System.Windows.Thickness]::new(1)
        $border.CornerRadius = [System.Windows.CornerRadius]::new(4)
        $border.Padding = [System.Windows.Thickness]::new(8, 6, 8, 6)
        $border.Child = $panel
        $border.IsHitTestVisible = $false

        # ── Conflict Zones section ──
        if ($ShowConflict) {
            $hdr = New-Object System.Windows.Controls.TextBlock
            $hdr.Text = 'Conflict Zones'
            $hdr.Foreground = $converter.ConvertFromString('#FF5555')
            $hdr.FontSize = 9; $hdr.FontWeight = 'Bold'
            $hdr.Margin = [System.Windows.Thickness]::new(0, 0, 0, 2)
            $panel.Children.Add($hdr) | Out-Null

            $conflictItems = @(
                @{ Size = 8.0; Alpha = 180; Label = '500+ events' },
                @{ Size = 5.5; Alpha = 140; Label = '100-499' },
                @{ Size = 3.5; Alpha = 100; Label = '20-99' },
                @{ Size = 2.0; Alpha = 60; Label = '< 20' }
            )
            foreach ($item in $conflictItems) {
                $row = New-Object System.Windows.Controls.StackPanel
                $row.Orientation = 'Horizontal'
                $row.Margin = [System.Windows.Thickness]::new(4, 1, 0, 1)
                $swatch = New-Object System.Windows.Shapes.Ellipse
                $swatch.Width = $item.Size; $swatch.Height = $item.Size
                $swatch.Fill = New-Object System.Windows.Media.SolidColorBrush(
                    [System.Windows.Media.Color]::FromArgb($item.Alpha, 255, 50, 50))
                $swatch.Margin = [System.Windows.Thickness]::new(0, 0, 5, 0)
                $swatch.VerticalAlignment = 'Center'
                $lbl = New-Object System.Windows.Controls.TextBlock
                $lbl.Text = $item.Label
                $lbl.Foreground = $converter.ConvertFromString('#CCCCCC')
                $lbl.FontSize = 8; $lbl.VerticalAlignment = 'Center'
                $row.Children.Add($swatch) | Out-Null
                $row.Children.Add($lbl) | Out-Null
                $panel.Children.Add($row) | Out-Null
            }
        }

        # ── Power Plants section ──
        if ($ShowPower) {
            $hdr = New-Object System.Windows.Controls.TextBlock
            $hdr.Text = 'Power Plants'
            $hdr.Foreground = $converter.ConvertFromString('#AA8855')
            $hdr.FontSize = 9; $hdr.FontWeight = 'Bold'
            $hdr.Margin = [System.Windows.Thickness]::new(0, $(if ($ShowConflict) { 5 } else { 0 }), 0, 2)
            $panel.Children.Add($hdr) | Out-Null

            $fuelItems = @(
                @{ Color = '#FFD700'; Label = 'Nuclear' },
                @{ Color = '#4A4A4A'; Label = 'Coal' },
                @{ Color = '#FF8C00'; Label = 'Gas' },
                @{ Color = '#8B4513'; Label = 'Oil' },
                @{ Color = '#1E90FF'; Label = 'Hydro' },
                @{ Color = '#32CD32'; Label = 'Wind' },
                @{ Color = '#FFD93D'; Label = 'Solar' },
                @{ Color = '#DC143C'; Label = 'Geothermal' }
            )
            foreach ($item in $fuelItems) {
                $row = New-Object System.Windows.Controls.StackPanel
                $row.Orientation = 'Horizontal'
                $row.Margin = [System.Windows.Thickness]::new(4, 1, 0, 1)
                $swatch = New-Object System.Windows.Shapes.Ellipse
                $swatch.Width = 6; $swatch.Height = 6
                $swatch.Fill = $converter.ConvertFromString($item.Color)
                $swatch.Opacity = 0.7
                $swatch.Margin = [System.Windows.Thickness]::new(0, 0, 5, 0)
                $swatch.VerticalAlignment = 'Center'
                $lbl = New-Object System.Windows.Controls.TextBlock
                $lbl.Text = $item.Label
                $lbl.Foreground = $converter.ConvertFromString('#CCCCCC')
                $lbl.FontSize = 8; $lbl.VerticalAlignment = 'Center'
                $row.Children.Add($swatch) | Out-Null
                $row.Children.Add($lbl) | Out-Null
                $panel.Children.Add($row) | Out-Null
            }
        }

        # ── Volcanoes section ──
        if ($ShowVolcano) {
            $hdr = New-Object System.Windows.Controls.TextBlock
            $hdr.Text = 'Volcanoes'
            $hdr.Foreground = $converter.ConvertFromString('#FF8800')
            $hdr.FontSize = 9; $hdr.FontWeight = 'Bold'
            $hdr.Margin = [System.Windows.Thickness]::new(0, $(if ($ShowConflict -or $ShowPower) { 5 } else { 0 }), 0, 2)
            $panel.Children.Add($hdr) | Out-Null

            $volcanoItems = @(
                @{ Color = '#FF2222'; Label = 'Warning' },
                @{ Color = '#FF8800'; Label = 'Watch' },
                @{ Color = '#FFCC00'; Label = 'Advisory' },
                @{ Color = '#44AA44'; Label = 'Normal' }
            )
            foreach ($item in $volcanoItems) {
                $row = New-Object System.Windows.Controls.StackPanel
                $row.Orientation = 'Horizontal'
                $row.Margin = [System.Windows.Thickness]::new(4, 1, 0, 1)
                $tri = New-Object System.Windows.Shapes.Polygon
                $tri.Fill = $converter.ConvertFromString($item.Color)
                $tri.Stroke = $converter.ConvertFromString('#88FFFFFF')
                $tri.StrokeThickness = 0.5
                $pts = New-Object System.Windows.Media.PointCollection
                $pts.Add([System.Windows.Point]::new(4, 0))
                $pts.Add([System.Windows.Point]::new(0, 8))
                $pts.Add([System.Windows.Point]::new(8, 8))
                $tri.Points = $pts
                $tri.Margin = [System.Windows.Thickness]::new(0, 0, 5, 0)
                $tri.VerticalAlignment = 'Center'
                $lbl = New-Object System.Windows.Controls.TextBlock
                $lbl.Text = $item.Label
                $lbl.Foreground = $converter.ConvertFromString('#CCCCCC')
                $lbl.FontSize = 8; $lbl.VerticalAlignment = 'Center'
                $row.Children.Add($tri) | Out-Null
                $row.Children.Add($lbl) | Out-Null
                $panel.Children.Add($row) | Out-Null
            }
        }

        # Position at bottom-right of map canvas (avoids market data panel on the left)
        $border.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
        $legendWidth = $border.DesiredSize.Width
        $legendHeight = $border.DesiredSize.Height
        [System.Windows.Controls.Canvas]::SetLeft($border, $Width - $legendWidth - 10)
        [System.Windows.Controls.Canvas]::SetTop($border, $Height - $legendHeight - 10)
        $canvasMap.Children.Add($border) | Out-Null
    }

    function Draw-GlobeOutline {
        param([double]$Width, [double]$Height, [string]$Style = 'VectorDark')
        $converter = [System.Windows.Media.BrushConverter]::new()
        $R = [Math]::Min($Width, $Height) / 2 * 0.92
        $cx = $Width / 2; $cy = $Height / 2
        $minimalStyle = $Style -eq 'Minimal'

        # Star field background (seeded for consistency)
        $rng = New-Object System.Random(42)
        for ($i = 0; $i -lt 200; $i++) {
            $sx = $rng.NextDouble() * $Width
            $sy = $rng.NextDouble() * $Height
            # Skip stars inside the globe circle
            $dx = $sx - $cx; $dy = $sy - $cy
            if ([Math]::Sqrt($dx * $dx + $dy * $dy) -lt ($R + 4)) { continue }
            $starSize = 0.5 + $rng.NextDouble() * 1.5
            $brightness = [int](80 + $rng.NextDouble() * 175)
            $star = New-Object System.Windows.Shapes.Ellipse
            $star.Width = $starSize; $star.Height = $starSize
            $hexBright = $brightness.ToString('X2')
            $star.Fill = $converter.ConvertFromString("#$hexBright$hexBright$hexBright")
            $star.IsHitTestVisible = $false
            [System.Windows.Controls.Canvas]::SetLeft($star, $sx)
            [System.Windows.Controls.Canvas]::SetTop($star, $sy)
            $canvasMap.Children.Add($star) | Out-Null
        }

        # Atmosphere glow — radial gradient ring behind globe
        $glowR = $R * 1.08
        $glowEllipse = New-Object System.Windows.Shapes.Ellipse
        $glowEllipse.Width = $glowR * 2; $glowEllipse.Height = $glowR * 2
        $glowBrush = New-Object System.Windows.Media.RadialGradientBrush
        $glowBrush.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(0, 60, 120, 255), 0.85)))
        $glowBrush.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(40, 60, 120, 255), 0.92)))
        $glowBrush.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(0, 60, 120, 255), 1.0)))
        $glowEllipse.Fill = $glowBrush
        $glowEllipse.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($glowEllipse, $cx - $glowR)
        [System.Windows.Controls.Canvas]::SetTop($glowEllipse, $cy - $glowR)
        $canvasMap.Children.Add($glowEllipse) | Out-Null

        # Globe circle
        $circle = New-Object System.Windows.Shapes.Ellipse
        $circle.Width = $R * 2; $circle.Height = $R * 2
        $circle.Stroke = $converter.ConvertFromString($(if ($minimalStyle) { '#596B91' } else { '#333355' }))
        $circle.StrokeThickness = 1
        $circle.Fill = $converter.ConvertFromString($(if ($minimalStyle) { '#17172B' } else { '#0D1B2A' }))
        $circle.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($circle, $cx - $R)
        [System.Windows.Controls.Canvas]::SetTop($circle, $cy - $R)
        $canvasMap.Children.Add($circle) | Out-Null
        # Graticule lines
        $gratBrush = $converter.ConvertFromString($(if ($minimalStyle) { '#334A70' } else { '#1AFFFFFF' }))
        # Latitude circles
        for ($lat = -60; $lat -le 60; $lat += 30) {
            $polyLine = New-Object System.Windows.Shapes.Polyline
            $polyLine.Stroke = $gratBrush; $polyLine.StrokeThickness = 0.5
            $polyLine.IsHitTestVisible = $false
            $pts = New-Object System.Windows.Media.PointCollection
            for ($lon = -180; $lon -le 180; $lon += 5) {
                $p = Convert-LatLonToGlobe -Lat $lat -Lon $lon -Width $Width -Height $Height
                if ($p.Visible) { $pts.Add([System.Windows.Point]::new($p.X, $p.Y)) }
            }
            $polyLine.Points = $pts
            $canvasMap.Children.Add($polyLine) | Out-Null
        }
        # Longitude arcs
        for ($lon = -180; $lon -lt 180; $lon += 30) {
            $polyLine = New-Object System.Windows.Shapes.Polyline
            $polyLine.Stroke = $gratBrush; $polyLine.StrokeThickness = 0.5
            $polyLine.IsHitTestVisible = $false
            $pts = New-Object System.Windows.Media.PointCollection
            for ($lat = -90; $lat -le 90; $lat += 5) {
                $p = Convert-LatLonToGlobe -Lat $lat -Lon $lon -Width $Width -Height $Height
                if ($p.Visible) { $pts.Add([System.Windows.Point]::new($p.X, $p.Y)) }
            }
            $polyLine.Points = $pts
            $canvasMap.Children.Add($polyLine) | Out-Null
        }
    }

    function Initialize-WorldMap {
        Fetch-LiveFeedData
        $focusedMapKey = $null
        if ($canvasMap.IsKeyboardFocusWithin -and
            [System.Windows.Input.Keyboard]::FocusedElement -is [System.Windows.Controls.Button]) {
            $focusedMapKey = [string][System.Windows.Input.Keyboard]::FocusedElement.Tag
        }
        $canvasMap.Children.Clear()
        $script:mapMarkers = @{}
        $script:mapClusters = @{}

        $converter = [System.Windows.Media.BrushConverter]::new()
        $w = $canvasMap.ActualWidth
        $h = $canvasMap.ActualHeight

        if ($w -lt 50 -or $h -lt 50) { return }

        $visibleMapLayers = Get-MarketMapVisibleLayers `
            -ExchangeLocationsRequested ([bool]$chkExchangeLocations.IsChecked) `
            -FinancialCentresRequested ([bool]$chkFinancialCentres.IsChecked) `
            -TimeZoneBoundariesRequested ([bool]$chkTZBoundaries.IsChecked) `
            -ExchangeLocationsAllowed $exchangeLocationsAvailability.allowed `
            -FinancialCentresAllowed $financialCentresAvailability.allowed `
            -TimeZoneBoundariesAllowed $timeZoneBoundariesAvailability.allowed
        if ($null -eq $script:mapLayerFailures) { $script:mapLayerFailures = @{} }
        $validatedExchangeLocations = @()
        if ($visibleMapLayers.ExchangeLocations -or $visibleMapLayers.FinancialCentres) {
            $exchangeLayerResult = Invoke-MarketMapLayerRender -LayerName 'exchange locations' `
                -Failures $script:mapLayerFailures -Render {
                if (-not $script:marketMapExchangeLocations) {
                    $locationCatalogPath = Join-Path $dataDir 'overlays\exchange-locations.json'
                    $locationCatalog = Get-Content -LiteralPath $locationCatalogPath -Raw -ErrorAction Stop |
                        ConvertFrom-Json -ErrorAction Stop
                    if ($locationCatalog._metadata.sourceId -ne 'project-map-locations') {
                        throw 'Exchange-location source metadata does not match the reviewed map source.'
                    }
                    $mapLocations = @(Get-MarketMapValidatedExchangeLocations -Exchanges $locationCatalog.Locations)
                    $exchangeRowsByCode = @{}
                    foreach ($exchangeRow in $script:exchangeRows) {
                        $exchangeRowsByCode[[string]$exchangeRow.Code] = $exchangeRow
                    }
                    $script:marketMapExchangeLocations = @(
                        foreach ($location in $mapLocations) {
                            if (-not $exchangeRowsByCode.ContainsKey([string]$location.Code)) {
                                throw "Map location '$($location.Code)' is not present in the exchange catalog."
                            }
                            $exchangeRow = $exchangeRowsByCode[[string]$location.Code]
                            $exchangeRow.Latitude = $location.Latitude
                            $exchangeRow.Longitude = $location.Longitude
                            $exchangeRow
                        }
                    )
                }
                , @($script:marketMapExchangeLocations)
            }
            if ($exchangeLayerResult.Succeeded) {
                $validatedExchangeLocations = @($exchangeLayerResult.Value)
            }
        }

        # Determine map style from ComboBox
        $selectedStyle = 'NightSatellite'
        if ($cmbMapStyle.SelectedItem -and $cmbMapStyle.SelectedItem.Tag) {
            $selectedStyle = $cmbMapStyle.SelectedItem.Tag
        }

        # Globe mode: draw globe background and graticule
        if ($script:mapProjection -eq 'Globe') {
            $globeBackground = if ($selectedStyle -eq 'Minimal') { '#111122' } else { '#0A0A1A' }
            $mapBg = New-Object System.Windows.Shapes.Rectangle
            $mapBg.Width = $w; $mapBg.Height = $h
            $mapBg.Fill = $converter.ConvertFromString($globeBackground)
            $mapBg.IsHitTestVisible = $false
            $canvasMap.Children.Add($mapBg) | Out-Null
            Draw-GlobeOutline -Width $w -Height $h -Style $selectedStyle
            # Draw continent polygons on globe
            Draw-GlobeContinents -Width $w -Height $h -Style $selectedStyle
        }
        else {
            # Flat map backgrounds
            $useImage = $false
            $imageToLoad = $null
            switch ($selectedStyle) {
                'NightSatellite' {
                    $imageToLoad = Get-MarketMapAvailableCachedImagePath `
                        -Sources $script:sourceRightsRegister.sources `
                        -SourceId 'nasa-earth-at-night' -Path $mapImagePath
                }
                'BlueMarble' {
                    $bmPath = Join-Path $appDataDir 'bluemarble.jpg'
                    $imageToLoad = Get-MarketMapAvailableCachedImagePath `
                        -Sources $script:sourceRightsRegister.sources `
                        -SourceId 'nasa-blue-marble' -Path $bmPath
                }
            }
            if ($imageToLoad -and (Test-Path $imageToLoad) -and $selectedStyle -ne 'VectorDark' -and $selectedStyle -ne 'Minimal') {
                try {
                    $uri = New-Object System.Uri($imageToLoad, [System.UriKind]::Absolute)
                    $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
                    $bmp.BeginInit()
                    $bmp.UriSource = $uri
                    $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
                    $bmp.EndInit()
                    $img = New-Object System.Windows.Controls.Image
                    $img.Source = $bmp; $img.Width = $w; $img.Height = $h
                    $img.Stretch = [System.Windows.Media.Stretch]::Fill
                    $img.IsHitTestVisible = $false
                    [System.Windows.Controls.Canvas]::SetLeft($img, 0)
                    [System.Windows.Controls.Canvas]::SetTop($img, 0)
                    $canvasMap.Children.Add($img) | Out-Null
                    $useImage = $true
                }
                catch {
                    Set-LiveMapRefreshFailure -Cache $script:mapRefreshState.Entries[$selectedStyle].Cache `
                        -Message "Cannot decode the cached map image: $($_.Exception.Message)"
                }
            }

            if (-not $useImage) {
                $bgColor = if ($selectedStyle -eq 'Minimal') { '#111122' } else { '#0D1B2A' }
                $mapBg = New-Object System.Windows.Shapes.Rectangle
                $mapBg.Width = $w; $mapBg.Height = $h
                $mapBg.Fill = $converter.ConvertFromString($bgColor)
                $canvasMap.Children.Add($mapBg) | Out-Null
            }

            # Grid lines
            $showGrid = (-not $useImage) -or ($chkShowGridLines -and $chkShowGridLines.IsChecked)
            if ($showGrid) {
                $gridBrush = $converter.ConvertFromString($(if ($useImage) { '#33FFFFFF' } else { '#152238' }))
                for ($i = 1; $i -lt 6; $i++) {
                    $line = New-Object System.Windows.Shapes.Line
                    $line.X1 = 0; $line.X2 = $w; $line.Y1 = ($h / 6) * $i; $line.Y2 = $line.Y1
                    $line.Stroke = $gridBrush; $line.StrokeThickness = 0.5
                    $line.IsHitTestVisible = $false
                    $canvasMap.Children.Add($line) | Out-Null
                }
                for ($i = 1; $i -lt 12; $i++) {
                    $line = New-Object System.Windows.Shapes.Line
                    $line.X1 = ($w / 12) * $i; $line.X2 = $line.X1; $line.Y1 = 0; $line.Y2 = $h
                    $line.Stroke = $gridBrush; $line.StrokeThickness = 0.5
                    $line.IsHitTestVisible = $false
                    $canvasMap.Children.Add($line) | Out-Null
                }
                $eqLine = New-Object System.Windows.Shapes.Line
                $eqLine.X1 = 0; $eqLine.X2 = $w; $eqLine.Y1 = $h / 2; $eqLine.Y2 = $h / 2
                $eqLine.Stroke = $converter.ConvertFromString($(if ($useImage) { '#44FFFFFF' } else { '#1E3A5F' }))
                $eqLine.StrokeThickness = 1; $eqLine.IsHitTestVisible = $false
                $da = New-Object System.Windows.Media.DoubleCollection; $da.Add(4.0); $da.Add(4.0)
                $eqLine.StrokeDashArray = $da
                $canvasMap.Children.Add($eqLine) | Out-Null
            }

            # Draw continent outlines (when no satellite image)
            if (-not $useImage) {
                $fillColor = switch ($selectedStyle) {
                    'Minimal' { '#1A1A33' }
                    default { '#1B3A2A' }
                }
                $strokeColor = switch ($selectedStyle) {
                    'Minimal' { '#333366' }
                    default { '#2D6B45' }
                }
                $landFill = $converter.ConvertFromString($fillColor)
                $landStroke = $converter.ConvertFromString($strokeColor)
                Draw-FlatContinents -Width $w -Height $h -Fill $landFill -Stroke $landStroke
            }
        } # end Flat vs Globe

        # ── Overlays (before markers); each layer fails independently ──
        $overlayRenders = [ordered]@{
            'political boundaries' = @{
                Enabled = $politicalBoundariesAvailability.allowed -and $chkPoliticalBounds -and $chkPoliticalBounds.IsChecked
                Render = { Draw-PoliticalBoundaries -Width $w -Height $h }
            }
            'UTC bands' = @{
                Enabled = $chkTimeZoneBands -and $chkTimeZoneBands.IsChecked
                Render = { Draw-TimeZoneBands -Width $w -Height $h }
            }
            'day/night' = @{
                Enabled = $chkTerminator -and $chkTerminator.IsChecked
                Render = { Draw-SolarTerminator -Width $w -Height $h }
            }
            'earthquakes' = @{
                Enabled = $earthquakeAvailability.allowed -and $chkEarthquakes -and $chkEarthquakes.IsChecked
                Render = { Draw-Earthquakes -Width $w -Height $h }
            }
            'volcanoes' = @{
                Enabled = $volcanoAvailability.allowed -and $chkVolcanoes -and $chkVolcanoes.IsChecked
                Render = { Draw-Volcanoes -Width $w -Height $h }
            }
            'natural events' = @{
                Enabled = $naturalEventsAllowed -and $chkNaturalEvents -and $chkNaturalEvents.IsChecked
                Render = { Draw-NaturalEvents -Width $w -Height $h }
            }
            'submarine cables' = @{
                Enabled = $submarineCablesAvailability.allowed -and $chkSubmarineCables -and $chkSubmarineCables.IsChecked
                Render = { Draw-SubmarineCables -Width $w -Height $h }
            }
            'time-zone boundaries' = @{
                Enabled = $visibleMapLayers.TimeZoneBoundaries
                Render = { Draw-TZBoundaries -Width $w -Height $h }
            }
            'power plants' = @{
                Enabled = $powerPlantsAvailability.allowed -and $chkPowerPlants -and $chkPowerPlants.IsChecked
                Render = { Draw-PowerPlants -Width $w -Height $h }
            }
            'datacentres' = @{
                Enabled = $dataCentersAvailability.allowed -and $chkDatacenters -and $chkDatacenters.IsChecked
                Render = { Draw-DataCenters -Width $w -Height $h }
            }
            'conflict zones' = @{
                Enabled = $conflictZonesAvailability.allowed -and $chkConflictZones -and $chkConflictZones.IsChecked
                Render = { Draw-ConflictZones -Width $w -Height $h }
            }
        }
        foreach ($overlayName in $overlayRenders.Keys) {
            $overlay = $overlayRenders[$overlayName]
            if ($overlay.Enabled) {
                $null = Invoke-MarketMapLayerRender -LayerName $overlayName `
                    -Failures $script:mapLayerFailures -Render $overlay.Render
            }
            else {
                $script:mapLayerFailures.Remove($overlayName)
            }
        }

        # Overlay legend
        Draw-OverlayLegend -Width $w -Height $h `
            -ShowConflict ($conflictZonesAvailability.allowed -and $chkConflictZones -and $chkConflictZones.IsChecked) `
            -ShowPower ($chkPowerPlants -and $chkPowerPlants.IsChecked) `
            -ShowVolcano ($chkVolcanoes -and $chkVolcanoes.IsChecked)
        Draw-MapFeedStatus -Width $w

        if ($visibleMapLayers.FinancialCentres) {
            $null = Invoke-MarketMapLayerRender -LayerName 'financial centres' `
                -Failures $script:mapLayerFailures -Render {
                if (-not $script:marketMapFinancialCentres) {
                    $financialCentresPath = Join-Path $dataDir 'overlays\financial-centres.json'
                    $financialCentreCatalog = Get-Content -LiteralPath $financialCentresPath -Raw -ErrorAction Stop |
                        ConvertFrom-Json -ErrorAction Stop
                    if ($financialCentreCatalog._metadata.sourceId -ne 'project-map-locations') {
                        throw 'Financial-centre source metadata does not match the reviewed map source.'
                    }
                    $script:marketMapFinancialCentres = @(
                        Get-MarketMapValidatedFinancialCentres `
                            -Centres $financialCentreCatalog.Centres `
                            -ExchangeIds @($validatedExchangeLocations.Code)
                    )
                }
                Draw-FinancialCentres -Width $w -Height $h `
                    -Centres $script:marketMapFinancialCentres
            }
        }
        else {
            $script:mapLayerFailures.Remove('financial centres')
        }
        if (-not ($visibleMapLayers.ExchangeLocations -or $visibleMapLayers.FinancialCentres)) {
            $script:mapLayerFailures.Remove('exchange locations')
        }
        $txtMapLayerStatus.Text = Get-MarketMapLayerStatusText -UnavailableLayers $script:mapUnavailableLayers `
            -Failures $script:mapLayerFailures

        # ── Place exchange markers with clustering ──

        $activeRows = if ($visibleMapLayers.ExchangeLocations) {
            @($validatedExchangeLocations | Where-Object { $_.IsActive })
        }
        else {
            @()
        }
        $clusterThreshold = 20  # pixel distance to cluster

        # Compute pixel positions for all active rows
        $positions = @{}
        foreach ($row in $activeRows) {
            $pos = Convert-LatLonToCanvas -Lat $row.Latitude -Lon $row.Longitude -Width $w -Height $h
            $positions[$row.Code] = @{ Row = $row; X = $pos.X; Y = $pos.Y; Visible = $pos.Visible; Clustered = $false }
        }

        # Find clusters (groups of markers within threshold distance)
        $clusters = [System.Collections.Generic.List[hashtable]]::new()
        $clustered = @{}
        foreach ($code1 in $positions.Keys) {
            if ($clustered.ContainsKey($code1)) { continue }
            $p1 = $positions[$code1]
            if (-not $p1.Visible) { continue }
            $group = @($code1)
            foreach ($code2 in $positions.Keys) {
                if ($code2 -eq $code1 -or $clustered.ContainsKey($code2)) { continue }
                $p2 = $positions[$code2]
                if (-not $p2.Visible) { continue }
                $dist = [Math]::Sqrt(($p1.X - $p2.X) * ($p1.X - $p2.X) + ($p1.Y - $p2.Y) * ($p1.Y - $p2.Y))
                if ($dist -lt $clusterThreshold) {
                    $group += $code2
                    $clustered[$code2] = $true
                }
            }
            if ($group.Count -gt 1) {
                $clustered[$code1] = $true
                $clusterRows = @($group | ForEach-Object { $positions[$_].Row })
                $clusters.Add(@{ Codes = $group; Rows = $clusterRows })
            }
        }

        # Render non-clustered markers
        foreach ($code in $positions.Keys) {
            if ($clustered.ContainsKey($code)) { continue }
            $p = $positions[$code]
            if (-not $p.Visible) { continue }
            Add-MapMarker -Row $p.Row -CanvasWidth $w -CanvasHeight $h
        }

        # Render clusters
        foreach ($cluster in $clusters) {
            $clusterKey = ($cluster.Codes | Sort-Object) -join '|'
            if ($script:expandedCluster -eq $clusterKey) {
                # Expanded: show individual markers in a fan layout
                $count = $cluster.Codes.Count
                $fanRadius = 25
                for ($i = 0; $i -lt $count; $i++) {
                    $angle = (2 * [Math]::PI / $count) * $i - [Math]::PI / 2
                    $ox = [Math]::Cos($angle) * $fanRadius
                    $oy = [Math]::Sin($angle) * $fanRadius
                    $row = $cluster.Rows[$i]
                    Add-MapMarker -Row $row -CanvasWidth $w -CanvasHeight $h -OffsetX $ox -OffsetY $oy -IsExpanded $true
                }
                # Draw a subtle connecting line from center to each expanded marker
                $centerLat = ($cluster.Rows | Measure-Object -Property Latitude -Average).Average
                $centerLon = ($cluster.Rows | Measure-Object -Property Longitude -Average).Average
                $centerPos = Convert-LatLonToCanvas -Lat $centerLat -Lon $centerLon -Width $w -Height $h
                if ($centerPos.Visible) {
                    for ($i = 0; $i -lt $count; $i++) {
                        $angle = (2 * [Math]::PI / $count) * $i - [Math]::PI / 2
                        $ox = [Math]::Cos($angle) * $fanRadius
                        $oy = [Math]::Sin($angle) * $fanRadius
                        $cLine = New-Object System.Windows.Shapes.Line
                        $cLine.X1 = $centerPos.X; $cLine.Y1 = $centerPos.Y
                        $cLine.X2 = $centerPos.X + $ox; $cLine.Y2 = $centerPos.Y + $oy
                        $cLine.Stroke = $converter.ConvertFromString('#44FFFFFF')
                        $cLine.StrokeThickness = 0.5; $cLine.IsHitTestVisible = $false
                        $canvasMap.Children.Add($cLine) | Out-Null
                    }
                }
            }
            # Keep a center control in expanded clusters so keyboard users can collapse them.
            Add-ClusterMarker -Cluster $cluster -CanvasWidth $w -CanvasHeight $h
        }
        if ($focusedMapKey) {
            $focusTarget = $null
            if ($script:mapMarkers.ContainsKey($focusedMapKey)) {
                $focusTarget = $script:mapMarkers[$focusedMapKey].Button
            }
            elseif ($script:mapClusters.ContainsKey($focusedMapKey)) {
                $focusTarget = $script:mapClusters[$focusedMapKey].Button
            }
            else {
                foreach ($cluster in $script:mapClusters.Values) {
                    if ($focusedMapKey -in $cluster.Codes) { $focusTarget = $cluster.Button; break }
                }
                if (-not $focusTarget) {
                    foreach ($code in $focusedMapKey.Split('|')) {
                        if ($script:mapMarkers.ContainsKey($code)) { $focusTarget = $script:mapMarkers[$code].Button; break }
                    }
                }
            }
            if ($focusTarget) { [void]$focusTarget.Focus() }
            else { [void]$btnZoomReset.Focus() }
        }
        Update-MarketMapZoomCompensation -Canvas $canvasMap -Zoom $script:mapZoom -PreviousZoom 1.0
        $script:mapRenderedZoom = $script:mapZoom
    }

    # Continent polygon data — loads Natural Earth-sourced JSON if available, falls back to inline data
    # Source: https://www.naturalearthdata.com/ (Public Domain) — generated by tools/Convert-NaturalEarthToPS.ps1
    function Get-ContinentData {
        # Try to load high-resolution Natural Earth data from JSON
        $jsonPath = Join-Path $PSScriptRoot '..\Data\continent-coords.json'
        if (Test-Path $jsonPath) {
            try {
                $jsonData = Get-Content $jsonPath -Raw | ConvertFrom-Json
                $regions = if ($jsonData.regions) { $jsonData.regions } else { $jsonData }
                $result = foreach ($r in $regions) {
                    $coords = foreach ($c in $r.Coords) {
                        , @([double]$c[0], [double]$c[1])
                    }
                    @{ Name = $r.Name; Coords = $coords }
                }
                return $result
            }
            catch {
                Write-Verbose "Failed to load continent data from JSON, using fallback: $_"
            }
        }

        # Fallback: original hand-crafted polygon data (~383 points, 12 regions)
        return @(
            @{ Name = 'NorthAmerica'; Coords = @(
                    @(49, -125), @(55, -130), @(60, -140), @(64, -140), @(68, -165), @(72, -160), @(72, -140),
                    @(70, -130), @(75, -120), @(78, -100), @(78, -75), @(75, -60), @(70, -55), @(65, -60),
                    @(60, -65), @(55, -60), @(52, -56), @(47, -53), @(45, -60), @(43, -66), @(42, -70),
                    @(40, -74), @(35, -75), @(30, -82), @(25, -80), @(25, -82), @(20, -87), @(15, -83),
                    @(10, -84), @(8, -77), @(10, -74), @(12, -72), @(15, -75), @(18, -88), @(20, -90),
                    @(22, -97), @(25, -100), @(28, -96), @(30, -94), @(30, -90), @(29, -89), @(30, -88),
                    @(30, -85), @(32, -81), @(35, -77), @(37, -76), @(39, -74), @(41, -72), @(42, -71),
                    @(43, -70), @(45, -67), @(47, -68), @(48, -65), @(49, -67), @(48, -69), @(46, -72),
                    @(46, -76), @(44, -79), @(42, -83), @(43, -87), @(45, -85), @(46, -84), @(48, -88),
                    @(49, -95), @(49, -105), @(49, -115), @(49, -125)
                )
            },
            @{ Name = 'SouthAmerica'; Coords = @(
                    @(12, -72), @(10, -74), @(8, -77), @(5, -77), @(2, -80), @(-2, -80), @(-5, -81),
                    @(-6, -77), @(-4, -70), @(-2, -50), @(-3, -42), @(-5, -35), @(-8, -35), @(-13, -39),
                    @(-18, -40), @(-23, -42), @(-28, -49), @(-33, -52), @(-38, -57), @(-42, -62),
                    @(-46, -66), @(-50, -70), @(-52, -70), @(-55, -68), @(-56, -70), @(-55, -73),
                    @(-50, -75), @(-46, -76), @(-42, -73), @(-38, -73), @(-35, -72), @(-30, -71),
                    @(-27, -70), @(-22, -70), @(-18, -70), @(-15, -75), @(-10, -78), @(-5, -80),
                    @(-2, -80), @(2, -78), @(5, -77), @(8, -72), @(10, -72), @(12, -72)
                )
            },
            @{ Name = 'Europe'; Coords = @(
                    @(36, -6), @(37, -9), @(39, -9), @(42, -9), @(43, -8), @(44, -2), @(46, -2),
                    @(47, 2), @(49, 0), @(51, 2), @(53, 5), @(54, 8), @(56, 8), @(55, 12), @(57, 10),
                    @(58, 12), @(60, 11), @(63, 10), @(65, 12), @(68, 15), @(70, 20), @(71, 26),
                    @(70, 28), @(69, 31), @(67, 26), @(60, 28), @(58, 23), @(55, 22), @(54, 18),
                    @(54, 14), @(53, 14), @(52, 10), @(50, 6), @(48, 8), @(47, 7), @(46, 14),
                    @(45, 14), @(44, 13), @(42, 15), @(40, 18), @(38, 24), @(36, 28), @(35, 25),
                    @(38, 20), @(39, 20), @(41, 18), @(40, 15), @(38, 13), @(37, 15), @(36, 14),
                    @(36, 12), @(38, 10), @(39, 3), @(38, 0), @(37, -2), @(36, -5), @(36, -6)
                )
            },
            @{ Name = 'Africa'; Coords = @(
                    @(37, -6), @(36, -5), @(36, 0), @(35, 10), @(33, 10), @(30, 10), @(32, 32),
                    @(30, 33), @(22, 36), @(15, 42), @(12, 44), @(12, 50), @(5, 42), @(0, 42),
                    @(-5, 39), @(-10, 40), @(-15, 40), @(-18, 36), @(-22, 35), @(-25, 33),
                    @(-30, 31), @(-34, 26), @(-34, 18), @(-30, 16), @(-25, 15), @(-18, 12),
                    @(-12, 14), @(-6, 12), @(0, 10), @(4, 10), @(5, 1), @(4, -2), @(5, -5),
                    @(4, -7), @(5, -10), @(10, -15), @(15, -17), @(20, -17), @(22, -16),
                    @(25, -14), @(28, -10), @(30, -10), @(32, -5), @(35, -2), @(37, -6)
                )
            },
            @{ Name = 'Asia'; Coords = @(
                    @(70, 28), @(72, 40), @(73, 55), @(75, 70), @(77, 100), @(75, 110),
                    @(73, 140), @(70, 170), @(67, 170), @(65, 165), @(62, 160), @(60, 150),
                    @(57, 140), @(55, 135), @(52, 140), @(48, 135), @(44, 132), @(40, 130),
                    @(38, 128), @(36, 127), @(35, 129), @(33, 126), @(30, 122), @(25, 120),
                    @(22, 114), @(22, 108), @(18, 108), @(12, 105), @(8, 105), @(5, 103),
                    @(2, 104), @(-2, 106), @(-7, 106), @(-8, 115), @(-6, 120), @(-7, 130),
                    @(-8, 140), @(-5, 142), @(-6, 148), @(-10, 148), @(-8, 140), @(-8, 130),
                    @(-8, 120), @(-8, 115), @(-10, 110), @(-8, 106), @(-5, 100), @(-2, 98),
                    @(5, 98), @(8, 100), @(12, 100), @(13, 93), @(8, 80), @(5, 80),
                    @(8, 77), @(15, 75), @(20, 73), @(25, 68), @(28, 65), @(25, 60),
                    @(28, 51), @(30, 48), @(32, 36), @(35, 36), @(38, 35), @(40, 28),
                    @(42, 28), @(45, 30), @(47, 35), @(50, 40), @(53, 40), @(55, 40),
                    @(58, 50), @(60, 55), @(60, 60), @(58, 70), @(55, 72), @(52, 55),
                    @(50, 50), @(50, 45), @(52, 40), @(55, 40), @(58, 50), @(60, 55),
                    @(60, 28), @(67, 26), @(69, 31), @(70, 28)
                )
            },
            @{ Name = 'India'; Coords = @(
                    @(28, 68), @(30, 74), @(30, 78), @(28, 85), @(26, 89), @(22, 90),
                    @(22, 88), @(18, 84), @(15, 80), @(10, 80), @(8, 77), @(10, 76),
                    @(13, 75), @(15, 74), @(20, 73), @(22, 69), @(25, 68), @(28, 68)
                )
            },
            @{ Name = 'Australia'; Coords = @(
                    @(-12, 130), @(-12, 136), @(-14, 136), @(-14, 141), @(-18, 146),
                    @(-24, 152), @(-28, 154), @(-33, 152), @(-37, 150), @(-39, 146),
                    @(-39, 144), @(-37, 140), @(-35, 137), @(-35, 135), @(-32, 132),
                    @(-32, 128), @(-34, 122), @(-34, 116), @(-32, 115), @(-28, 114),
                    @(-24, 114), @(-22, 114), @(-18, 122), @(-15, 129), @(-12, 130)
                )
            },
            @{ Name = 'Japan'; Coords = @(
                    @(45, 142), @(43, 145), @(40, 140), @(38, 140), @(36, 140),
                    @(34, 135), @(33, 131), @(34, 130), @(35, 133), @(36, 136),
                    @(37, 137), @(39, 140), @(41, 140), @(43, 143), @(45, 142)
                )
            },
            @{ Name = 'UK'; Coords = @(
                    @(50, -6), @(51, -5), @(52, -4), @(53, -3), @(54, -3), @(55, -2),
                    @(56, -3), @(57, -2), @(58, -3), @(59, -3), @(58, -5), @(57, -6),
                    @(56, -5), @(55, -5), @(54, -5), @(53, -4), @(52, -5), @(51, -5), @(50, -6)
                )
            },
            @{ Name = 'Greenland'; Coords = @(
                    @(60, -45), @(63, -42), @(68, -30), @(72, -22), @(76, -20), @(78, -18),
                    @(80, -25), @(82, -35), @(82, -50), @(80, -60), @(78, -68), @(76, -70),
                    @(72, -55), @(68, -52), @(65, -53), @(62, -50), @(60, -45)
                )
            },
            @{ Name = 'Iceland'; Coords = @(
                    @(64, -22), @(65, -18), @(66, -16), @(66, -14), @(65, -14),
                    @(64, -16), @(63, -18), @(63, -22), @(64, -22)
                )
            },
            @{ Name = 'NewZealand'; Coords = @(
                    @(-35, 174), @(-37, 176), @(-39, 177), @(-41, 176), @(-42, 174),
                    @(-44, 170), @(-46, 167), @(-47, 167), @(-46, 169), @(-44, 172),
                    @(-42, 173), @(-40, 176), @(-38, 176), @(-36, 175), @(-35, 174)
                )
            }
        )
    }

    function Draw-FlatContinents {
        param([double]$Width, [double]$Height, $Fill, $Stroke)
        foreach ($cont in Get-ContinentData) {
            $poly = New-Object System.Windows.Shapes.Polygon
            $poly.Fill = $Fill; $poly.Stroke = $Stroke
            $poly.StrokeThickness = 1; $poly.Opacity = 0.85
            $poly.IsHitTestVisible = $false
            $points = New-Object System.Windows.Media.PointCollection
            foreach ($c in $cont.Coords) {
                $px = (($c[1] + 180) / 360) * $Width
                $py = ((90 - $c[0]) / 180) * $Height
                $points.Add([System.Windows.Point]::new($px, $py))
            }
            $poly.Points = $points
            $canvasMap.Children.Add($poly) | Out-Null
        }
    }

    function Draw-GlobeContinents {
        param([double]$Width, [double]$Height, [string]$Style = 'VectorDark')
        $converter = [System.Windows.Media.BrushConverter]::new()
        $minimalStyle = $Style -eq 'Minimal'
        $landFill = $converter.ConvertFromString($(if ($minimalStyle) { '#26395C' } else { '#1B3A2A' }))
        $landStroke = $converter.ConvertFromString($(if ($minimalStyle) { '#7085B3' } else { '#2D6B45' }))
        foreach ($cont in Get-ContinentData) {
            $poly = New-Object System.Windows.Shapes.Polygon
            $poly.Fill = $landFill; $poly.Stroke = $landStroke
            $poly.StrokeThickness = 1; $poly.Opacity = 0.85
            $poly.IsHitTestVisible = $false
            $points = New-Object System.Windows.Media.PointCollection
            $anyVisible = $false
            foreach ($c in $cont.Coords) {
                $p = Convert-LatLonToGlobe -Lat $c[0] -Lon $c[1] -Width $Width -Height $Height -ClampToLimb
                if ($p.Visible -or $p.OnLimb) {
                    $points.Add([System.Windows.Point]::new($p.X, $p.Y))
                    if ($p.Visible) { $anyVisible = $true }
                }
            }
            if ($anyVisible -and $points.Count -ge 3) {
                $poly.Points = $points
                $canvasMap.Children.Add($poly) | Out-Null
            }
        }
    }

    # ── Exchange Detail Flyout ────────────────────────────────────

    function Close-ExchangeFlyout {
        $flyoutPanel.Visibility = 'Collapsed'
        $script:currentFlyoutCode = $null
        Update-DashboardResponsiveLayout
        $target = $script:flyoutReturnControl
        $script:flyoutReturnControl = $null
        if ($target -and -not [System.Windows.PresentationSource]::FromVisual($target)) {
            $code = [string]$target.Tag
            if ($target.Content -is [System.Windows.Controls.Border]) {
                $target = $script:cardElements[$code].Card
            }
            else {
                $target = $script:mapMarkers[$code].Button
                if (-not $target) {
                    foreach ($cluster in $script:mapClusters.Values) {
                        if ($code -in $cluster.Codes) { $target = $cluster.Button; break }
                    }
                }
            }
        }
        if ($target -and $target.IsVisible) { [void]$target.Focus() }
        else { [void]$btnZoomReset.Focus() }
    }

    function Show-ExchangeFlyout {
        param([string]$ExchangeCode, [System.Windows.Controls.Button]$Invoker)

        if ($Invoker) { $script:flyoutReturnControl = $Invoker }

        # Toggle off if same exchange clicked
        if ($script:currentFlyoutCode -eq $ExchangeCode -and $flyoutPanel.Visibility -eq 'Visible') {
            Close-ExchangeFlyout
            return
        }

        $script:currentFlyoutCode = $ExchangeCode
        $marketDataPanel.Visibility = 'Collapsed'
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Find the exchange row
        $row = $script:exchangeRows | Where-Object { $_.Code -eq $ExchangeCode } | Select-Object -First 1
        if (-not $row) { return }

        # Get status info
        $exObj = [PSCustomObject]@{
            TimeZoneId      = $row.TimeZoneId
            OpenTimeLocal   = $row.OpenTime
            CloseTimeLocal  = $row.CloseTime
            LunchBreakStart = $row.LunchBreakStart
            LunchBreakEnd   = $row.LunchBreakEnd
            Code            = $row.Code
        }
        $statusInfo = Get-ExchangeStatus -Exchange $exObj
        $statusColor = Get-StatusColor -Status $statusInfo.Status

        # Set header
        $flyoutTitle.Text = "$($row.Symbol) - $($row.DisplayName)"

        # Clear and rebuild content
        $flyoutContent.Children.Clear()

        # Helper: add a detail row
        function Add-FlyoutRow {
            param([string]$Label, [string]$Value, [string]$ValueColor = '#E0E0E0', [bool]$IsLink = $false, [string]$LinkUrl = '')

            $panel = New-Object System.Windows.Controls.StackPanel
            $panel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)

            $lblKey = New-Object System.Windows.Controls.TextBlock
            $lblKey.Text = $Label
            $lblKey.FontSize = 10
            $lblKey.Foreground = $converter.ConvertFromString('#AAAAAA')
            $panel.Children.Add($lblKey) | Out-Null

            if ($IsLink -and $LinkUrl) {
                $lblVal = New-Object System.Windows.Controls.TextBlock
                $lblVal.FontSize = 12
                $lblVal.Cursor = [System.Windows.Input.Cursors]::Hand
                $lblVal.Foreground = $converter.ConvertFromString('#4488FF')
                $lblVal.TextDecorations = [System.Windows.TextDecorations]::Underline
                $lblVal.Text = $Value
                $lblVal.TextWrapping = 'Wrap'
                $link = New-DashboardLinkButton -Content $lblVal -Metadata $lblKey -Uri $LinkUrl `
                    -Name "Open exchange website: $($row.DisplayName)" -LinkType 'exchange website' `
                    -Description 'Press Enter or Space to open the exchange website in your browser.'
                $panel.Children.Add($link) | Out-Null
            }
            else {
                $lblVal = New-Object System.Windows.Controls.TextBlock
                $lblVal.Text = $Value
                $lblVal.FontSize = 12
                $lblVal.Foreground = $converter.ConvertFromString($ValueColor)
                $lblVal.TextWrapping = 'Wrap'
                $panel.Children.Add($lblVal) | Out-Null
            }

            $flyoutContent.Children.Add($panel) | Out-Null
        }

        # Status and countdown
        Add-FlyoutRow -Label 'Status' -Value $statusInfo.Text -ValueColor $statusColor
        Add-FlyoutRow -Label 'Countdown' -Value $row.CountdownText -ValueColor $statusColor
        Add-FlyoutRow -Label 'Local Time' -Value $row.CurrentLocalTime
        Add-FlyoutRow -Label 'Hours' -Value "$($row.OpenTime) – $($row.CloseTime)"
        Add-FlyoutRow -Label 'Location' -Value "$($row.City), $($row.Country)"

        # Divider
        $divider = New-Object System.Windows.Shapes.Rectangle
        $divider.Height = 1
        $divider.Fill = $converter.ConvertFromString('#0F3460')
        $divider.Margin = [System.Windows.Thickness]::new(0, 4, 0, 8)
        $flyoutContent.Children.Add($divider) | Out-Null

        # Exchange details from JSON
        if ($script:exchangeDetails.ContainsKey($ExchangeCode)) {
            $detail = $script:exchangeDetails[$ExchangeCode]
            Add-FlyoutRow -Label 'Primary Index' -Value $detail.PrimaryIndex
            Add-FlyoutRow -Label 'Market Cap' -Value $detail.MarketCapUSD -ValueColor '#00CC66'
            Add-FlyoutRow -Label 'Listed Companies' -Value "$($detail.ListedCompanies)"
            Add-FlyoutRow -Label 'Currency' -Value "$($detail.CurrencySymbol) $($detail.Currency)"
            Add-FlyoutRow -Label 'Founded' -Value "$($detail.Founded)"
            Add-FlyoutRow -Label 'Regulator' -Value $detail.Regulator
            Add-FlyoutRow -Label 'Website' -Value $detail.Website -IsLink $true -LinkUrl $detail.Website

            # Description divider + text
            $div2 = New-Object System.Windows.Shapes.Rectangle
            $div2.Height = 1
            $div2.Fill = $converter.ConvertFromString('#0F3460')
            $div2.Margin = [System.Windows.Thickness]::new(0, 4, 0, 8)
            $flyoutContent.Children.Add($div2) | Out-Null

            $descBlock = New-Object System.Windows.Controls.TextBlock
            $descBlock.Text = $detail.Description
            $descBlock.FontSize = 11
            $descBlock.Foreground = $converter.ConvertFromString('#AAAAAA')
            $descBlock.TextWrapping = 'Wrap'
            $flyoutContent.Children.Add($descBlock) | Out-Null
        }
        else {
            Add-FlyoutRow -Label 'Details' -Value 'No additional data available' -ValueColor '#AAAAAA'
        }

        $flyoutPanel.Visibility = 'Visible'
        Update-DashboardResponsiveLayout
        if ($Invoker -and $Invoker.IsKeyboardFocusWithin) { [void]$btnCloseFlyout.Focus() }
    }

    # ── Countdown Card Creation ──────────────────────────────────

    $script:cardElements = @{}

    function New-CountdownCard {
        param([PSCustomObject]$Row)

        $converter = [System.Windows.Media.BrushConverter]::new()

        $card = New-Object System.Windows.Controls.Border
        $card.Width = 220
        $card.Margin = [System.Windows.Thickness]::new(5)
        $card.Padding = [System.Windows.Thickness]::new(10)
        $card.CornerRadius = [System.Windows.CornerRadius]::new(6)
        $card.Background = $converter.ConvertFromString('#16213E')
        $card.BorderBrush = $converter.ConvertFromString('#0F3460')
        $card.BorderThickness = [System.Windows.Thickness]::new(1)

        $stack = New-Object System.Windows.Controls.StackPanel

        # Exchange name
        $lblName = New-Object System.Windows.Controls.TextBlock
        $lblName.Text = "$($Row.Symbol) - $($Row.City)"
        $lblName.FontSize = 13
        $lblName.FontWeight = [System.Windows.FontWeights]::Bold
        $lblName.Foreground = $converter.ConvertFromString('#E0E0E0')
        $lblName.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
        $stack.Children.Add($lblName) | Out-Null

        # Full name
        $lblFull = New-Object System.Windows.Controls.TextBlock
        $lblFull.Text = $Row.DisplayName
        $lblFull.FontSize = 10
        $lblFull.Foreground = $converter.ConvertFromString('#AAAAAA')
        $lblFull.TextTrimming = 'CharacterEllipsis'
        $lblFull.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
        $stack.Children.Add($lblFull) | Out-Null

        # Countdown text
        $lblCountdown = New-Object System.Windows.Controls.TextBlock
        $lblCountdown.Text = '--:--:--'
        $lblCountdown.FontSize = 24
        $lblCountdown.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
        $lblCountdown.FontWeight = [System.Windows.FontWeights]::Bold
        $lblCountdown.Foreground = $converter.ConvertFromString('#00CC66')
        $lblCountdown.HorizontalAlignment = 'Center'
        $lblCountdown.Margin = [System.Windows.Thickness]::new(0, 2, 0, 4)
        $stack.Children.Add($lblCountdown) | Out-Null

        # Status text
        $lblStatus = New-Object System.Windows.Controls.TextBlock
        $lblStatus.Text = 'Loading...'
        $lblStatus.FontSize = 11
        $lblStatus.Foreground = $converter.ConvertFromString('#AAAAAA')
        $lblStatus.HorizontalAlignment = 'Center'
        $stack.Children.Add($lblStatus) | Out-Null

        # Hours line
        $lblHours = New-Object System.Windows.Controls.TextBlock
        $lblHours.Text = "Hours: $($Row.OpenTime) - $($Row.CloseTime)"
        $lblHours.FontSize = 10
        $lblHours.Foreground = $converter.ConvertFromString('#AAAAAA')
        $lblHours.HorizontalAlignment = 'Center'
        $lblHours.Margin = [System.Windows.Thickness]::new(0, 4, 0, 0)
        $stack.Children.Add($lblHours) | Out-Null

        $card.Child = $stack
        $card.Cursor = [System.Windows.Input.Cursors]::Hand

        $card.Tag = $Row.Code
        $button = New-DashboardExchangeButton -Content $card -Code $Row.Code -Name "$($Row.DisplayName) countdown"

        $script:cardElements[$Row.Code] = @{
            Card      = $button
            Countdown = $lblCountdown
            Status    = $lblStatus
            Border    = $card
        }

        return $button
    }

    function Rebuild-Cards {
        $panelCards.Children.Clear()
        $script:cardElements = @{}
        foreach ($row in $script:exchangeRows) {
            if ($row.IsActive) {
                $card = New-CountdownCard -Row $row
                $panelCards.Children.Add($card) | Out-Null
            }
        }
    }

    # ── Notification System ───────────────────────────────────────

    $script:notifyIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:notifyIcon.Icon = [System.Drawing.SystemIcons]::Information
    $script:notifyIcon.Text = 'Stock Exchange Countdown'
    $script:notifyIcon.Visible = $true

    # Context menu
    $contextMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $showItem = New-Object System.Windows.Forms.ToolStripMenuItem
    $showItem.Text = 'Show Dashboard'
    $showItem.Add_Click({ $window.WindowState = 'Normal'; $window.Activate() })
    $contextMenu.Items.Add($showItem) | Out-Null

    $separator = New-Object System.Windows.Forms.ToolStripSeparator
    $contextMenu.Items.Add($separator) | Out-Null

    $exitItem = New-Object System.Windows.Forms.ToolStripMenuItem
    $exitItem.Text = 'Exit'
    $exitItem.Add_Click({
            $script:forceExit = $true
            $script:notifyIcon.Visible = $false
            $script:notifyIcon.Dispose()
            $window.Close()
        })
    $contextMenu.Items.Add($exitItem) | Out-Null
    $script:notifyIcon.ContextMenuStrip = $contextMenu

    $script:notifyIcon.Add_MouseDoubleClick({
            $window.WindowState = 'Normal'
            $window.Activate()
        })

    # Exit button in header bar
    $btnExit.Add_Click({
            $result = [System.Windows.MessageBox]::Show('Exit the dashboard?', 'Confirm Exit', 'YesNo', 'Question')
            if ($result -eq 'Yes') {
                $script:forceExit = $true
                $script:notifyIcon.Visible = $false
                $script:notifyIcon.Dispose()
                $window.Close()
            }
        })

    function Send-Notification {
        param([string]$Title, [string]$Message)
        try {
            $script:notifyIcon.ShowBalloonTip(5000, $Title, $Message, [System.Windows.Forms.ToolTipIcon]::Information)
        }
        catch {
            Write-Verbose "Notification failed: $($_.Exception.Message)"
        }
    }

    function Check-Notifications {
        param([PSCustomObject]$Row, [hashtable]$StatusInfo)

        if ($StatusInfo.Status -notin @('Open', 'ClosingSoon', 'ClosingImminent')) { return }
        if (-not $StatusInfo.TimeRemaining) { return }

        $key30 = "$($Row.Code)_30_$((Get-Date).ToString('yyyy-MM-dd'))"
        $key15 = "$($Row.Code)_15_$((Get-Date).ToString('yyyy-MM-dd'))"
        $key5 = "$($Row.Code)_5_$((Get-Date).ToString('yyyy-MM-dd'))"

        $mins = $StatusInfo.TimeRemaining.TotalMinutes
        $qualifier = if ($StatusInfo.IsEstimate) { ' (estimated from regular hours; holidays not verified)' } else { '' }

        if ($chkNotify30.IsChecked -and $mins -le 30 -and $mins -gt 15 -and -not $script:notificationsFired.ContainsKey($key30)) {
            Send-Notification -Title "$($Row.Symbol) Closing Soon" -Message "$($Row.DisplayName) closes in 30 minutes$qualifier"
            $script:notificationsFired[$key30] = $true
        }
        if ($chkNotify15.IsChecked -and $mins -le 15 -and $mins -gt 5 -and -not $script:notificationsFired.ContainsKey($key15)) {
            Send-Notification -Title "$($Row.Symbol) Closing" -Message "$($Row.DisplayName) closes in 15 minutes$qualifier"
            $script:notificationsFired[$key15] = $true
        }
        if ($chkNotify5.IsChecked -and $mins -le 5 -and -not $script:notificationsFired.ContainsKey($key5)) {
            Send-Notification -Title "$($Row.Symbol) CLOSING IMMINENT" -Message "$($Row.DisplayName) closes in 5 minutes!$qualifier"
            $script:notificationsFired[$key5] = $true
        }
    }

    # ── Timer Tick Handler ────────────────────────────────────────

    function Update-AllDisplays {
        $converter = [System.Windows.Media.BrushConverter]::new()

        # Update header UTC clock
        $txtHeaderClock.Text = "UTC: $([DateTime]::UtcNow.ToString('HH:mm:ss'))"

        # Update world clocks
        foreach ($key in $script:clockLabels.Keys) {
            $info = $script:clockLabels[$key]
            try {
                $tz = [System.TimeZoneInfo]::FindSystemTimeZoneById($info.TzId)
                $localTime = [System.TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $tz)
                $info.TimeLabel.Text = "$($localTime.ToString('HH:mm:ss')) $($info.Abbrev)"
            }
            catch {
                $info.TimeLabel.Text = 'Error'
            }
        }

        # Track next close for status bar
        $nextCloseExchange = $null
        $nextCloseRemaining = $null

        foreach ($row in $script:exchangeRows) {
            # Build a temporary exchange object for the status function
            $exObj = [PSCustomObject]@{
                TimeZoneId      = $row.TimeZoneId
                OpenTimeLocal   = $row.OpenTime
                CloseTimeLocal  = $row.CloseTime
                LunchBreakStart = $row.LunchBreakStart
                LunchBreakEnd   = $row.LunchBreakEnd
                Code            = $row.Code
            }

            $statusInfo = Get-ExchangeStatus -Exchange $exObj
            $color = Get-StatusColor -Status $statusInfo.Status

            # Update DataGrid row properties
            $row.StatusText = $statusInfo.Text
            $row.StatusColor = $color

            if ($statusInfo.TimeRemaining) {
                $row.CountdownText = "{0:D2}:{1:D2}:{2:D2}" -f [int]$statusInfo.TimeRemaining.TotalHours, $statusInfo.TimeRemaining.Minutes, $statusInfo.TimeRemaining.Seconds
            }
            else {
                $row.CountdownText = '--:--:--'
            }

            # Update local time
            try {
                $localNow = Get-ExchangeLocalTime -Exchange $exObj
                $row.CurrentLocalTime = $localNow.ToString('HH:mm:ss')
            }
            catch {
                $row.CurrentLocalTime = '--:--:--'
            }

            # Track next close
            if ($row.IsActive -and $statusInfo.CountdownTarget -eq 'Close' -and $statusInfo.TimeRemaining) {
                if (-not $nextCloseRemaining -or $statusInfo.TimeRemaining -lt $nextCloseRemaining) {
                    $nextCloseExchange = $row.Symbol
                    $nextCloseRemaining = $statusInfo.TimeRemaining
                }
            }

            # Update card if active
            if ($row.IsActive -and $script:cardElements.ContainsKey($row.Code)) {
                $ce = $script:cardElements[$row.Code]
                $ce.Countdown.Text = $row.CountdownText
                $ce.Countdown.Foreground = $converter.ConvertFromString($color)
                $ce.Status.Text = $statusInfo.Text
                $ce.Status.Foreground = $converter.ConvertFromString($color)
                $ce.Border.BorderBrush = $converter.ConvertFromString($color)
            }

            # Update map marker
            if ($script:mapMarkers -and $script:mapMarkers.ContainsKey($row.Code)) {
                $mm = $script:mapMarkers[$row.Code]
                $mm.Marker.Fill = $converter.ConvertFromString($color)
                $mm.Glow.Fill = $converter.ConvertFromString(($color -replace '^#', '#33'))
                $mm.Tooltip.Content = "$($row.DisplayName) ($($row.Symbol))`n$($statusInfo.Text)"
            }

            # Check notifications
            if ($row.IsActive) {
                Check-Notifications -Row $row -StatusInfo $statusInfo
            }
        }

        # Update cluster markers
        if ($script:mapClusters) {
            foreach ($key in @($script:mapClusters.Keys)) {
                $cl = $script:mapClusters[$key]
                $clusterColor = Get-ClusterPriorityColor -Codes $cl.Codes
                $cl.Dot.Fill = $converter.ConvertFromString($clusterColor)
                $cl.Glow.Fill = $converter.ConvertFromString(($clusterColor -replace '^#', '#33'))
                # Update cluster tooltip with current status
                $names = @()
                foreach ($code in $cl.Codes) {
                    $r = $script:exchangeRows | Where-Object { $_.Code -eq $code } | Select-Object -First 1
                    if ($r) { $names += "$($r.DisplayName) ($($r.Symbol)) — $($r.StatusText)" }
                }
                $cl.Tooltip.Content = $names -join "`n"
            }
        }

        # Update status bar
        $scheduleSuffix = if ($script:holidayCoverageVerified) { '' } else { ' (est.)' }
        if ($nextCloseExchange -and $nextCloseRemaining) {
            $ncs = "{0:D2}:{1:D2}:{2:D2}" -f [int]$nextCloseRemaining.TotalHours, $nextCloseRemaining.Minutes, $nextCloseRemaining.Seconds
            $txtNextClose.Text = "Next close: $nextCloseExchange in $ncs$scheduleSuffix"
            $window.Title = "PSExchangeClock — Next: $nextCloseExchange $ncs"
        }
        elseif (-not $script:scheduleDisplayDecision.allowed) {
            $txtNextClose.Text = 'Exchange schedules unavailable'
            $window.Title = 'PSExchangeClock — Global Market Dashboard'
        }
        else {
            $txtNextClose.Text = "All markets closed$scheduleSuffix"
            $window.Title = 'PSExchangeClock — Global Market Dashboard'
        }

        $txtStatus.Text = "Active: $(@($script:exchangeRows | Where-Object { $_.IsActive }).Count) exchanges | Updated: $([DateTime]::Now.ToString('HH:mm:ss'))"

        # Refresh DataGrid display
        $gridExchanges.Items.Refresh()
    }

    # ── Event Handlers ────────────────────────────────────────────

    # Flyout close button — show market data panel when flyout closes
    $closeExchangeFlyout = Get-Command Close-ExchangeFlyout -CommandType Function -ErrorAction Stop
    Initialize-DashboardExchangeDetailsKeyboard -Panel $flyoutPanel -CloseButton $btnCloseFlyout `
        -CloseCommand $closeExchangeFlyout

    $btnToggleMarketData.Add_Click({
            $script:responsiveShowMarketData = -not $script:responsiveShowMarketData
            if ($flyoutPanel.Visibility -eq 'Visible') {
                $flyoutPanel.Visibility = 'Collapsed'
                $script:currentFlyoutCode = $null
                $script:flyoutReturnControl = $null
            }
            Update-DashboardResponsiveLayout
        })

    $btnToggleWorldClocks.Add_Click({
            $script:responsiveShowWorldClocks = -not $script:responsiveShowWorldClocks
            Update-DashboardResponsiveLayout
        })

    $window.Add_SizeChanged({
            Update-DashboardResponsiveLayout
        })

    # Market Data tab button handlers
    $btnTabNews.Add_Click({ Set-ActiveMarketTab -TabName 'News' })
    $btnTabFx.Add_Click({ Set-ActiveMarketTab -TabName 'FX' })
    $btnTabCrypto.Add_Click({ Set-ActiveMarketTab -TabName 'Crypto' })
    $btnTabIndices.Add_Click({ Set-ActiveMarketTab -TabName 'Indices' })
    $btnTabCommodities.Add_Click({ Set-ActiveMarketTab -TabName 'Commodities' })
    $btnTabStocks.Add_Click({ Set-ActiveMarketTab -TabName 'Stocks' })

    # API key save button
    $btnSaveApiKeys.Add_Click({
            $fredSecret = $txtFredKey.SecurePassword.Copy()
            $avSecret = $txtAlphaVantageKey.SecurePassword.Copy()
            $cmcSecret = $txtCoinMarketCapKey.SecurePassword.Copy()
            try {
                if ($null -eq $script:credentialStore) {
                    $txtStatus.Text = 'Select an available credential backend before saving API keys.'
                    return
                }

                $fredConfigured = [bool]$script:credentialConfigured.Fred
                $alphaVantageConfigured = [bool]$script:credentialConfigured.AlphaVantage
                $coinMarketCapConfigured = [bool]$script:credentialConfigured.CoinMarketCap
                $verifiedLegacyFields = [System.Collections.Generic.List[string]]::new()
                if ($fredSecret.Length -gt 0) {
                    Set-CredentialSecretVerified -CredentialStore $script:credentialStore `
                        -CredentialName 'Fred' -Secret $fredSecret | Out-Null
                    $fredConfigured = $true
                }
                if ($avSecret.Length -gt 0) {
                    Set-CredentialSecretVerified -CredentialStore $script:credentialStore `
                        -CredentialName 'AlphaVantage' -Secret $avSecret | Out-Null
                    $alphaVantageConfigured = $true
                    $verifiedLegacyFields.Add('AlphaVantageApiKey')
                }
                if ($cmcSecret.Length -gt 0) {
                    Set-CredentialSecretVerified -CredentialStore $script:credentialStore `
                        -CredentialName 'CoinMarketCap' -Secret $cmcSecret | Out-Null
                    $coinMarketCapConfigured = $true
                }
                if ($null -ne $script:userPrefs) {
                    foreach ($legacyField in $verifiedLegacyFields) {
                        $script:userPrefs.PSObject.Properties.Remove($legacyField)
                    }
                }

                Save-UserPreferences
                $script:credentialConfigured = @{
                    Fred = $fredConfigured
                    AlphaVantage = $alphaVantageConfigured
                    CoinMarketCap = $coinMarketCapConfigured
                }
                Set-CredentialControlState -PasswordBox $txtFredKey -StatusText $txtFredStatus `
                    -IsConfigured:$fredConfigured
                Set-CredentialControlState -PasswordBox $txtAlphaVantageKey -StatusText $txtAlphaVantageStatus `
                    -IsConfigured:$alphaVantageConfigured
                Set-CredentialControlState -PasswordBox $txtCoinMarketCapKey -StatusText $txtCoinMarketCapStatus `
                    -IsConfigured:$coinMarketCapConfigured
                Update-ApiKeyTabVisibility
                $txtStatus.Text = "Settings saved; credential backend: $($script:secretsBackend)"
                if ($script:activeMarketTab -in @('Crypto', 'Indices', 'Commodities', 'Stocks')) {
                    Update-MarketDataContent
                }
            }
            catch [System.Management.Automation.RuntimeException] {
                $txtStatus.Text = 'Could not verify secure credential storage. Entries were retained for retry.'
            }
            catch [System.ComponentModel.Win32Exception] {
                $txtStatus.Text = 'Could not access the selected credential backend. Entries were retained for retry.'
            }
            catch [System.IO.IOException] {
                $txtStatus.Text = 'Could not access the selected credential backend. Entries were retained for retry.'
            }
            catch [System.UnauthorizedAccessException] {
                $txtStatus.Text = 'Could not access the selected credential backend. Entries were retained for retry.'
            }
            catch [System.Security.SecurityException] {
                $txtStatus.Text = 'Could not access the selected credential backend. Entries were retained for retry.'
            }
            catch [System.InvalidOperationException] {
                $txtStatus.Text = 'Could not verify secure credential storage. Entries were retained for retry.'
            }
            catch [System.Xml.XmlException] {
                $txtStatus.Text = 'Could not access the selected credential backend. Entries were retained for retry.'
            }
            finally {
                $fredSecret.Dispose()
                $avSecret.Dispose()
                $cmcSecret.Dispose()
            }
        })

    # Helper: update tab visibility based on API keys
    function Update-ApiKeyTabVisibility {
        $converter = [System.Windows.Media.BrushConverter]::new()
        if ($script:credentialConfigured.Fred) {
            $btnTabIndices.Visibility = 'Visible'
            $btnTabCommodities.Visibility = 'Visible'
            $txtFredStatus.Text = 'Configured; saved value is not displayed.'
            $txtFredStatus.Foreground = $converter.ConvertFromString('#00CC66')
        }
        else {
            $btnTabIndices.Visibility = 'Collapsed'
            $btnTabCommodities.Visibility = 'Collapsed'
            $txtFredStatus.Text = if ($null -eq $script:credentialStore) {
                'Backend unavailable.'
            }
            else {
                'Not configured.'
            }
            if ($script:activeMarketTab -in @('Indices', 'Commodities')) { Set-ActiveMarketTab -TabName 'News' }
        }
        if ($script:credentialConfigured.AlphaVantage) {
            $btnTabStocks.Visibility = 'Visible'
            $txtAlphaVantageStatus.Text = 'Configured; saved value is not displayed.'
            $txtAlphaVantageStatus.Foreground = $converter.ConvertFromString('#00CC66')
        }
        else {
            $btnTabStocks.Visibility = 'Collapsed'
            $txtAlphaVantageStatus.Text = if ($null -eq $script:credentialStore) {
                'Backend unavailable.'
            }
            else {
                'Not configured.'
            }
            if ($script:activeMarketTab -eq 'Stocks') { Set-ActiveMarketTab -TabName 'News' }
        }
        if (-not $script:credentialConfigured.Fred) {
            $txtFredStatus.Foreground = $converter.ConvertFromString('#AAAAAA')
        }
        if (-not $script:credentialConfigured.AlphaVantage) {
            $txtAlphaVantageStatus.Foreground = $converter.ConvertFromString('#AAAAAA')
        }
    }

    function Apply-MapZoom {
        if (-not $canvasMap.RenderTransform -or $canvasMap.RenderTransform -isnot [System.Windows.Media.TransformGroup]) {
            $tg = New-Object System.Windows.Media.TransformGroup
            $tg.Children.Add((New-Object System.Windows.Media.ScaleTransform))
            $tg.Children.Add((New-Object System.Windows.Media.TranslateTransform))
            $canvasMap.RenderTransform = $tg
        }
        $tg = $canvasMap.RenderTransform
        $st = $tg.Children[0]
        $tt = $tg.Children[1]
        $st.ScaleX = $script:mapZoom
        $st.ScaleY = $script:mapZoom
        if ($script:mapZoom -le 1.01) {
            $tt.X = 0; $tt.Y = 0
        }
        else {
            $cw = $canvasMap.ActualWidth; $ch = $canvasMap.ActualHeight
            $maxPanX = $cw * ($script:mapZoom - 1); $maxPanY = $ch * ($script:mapZoom - 1)
            $script:mapPanX = [Math]::Max(-$maxPanX, [Math]::Min(0, $script:mapPanX))
            $script:mapPanY = [Math]::Max(-$maxPanY, [Math]::Min(0, $script:mapPanY))
            $tt.X = $script:mapPanX
            $tt.Y = $script:mapPanY
        }
        $previousZoom = if ($script:mapRenderedZoom -gt 0) { $script:mapRenderedZoom } else { 1.0 }
        Update-MarketMapZoomCompensation -Canvas $canvasMap -Zoom $script:mapZoom -PreviousZoom $previousZoom
        $script:mapRenderedZoom = $script:mapZoom
    }

    $initializeWorldMapCommand = Get-Command Initialize-WorldMap -CommandType Function -ErrorAction Stop
    $applyMapZoomCommand = Get-Command Apply-MapZoom -CommandType Function -ErrorAction Stop
    $rebuildCardsCommand = Get-Command Rebuild-Cards -CommandType Function -ErrorAction Stop
    $rebuildWorldClocksCommand = Get-Command Rebuild-WorldClocks -CommandType Function -ErrorAction Stop
    $saveUserPreferencesCommand = Get-Command Save-UserPreferences -CommandType Function -ErrorAction Stop
    $mapRefreshHandler = { & $initializeWorldMapCommand }.GetNewClosure()
    $refreshExchangeSelection = {
        & $rebuildCardsCommand
        & $rebuildWorldClocksCommand
        & $initializeWorldMapCommand
        & $saveUserPreferencesCommand
    }.GetNewClosure()

    # Select All / Deselect All buttons
    $btnSelectAll.Add_Click({
            $currentSource = $gridExchanges.ItemsSource
            foreach ($row in $currentSource) {
                $row.IsActive = $true
            }
            $gridExchanges.Items.Refresh()
            & $refreshExchangeSelection
            $txtStatus.Text = "All visible exchanges selected"
        }.GetNewClosure())

    $btnDeselectAll.Add_Click({
            $currentSource = $gridExchanges.ItemsSource
            foreach ($row in $currentSource) {
                $row.IsActive = $false
            }
            $gridExchanges.Items.Refresh()
            & $refreshExchangeSelection
            $txtStatus.Text = "All visible exchanges deselected"
        }.GetNewClosure())

    # DataGrid cell edit — instant sync when Active toggled
    $gridExchanges.Add_CellEditEnding({
            param($cellSender, $cellArgs)
            if ($cellArgs.Column.Header -eq 'Active') {
                $window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action] {
                        & $refreshExchangeSelection
                    }.GetNewClosure())
            }
        }.GetNewClosure())

    # ── Map Toolbar Event Handlers ────────────────────────────────

    $chkShowGridLines.Add_Checked($mapRefreshHandler)
    $chkShowGridLines.Add_Unchecked($mapRefreshHandler)
    $cmbMapStyle.Add_SelectionChanged($mapRefreshHandler)

    # Map projection ComboBox
    $mapProjectionChangedHandler = {
            $sel = $cmbMapProjection.SelectedItem
            if ($sel -and $sel.Tag) {
                $script:mapProjection = [string]$sel.Tag
                $script:expandedCluster = $null
                if ($script:mapProjection -eq 'Globe') {
                    $currentStyle = if ($cmbMapStyle.SelectedItem) { [string]$cmbMapStyle.SelectedItem.Tag } else { 'VectorDark' }
                    if ($currentStyle -in @('NightSatellite', 'BlueMarble')) {
                        $script:preferredFlatMapStyle = $currentStyle
                    }
                    foreach ($item in $cmbMapStyle.Items) {
                        if ($item.Tag -notin @('NightSatellite', 'BlueMarble')) { continue }
                        $item.IsEnabled = $false
                        $attribution = if ($item.Tag -eq 'NightSatellite') {
                            $nightImageAvailability.attribution
                        }
                        else {
                            $blueMarbleAvailability.attribution
                        }
                        $item.ToolTip = "Image backgrounds are available in Flat Map view only. $attribution"
                    }
                    if ($currentStyle -in @('NightSatellite', 'BlueMarble')) {
                        $cmbMapStyle.SelectedItem = @($cmbMapStyle.Items |
                            Where-Object { $_.Tag -eq 'VectorDark' })[0]
                    }
                }
                else {
                    foreach ($item in $cmbMapStyle.Items) {
                        if ($item.Tag -eq 'NightSatellite') {
                            $item.IsEnabled = $nightImageAvailability.allowed
                            $item.ToolTip = if ($nightImageAvailability.allowed) {
                                "$($nightImageAvailability.attribution); historical 2012 background image."
                            }
                            else {
                                "Unavailable: source rights are not approved ($($nightImageAvailability.reason))."
                            }
                        }
                        elseif ($item.Tag -eq 'BlueMarble') {
                            $item.IsEnabled = $blueMarbleAvailability.allowed
                            $item.ToolTip = if ($blueMarbleAvailability.allowed) {
                                $blueMarbleAvailability.attribution
                            }
                            else {
                                "Unavailable: source rights are not approved ($($blueMarbleAvailability.reason))."
                            }
                        }
                    }
                    $preferredStyle = @($cmbMapStyle.Items |
                        Where-Object { $_.Tag -eq $script:preferredFlatMapStyle -and $_.IsEnabled })
                    if ($preferredStyle.Count) { $cmbMapStyle.SelectedItem = $preferredStyle[0] }
                }
                & $initializeWorldMapCommand
            }
    }
    $cmbMapProjection.Add_SelectionChanged($mapProjectionChangedHandler)

    # Overlay toggles
    foreach ($mapLayerControl in @(
            $chkExchangeLocations, $chkFinancialCentres, $chkTerminator, $chkTimeZoneBands,
            $chkPoliticalBounds, $chkEarthquakes, $chkVolcanoes, $chkNaturalEvents,
            $chkSubmarineCables, $chkPowerPlants, $chkDatacenters, $chkTZBoundaries, $chkConflictZones
        )) {
        $mapLayerControl.Add_Checked($mapRefreshHandler)
        $mapLayerControl.Add_Unchecked($mapRefreshHandler)
    }

    # Overlays flyout popup toggle
    $btnOverlays.Add_Checked({
            $popOverlays.PlacementTarget = $btnOverlays
            $popOverlays.IsOpen = $true
        })
    $btnOverlays.Add_Unchecked({
            $popOverlays.IsOpen = $false
        })
    $popOverlays.Add_Closed({
            $btnOverlays.IsChecked = $false
        })
    Initialize-DashboardOverlayKeyboard -Popup $popOverlays -Button $btnOverlays -InitialControl $chkTerminator

    # Zoom controls
    $btnZoomIn.Add_Click({
            $script:mapZoom = [Math]::Min($script:mapZoom * 1.4, 8.0)
            & $applyMapZoomCommand
        })

    $btnZoomOut.Add_Click({
            $script:mapZoom = [Math]::Max($script:mapZoom / 1.4, 1.0)
            if ($script:mapZoom -le 1.01) {
                $script:mapZoom = 1.0; $script:mapPanX = 0; $script:mapPanY = 0
            }
            & $applyMapZoomCommand
        })

    $btnZoomReset.Add_Click({
            $script:mapZoom = 1.0; $script:mapPanX = 0; $script:mapPanY = 0
            & $applyMapZoomCommand
        })

    # Globe auto-rotation toggle
    $btnGlobeSpin.Add_Checked({
            $script:globeSpinning = $true
        })
    $btnGlobeSpin.Add_Unchecked({
            $script:globeSpinning = $false
        })

    # Mouse wheel zoom on canvas
    $canvasMap.Add_MouseWheel({
            param($sender, $e)
            $delta = $e.Delta
            $oldZoom = $script:mapZoom
            if ($delta -gt 0) {
                $script:mapZoom = [Math]::Min($script:mapZoom * 1.15, 8.0)
            }
            else {
                $script:mapZoom = [Math]::Max($script:mapZoom / 1.15, 1.0)
            }
            if ($script:mapZoom -le 1.01) {
                $script:mapZoom = 1.0; $script:mapPanX = 0; $script:mapPanY = 0
            }
            # Zoom toward cursor position
            if ($script:mapZoom -gt 1.0 -and $oldZoom -gt 0) {
                # Pan offsets live in the unscaled container's coordinates, not the zoomed canvas's.
                $mousePos = $e.GetPosition($canvasMap.Parent)
                $scale = $script:mapZoom / $oldZoom
                $script:mapPanX = $mousePos.X - $scale * ($mousePos.X - $script:mapPanX)
                $script:mapPanY = $mousePos.Y - $scale * ($mousePos.Y - $script:mapPanY)
            }
            & $applyMapZoomCommand
            $e.Handled = $true
        })

    # Mouse drag to pan (right button for flat, left button for globe rotation)
    $canvasMap.Add_MouseRightButtonDown({
            param($sender, $e)
            if ($script:mapZoom -gt 1.0) {
                $script:mapDragging = $true
                $script:mapDragStart = $e.GetPosition($canvasMap.Parent)
                $script:mapPanStart = @{ X = $script:mapPanX; Y = $script:mapPanY }
                $canvasMap.CaptureMouse()
                $e.Handled = $true
            }
        })

    $canvasMap.Add_MouseMove({
            param($sender, $e)
            if ($script:mapDragging -and $script:mapDragStart) {
                $pos = $e.GetPosition($canvasMap.Parent)
                $script:mapPanX = $script:mapPanStart.X + ($pos.X - $script:mapDragStart.X)
                $script:mapPanY = $script:mapPanStart.Y + ($pos.Y - $script:mapDragStart.Y)
                & $applyMapZoomCommand
            }
            if ($script:globeDragging -and $script:mapProjection -eq 'Globe') {
                $pos = $e.GetPosition($canvasMap)
                $dx = $pos.X - $script:globeDragStart.X
                $dy = $pos.Y - $script:globeDragStart.Y
                $script:globeCenterLon = $script:globeDragStartLon - $dx * 0.3
                $script:globeCenterLat = [Math]::Max(-80, [Math]::Min(80, $script:globeDragStartLat + $dy * 0.3))
                & $initializeWorldMapCommand
                $script:globeDragStart = $pos
                $script:globeDragStartLon = $script:globeCenterLon
                $script:globeDragStartLat = $script:globeCenterLat
            }
        })

    $canvasMap.Add_MouseRightButtonUp({
            param($sender, $e)
            if ($script:mapDragging) {
                $script:mapDragging = $false
                $canvasMap.ReleaseMouseCapture()
                $e.Handled = $true
            }
        })

    # Globe rotation via left mouse drag
    $script:globeDragging = $false
    $script:globeDragStart = $null
    $script:globeDragStartLon = 0
    $script:globeDragStartLat = 0

    $canvasMap.Add_MouseLeftButtonDown({
            param($sender, $e)
            if ($script:mapProjection -eq 'Globe') {
                $script:globeDragging = $true
                $script:globeDragStart = $e.GetPosition($canvasMap)
                $script:globeDragStartLon = $script:globeCenterLon
                $script:globeDragStartLat = $script:globeCenterLat
                $canvasMap.CaptureMouse()
            }
        })

    $canvasMap.Add_MouseLeftButtonUp({
            param($sender, $e)
            if ($script:globeDragging) {
                $script:globeDragging = $false
                $canvasMap.ReleaseMouseCapture()
            }
        })

    # Filter textbox
    $txtFilter.Add_TextChanged({
            $filter = $txtFilter.Text.Trim()
            if ([string]::IsNullOrEmpty($filter)) {
                $gridExchanges.ItemsSource = $script:exchangeRows
            }
            else {
                $filtered = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
                foreach ($row in $script:exchangeRows) {
                    if ($row.DisplayName -match [regex]::Escape($filter) -or
                        $row.Country -match [regex]::Escape($filter) -or
                        $row.Symbol -match [regex]::Escape($filter) -or
                        $row.Code -match [regex]::Escape($filter) -or
                        $row.City -match [regex]::Escape($filter)) {
                        $filtered.Add($row)
                    }
                }
                $gridExchanges.ItemsSource = $filtered
            }
        })

    # Always on top
    $chkAlwaysOnTop.Add_Checked({ $window.Topmost = $true })
    $chkAlwaysOnTop.Add_Unchecked({ $window.Topmost = $false })

    # Refresh button (local catalog only; no network work on the dispatcher)
    function Invoke-ExchangeScheduleReload {
        $refreshed = @(Get-StockExchangeData -ForceRefresh)
        $byCode = @{}
        foreach ($exchange in $refreshed) { $byCode[$exchange.Code] = $exchange }
        foreach ($row in $script:exchangeRows) {
            $exchange = $byCode[$row.Code]
            if (-not $exchange) { continue }
            $row.OpenTime = $exchange.OpenTimeLocal
            $row.CloseTime = $exchange.CloseTimeLocal
            $row.LunchBreakStart = $exchange.LunchBreakStart
            $row.LunchBreakEnd = $exchange.LunchBreakEnd
        }
        $txtLastUpdated.Text = "Last updated: $([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')). $script:scheduleNote"
        "Reloaded $($refreshed.Count) exchange schedules from the bundled catalog"
    }

    $btnRefresh.Add_Click({
            try {
                $message = Invoke-ExchangeScheduleReload
                Update-AllDisplays
                $txtStatus.Text = $message
            }
            catch {
                $txtStatus.Text = "Refresh failed: $(ConvertTo-SanitizedDiagnosticText -Text $_.Exception.Message)"
            }
        })

    # Reset defaults
    $btnResetDefaults.Add_Click({
            foreach ($row in $script:exchangeRows) {
                $row.IsActive = $row.IsDefault
            }
            $gridExchanges.Items.Refresh()
            & $refreshExchangeSelection
            $txtStatus.Text = 'Reset to default exchanges'
        })

    # Canvas resize handler to redraw map
    $canvasMap.Add_SizeChanged($mapRefreshHandler)

    # Window loaded
    $window.Add_Loaded({
            Rebuild-WorldClocks
            Rebuild-Cards
            Update-DashboardResponsiveLayout

            # Apply user preferences to UI controls
            if ($script:userPrefs) {
                if ($script:userPrefs.NotifyThresholds) {
                    $chkNotify30.IsChecked = $script:userPrefs.NotifyThresholds -contains 30
                    $chkNotify15.IsChecked = $script:userPrefs.NotifyThresholds -contains 15
                    $chkNotify5.IsChecked = $script:userPrefs.NotifyThresholds -contains 5
                }
                if ($script:userPrefs.AlwaysOnTop) {
                    $chkAlwaysOnTop.IsChecked = $true
                    $window.Topmost = $true
                }
                # Load commodity base currency preference
                if ($script:userPrefs.CommodityBaseCurrency) {
                    $script:commodityBaseCurrency = $script:userPrefs.CommodityBaseCurrency
                }
            }

            $savedBackend = if ($script:userPrefs -and $script:userPrefs.SecretsBackend) {
                [string]$script:userPrefs.SecretsBackend
            }
            else {
                'CredentialManager'
            }
            $script:credentialBackendSelectionInitializing = $true
            try {
                $script:secretsBackend = $savedBackend
                $backendFound = $false
                for ($i = 0; $i -lt $cmbSecretsBackend.Items.Count; $i++) {
                    if ($cmbSecretsBackend.Items[$i].Tag -eq $savedBackend) {
                        $cmbSecretsBackend.SelectedIndex = $i
                        $txtSecretsBackendNote.Text = ($secretsBackendOptions | Where-Object Value -EQ $savedBackend).Note
                        $backendFound = $true
                        break
                    }
                }
                if (-not $backendFound) {
                    $cmbSecretsBackend.SelectedIndex = -1
                    $txtSecretsBackendNote.Text = 'Saved backend is not recognized. Select a backend explicitly.'
                }
            }
            finally {
                $script:credentialBackendSelectionInitializing = $false
            }

            if ($backendFound) {
                [void](Set-DashboardCredentialBackend -Backend $savedBackend)
            }
            else {
                Set-CredentialBackendUnavailable -Message 'Saved backend is not recognized. Select a backend explicitly.'
            }

            $legacyKeyMappings = @{
                TwelveDataApiKey = 'TwelveData'
                AlphaVantageApiKey = 'AlphaVantage'
            }
            $hasLegacyKeys = $false
            if ($script:userPrefs) {
                foreach ($legacyField in $legacyKeyMappings.Keys) {
                    $legacyProperty = $script:userPrefs.PSObject.Properties[$legacyField]
                    if ($legacyProperty -and -not [string]::IsNullOrWhiteSpace([string]$legacyProperty.Value)) {
                        $hasLegacyKeys = $true
                        break
                    }
                }
            }

            if ($hasLegacyKeys -and $null -ne $script:credentialStore) {
                try {
                    $migration = Move-LegacyApiKeysToCredentialStore -Preferences $script:userPrefs `
                        -CredentialStore $script:credentialStore -Mappings $legacyKeyMappings
                    if ($migration.Migrated.Count -gt 0) {
                        Save-UserPreferences
                        foreach ($legacyField in $migration.Migrated) {
                            if ($legacyKeyMappings[$legacyField] -eq 'TwelveData') {
                                $script:credentialConfigured.TwelveData = $true
                            }
                            elseif ($legacyKeyMappings[$legacyField] -eq 'AlphaVantage') {
                                $script:credentialConfigured.AlphaVantage = $true
                            }
                        }
                        $txtStatus.Text = 'Legacy API keys migrated to secure storage.'
                    }
                }
                catch [System.Management.Automation.RuntimeException] {
                    $txtStatus.Text = 'Legacy API-key migration could not be verified; plaintext preferences were retained.'
                }
                catch [System.ComponentModel.Win32Exception] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
                catch [System.IO.IOException] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
                catch [System.UnauthorizedAccessException] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
                catch [System.Security.SecurityException] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
                catch [System.InvalidOperationException] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
                catch [System.Xml.XmlException] {
                    $txtStatus.Text = 'Credential backend failed; plaintext preferences were retained for recovery.'
                }
            }
            elseif ($hasLegacyKeys) {
                $txtStatus.Text = 'Credential backend unavailable; plaintext preferences were retained for recovery.'
            }

            # Set up API key tab visibility
            Update-ApiKeyTabVisibility

            # Set last updated from cache
            $cachePath = Join-Path $dataDir 'exchange-data.json'
            if (Test-Path $cachePath) {
                try {
                    $cache = Get-Content $cachePath -Raw | ConvertFrom-Json
                    if ($cache.LastUpdated) {
                        $txtLastUpdated.Text = "Last updated: $($cache.LastUpdated). $script:scheduleNote"
                    }
                }
                catch { Write-Verbose "Exchange data cache could not be read. $_" }
            }
            $txtNextClose.ToolTip = $script:scheduleNote
            [System.Windows.Automation.AutomationProperties]::SetHelpText($txtNextClose, $script:scheduleNote)

            # Initial update
            Update-AllDisplays

            # Initialize market data panel with News tab
            Set-ActiveMarketTab -TabName 'News'
        })

    # Window closing — minimize to tray instead of closing (unless force exit)
    $script:forceExit = $false

    $window.Add_Closing({
            param($closeSender, $closeArgs)
            if ($script:forceExit) {
                $closeArgs.Cancel = $false
            }
            else {
                $closeArgs.Cancel = $true
                $window.WindowState = 'Minimized'
                $window.ShowInTaskbar = $false
                $script:notifyIcon.ShowBalloonTip(2000, 'Stock Exchange Countdown', 'Minimized to system tray. Double-click icon to restore.', [System.Windows.Forms.ToolTipIcon]::Info)
            }
        })

    # Restore from tray on state change
    $window.Add_StateChanged({
            if ($window.WindowState -ne 'Minimized') {
                $window.ShowInTaskbar = $true
            }
        })

    # ── Start Timers ──────────────────────────────────────────────

    $dashboardLifetime = @{ Active = $true }
    # Main 1-second countdown timer
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(1)
    $countdownAction = New-DashboardRefreshAction `
        -Command (Get-Command Update-AllDisplays -CommandType Function -ErrorAction Stop) -Lifetime $dashboardLifetime
    $timer.Add_Tick($countdownAction)
    $timer.Start()

    # Market data refresh timer (60 seconds)
    $marketDataTimer = New-Object System.Windows.Threading.DispatcherTimer
    $marketDataTimer.Interval = [TimeSpan]::FromSeconds(60)
    $marketDataTimer.Add_Tick({
            # Only refresh if market data panel is visible and on the Dashboard tab
            if ($marketDataPanel.Visibility -eq 'Visible') {
                Update-MarketDataContent
            }
        })
    $marketDataTimer.Start()

    $stockQuoteTimer = New-Object System.Windows.Threading.DispatcherTimer
    $stockQuoteTimer.Interval = [TimeSpan]::FromMilliseconds(250)
    $stockQuoteAction = New-DashboardRefreshAction `
        -Command (Get-Command Complete-StockQuote -CommandType Function -ErrorAction Stop) -Lifetime $dashboardLifetime
    $newsRefreshAction = New-DashboardRefreshAction `
        -Command (Get-Command Complete-NewsRefresh -CommandType Function -ErrorAction Stop) -Lifetime $dashboardLifetime
    $marketRefreshAction = New-DashboardRefreshAction `
        -Command (Get-Command Complete-MarketRefresh -CommandType Function -ErrorAction Stop) -Lifetime $dashboardLifetime
    $mapRefreshAction = New-DashboardRefreshAction `
        -Command (Get-Command Complete-MapRefresh -CommandType Function -ErrorAction Stop) -Lifetime $dashboardLifetime
    $stockQuoteTimer.Add_Tick($stockQuoteAction)
    $stockQuoteTimer.Add_Tick($newsRefreshAction)
    $stockQuoteTimer.Add_Tick($marketRefreshAction)
    $stockQuoteTimer.Add_Tick($mapRefreshAction)
    $completeHistoricalDashboardRefreshCommand = Get-Command Complete-HistoricalDashboardRefresh `
        -CommandType Function -ErrorAction Stop
    $historicalRefreshAction = {
        if ($null -ne $historicalChartState -and $null -ne $historicalChartState.Request) {
            [void](& $completeHistoricalDashboardRefreshCommand -State $historicalChartState)
        }
    }.GetNewClosure()
    $stockQuoteTimer.Add_Tick($historicalRefreshAction)
    $stockQuoteTimer.Start()

    $marketOverviewTimer = New-Object System.Windows.Threading.DispatcherTimer
    $marketOverviewTimer.Interval = [TimeSpan]::FromSeconds(60)
    $marketOverviewTimer.Add_Tick({
            if ($tabMain.SelectedItem -eq $tabMarketOverview) {
                & $updateMarketOverview
            }
        }.GetNewClosure())
    $marketOverviewTimer.Start()

    # Map overlay refresh timer (5 minutes — re-renders solar terminator + time line)
    $mapOverlayTimer = New-Object System.Windows.Threading.DispatcherTimer
    $mapOverlayTimer.Interval = [TimeSpan]::FromMinutes(5)
    $initializeWorldMap = Get-Command Initialize-WorldMap -CommandType Function -ErrorAction Stop
    $mapOverlayTimer.Add_Tick((New-MapOverlayRefreshAction -Canvas $canvasMap `
                -RefreshCommand $initializeWorldMap))
    $mapOverlayTimer.Start()

    # Globe spin timer (100ms — smooth auto-rotation when enabled)
    $globeSpinTimer = New-Object System.Windows.Threading.DispatcherTimer
    $globeSpinTimer.Interval = [TimeSpan]::FromMilliseconds(100)
    $globeSpinTimer.Add_Tick({
            if ($script:globeSpinning -and -not $script:globeDragging -and
                -not $canvasMap.IsKeyboardFocusWithin -and $script:mapProjection -eq 'Globe') {
                $script:globeCenterLon = ($script:globeCenterLon + 0.5) % 360
                if ($canvasMap.ActualWidth -gt 50 -and $canvasMap.ActualHeight -gt 50) {
                    & $initializeWorldMap
                }
            }
        })
    $globeSpinTimer.Start()

    # ── Show Window ───────────────────────────────────────────────

    # Use ShowDialog so the script can be re-run in the same session
    try {
        $app = [System.Windows.Application]::Current
        if (-not $app) {
            $app = New-Object System.Windows.Application
            $app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
        }
        $window.ShowDialog()
    }
    finally {
        $dashboardLifetime.Active = $false
        foreach ($dashboardTimer in @($timer, $marketDataTimer, $stockQuoteTimer,
                $marketOverviewTimer, $mapOverlayTimer, $globeSpinTimer)) {
            $dashboardTimer.Stop()
        }
        $timer.Remove_Tick($countdownAction)
        $stockQuoteTimer.Remove_Tick($stockQuoteAction)
        $stockQuoteTimer.Remove_Tick($newsRefreshAction)
        $stockQuoteTimer.Remove_Tick($marketRefreshAction)
        $stockQuoteTimer.Remove_Tick($mapRefreshAction)
        $stockQuoteTimer.Remove_Tick($historicalRefreshAction)
        try {
            if ($script:stockQuoteCoordinator) {
                Close-RefreshCoordinator -Coordinator $script:stockQuoteCoordinator
            }
        }
        finally {
            try {
                if ($script:newsRefreshCoordinator) {
                    Close-RefreshCoordinator -Coordinator $script:newsRefreshCoordinator
                }
            }
            finally {
                try {
                    if ($script:marketRefreshState -and $script:marketRefreshState.Coordinator) {
                        Close-RefreshCoordinator -Coordinator $script:marketRefreshState.Coordinator
                    }
                }
                finally {
                    try {
                        if ($script:mapRefreshState -and $script:mapRefreshState.Coordinator) {
                            Close-RefreshCoordinator -Coordinator $script:mapRefreshState.Coordinator
                        }
                    }
                    finally {
                        try {
                            if ($historicalChartState -and $historicalChartState.Coordinator) {
                                Close-RefreshCoordinator -Coordinator $historicalChartState.Coordinator
                            }
                        }
                        finally {
                            if ($script:notifyIcon) {
                                $script:notifyIcon.Visible = $false
                                $script:notifyIcon.Dispose()
                            }
                        }
                    }
                }
            }
        }
    }
} # end function New-StockExchangeCountdownDashboard
