# Tests

The test suite targets Windows and PowerShell 7+. Install Pester 5.x before
running it; `Invoke-Tests.ps1` selects the newest installed Pester 5 release and
rejects other major versions.

CI pins Pester 5.7.1. To match it locally:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser
Import-Module Pester -RequiredVersion 5.7.1 -Force
```

## Running tests

Run all discovered tests from the module root in STA. This includes the real
15-minute performance profile:

```powershell
pwsh -STA -NoProfile -File .\Tests\Invoke-Tests.ps1
```

For fast validation, select unit, integration, and UI fixtures without the long
performance profile:

```powershell
pwsh -STA -NoProfile -Command '$r = Invoke-Pester -Path .\Tests\Unit,.\Tests\Integration,.\Tests\UI -PassThru; if ($r.FailedCount -or $r.FailedContainersCount -or $r.NotRunCount -or $r.TotalCount -eq 0) { exit 1 }'
```

Select one layer or test file:

```powershell
.\Tests\Invoke-Tests.ps1 -Path .\Tests\Unit
.\Tests\Invoke-Tests.ps1 -Path .\Tests\Integration\ProviderAdapter.Tests.ps1
pwsh -STA -NoProfile -File .\Tests\Invoke-Tests.ps1 -Path .\Tests\UI
```

WPF/UI tests must run in a Windows STA process. Unit and integration tests should
use deterministic fixtures, fixed clocks, temporary local storage, and mocked
HTTP. Routine tests must not call live market-data providers or require production
credentials. Credential tests must use disposable test entries and clean them up.
Migration tests use fixture-only values and temporary CLIXML files; the unavailable
SecretManagement case uses a random nonexistent vault and never reads a registered
user vault. UI tests verify that stored credentials are represented only by configured
status and that password-entry controls are cleared after successful handling.
Diagnostic tests verify query-key and portfolio-value redaction without live data.
Responsive-layout tests run in STA, exercise 800×500, laptop, and widescreen
breakpoints, and convert physical work-area sizes to DIPs at 150% and 200% scale.
Those simulated DPI cases do not certify the `pwsh.exe` host; run
`Tests\Prototypes\WorkspaceDpiSpike.ps1` and perform a real mixed-monitor check
before claiming mixed-DPI support.

Accessibility fixtures measure unrounded sRGB text-contrast ratios against actual
card backgrounds, inherited control backgrounds, and rendered market source footers.
Session text must meet 4.5:1 on every standard dashboard surface. These checks do not
certify Windows high-contrast mode, imagery-overlay contrast, or scalable-text layouts.

Market Overview fixtures check stable exchange/region selection through refreshes,
updated details, disappearing rows/regions, cached observation/retrieval timestamps,
interval and proxy labels, and explicit unavailable activity. A shown-window case
checks the actual focused grid cell and arrow-key navigation after rows reorder;
selection properties alone do not prove keyboard continuity. These fixtures do not
enable or certify a live activity source.
Rendered accessibility cases additionally measure actual row/header and selected-cell
contrast, including selection after focus moves to the region filter. They require
4.5:1 text contrast and 3:1 keyboard-focus border contrast without rounding. At
800×500, the fixture enlarges overview text to 18 DIPs and checks wrapped cell text
and visible legend placement. This is not a Windows high-contrast or system-wide
text-scaling certification.

## Real responsiveness profile

Run this profile separately from other UI tests so competing fixture windows do
not distort the measurements:

```powershell
pwsh -STA -NoProfile -Command '$r = Invoke-Pester -Path .\Tests\Performance\RefreshResponsiveness.Tests.ps1 -PassThru -Output Normal; if ($r.FailedCount -or $r.FailedContainersCount -or $r.NotRunCount -or $r.TotalCount -ne 1) { exit 1 }'
```

The shown WPF fixture runs for at least 900 real seconds. Thirty cycles, spaced
30 seconds apart, each start five concurrent workers that normalize 100 fixture
observations apiece. The production earthquake and natural-event renderers keep
100 markers per layer on screen, redrawing approximately every 500 ms. Workers
use a bounded overlap barrier; completion timestamps prove actual concurrency.
Temporary files stay in Pester's disposable test storage.

An independent background timer queues native exchange-button activations every
200 ms. Latency starts before dispatcher enqueue and ends at the next rendered
frame after the production details view updates. The gate requires p95 below
250 ms, maximum latency and completion-heartbeat gaps below one second, at least
3,000 completed interactions, the full refresh workload, and resource cleanup.
The test prints compact `SC-001 evidence:` JSON with counts, timings, timestamp,
and PowerShell/WPF versions.

Keep the fixture window visible and the desktop session active throughout the run.
It uses no live provider requests or production credentials. The shorter UI
regressions validate the harness and failure cleanup, but cannot replace the
15-minute gate. This focused fixture does not certify every dashboard workflow,
host/DPI configuration, or future feature.

## Manual offline dashboard demo

The source-rights register intentionally keeps unreviewed live providers disabled.
To exercise the market sidebar without approving a provider or making network
requests, launch the dashboard with synthetic fixtures:

```powershell
Import-Module .\PSExchangeClock.psd1 -Force
New-StockExchangeCountdownDashboard -UseFixtureData
```

Fixture mode is visibly labeled in the market panel, news, and stock quotes.
These example values are synthetic, are not live financial information, and
must not be used for trading or historical analysis. Map/provider feeds remain
subject to the normal rights checks.

## Holiday and early-close release checks

From the module root in a Windows STA shell, run:

```powershell
.\Tests\Invoke-Tests.ps1 -Path @(
    '.\Tests\Unit\ExchangeSession.Tests.ps1'
    '.\Tests\UI\DashboardSourceResilience.Tests.ps1'
    '.\Tests\UI\MarketOverview.Tests.ps1'
)
```

Tests inject fixed times rather than changing the Windows clock. They cover
before/at/after an early close, regular-day behavior, full-day holiday precedence,
local-to-UTC boundaries, estimate labels, and omission of entries without exact
times. Listed provisional calendar exceptions apply without source-rights
approval; other provider checks remain unchanged.

For a manual check on December 24, compare XLON's 12:30 local, XPAR's 14:05
Paris (13:05 GMT), and XNYS/XNAS/XTSE's 13:00 Eastern (18:00 GMT) across the
countdown and Market Overview. On December 31, XLON and XPAR use the same
configured early closes. The supplied dates are not a complete annual calendar.

## Market-map and source-rights fixtures

Run the focused market schedule, map-layer, source-rights, and failure-resilience
regressions in a Windows STA process:

```powershell
pwsh -STA -NoProfile -Command '$r = Invoke-Pester -Path .\Tests\Unit\ExchangeSession.Tests.ps1,.\Tests\Unit\SourceRights.Tests.ps1,.\Tests\UI\MarketOverview.Tests.ps1,.\Tests\UI\MarketMap.Tests.ps1,.\Tests\UI\DashboardSourceResilience.Tests.ps1 -PassThru; if ($r.FailedCount -or $r.FailedContainersCount -or $r.NotRunCount -or $r.TotalCount -eq 0) { exit 1 }'
```

The map tests use synthetic sources and validate that each layer is independently
selectable, coordinates and exchange references are valid, and unreviewed time-zone
geometry is suppressed. Exchange and financial-centre markers use a separate,
project-curated catalog of approximate city-level points; this does not approve the
separate exchange schedule catalog. Bundled time-zone boundary rights remain
unverified, so those polygons are unavailable. The longitude-based UTC bands are
approximate visual guides, not civil time-zone geometry.

## T015 feedback follow-up

Aggregate feedback from 15 intended users raised four themes: market data was still
shown as cached, map-image-use disclaimers remained visible, no news feeds appeared,
and additional data overlays were unavailable. Per-theme counts and task-completion
measurements were not provided; no individual feedback or identifying details are
recorded.

The follow-up enables EIA, Federal Reserve, ECB, and SEC public RSS feeds for
headline-and-link display, adds rights-gated Natural Earth boundaries, WRI Global
Power Plant Database v1.3.0 records (at least 500 MW), USGS earthquake data, and the
attributed NASA Blue Marble and historical 2012 Earth-at-Night images. News errors
identify the feed and a sanitized failure category. Cached imagery is suppressed
unless its source still allows display and local persistence. Map style controls now
work in both projections; Globe view uses vector palettes, while satellite images are
available in Flat Map view. Submarine-cable layers remain disabled pending rights
review, and timezone polygons remain unavailable because their provenance or reuse
terms are unverified.

These regressions validate feed eligibility, source-rights gating, and cache handling
without network access. A live dashboard session with internet access is still needed
to confirm the feed and USGS services are reachable from the user's environment.
Market quote sources remain subject to provider approval and credentials; if a
specific market panel continues to show cached values, record its category and
displayed source/timestamp before changing provider policy.

Crypto quotes use the CoinMarketCap Basic latest-listings endpoint when the user
enters a key in Settings. The key stays in the selected secure credential backend;
the dashboard sends it in the provider header and does not store quote history.
Requests are limited to one per 15 minutes while the app runs (at most 96 daily
requests for continuous use). Fixture tests mock the endpoint and validate the key
header, response normalization, quota interval, and source-rights gate without a
production key.

The Datacentres overlay bundles 237 point/campus centroids from the PNNL IM3 Atlas:
105 point records and 132 deduplicated campus records. Coverage is U.S.-only,
crowdsourced, and incomplete; building records are omitted. The derived catalog is
licensed under ODbL 1.0 and carries OpenStreetMap/PNNL attribution in its metadata
and map tooltip. `Tests/UI/MarketMap.Tests.ps1` validates the catalog and approved
display/redistribution rights without network access.

Verified run recorded at 2026-11-22T03:41:51Z on Windows with PowerShell 7.7.0
and WPF 11.0.0.0: 900,101.8534 ms, 30 cycles, 150 requests, 15,000 normalized
records, five overlapping workers, and 100 markers per layer. Across 4,493
completed interactions, p95 was 71.1029 ms, maximum latency 622.5557 ms, and
maximum completion-heartbeat gap 656.9261 ms. All performance assertions passed.
Rerun this profile after release features change; these timings are evidence from
this fixture/environment, not a guarantee for every desktop or workload.

## T038 usability evidence (2026-11-22)

Participants: 15 intended users. The maintainer excluded 5 for inattention, and their
results are not recorded. This exclusion is a selection caveat. Including those 5 as
failures would give 10/15.

Recorded: 10/10 attentive testers completed the two-minute task check (identify
exchange status, then find and toggle a map layer). Times ranged from 0:34 to 1:43
(median 1:01.5, mean 1:05.2). Completion was reported as one status per tester,
not separately for each workflow.

Anonymized issues (testers reporting each):

| Issue | Testers | Cause |
|---|---|---|
| Crypto, indices, commodities, and stocks unavailable | 3 | Twelve Data is restricted and Alpha Vantage is unreviewed; crypto needs a CoinMarketCap key |
| News missing Technology, Business, or General categories | 3 | Only official RSS feeds (Fed, ECB, SEC, EIA) are approved; BBC/CNBC are unreviewed |
| Time-zone boundaries not visible or need refinement | 2 | Boundary data is unreviewed; only approximate UTC bands are shown |
| Overlay display issues, including when zooming | 2 | Rendering defect to investigate |
| Conflict zones unavailable | 2 | Provenance unreviewed (T032) |
| Natural events layer disabled | 2 | NASA EONET and GDACS are unreviewed |
| Submarine cables switched off | 2 | Source is restricted |
| Volcanoes layer unavailable | 2 | Smithsonian GVP is unreviewed |

SC-001 and SC-004 are met for the recorded testers. Most issues come from the
source-rights gates rather than defects. The zoom/overlay rendering issue is the
only reported defect.

Follow-up (2026-11-22):

- The zoom defect is fixed. Markers and labels keep their on-screen size, line widths
  scale with zoom, and wheel/pan positions use the unscaled map frame.
- Terms reviews approved timezone-boundary-builder (ODbL), NASA EONET, GDACS
  (CC BY 4.0), and Smithsonian GVP (non-commercial, polled at most daily).
- BBC and CNBC are now restricted, because their terms don't allow feed reuse.
  NIST (Technology), NASA (General), and U.S. Census (Business) feeds were added instead.
- Layers and panels that remain unavailable show a plain-language reason.
