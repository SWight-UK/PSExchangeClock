# Quickstart: Validate the Market and Infrastructure Dashboard

This guide validates the initial workflows without requiring live provider access,
paid keys, or network calls in automated tests.

This specification records the initial feature scope and source-policy decisions.
For current release behavior and commands, use [Tests/README.md](../../Tests/README.md)
and the root [README](../../../README.md); source eligibility may have changed.

## Prerequisites

- Windows with PowerShell 7+ and WPF.
- Pester 5.x installed.
- The repository checked out, with commands run from its `PSExchangeClock` module directory.
- No production credentials are needed for fixture-based validation.

## Run focused tests

Run unit, integration, and UI tests in a Windows STA process:

```powershell
pwsh -STA -NoProfile -Command '$r = Invoke-Pester -Path .\Tests\Unit,.\Tests\Integration,.\Tests\UI -PassThru; if ($r.FailedCount -or $r.FailedContainersCount -or $r.NotRunCount -or $r.TotalCount -eq 0) { exit 1 }'
```

Expected result: fixture-based exchange, provider, source-policy, map, market, and
UI tests complete with no failures or skipped tests. Tests do not call production
market providers.

## Review the fixture dashboard

From the module directory, run:

```powershell
Import-Module .\PSExchangeClock.psd1 -Force
New-StockExchangeCountdownDashboard -UseFixtureData
```

Expected result: the dashboard is visibly in fixture mode; synthetic values are not
presented as live. Check that the existing countdown, market/news, preferences,
notifications, and map workflows remain reachable. The map exposes independent
exchange-location, financial-centre, time-zone, and U.S. datacenter controls. Exchange and financial
centre markers use project-curated, approximate city-level points, not verified
exchange entrances; schedule data remains independently gated. Bundled time-zone
boundaries remain disabled because their provenance or reuse rights are unverified.
Approximate longitude-based UTC bands remain available, but are not civil time-zone
boundaries. Reviewed public sources also enable Natural Earth political boundaries,
the selected WRI power-plant subset, USGS earthquake data, and the Blue Marble image.
The Earth-at-Night background is a historical 2012 image with NASA/NOAA attribution,
not live satellite imagery. Satellite backgrounds are available in Flat Map view;
Globe view offers selectable vector styles. The bundled submarine-cable layer remains
disabled because its reuse terms are unverified. EIA, Federal Reserve, ECB, and SEC
RSS feeds are eligible for headline-and-link display; network access is required to
retrieve current items.
The datacenter layer uses a bundled U.S.-only subset of the PNNL IM3 Atlas, derived
from OpenStreetMap under ODbL 1.0. It displays point and campus centroids, omits
building records, and has incomplete crowdsourced coverage; attribution and license
information appear in the layer status/tooltip.

## Check failure and source-rights behavior

1. Use the existing fixture tests to simulate an unavailable or rate-limited source.
2. Confirm unrelated market categories and map layers remain usable.
3. Confirm cached information retains its original timestamp and unavailable data is
   not presented as current.
4. Confirm sources with unreviewed terms or unapproved display/cache/retention/
   redistribution rights remain disabled, including the schedule catalog and bundled
   time-zone polygons. Market panels also explain disabled providers: CoinGecko's
   keyless API is not suitable for scheduled production polling; crypto quotes use
   CoinMarketCap Basic only when the user supplies a key in Settings. That key is
   stored by the selected secure credential backend. Refreshes are limited to one
   request per 15 minutes while the app runs. Twelve Data's free Basic plan is
   non-display only. Denied-source cached values are cleared rather than served.
5. Confirm later infrastructure overlays do not block initial-map acceptance.
6. Confirm tooltips identify approximate city-level locations, Natural Earth
   boundaries, WRI power-plant records (500 MW minimum; static and incomplete), and
   NASA image attribution.

The financial-centre data is a small project-curated selection of city-level points,
not a comprehensive ranking or exact venue-location dataset. Its map-only source
record does not approve the separate exchange schedule catalog.
Datacenter records are U.S.-only, incomplete, OSM-derived data licensed under ODbL
1.0; see the bundled catalog metadata and
[ODbL license](https://opendatacommons.org/licenses/odbl/1-0/).

## Full responsiveness regression

Run separately from other UI tests; this documented profile takes at least 15
minutes and requires an active Windows desktop session:

```powershell
pwsh -STA -NoProfile -Command '$r = Invoke-Pester -Path .\Tests\Performance\RefreshResponsiveness.Tests.ps1 -PassThru; if ($r.FailedCount -or $r.FailedContainersCount -or $r.NotRunCount -or $r.TotalCount -ne 1) { exit 1 }'
```

Expected result: the fixture workload meets the existing p95 interaction latency
below 250 ms, maximum latency and completion-heartbeat gaps below one second, and
cleans up its windows and workers. These are regression thresholds for the documented
test environment, not guarantees for every machine or all future workloads.

## Data source release gate

Before any real source is enabled, verify its current terms, attribution, usage limits,
and display/cache/retention permissions in `Data/data-source-register.json`. Do not
use a live feed as a substitute for fixture validation. The register links to the
official terms for enabled and blocked sources, including EIA, the Federal Reserve,
USGS, Natural Earth, WRI, NASA, CoinGecko, CoinMarketCap, IM3/OSM, and Twelve Data. Cached imagery is
displayed only while its current display and persistence permissions remain approved.
