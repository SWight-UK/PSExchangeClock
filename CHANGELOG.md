# Changelog

All notable changes to PSExchangeClock will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.3.0] - 2026-12-24

### Added

- Provisional Christmas/New Year 2026/27 full-day holiday dates for all 20 supported exchanges, including the supplied additional December 28 and 30 closures.
- Date-specific early-close overrides in `Data/early-closes.json`, stored in exchange-local time:
  - XNYS, XNAS and XTSE: 13:00 on December 24.
  - XLON: 12:30 on December 24 and 31.
  - XPAR: 14:05 on December 24 and 31.
- Countdown and Market Overview early-close labels, shortened close boundaries, and focused calendar regression tests.

### Changed

- Listed holiday and early-close exceptions apply without a source-rights approval gate. Unverified calendar coverage remains visibly qualified; other source-rights checks are unchanged.
- Full-day holidays take precedence over early-close overrides. Unconfigured dates retain regular hours.
- Release documentation and help describe calendar coverage and local-time configuration.
- CI uses Pester 5.7.1 consistently with the repository's Pester 5 runner.
- Removed the obsolete .NET Framework CLR manifest constraint; the module requires PowerShell 7+ on Windows with WPF.

### Limitations

- These user-supplied dates are provisional, not a complete annual calendar. Confirm schedules with the exchange before relying on them.
- XHKG, XASX and XSES have no early-close override because exact times were not supplied. Auctions, derivatives and extended-hours sessions are not modeled.

## [1.2.0] - 2026-11-22

### Added

- **Historical Data tab.**
  - Delayed daily charts from 1 day to 5 years, or a custom range.
  - Instruments: 8 ECB currency pairs and 9 FRED series (S&P 500, NASDAQ Composite, Dow, Nikkei 225, VIX, US 10Y yield, WTI and Brent crude, Henry Hub natural gas).
  - X and Y axes, a legend, a click crosshair, zoom and pan.
  - A local cache in AppData.
- **Market Overview tab**: regional session states, a legend, and keyboard-navigable grid details.
- **FRED market data**: 8 index series and 10 commodity series, refreshed at most hourly (needs a free FRED key).
- **Alpha Vantage daily supplements**: index ETF proxies, and AED/SAR/TWD FX pairs.
  - Fetched once a day and cached in AppData so restarts don't use the quota again.
- **CoinMarketCap crypto**: the top 10 coins, refreshed at most every 15 minutes (needs a free CoinMarketCap key).
- **Public news feeds**: EIA, ECB, Federal Reserve, SEC, NIST, NASA, U.S. Census, Bank of England, BEA, NPR (Business, Technology, News), DW (News, Business) and PBS NewsHour. That makes 15 approved feeds with source and category filters.
- **Map overlays**: global financial centres, and U.S. datacentres (IM3 Open Source Data Center Atlas).
- **Source-rights register** (`Data/data-source-register.json`). A source is displayed, cached or retained only when its reviewed terms allow it.
- Resizable and collapsible Market Data panel.
- **Get a free key** links beside the FRED, Alpha Vantage and CoinMarketCap fields in Settings.
- `-UseFixtureData` switch on `New-StockExchangeCountdownDashboard` for offline demos.
- Keyboard navigation, screen-reader names, focus outlines and contrast improvements.
- Refreshed help: comment-based help, `about_PSExchangeClock`, README and GitHub Pages screenshots.

### Changed

- FX rates now come from ECB reference rates.
- Indices and commodities now come from FRED instead of Twelve Data.
- News, FX, crypto, index, commodity and map-layer refreshes run in bounded background workers.
  - Each panel shows live, cached, partial or unavailable status.
  - Panels keep the last good data when a refresh fails.
- Exchange hours come from a curated, offline catalogue. `Get-StockExchangeData` makes no network request.
- The publish workflow now:
  - checks that the tag matches the manifest version
  - runs PSScriptAnalyzer and Pester
  - publishes only the module's runtime files
  - creates a GitHub Release
- Linting uses a shared `PSScriptAnalyzerSettings.psd1`.

### Fixed

- Globe view: countries no longer break apart when zooming in, and the map-style selector now works in globe view.
- Submarine cables, volcanoes and time-zone boundaries render correctly again.
- Historical refresh no longer fails with "ECB returned a record for an unexpected series".
- Market tabs no longer collapse multiple rows into one when a single result is returned.
- Overlay menu no longer shows source disclaimers as menu items.

### Removed

- BBC Business and CNBC Markets feeds, CoinGecko, Frankfurter and Twelve Data are switched off.
  - Their terms are not yet approved in the source register.
  - Their entries remain in the register, so they can be re-enabled after review.

## [1.1.0] - 2026-09-28

### Fixed

- Overlapping exchange markers (XNYS/XNAS in New York, XBOM/XNSE in Mumbai) now render as cluster markers with a count badge; click to expand into a radial fan layout
- BBC RSS titles no longer render as `System.Xml.XmlElement`; titles are now read from the XML node's inner text
- Natural Events map markers are now hit-testable so their hover tooltips display correctly

### Added

