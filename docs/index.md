---
layout: default
title: PSExchangeClock
---

# PSExchangeClock

**A WPF desktop dashboard for global stock exchange hours, free market data, financial news, delayed history and an infrastructure map, built entirely in PowerShell.**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://github.com/SWight-UK/PSExchangeClock/blob/main/LICENSE)

![PSExchangeClock dashboard with the Earth at Night map, overlays, Market Data news and countdown cards](images/dashboard.png)

## Quick start

```powershell
Install-Module PSExchangeClock -Scope CurrentUser
Start-PSExchangeClock
```

Requires PowerShell 7 on Windows. No API key is needed to get started.

Maintained by [SWight-UK](https://github.com/SWight-UK/PSExchangeClock); the Gallery package name is **PSExchangeClock**.

## What's new in 1.3.0

- Provisional Christmas/New Year 2026/27 full-day holiday dates for 20 exchanges.
- Date-specific early closes for XNYS, XNAS, XLON, XPAR and XTSE, applied to countdowns and Market Overview with explicit estimate labels.
- Full-day holidays take precedence; calendar exceptions apply without a source-rights gate.
- These are not complete annual calendars. Confirm schedules with the exchange. XHKG, XASX and XSES retain regular-hour estimates because exact early-close times were not supplied.

## What's new in 1.2.0

- **An infrastructure map.**
  - Overlays: financial centres, U.S. datacentres, submarine cables, power plants, earthquakes, volcanoes, natural events and time-zone boundaries.
  - Map styles: Earth at Night, Blue Marble, Vector Dark and Minimal.
  - A fixed globe view: the countries no longer break apart when you zoom in.
- **A Historical Data tab.**
  - Delayed daily charts for 8 ECB currency pairs and 9 FRED series, including the S&P 500, NASDAQ, Dow, Nikkei, VIX, US 10Y yield, crude oil and natural gas.
  - Axes, a legend and a click crosshair.
- **More free market data.**
  - FRED indices and commodities, and CoinMarketCap crypto.
  - Alpha Vantage index ETF proxies and extra FX pairs, refreshed once a day.
- **15 public news feeds** from central banks, U.S. agencies, NPR, DW and PBS NewsHour, in a Market Data panel you can resize.
- **Get a free key** links next to each API key in Settings.
- **A source-rights register.** A data source appears only when its terms allow it.

![Globe view](images/globe.png)

![Historical Data tab with a one-year EUR/USD chart](images/historical.png)

## Built to be sustainable

PSExchangeClock is a hobby project with one maintainer. It uses free public data and handles rate limits carefully.

When a source fails, the panel says so and keeps showing the last good data. The market values are for information only; don't use them for trading decisions.

## Links

- [Source and full README](https://github.com/SWight-UK/PSExchangeClock)
- [PSExchangeClock on the PowerShell Gallery](https://www.powershellgallery.com/packages/PSExchangeClock)
- [Changelog](https://github.com/SWight-UK/PSExchangeClock/blob/main/CHANGELOG.md)
- [Report an issue](https://github.com/SWight-UK/PSExchangeClock/issues)
