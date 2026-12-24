# PSExchangeClock

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Lint](https://github.com/SWight-UK/PSExchangeClock/actions/workflows/lint.yml/badge.svg)](https://github.com/SWight-UK/PSExchangeClock/actions/workflows/lint.yml)

A WPF desktop dashboard for watching global stock exchange hours, free market data, financial news, delayed history and an infrastructure map, built entirely in PowerShell.

PSExchangeClock is an informational, hobby project maintained by one person. Market values are delayed or end-of-day data from free public sources. Don't use them for trading decisions.

Maintained at [SWight-UK/PSExchangeClock](https://github.com/SWight-UK/PSExchangeClock). The Gallery package name remains **PSExchangeClock**; the publishing account determines Gallery ownership.

![PSExchangeClock dashboard: Earth at Night map with exchanges, submarine cables and volcanoes, the Market Data news panel, countdown cards and world clocks](docs/images/dashboard.png)

## Features

### Dashboard

- **Countdown cards** for 20 major exchanges, colour-coded for open, closing soon, closed, pre-market and holiday. Lunch breaks are tracked for Tokyo, Shanghai and Hong Kong.
- **Calendar exceptions**: provisional Christmas/New Year 2026/27 full-day holidays and date-specific early closes for five exchanges. Coverage is incomplete; confirm times with the exchange.
- **World map** with clickable, clustered exchange markers.
  - Map styles: Earth at Night, Blue Marble, Vector Dark and Minimal.
  - Views: flat map or a rotating globe, both with zoom and pan.
- **Map overlays** from the toolbar:
  - *Markets*: exchange locations and global financial centres.
  - *Geography*: day/night terminator, approximate UTC bands, political borders and time-zone boundaries.
  - *Live events*: earthquakes (USGS), volcanoes (Smithsonian GVP), and natural events (GDACS and NASA EONET). Conflict zones (UCDP) also appear here, controlled by the source register.
  - *Infrastructure*: submarine cables, power plants by fuel type, and U.S. datacentres (IM3 open data).
- **Market Data panel**. Drag its edge to resize it, or collapse it.
  - **News**: 15 free public feeds, with source and category filters.
  - **FX Rates**: ECB reference rates.
  - **Crypto**: the top 10 coins.
  - **Indices**, **Commodities** and **Stocks**.
- **World clocks** for the base time zones and every active exchange.

### Other tabs

- **All Exchanges**: a sortable, filterable grid. Choose which exchanges to show.
- **Market Overview**: regional session states, with a legend and accessible grid navigation.
- **Historical Data**: delayed daily charts from 1 day to 5 years.
  - Instruments: 8 ECB currency pairs and 9 FRED series (S&P 500, NASDAQ, Dow, Nikkei 225, VIX, US 10Y yield, WTI and Brent crude, natural gas).
  - Charts have axes, a legend, a click crosshair, zoom and pan, and a local cache.
- **Settings**: notification thresholds, always-on-top, currencies, API keys with **Get a free key** links, and the key-storage backend.

### Built for low maintenance

- External provider sources use a source-rights register (`Data/data-source-register.json`). Listed holiday and early-close exceptions apply separately, with accuracy caveats rather than a rights gate.
- Rate limits are respected, and each panel keeps its last good data.
- Failures are shown in the panel rather than crashing the dashboard.
- Exchange hours work offline.

![Globe view with Vector Dark map style](docs/images/globe.png)

![Historical Data tab showing a one-year EUR/USD chart with axes and legend](docs/images/historical.png)

## Quick Start

```powershell
Install-Module PSExchangeClock -Scope CurrentUser
Start-PSExchangeClock
```

Or use the full function name:

```powershell
New-StockExchangeCountdownDashboard
```

## Requirements

- **PowerShell 7+** on Windows (WPF requires Windows)
- Use a **PowerShell 7 STA process** for the WPF dashboard; no separate .NET Framework installation is required by the module.
- **Internet connection** for news, market data and live map layers (exchange hours work offline)

### Optional free API keys

The dashboard works without keys. With no keys you still get exchange hours, the map and overlays, news, ECB FX rates and ECB history. Free keys unlock more data:

| Service | Get a key | Unlocks |
|---------|-----------|---------|
| FRED (St. Louis Fed) | [fred.stlouisfed.org](https://fred.stlouisfed.org/docs/api/api_key.html) | Indices (8 series), commodities (10 series), FRED history |
| Alpha Vantage | [alphavantage.co](https://www.alphavantage.co/support/#api-key) | Stock quotes, index ETF proxies, extra FX pairs (AED, SAR, TWD) |
| CoinMarketCap | [coinmarketcap.com/api](https://coinmarketcap.com/api/) | Top 10 cryptocurrencies |

Enter keys in the **Settings** tab. Each key field has a **Get a free key** link next to it.

New keys are stored in Windows Credential Manager by default. You can switch to SecretManagement or DPAPI-protected CliXml instead. Legacy plaintext keys in preferences are removed only after secure migration succeeds; a failed migration preserves them for recovery and surfaces a warning.

## Installation

### From PowerShell Gallery (recommended)

```powershell
Install-Module PSExchangeClock -Scope CurrentUser
```

### From Source

```powershell
git clone https://github.com/SWight-UK/PSExchangeClock.git
Set-Location .\PSExchangeClock
pwsh -STA -NoProfile
Import-Module .\PSExchangeClock\PSExchangeClock.psd1 -Force
Start-PSExchangeClock
```

## Configuration

User preferences are stored in `%APPDATA%\PSExchangeClock\user-preferences.json` and are created automatically on first run. You can also change settings via the **Settings** tab in the dashboard.

### Preferences

| Setting | Description | Default |
|---------|-------------|---------|
| `ActiveExchanges` | Array of exchange codes to display | All 20 exchanges |
| `NotifyThresholds` | Minutes before close to show notifications | `[30, 15, 5]` |
| `AlwaysOnTop` | Keep dashboard window above other windows | `false` |
| `CommodityBaseCurrency` | Currency for commodity price display | `EUR` |
| `SecretsBackend` | Where API keys are stored | `CredentialManager` |

### Stock watchlists

In the **Stocks** market-data tab, enter a symbol and select **Add**, or use a
quick-pick button. Added stocks stay in the current list when switching tabs.
**Clear** empties the current list without deleting saved presets.

Enter a name and select **Save** to store the current list. Choose a saved preset
and select **Load** to replace the current list, or **Set default** to load it at
dashboard startup. Changes to a list are not saved to its preset until **Save**
is selected again. Presets contain symbols, not holdings or transactions, and are
stored as unencrypted JSON in `%APPDATA%\PSExchangeClock\stock-watchlists.json`;
API keys are not stored there.

Quotes are fetched when the Stocks tab is open. Loading a preset may use one
Alpha Vantage request per uncached symbol; cached quotes are refreshed after 30
minutes while the tab is open, so provider quotas apply. Cached quotes
and unavailable results display their retrieval time or failure state. Provider
quota notices and request errors are shown separately. Stock quote requests are
spaced at least 1.1 seconds apart; a provider limit pauses further requests while
retaining cached quotes. Wait for the provider allowance to reset, then add a
symbol again to retry. Restarting the dashboard does not reset provider quotas.
If a quote is unavailable,
use [Alpha Vantage's ticker search](https://www.alphavantage.co/documentation/#symbolsearch)
to check its symbol and exchange; international suffixes differ between providers,
and the search itself uses an API request.

### Market data refresh

FX, crypto, index, and commodity requests run in bounded background workers.
Each panel shows refresh progress, source, last-successful time, cached data, and
failure or partial-result status. Currency changes cancel obsolete work; late
results cannot overwrite the new selection. Failed attempts wait at least one
minute before automatic retry, while retaining same-currency cached values.

Refresh intervals respect free-tier limits:

| Source | Refresh | Notes |
|--------|---------|-------|
| ECB reference rates | Daily data, cached per session | No key |
| FRED indices and commodities | At most hourly | Daily close values |
| CoinMarketCap crypto | At most every 15 minutes | Top 10 coins |
| Alpha Vantage supplements (ETF proxies, extra FX) | Once a day | Cached in AppData so restarts don't use the quota again |

If commodity currency conversion is unavailable, the panel shows USD prices and explains why. It does not relabel USD prices as another currency.

### Historical Data

Choose an instrument and a range (1 day to 5 years, or a custom range), then press **Refresh**.

- **ECB pairs**: no key needed.
- **FRED series**: need a FRED key.

Results are cached under `%APPDATA%\PSExchangeClock\historical-cache`, so a failed refresh still shows the last good series.

Click the line to show a crosshair with the exact date and value. Use **+**, **-**, **<**, **>** and **Reset** to zoom and pan.

### Financial news refresh

News feeds refresh in a background runspace. The panel shows loading/refreshing
status while countdowns and navigation remain usable. Existing stories retain
their last-successful timestamp and are labelled cached until a refresh succeeds;
partial results identify unavailable sources. Changing news filters or repeatedly
opening the tab does not start duplicate requests. After a failed attempt, automatic
refresh waits five minutes; **Refresh news** retries explicitly. Closing the
dashboard cancels a pending news refresh.

### Map refresh and offline behaviour

Earthquakes, volcanoes, natural events, and missing NASA map images load in bounded
background workers. Only selected live layers are fetched; rotation, resizing,
and repeated redraws do not duplicate pending requests. Live layers refresh at
most every five minutes, including automatic retries after failure.

The map shows source, refresh state, last-successful time, cache age, and failures.
Live-layer caches last for the current dashboard session. Failed sources retain
their last-successful data and timestamps; partial natural-event refreshes retain
failed-source records within the configured event limit. Natural-event tooltips
distinguish cached records and unknown event times. Unavailable volcano feeds no
longer substitute hardcoded locations with invented alert levels.

Missing satellite imagery uses the vector background while downloading. Images
are validated before being saved in AppData; failed downloads leave the vector
fallback and a visible error, rather than a corrupt cached image. Closing the
dashboard cancels outstanding map workers.

### Keyboard navigation

Use **Ctrl+Tab** / **Ctrl+Shift+Tab** to switch dashboard views, and **Tab** /
**Shift+Tab** to move between controls. Map controls, currency selectors, credential
inputs, and stock watchlist actions now have explicit screen-reader names and help.
Existing rich tooltips and masked credential values are preserved.

Open **Overlays** from the keyboard: focus moves into the layer list, Tab cycles
within it, and **Escape** closes it and returns focus to the Overlays button.
News stories are focusable buttons; **Enter** or **Space** opens the original
article. Failed or unsupported links show an inline error instead of failing
silently. Currency selectors and news buttons show a green keyboard-focus outline.

Exchange markers and countdown cards are native buttons with screen-reader names
and green focus outlines. **Enter** or **Space** opens exchange details and focuses
the Close button; **Escape** closes details and returns focus to the exchange.
Website links in details support the same keyboard activation and inline errors
as news articles.

Activating a cluster focuses its first expanded exchange; Tab reaches the other
members and the center **Collapse** button. Focus follows exchange controls through
map redraws and falls back to Reset map view if the selected marker disappears.
Automatic globe rotation pauses while a map control has keyboard focus and resumes
when focus leaves the map.

Secondary labels and source/refresh footers now use brighter grey text. Closed,
pre-market, holiday, and imminent-close colours remain distinct, with session text
tested for at least 4.5:1 contrast on the standard navy surfaces.

In **Market Overview**, refreshes retain the selected region and exchange, update
its details, and preserve the current grid cell for continued arrow-key navigation.
If the exchange disappears, its old details are cleared; if the region disappears,
the filter returns to All regions. Activity details include interval, freshness,
proxy identity, and separate observation/retrieval timestamps when records are
available. Approved-source activity integration remains incomplete; this does not
enable a new live feed.
The overview table now uses dark rows and headers, readable selected cells, and
a visible keyboard-focus border. Cell text wraps instead of disappearing at column
edges. Its legend explains session states and why activity values from different
units, intervals, sources, or proxies must not be compared as a liquidity scale.

Complete keyboard workflows, scalable-text layout, and release-wide contrast checks
are still being audited; this is not a claim of full accessibility compliance.

### Holiday Overrides

Edit the `holidays.json` file in the module's `Data` directory to add full-day market holidays. Each exchange code maps to an array of ISO 8601 dates. The bundled 2026 Christmas/New Year dates are provisional and applied as informational reference data; confirm dates with the exchange before relying on them.

```json
{
    "XNYS": ["2026-01-01", "2026-01-19", "2026-02-16"],
    "XLON": ["2026-01-01", "2026-04-03"]
}
```

### Early-close overrides

Date-specific shortened sessions are stored separately in `Data/early-closes.json` as `date` and `closeTimeLocal` entries. The close time uses the exchange's local time zone; supplied UK GMT times are converted before storage. Full-day holiday entries take precedence over early closes. Configured provisional times are used by the countdown and market overview with an estimate label until verified.

```json
{
    "XNYS": [
        { "date": "2026-12-24", "closeTimeLocal": "13:00" }
    ]
}
```

The supplied exact times configure XNYS, XNAS, and XTSE at 13:00 local on 2026-12-24; XLON at 12:30 local on 2026-12-24 and 2026-12-31; and XPAR at 14:05 local on both dates. XHKG, XASX, and XSES were marked “Early” without exact times, so no close time is guessed for them; they continue to use regular hours, shown as estimates.

## Supported Exchanges

| Symbol | Exchange | City | Timezone |
|--------|----------|------|----------|
| NYSE | New York Stock Exchange | New York | Eastern |
| NASDAQ | NASDAQ | New York | Eastern |
| LSE | London Stock Exchange | London | GMT/BST |
| EPA | Euronext Paris | Paris | CET/CEST |
| TSE | Tokyo Stock Exchange | Tokyo | JST |
| SSE | Shanghai Stock Exchange | Shanghai | CST |
| HKEX | Hong Kong Stock Exchange | Hong Kong | HKT |
| TSX | Toronto Stock Exchange | Toronto | Eastern |
| FRA | Frankfurt Stock Exchange | Frankfurt | CET/CEST |
| ASX | Australian Securities Exchange | Sydney | AEST/AEDT |
| BSE | Bombay Stock Exchange | Mumbai | IST |
| NSE | National Stock Exchange | Mumbai | IST |
| KRX | Korea Exchange | Seoul | KST |
| SIX | SIX Swiss Exchange | Zurich | CET/CEST |
| JSE | Johannesburg Stock Exchange | Johannesburg | SAST |
| B3 | B3 (Brasil Bolsa Balcao) | Sao Paulo | BRT |
| BMV | Bolsa Mexicana de Valores | Mexico City | CST |
| SGX | Singapore Exchange | Singapore | SGT |
| TWSE | Taiwan Stock Exchange | Taipei | CST |
| MOEX | Moscow Exchange | Moscow | MSK |

## Data sources and rights

`PSExchangeClock/Data/data-source-register.json` records external provider licences, attribution, quota policies and approved uses. Holiday and early-close files are separate provisional reference calendars; their listed exceptions apply without a rights gate.

The dashboard shows only approved sources. Sources still awaiting a terms review stay switched off; for example, BBC and CNBC feeds, CoinGecko and Twelve Data.

| Data | Source |
|------|--------|
| Exchange hours | Curated catalogue shipped with the module (no network) |
| Calendar exceptions | Provisional dates and exact early-close times supplied by the project user; incomplete 2026/27 coverage |
| Financial news | EIA, ECB, Federal Reserve, SEC, NIST, NASA, U.S. Census, Bank of England, BEA, NPR, DW and PBS NewsHour RSS feeds (`market-news-feeds.json`) |
| FX rates and FX history | [European Central Bank](https://data.ecb.europa.eu/), plus [Alpha Vantage](https://www.alphavantage.co/) for AED, SAR and TWD |
| Indices, commodities and their history | [FRED](https://fred.stlouisfed.org/) |
| Index ETF proxies and stock quotes | [Alpha Vantage](https://www.alphavantage.co/) |
| Cryptocurrency | [CoinMarketCap](https://coinmarketcap.com/api/) |
| Map imagery | [NASA](https://earthobservatory.nasa.gov/) Earth at Night and Blue Marble |
| Earthquakes | [USGS](https://earthquake.usgs.gov/) |
| Volcanoes | [Smithsonian GVP](https://volcano.si.edu/) |
| Natural events | [GDACS](https://www.gdacs.org/) and [NASA EONET](https://eonet.gsfc.nasa.gov/) (`map-event-feeds.json`) |
| Conflict zones | [UCDP GED](https://ucdp.uu.se/) v25.1, CC BY 4.0 (bundled snapshot) |
| Power plants | [WRI Global Power Plant Database](https://datasets.wri.org/datasets/global-power-plant-database) (bundled) |
| Submarine cables | Bundled route data |
| Datacentres | [IM3 Open Source Data Center Atlas (PNNL)](https://www.osti.gov/biblio/3017294), derived from OpenStreetMap (ODbL 1.0; bundled, U.S. only) |

## Exchange data

Trading hours come from a curated catalogue shipped with the module, with no network request. Regular weekday hours are adjusted by `holidays.json` for full-day closures and `early-closes.json` for configured shortened sessions. These files do not provide complete annual calendars or model auctions and extended sessions.

To rewrite the local cache from the catalogue:

```powershell
Get-StockExchangeData -ForceRefresh
```

To start the dashboard with synthetic market, news and history data (useful for demos and testing):

```powershell
New-StockExchangeCountdownDashboard -UseFixtureData
```

Map feeds and imagery still follow normal source checks and may access the network in fixture mode.

## Help

```powershell
Get-Help New-StockExchangeCountdownDashboard -Full
Get-Help about_PSExchangeClock
```

## Contributing

This is a side project with one maintainer. Issues and small, focused pull requests are welcome. New data sources should be free and should come with clear terms of use, so they can be added to the source register.

Run the tests from the module folder with Pester 5:

```powershell
pwsh -STA -NoProfile
.\Tests\Invoke-Tests.ps1 -Path @('.\Tests\Unit', '.\Tests\Integration', '.\Tests\UI')
```

See [the testing guide](PSExchangeClock/Tests/README.md) for fixture and manual checks.

## Publishing 1.3.0

The package name remains `PSExchangeClock`. Publish using an API key issued to the intended **SWight-UK PowerShell Gallery account**; GitHub ownership and the manifest Author field do not transfer Gallery ownership. Confirm that account can publish the package name and that version 1.3.0 is unused before tagging.

Before release, run the Pester fixtures in a Windows STA process, PSScriptAnalyzer with the module's settings, `Test-ModuleManifest`, and a manual dashboard smoke test. Use synthetic fixtures for automated checks, not production keys. Current calendar tests cover before/at/after shortened closes, holiday precedence, provisional labels and local-time conversion.

The tag-triggered [publish workflow](.github/workflows/publish.yml) requires a tag matching the manifest (`v1.3.0`), passing lint/tests, and approval of the `release` environment with its `PSGALLERY_API_KEY` secret. It stages only runtime files, validates/imports that package, publishes it, and creates GitHub release notes from [CHANGELOG.md](CHANGELOG.md). Configure the environment protection and secret in the SWight-UK repository before pushing a release tag. Keep API keys out of commands, documentation and source control.

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
