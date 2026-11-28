# PSExchangeClock Market Intelligence - Repository and Design Notes

**Prepared**: 2026-11-13

**Status**: Planning input; recommendations are not implementation commitments.

These notes accompany [spec.md](spec.md). Provider prices and terms are indicative
snapshots; reconfirm them before procurement, display, caching, or distribution.

## Executive Summary

PSExchangeClock currently delivers global exchange countdowns, market-data panels, a
world map with overlays, desktop notifications, and local preferences. Its main
release risk is the concentration of UI, data, rendering, persistence, and provider
logic in one large dashboard script. Some refresh paths perform synchronous network
work from the WPF dispatcher; heavy map layers are rebuilt together. Those issues
make UI responsiveness, test isolation, and reliable stale-data handling the necessary
first milestone.

The recommended sequence is a reliability and data-provenance foundation followed by
historical charts, market session heatmap, economic calendar, and local portfolio
tracking for the proposed 2.0 milestone. Alerts and correlation depend on those
foundations. The globe, market-impact estimates, and AI briefings should follow only
after performance, source quality, licensing, privacy, and cost are validated.

## Repository Analysis

Repository observations below were confirmed from the files present on 2026-11-13.

| Area | Observed state | Design implication |
|---|---|---|
| Module boundary | [PSExchangeClock.psd1](../../PSExchangeClock.psd1) declares PowerShell 7.0 and exports two public functions. [PSExchangeClock.psm1](../../PSExchangeClock.psm1) dot-sources `Public/*.ps1`. | Keep the current public command surface; evolve internal boundaries in small increments. |
| Runtime documentation | The manifest declares `CLRVersion = 4.0`, while [about_PSExchangeClock.help.txt](../../en-US/about_PSExchangeClock.help.txt) describes a .NET Framework 4.5+ requirement alongside PowerShell 7+. | Verify supported Windows/PowerShell combinations and make package metadata and user help agree before the next release. |
| Main UI | [New-StockExchangeCountdownDashboard.ps1](../../Public/New-StockExchangeCountdownDashboard.ps1) is about 5,148 lines. It builds inline WPF XAML and contains nested UI, data, rendering, credential, and notification functions. | A single public function/file owns too many change domains and is difficult to isolate in tests. |
| Exchange data | [Get-StockExchangeData.ps1](../../Public/Get-StockExchangeData.ps1) provides fallback records for 20 exchanges and attempts to scrape Wikipedia. It uses a local cache for up to 30 days. [holidays.json](../../Data/holidays.json) has empty default holiday lists. | Validate schedules independently, record provenance, and do not treat scrape success as market-calendar authority. |
| View layout | The inline XAML contains Dashboard, All Exchanges, and Settings areas. The dashboard combines map, clocks, countdown cards, and a market sidebar in a dark theme. | New views must fit the current workflow and improve keyboard access, scaling, and contrast. |
| Data model | Exchange rows use `PSCustomObject` values in an `ObservableCollection[object]`; preferences, status, and most caches use script-scoped hashtables. | Define and validate durable records before adding transactions, series, event updates, and alert history. |
| Market providers | Current panels use Frankfurter with ECB XML fallback for FX; CoinGecko for crypto; Twelve Data for ETF-proxy indices and commodity products; Alpha Vantage for stock quotes; and a JSON catalog of RSS feeds. | Normalize instrument identity, units, timestamps, capabilities, and provider status. Label index/commodity proxies accurately. |
| Event providers | Existing map data includes USGS earthquakes, Smithsonian GVP volcano alerts, NASA EONET, and GDACS feeds. Additional bundled layers include conflict zones, power plants, submarine cables, political boundaries, and time-zone boundaries. | Retain source and update timestamps; review attribution, data quality, display rights, and location precision per layer. |
| Cache and status | Market panels use in-memory TTL caches. News tracks Live, Partial, Cached, and Unavailable, while several other panels return null on errors. Most market cache data is lost on process exit. | Establish a common freshness/status vocabulary and persist only the cache data needed for useful offline operation. |
| Asynchronous behavior | A few handlers call `Dispatcher.BeginInvoke`, but their delegates call synchronous provider functions before returning. Dispatcher timers also trigger market refreshes. No runspace/worker abstraction is present in the inspected source. | A dispatcher callback is not background work. Data acquisition must complete away from the UI thread, with UI updates applied after completion. |
| Rendering | Flat and globe projections use WPF Canvas shapes. Map initialization clears/rebuilds overlays, and live-feed fetching is reachable from the rendering path. Globe rotation requests redraws every 100 ms. | Separate data acquisition from drawing, avoid rebuilding unchanged geometry, and validate both normal and worst-case views. |
| Bundled data volume | [continent-coords.json](../../Data/continent-coords.json) includes 268 regions; overlay catalogs include 333 political boundaries, 1,896 conflict zones, 3,234 power plants, 638 cable records, and 61 time-zone zones. | Visibility-based layers, bounded rendering, and data simplification are important for input and memory budgets. |
| Preferences and secrets | Preferences are placed under AppData. The current UI supports Windows Credential Manager (default), SecretManagement, and DPAPI-protected CliXml backends for API keys. | Preserve explicit backend selection behind a tested credential-store boundary; keep secrets out of preferences, portfolio transactions, exports, and logs, and migrate legacy plaintext keys only after secure storage succeeds. |
| Tests and docs | The inspected application root has module help but no application test files, dependency lock/manifest, or general README. Spec Kit metadata and skills are present but are not application tests. | Add test harness and onboarding documentation before broad feature growth. |