- **Zoom & pan** — mouse-wheel zoom (1×–8×), right-drag to pan, reset button
- **Solar terminator** — semi-transparent day/night overlay updated every 5 minutes
- **Current time line** — vertical UTC time indicator on the flat map
- **Map style selector** — Night Satellite (default), Blue Marble, Vector Dark, and Minimal styles
- **Projection selector** — switch between Flat (equirectangular) and Globe (orthographic) views
- **Globe view** — orthographic projection with left-drag rotation, graticule lines, and continent outlines
- **Timezone bands overlay** — alternating colour strips with UTC offset labels
- **Trading sessions overlay** — Asia, Europe, and Americas session bands
- **Political borders overlay** — country boundaries from Natural Earth
- **Timezone boundaries overlay** — timezone region outlines
- **Earthquakes overlay** — live USGS earthquake feed with magnitude-scaled markers
- **Volcanoes overlay** — Smithsonian GVP weekly volcano alerts with alert-level colour coding
- **Natural events overlay** — GDACS and NASA EONET feeds, configurable via `map-event-feeds.json`
- **Conflict zones overlay** — UCDP/PRIO armed conflict data with intensity-scaled markers
- **Submarine cables overlay** — global undersea cable network from TeleGeography
- **Power plants overlay** — major power stations colour-coded by fuel type (nuclear, coal, gas, hydro, wind, solar, geothermal, oil)
- **Overlay legend** — auto-displayed when conflict zones, power plants, or volcanoes are active; shows symbology for marker sizes, fuel types, and alert levels
- Map toolbar with controls for style, projection, overlays, and zoom
- 5-minute overlay refresh timer for terminator and time line
- **Configurable financial news catalog** — `market-news-feeds.json` drives BBC Business, CNBC Markets, and U.S. EIA RSS sources with per-feed category and tier metadata
- **News source/category filters** — tick sources and categories on/off; selections are pruned automatically if a feed is removed from the catalog
- **Manual news refresh** — a News-only refresh action that bypasses the 5-minute cache without affecting other market tabs
- **News source-health status** — Live, Partial, Cached, and Unavailable states with last-successful and last-attempted timestamps

### Removed

- Exclusive Economic Zones (EEZ) overlay — removed due to poor visual quality at map scale

### Changed

- `Initialize-WorldMap` rewritten to support multiple styles, projections, overlays, and clustering
- `Convert-LatLonToCanvas` updated with globe-mode routing and visibility flag
- `Add-MapMarker` updated with offset and expanded-fan support

## [0.9.1-beta] - 2026-04-03

### Changed

- Enforced PowerShell 7+ in the module manifest via `PowerShellVersion = '7.0'`
- Added `#requires -Version 7.0` to public entry scripts to block Windows PowerShell 5.1 at runtime
- Updated installation guidance to use `Install-Module PSExchangeClock -AllowPrerelease -Scope CurrentUser`
- Updated `about_PSExchangeClock` requirements/help text to match PowerShell 7+ prerelease usage

## [1.0.0] - 2026-04-02

### Added

- Rebranded from **Countdown-Gui-s** to **PSExchangeClock** and restructured as a proper PowerShell module
- Module manifest (`.psd1`) and loader (`.psm1`) for `Install-Module` support
- `Start-PSExchangeClock` alias for `New-StockExchangeCountdownDashboard`
- User preferences now stored in `%APPDATA%\PSExchangeClock\` (module directory may be read-only)
- Comprehensive `README.md` with full feature documentation, API setup guide, and exchange table
- `about_PSExchangeClock` help topic (`Get-Help about_PSExchangeClock`)
- Expanded comment-based help for all exported functions (`.SYNOPSIS`, `.DESCRIPTION`, `.EXAMPLE`, `.NOTES`, `.LINK`)
- `CHANGELOG.md` (this file)
- MIT License
- GitHub Actions CI/CD:
  - `lint.yml` — PSScriptAnalyzer on push and pull requests
  - `publish.yml` — Automatic publish to PowerShell Gallery on version tags (`v*`)

### Removed

- Legacy scripts: `Countdown-LSEClose.ps1`, `Countdown-Shutdown.Ps1`, `New-StockExchangeCloseCountdown.ps1`, `New-StockExchangeCloseCountdownmk2.ps1`

### Changed

- Window title: "Stock Exchange Countdown Dashboard" → "PSExchangeClock — Global Market Dashboard"
- Data files moved to `PSExchangeClock/Data/` subdirectory
- Exchange data cache and map image now stored alongside user preferences in AppData

### Features (carried forward from pre-module development)

- Live countdown timers with color transitions for 20 global stock exchanges
- Interactive world map with clickable markers (NASA Earth at Night imagery)
- World clocks across multiple time zones
- Market data sidebar: financial news, forex, crypto, indices, commodities, stock quotes
- Desktop notifications at configurable thresholds before exchange close
- Secure API key management (Credential Manager / SecretManagement / CliXml)
- Lunch break tracking (Tokyo, Shanghai, Hong Kong)
- Holiday support via `holidays.json`
- System tray integration, always-on-top toggle
- Sortable/filterable exchange DataGrid
- User preference persistence and multi-currency support