### Likely Technical Debt and Bottlenecks

1. **UI-thread network activity**: the dispatcher callbacks used for stock lookups
   execute synchronous requests; periodic market-panel updates can also reach
   synchronous fetch functions.
2. **Monolithic dashboard ownership**: UI construction, calculations, provider logic,
   rendering, settings, and security are nested in one public entry point and share
   script state.
3. **Map redraw cost**: map initialization clears and reconstructs dense geometry,
   while large static catalogs are iterated on the UI path. The 100-ms globe timer can
   compound this cost.
4. **Uneven stale-data behavior**: news has explicit status and partial results, but
   several other data functions return null on failure rather than a consistent
   stale-data result.
5. **Thin verification**: there are no app tests in the inspected tree for exchange
   schedules, DST transitions, parsers, provider failures, portfolio math, or UI
   refresh behavior.
6. **Hard-to-audit data rights**: data sources are hardcoded or catalogued without a
   central record of plan coverage, caching permission, attribution, and redistribution
   terms.
7. **Runtime documentation mismatch**: the PowerShell 7 declaration, `CLRVersion`
   manifest field, and .NET Framework requirement in help should be reconciled against
   tested runtimes.
8. **Static calendar reference data**: the holiday lists are empty by default and the
   current hardcoded hours cannot represent every exceptional session schedule.

## Feature Priority Scorecard

Scores are planning estimates, not measured engineering facts. User value is 1 (low)
to 10 (high); complexity, performance impact, technical risk, and maintenance cost
are 1 (low) to 10 (high). Rank follows the user-specified tiers, ordering by value
within each tier.

| Rank | Tier / feature | Value | Complexity | Performance impact | Risk | Maintenance |
|---:|---|---:|---:|---:|---:|---:|
| 1 | Tier 1 - Historical charts | 9 | 7 | 6 | 6 | 6 |
| 2 | Tier 1 - Market session heatmap | 9 | 6 | 5 | 5 | 5 |
| 3 | Tier 1 - Economic calendar | 9 | 6 | 4 | 5 | 5 |
| 4 | Tier 1 - Portfolio tracker | 8 | 7 | 4 | 7 | 8 |
| 5 | Tier 2 - Alert engine | 8 | 6 | 5 | 5 | 6 |
| 6 | Tier 2 - Market correlation viewer | 6 | 7 | 6 | 6 | 6 |
| 7 | Tier 3 - AI market briefing | 8 | 8 | 7 | 8 | 8 |
| 8 | Tier 3 - Market impact overlay | 6 | 8 | 6 | 8 | 8 |
| 9 | Tier 3 - 3D interactive globe | 7 | 8 | 9 | 7 | 8 |

## User Experience Sketches

- **Historical charts**: Put instrument and data-source selection above the plot,
  followed by range chips (1D, 1W, 1M, 3M, 6M, 1Y, 5Y, Custom), interval and chart
  style controls. The chart supports pan/zoom and a crosshair/value inspection; place
  volume beneath price where the source provides it. Keep currency, units, proxy
  identity, stale state, and cache age visible without obscuring the data.
- **Market session heatmap**: Use region tabs or filters above a grid of exchange
  tiles. Tile labels show exchange and local state; tile size or a separate numeric
  field can communicate activity/volume while a labelled scale communicates relative
  intensity. Include a text/table alternative, explicit legend, source/freshness, and
  a detail popover for local time, volume period, and session schedule. Do not equate
  activity with order-book liquidity unless the source measures it.
- **Economic calendar**: Default to a chronological agenda grouped by local date, with
  an optional week view. Keep date, country/currency, category, impact, and time-zone
  filters in a compact bar; show actual/forecast/previous values and source/revision
  state in each event row. Impact uses both text/icon and colour.
- **Portfolio**: Show total value and daily/total P&L above an asset/holding list, with
  currency and quote freshness in each row. Provide an allocation visualization with
  a tabular alternative and transaction history accessible from each holding. Make
  backup/export and data-retention controls explicit.
- **Alerts**: Use a rule list with enabled state, instrument/event scope, condition,
  quiet period, and last-fired time. A create/edit flow selects the category first,
  then only the fields applicable to that rule; a separate history view explains
  fired, suppressed, and not-evaluated checks.
- **Correlation**: Let users choose two instruments, period, and interval. Show
  aligned normalized series in a shared timeline plus a clearly labelled correlation
  value, sample count, and warning for gaps or stale inputs. A searchable saved-pair
  list includes the built-in examples and user-defined pairs.
- **Globe and impact layers**: Retain the existing map workflow as a 2D fallback.
  Layer controls group exchange/session state, natural events, and other world
  events. Selecting a marker opens a keyboard-reachable detail panel with source,
  timestamp, location precision, severity, confidence, and any separate impact
  estimate.
- **AI briefing**: Present report type and period, selected input categories, source
  freshness, estimated cost, and external sharing before generation. The report
  separates overnight moves, headlines, futures, scheduled events, winners/losers,
  and sector performance as available; source links and generated-analysis labels
  accompany claims.

## Architecture Recommendations

### Responsibility Boundaries

- **Presentation**: current desktop shell, accessible controls, view state, and
  completion/error rendering.
- **Domain**: instruments, observations, exchange sessions, event severity,
  transactions, portfolio calculations, alert rules, and correlation semantics.
- **Provider adapters**: source-specific fetch/parsing, capability declarations,
  attribution, quotas, licensing metadata, and normalized records.
- **Application services**: cancellable refresh coordination, cache policy, alert
  evaluation, report generation, and source-health status.
- **Persistence**: preferences, bounded historical cache, portfolio ledger, alert
  configuration/history, and report history with explicit retention rules.
- **Quality**: domain tests, parser/provider fixture tests, Windows desktop smoke
  tests, accessibility checks, and representative load/performance tests.

### Refresh, Cache, Logging, and Configuration

1. Data acquisition MUST be independent from WPF control event/render paths. Requests
   need timeout, cancellation, deduplication, per-provider concurrency/rate limits,
   and a clear completion/error result.
2. UI updates MUST consume completed values and marshal only the minimal presentation
   change to the dispatcher. Closing a panel or window should cancel unneeded work.
3. Cache records should preserve source, instrument/event identity, fetched time,
   source event time, data interval, currency/unit, and expiry. Separate in-session
   reuse from persistent offline cache.
4. Use bounded retry with backoff for transient errors; do not retry permanent
   authorization, schema, or terms failures indefinitely. Avoid overlapping timer
   refreshes for the same source/instrument.
5. Diagnostics should be structured and privacy-safe. Never log API keys, secret
   bearing URLs, full portfolio transactions, or holdings.
6. Keep application preferences, credentials, portfolio records, and cache data
   separate. Validate settings and provide explicit migration and recovery behavior.
7. Record required and optional dependencies, supported versions, install steps, and
   licensing centrally. Pin or constrain versions where practical; do not make
   application startup depend on an undocumented or silent package installation.
8. Maintain the existing public commands while progressively moving cohesive logic
   behind internal functions/modules. Avoid replacing the current application shell
   wholesale without a measured reason.

### Data and Calculation Boundaries

- **Historical series**: instrument, source, interval, timestamp, OHLC/value, volume,
  unit/currency, adjustment basis, and quality/freshness flags.
- **Exchange session**: exchange identity, local zone, regular/exceptional session,
  holiday/break state, source, and valid-from date.
- **Economic event**: stable source ID, country/currency, category, scheduled instant,
  actual/forecast/previous values, impact, update/revision time, and source link.
- **Portfolio ledger**: dated buy/sell transactions, quantity, unit price, currency,
  fees if supported, and external price/FX observation used for each valuation.
- **Alert**: condition, subject, threshold, enabled state, quiet interval/cooldown,
  last evaluation, last trigger, and source freshness.
- **World event**: source ID, category, coordinates/precision, event/update time,
  source severity, confidence, and any separate market-relevance estimate.

Calculations must declare their units and time basis. FX conversion should preserve
the quote timestamp. The proposed correlation default is Pearson correlation of aligned
period returns, with the selected interval and observation count displayed; fewer than
30 paired observations should be labelled insufficient rather than presented as a
reliable estimate. Avoid implying causality. Economic release times must preserve an
absolute instant through local time-zone display changes.

### Portfolio Storage Recommendation

Use SQLite as the primary local transaction ledger: purchases, sales, holdings, and
valuation history benefit from atomic updates, relationships, and queries. Keep JSON
for preferences, human-editable catalogs, and user-controlled import/export rather
than as the authoritative multi-record ledger. Keep secrets in the existing secure
credential backends, never in the ledger or default export. Provide backup/restore,
schema migration, corrupt-file recovery, and privacy tests before release.

### Suggested Project Structure

This is a gradual target, not a mandate to move every existing file at once:

```text
Public/                  Public PowerShell commands and dashboard entry point
Private/
  Application/           Refresh coordination and feature workflows
  Providers/              Market, calendar, news, and event adapters
  Domain/                 Instruments, sessions, events, alerts, portfolio math
  Persistence/            Preferences, cache, ledger, migrations
  Presentation/           WPF view helpers and view state
Views/                    Focused WPF view definitions
Data/                     Versioned catalogs and static reference data
Tests/
  Unit/                   Domain calculations and parser tests
  Integration/            Provider fixtures and persistence tests
  UI/                     Windows/WPF smoke and accessibility checks
docs/                     Setup, user guidance, source rights, and freshness
```

The product remains compatible with PowerShell 7+, WPF, and Windows desktop
deployment. Keep platform-specific view code isolated and preserve the existing public
command surface.

### AI Briefing Data and Prompt Workflow

1. Select the requested briefing type and date window; show the source and user-data
   categories that will be included.
2. Gather only eligible quotes/returns, headlines, calendar events, and futures data.
   Normalize timestamps, remove duplicates, enforce source limits, and omit stale or
   unlicensed inputs.
3. Build a report request from fixed sections and explicit evidence records. Require
   claims to reference evidence IDs; do not ask the model to invent missing values,
   causes, or forecasts.
4. Validate the response against evidence, redact sensitive fields, and render
   citations/links with generated-analysis labels. If validation fails, show a clear
   failure instead of an unsupported success-shaped report.
5. Show actual usage/cost and persist a report only under the user's configured
   retention preference. Do not include portfolio details without separate consent.

### Globe Hardware and Fallback Requirements

No minimum GPU model is selected in this specification. Agree on a minimum supported
Windows device profile during planning, then measure startup time, memory, interaction
latency, and rendering stability on both integrated graphics and a software-rendering
fallback. Evaluate HelixToolkit.Wpf, native WPF 3D, and an embedded web globe only
through a time-boxed prototype that includes library/runtime maintenance, license,
high-DPI, accessibility, and deployment costs. A flat-map fallback must preserve
exchange and event details when 3D support is unavailable.

## Provider and API Research

### Historical Market Data

| Provider | API and asset fit | Indicative price and limits (checked 2026-11-13) | Reliability, licensing, and decision |
|---|---|---|---|
| [Twelve Data](https://twelvedata.com/pricing) | Cross-asset REST/time-series products; advertised coverage includes equities/ETFs, forex, crypto, and commodities. Confirm exact instrument, interval, and history availability before relying on it for a chart. | Individual Basic: $0, 8 API credits/minute and 800/day; listed as internal non-display. Grow: $79/month and 377 credits/minute; listed as internal display. Credits are weighted by endpoint and symbol; tiers and prices can change. | Display access is not redistribution or commercial display approval; those terms and exact product entitlements need confirmation. Only Ultra listed a 99.95% SLA in this research; verify the current plan page before procurement. |
| [Alpha Vantage](https://www.alphavantage.co/premium/) | REST APIs for supported market series and indicators; historical index access may require a separate entitlement. | Standard usage: 25 requests/day. Premium lists $49.99/month for 75 requests/minute, with higher tiers. | Low daily quota constrains multi-symbol polling. Confirm per-product history, commercial display terms, and data entitlements before selection. |
| [Binance Spot Market Data](https://developers.binance.com/docs/binance-spot-api-docs/rest-api/market-data-endpoints) | Public crypto market endpoints, including venue-specific candles. | Public endpoints; request-weight/IP constraints are endpoint-specific and can change. Do not equate requests to symbols because weights differ. | Covers a single venue, not a consolidated market. Review terms and redistribution limits; measure uptime/error rates in a pilot. |
| [CoinGecko API](https://www.coingecko.com/en/api/pricing) | Crypto aggregate market history and reference data. | Current plans/quotas are published by the provider, but the pricing page was not machine-readable during this research; verify exact price and quota during evaluation. | Confirm historical depth, attribution, and app display/redistribution rights with the selected plan. |
| [Stooq](https://stooq.com/) | Potential free end-of-day research source, but no stable official API contract was confirmed in this review. | No dependable API pricing/quota basis established. | Do not depend on scraping or undocumented endpoints for a shipped feature without written permission and reliability checks. |

For each historical provider, compare symbol coverage, adjusted/unadjusted values,
intervals, history depth, correction policy, per-symbol credit cost, server status,
quotas, caching rights, attribution, display rights, commercial redistribution, and
data retention. Free access is a prototype option, not presumed production approval.
Reliability and free-tier uptime were not independently verified for these candidates;
do not infer reliability from API availability or vendor popularity. Run a time-bounded
pilot and record successful refresh rate, latency, missing data, corrections, and
support response before selecting a production source.

### Economic Calendar and Macro Data

| Provider | API availability and coverage | Price/quota status | Reliability and licensing decision |
|---|---|---|---|
| [Finnhub Calendar](https://finnhub.io/docs/api/economic-calendar) | Documented calendar endpoint for scheduled macro events; candidate for global events and actual/forecast/previous fields. | Exact plan price, calendar entitlement, and current quota require account/vendor confirmation. | Review commercial display rights, source attribution, event coverage, revisions, and latency. |
| [Trading Economics Calendar](https://tradingeconomics.com/api/calendar.aspx) | Commercial calendar API with broad international coverage; validate country and event depth in a pilot. | Plan-based; current quote, quotas, and calendar entitlement must be confirmed. | Require written display/redistribution terms and measure update latency and missing-event rate. |
| [FRED / ALFRED](https://fred.stlouisfed.org/docs/api/fred/) | Free API for macroeconomic series, observations, revisions, and release dates; strongest as an official US-source complement. It is not a complete global consensus calendar. | Free API key; follow the current published API usage policy. | Apply FRED terms and attribution per series; third-party source data can have separate restrictions. Preserve vintage/revision information where relevant. |
| [Financial Modeling Prep](https://site.financialmodelingprep.com/pricing-plans) | Economic calendar and macro endpoints are documented; verify available regions and historical depth. | Pricing page is dynamic and did not yield a verifiable current plan in this review. Confirm free quota, paid plans, and calendar product in vendor account. | Obtain a data display/license determination before public or commercial distribution. |
| [EconDB](https://www.econdb.com/) | Candidate for open macroeconomic time series; completeness as a forward-looking event calendar was not established. | Confirm current API quotas and any service plans. | Verify source-level data license and redistribution rights; not a replacement for a consensus calendar without coverage proof. |

Recommendation: use a licensed global calendar provider for consensus/forecast fields
and FRED as a complementary official source for US release schedules and historic
actuals. Keep event IDs, absolute scheduled instants, country/currency, revisions, and
source attribution.

### World Event Sources

| Source | Suitable data | Access and caveats |
|---|---|---|
| [USGS Earthquake Web Services](https://earthquake.usgs.gov/ws/) | Global earthquakes, magnitude, depth, time, and coordinates. | Public service; honor service policies and preserve source timestamp and attribution. |
| [NASA EONET v3](https://eonet.gsfc.nasa.gov/docs/v3) | Curated natural events such as fires, storms, and volcanoes, with event and geometry metadata. | Public API; read the API disclaimer and treat event geometry/date as source metadata, not necessarily a precise live location. |
| [GDACS API](https://www.gdacs.org/gdacsapi/swagger/index.html) | Global disaster alerts such as earthquakes, cyclones, and floods. | Public API documentation is available; confirm terms, attribution, limits, and event fields before redistribution. |
| [ACLED Data API](https://acleddata.com/data-export-tool/) | Conflict/political-violence events. | Registration and current usage terms apply; location precision, collection methodology, and redistribution must be reviewed. |
| [NOAA/NWS API](https://www.weather.gov/documentation/services-web-api) | US weather alerts and forecast products. | Strong US focus; follow request identification and service policies. For global severe weather, compare a licensed provider. |
| [OpenStreetMap / Overpass](https://overpass-api.de/) | Candidate geographic context for infrastructure. | Public query service subject to usage policy; OpenStreetMap data is ODbL and requires attribution/share-alike review. |
| MarineTraffic or equivalent commercial AIS | Shipping disruption context. | Commercial access and redistribution are plan-dependent; free availability and limits were not verified. Do not use as a release dependency until licensed. |
| AlienVault OTX | Cyber threat indicators. | Public API candidate; indicators are not proof of a real-world market event. Confirm terms and avoid presenting raw threat indicators as verified impact. |

The current map catalog already includes natural hazards, conflict zones, power plants,
cables, political boundaries, and time-zone boundaries. The requested new scope should
add only sources whose licenses, attribution, data quality, update cadence, and
geographic precision are known. Cyber and infrastructure events require particularly
careful provenance and confidence labels.

### 3D Globe Library Evaluation

- **Helix Toolkit / HelixToolkit.Wpf**: WPF-oriented 3D toolkit; repository is MIT
  licensed. Evaluate package targets, maintenance status, hardware rendering, large
  marker/geometry performance, and high-DPI behavior in a short prototype.
- **WPF Media3D**: native platform capability, but performance and rendering limits
  must be measured for the required globe and overlays.
- **Web-based globe engines (for example CesiumJS)**: richer globe capability but
  require an embedded browser/interoperability surface, additional runtime/testing,
  and review of map imagery/data terms.
- **Fallback**: retain the existing 2D map as a complete feature path. Reduced-motion,
  software-rendering, low-memory, and unsupported graphics modes must not lose access
  to exchange status or event details.

No 3D library should be selected from a demo alone. Benchmark exchange markers, a
representative subset of large overlays, interaction latency, memory, startup cost,
driver compatibility, and fallback accessibility on the agreed minimum Windows
hardware.

## Performance and Quality Plan

### Proposed Release Budgets

- Navigation/input response: p95 below 250 ms with five data refreshes pending; no
  interaction stall longer than one second in a 15-minute representative run.
- Map: no network call during render; measure map input latency, redraw time, frame
  stability, and peak memory with representative overlays, including at least 3,234
  power-plant records and 638 cable records.
- Provider activity: cancel obsolete work, deduplicate identical requests, observe
  source quotas, bound retries, and avoid refreshing hidden panels unless needed.
- Cache: set and test upper bounds for time-series, events, map records, and reports;
  show last update and stale state.
- Reliability: inject timeouts, rate limits, invalid schemas, expired credentials,
  corrupted local cache, and app close during refresh.

Exact minimum hardware and retention caps remain plan decisions; measure first rather
than guessing a universal GPU or memory floor.

### Test Strategy

1. Unit-test exchange session and holiday logic, DST conversion, OHLC normalization,
   portfolio ledger/P&L, FX conversions, correlation calculations, alert transitions,
   and event relevance labeling.
2. Use fixed provider payload fixtures for RSS, market quotes, history, calendar,
   macro data, and geo-event parsers. Cover schema drift, empty responses, rate limits,
   malformed coordinates, duplicate events, and revision handling.
3. Add local persistence round-trip, migration, interruption, recovery, export/import,
   and privacy tests for portfolio and preferences.
4. Add Windows desktop startup/navigation smoke tests and keyboard, tooltip,
   high-contrast, text-scaling, and reduced-motion checks.
5. Run representative concurrent-refresh and overlay-load tests against the proposed
   input/rendering budgets. No provider credential or uncontrolled live API call is
   required in routine CI.

## Roadmap and Issue/Epic Breakdown

### Prioritized Milestones

| Timing | Epic | Work packages and exit gate |
|---|---|---|
| Phase 0 | E0 - Reliability foundation | Baseline tests; source/rights register; refresh lifecycle; normalized provenance/freshness; bounded cache; diagnostics. Gate: slow/failed data cannot block the UI and stale data is consistently identified. |
| 2.0 | E1 - Historical charts | Instrument coverage; source/licensing evaluation; time ranges and chart interaction; cached history; proxy/gap states. Gate: four asset classes where rights and source coverage permit. |
| 2.0 | E2 - Market session heatmap | Session schedules; activity normalization; region filter; legend and non-colour cues; source comparability. Gate: users can distinguish market state from activity. |
| 2.0 | E3 - Economic calendar | Calendar-source decision; event categories/severity; date and country filters; local-time display; revisions and cache states. Gate: required event types display correctly through DST changes. |
| 2.0 | E4 - Portfolio tracker | Transaction rules; local ledger; quote/FX valuation; allocation; backup/recovery. Gate: offline persistence and known-example arithmetic. |
| 2.x | E5 - Alert engine | Market/session/news/calendar rules; cooldown/deduplication; notification preferences; evaluation history. Gate: one alert per matching condition/cooldown and explicit unavailable states. |
| 2.x | E6 - Correlation viewer | Standard/custom pairs; aligned history; correlation definition; sample sufficiency; visualization. Gate: period, sample count, and gaps are visible. |
| 12-24 months | E7 - 3D globe | Library/license/hardware spike; globe interactions; accessible fallback; reduced motion. Gate: no loss of status access on unsupported hardware. |
| 12-24 months | E8 - Market impact overlay | Source/legal review; event normalization; confidence/severity; market-relevance methodology. Gate: estimates are attributed, uncertain, and non-causal. |
| 12-24 months | E9 - AI briefing | Consent, model/provider/cost choice; source-linked templates; input aggregation; budget cap; quality and privacy tests. Gate: reports are opt-in, grounded, and bounded in cost. |

### Candidate Issue Breakdown

- **E0 Reliability**: capture baseline startup/UI responsiveness; test public commands;
  inventory sources and rights; define source-status model; isolate refresh lifecycle;
  define cache expiry/recovery; add sanitized diagnostics and provider fixtures.
- **E1 Charts**: inventory symbols by class; verify historical coverage and license;
  define range/interval UX; validate gaps and currency/unit labels; add chart usability,
  accessibility, and performance tests.
- **E2 Heatmap**: verify exchange calendars; define activity semantics; create region
  filters and accessible legend; validate stale/closed/holiday states.
- **E3 Calendar**: compare global sources; model event revisions; implement categories,
  impact filters, and time-zone fixtures; document attribution/coverage.
- **E4 Portfolio**: define transaction scenarios; compare local storage; validate
  fees/fractional shares/multi-currency; add backup, restore, and privacy checks.
- **E5 Alerts**: define rule lifecycle and cooldown semantics; test every rule type;
  add desktop notification preferences and audit history.
- **E6 Correlation**: define return interval and coefficient semantics; align history;
  test custom pairs and insufficient samples; add limitations and chart explanation.
- **E7 Globe**: prototype candidate libraries; test hardware and license; implement
  fallback parity and reduced-motion behavior.
- **E8 Impact**: approve event sources; define severity/confidence separately from
  market relevance; test attribution and uncertainty labels.
- **E9 Briefing**: confirm external model terms and rates; implement explicit consent,
  source attribution, output review, spending cap, and portfolio-data exclusion.

## Cost Estimate: Optional AI Briefings

Illustrative usage-only estimate as of 2026-11-13 using the official [OpenAI API
pricing page](https://developers.openai.com/api/docs/pricing) rate for GPT-4.1 mini:
$0.40 per million input tokens and $1.60 per million output tokens. Assume 103 reports
per month per opted-in user (three daily report types plus three weekly report types
averaged over a month), 8,000 input tokens and 1,000 output tokens per report:

- Input: 824,000 tokens x $0.40 / 1,000,000 = $0.33
- Output: 103,000 tokens x $1.60 / 1,000,000 = $0.16
- Approximate model usage total: **$0.50 per active user per month**

This excludes taxes, retries, provider data fees, future pricing changes, and larger
input/output sizes. Use actual model estimates and a user-configurable cost ceiling;
the estimate is not a price guarantee.

## 12-24 Month Vision

- **Months 0-3**: reliability foundation, rights inventory, performance baseline,
  historical chart prototype, and user validation of source/freshness labels.
- **Months 3-6**: Tier 1 charts, session heatmap, economic calendar, and portfolio
  tracking for the proposed 2.0 milestone.
- **Months 6-12**: alert engine and correlation viewer; improve data coverage based on
  provider quality and user adoption.
- **Months 12-18**: market-impact layers after source rights, confidence, and
  relevance methodology review; test the 3D globe with an accessible fallback.
- **Months 18-24**: optional AI briefings after input quality, user consent, privacy,
  and per-user cost limits are validated.

## Research References

Provider facts above were checked on 2026-11-13 using official pricing, API, or terms
pages where available. Several plan pages are dynamic or inaccessible to automated
reading; those details are intentionally left for vendor confirmation.

- [Twelve Data pricing](https://twelvedata.com/pricing)
- [Alpha Vantage premium pricing](https://www.alphavantage.co/premium/)
- [Finnhub economic calendar](https://finnhub.io/docs/api/economic-calendar)
- [Trading Economics calendar API](https://tradingeconomics.com/api/calendar.aspx)
- [FRED API](https://fred.stlouisfed.org/docs/api/fred/) and [terms](https://fred.stlouisfed.org/legal/)
- [Financial Modeling Prep plans](https://site.financialmodelingprep.com/pricing-plans)
- [EconDB](https://www.econdb.com/)
- [CoinGecko pricing](https://www.coingecko.com/en/api/pricing)
- [Binance market-data endpoints](https://developers.binance.com/docs/binance-spot-api-docs/rest-api/market-data-endpoints)
- [NASA EONET v3](https://eonet.gsfc.nasa.gov/docs/v3)
- [GDACS API](https://www.gdacs.org/gdacsapi/swagger/index.html)
- [USGS web services](https://earthquake.usgs.gov/ws/)
- [ACLED data API](https://acleddata.com/data-export-tool/)
- [NOAA/NWS API](https://www.weather.gov/documentation/services-web-api)
- [OpenStreetMap Overpass](https://overpass-api.de/)
- [Helix Toolkit](https://github.com/helix-toolkit/helix-toolkit)
- [OpenAI model pricing](https://developers.openai.com/api/docs/pricing)
