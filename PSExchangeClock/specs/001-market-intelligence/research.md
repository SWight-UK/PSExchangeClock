# Research: Global Market Intelligence Release

**Date**: 2026-11-13; workspace research addenda **2026-11-14** and **2026-11-15**

Research supports the planning decisions in [plan.md](plan.md). Pricing, API limits,
and provider terms change; verify them directly and record approval before a source is
enabled in a release build. "Verified" below means the cited primary page was
retrieved for this research, not that every contract clause or uptime characteristic
was independently audited.

## Decisions

### 1. Keep providers behind normalized adapters; defer production-source approval

**Decision**: Define a provider boundary with normalized data, source attribution,
freshness, quotas, and explicit display/cache/retention rights. Do not embed vendor
URLs or fetch logic in WPF controls. No candidate becomes a production dependency
until its exact instruments, quota, SLA, and terms are approved.

**Rationale**: No single researched source covers all required asset classes and the
global economic calendar under verified free display and retention terms. Requests
must be cached and batched, and source failure must not block other views.

**Alternatives considered**: Use one cross-asset provider for all features; rejected
because advertised coverage and plan rights differ by instrument and tier. Scrape
consumer finance pages; rejected because a stable API contract and permission were not
established.

**Candidate findings**:

| Candidate | Verified information and limits | Planning consequence |
|---|---|---|
| [Frankfurter](https://frankfurter.dev/) / [ECB reference rates](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html) | Frankfurter documents date-range daily rates, explicit `providers=ECB`, pair-specific `/coverage`, and date-only rates. Its terms say it does not own the rates or grant rights beyond the original provider; the MIT license covers software, not data. ECB's [ESCB statistics reuse policy](https://www.ecb.europa.eu/stats/ecb_statistics/governance_and_quality_framework/html/usage_policy.en.html) permits free commercial and non-commercial reuse of public statistics when cited and unmodified, including metadata. Its copyright notice adds a disclosure condition for information incorporated into documents sold. No formal Frankfurter hosted-service quota or SLA was found. | Implement a fixture-tested adapter for direct EUR-base ECB pairs. ECB reuse is reviewed and conditionally approved for display, cache, retention, commercial use, and redistribution, with source attribution and unchanged data/metadata. Keep Frankfurter service use unapproved pending confirmation of service terms and quota/SLA. |
| [Twelve Data pricing](https://twelvedata.com/pricing) | Basic lists $0, 8 credits/minute and 800/day, with internal non-display restrictions; Grow lists $79/month and internal display access. Higher tiers and product entitlements vary; only Ultra listed a 99.95% SLA in this review. | Do not use Basic for a dashboard display without written confirmation. Confirm commodity/index coverage, quotas, and redistribution terms for the exact plan. |
| [Alpha Vantage pricing](https://www.alphavantage.co/premium/) | Standard usage lists 25 requests/day; Premium starts at $49.99/month for 75 requests/minute. Terms and product-specific display entitlements were not verified. | Too restrictive for broad polling on the free tier; do not make it the default production source. |
| [CoinGecko API](https://docs.coingecko.com/) | API and Demo plan exist, but pricing/quota page could not be verified during this research. Attribution, history depth, and storage terms remain open. | Evaluate only after plan and data-rights confirmation. |
| [Binance Spot Market Data](https://developers.binance.com/docs/binance-spot-api-docs/rest-api/market-data-endpoints) | Public market endpoints exist; request weights are endpoint-specific and can change. Coverage is venue-specific. Redistribution terms were not verified. | Candidate for venue-specific crypto candles only, not consolidated market representation. |
| [FRED API terms](https://fred.stlouisfed.org/docs/api/terms_of_use.html) and [release dates](https://fred.stlouisfed.org/docs/api/fred/releases_dates.html) | Free key-based macro API; some series have third-party copyrights. Release-date data does not provide a complete consensus calendar with forecast/previous/actual fields. The Fed can change or limit access; no SLA or request limit was verified. | Use as an official macro/release-date complement, with per-series terms checks; not the sole global calendar. |
| [EIA Open Data](https://www.eia.gov/opendata/documentation.php) | Official energy API documentation and a 5,000-row request maximum were reported. Exact current entitlement and SLA were not confirmed. | Candidate for US energy series; validate key requirements and per-series display rights. |
| [Finnhub calendar terms](https://finnhub.io/terms-of-service) | Economic calendar API candidate; terms prohibit redistribution without written approval and impose restrictions on personal plans. Pricing and endpoint entitlements could not be verified. | Require account-level confirmation and written permission before evaluation beyond local/private testing. |
| [Financial Modeling Prep pricing](https://site.financialmodelingprep.com/pricing-plans) / [Trading Economics calendar](https://tradingeconomics.com/api/calendar.aspx) | APIs are candidates for calendar coverage; current plan/quota and display terms were not verifiable in this research. | Shortlist for manual vendor review; do not assume free forecast/consensus access. |

No reviewed source was confirmed as a free, licensed global calendar with consensus,
forecast, previous, and actual values. Avoid treating release-date endpoints as
equivalent to such a calendar.

#### Frankfurter/ECB historical FX adapter review (2026-11-15)

- Frankfurter's [v2 OpenAPI](https://api.frankfurter.dev/v2/openapi.json) documents
  `GET /rates?from=...&to=...&base=...&quotes=...&providers=...`; the default is a
  blend, so the adapter explicitly requests `providers=ECB`. The response has a
  date-only `date` field. The adapter anchors that date at UTC midnight for plotting,
  retains `timestampPrecision=date`, and never presents the anchor as a publication
  time.
- The API exposes `/coverage` for the exact base/quote/provider query. Pair coverage
  may contain interior gaps and coverage bounds are observation dates. The adapter
  performs this lookup before exposing a capability and rejects ranges outside the
  verified pair bounds; dashboard integration remains pending.
- ECB's [ESCB statistics reuse policy](https://www.ecb.europa.eu/stats/ecb_statistics/governance_and_quality_framework/html/usage_policy.en.html)
  permits free commercial and non-commercial reuse of public statistics when the
  source is quoted and the statistics and metadata are not modified; third-party data
  are excluded. The [ECB copyright notice](https://www.ecb.europa.eu/services/using-our-site/disclaimer/html/index.en.html)
  also requires a notice when information is incorporated into documents sold. Rates
  remain informational, not transaction prices. The adapter retains the exact rate
  value, labels the observation as date-only, and Frankfurter-backed history displays
  both Frankfurter API and ECB statistics attribution.
- Based on these published conditions, `ecb-reference-rates` is marked reviewed and
  approved for display, cache, retention, commercial use, and redistribution in
  `Data/data-source-register.json`, conditional on accurate source attribution and
  unchanged published data and metadata. No separate retention limit was found in
  the reviewed policy.
- Frankfurter's [license and terms](https://frankfurter.dev/license/) distinguish its
  MIT-licensed software from upstream data and state that Frankfurter cannot grant
  additional data rights. No formal hosted-service quota or SLA was found in the
  reviewed documentation. `frankfurter` therefore remains unreviewed with all
  `approvedUses` false; live acquisition remains blocked pending service-use and
  quota/SLA review.
- Tests use saved response fixtures, verify upstream ECB attribution, and assert that
  live transport remains blocked while Frankfurter is unapproved. No live request was
  made. This is a product source-rights review, not legal advice.

#### Direct ECB Data Portal adapter (2026-11-15)

- Added a direct adapter for the ECB Data Portal SDMX series
  `EXR/D.{quote}.EUR.SP00.A`, using `format=csvdata`, `detail=dataonly`, and
  `startPeriod`/`endPeriod`. Coverage is discovered with separate
  `firstNObservations=1` and `lastNObservations=1` requests; no Frankfurter service
  is involved.
- The adapter validates series identity, daily frequency, ISO date, unique
  observations, positive decimal values, and requested date bounds before producing
  date-only delayed observations. It requires the reviewed ECB source to permit both
  display and persistence. Tests use synthetic fixtures only; no live request was made.
- The reviewed ECB reuse policy applies to its public statistics regardless of access
  route, but the endpoint-service quota/SLA was not confirmed. The source register
  therefore calls for bounded user-triggered requests and local throttling; dashboard
  integration remains a separate task.

### 2. Use a worker boundary and dispatcher-only presentation updates

**Decision**: Use a bounded runspace/worker pool for network and database work. Workers
receive immutable request data and return plain records; only the WPF dispatcher
updates controls. Include timeout, cancellation, throttling, deduplication, and
explicit completion/error states.

**Rationale**: Existing dispatcher delegates can still run synchronous requests on
the UI thread. Background execution must be real work isolation, not merely a
`Dispatcher.BeginInvoke` wrapper. This approach avoids adding a required job module
and keeps WPF controls confined to their owning thread.

**Alternatives considered**: `Start-Job`; rejected for per-process and serialization
overhead. `Start-ThreadJob`; valid option with `-ThrottleLimit`, but introduces a
module dependency. UI-bound async calls or `.Wait()`/`.Result`; rejected because they
can block or deadlock the dispatcher.

**Source**: [Microsoft Start-ThreadJob documentation](https://learn.microsoft.com/en-us/powershell/module/threadjob/start-threadjob?view=powershell-7.5).
Dispatcher/runspace details and `HttpClient` reuse recommendations are design guidance
to validate with a Windows STA prototype.

### 3. Use SQLite for the local ledger; preserve the current runtime floor

**Decision**: Use SQLite as the authoritative portfolio transaction ledger; continue
using JSON for preferences and explicit import/export. Prefer a small internal ADO.NET
data-access boundary and Microsoft.Data.Sqlite as the first package to prototype.
Validate assembly/native asset loading against the current PowerShell 7.0 minimum
before choosing a package version or changing the manifest floor.

**Rationale**: Transactions, FIFO lots, migrations, and recovery need atomic updates
and structured queries. JSON remains useful for portable preferences and explicit
backup but is less suitable as the authoritative concurrent multi-record store.

**Alternatives considered**: JSON-only ledger; rejected for transaction consistency
and migration/recovery complexity. PSSQLite; useful for a prototype, but its README
describes minimal testing and limited functionality. A newer runtime minimum; not
assumed because it could break the existing support promise.

**Sources**: [Microsoft.Data.Sqlite](https://learn.microsoft.com/en-us/dotnet/standard/data/sqlite/),
[SQLite async limitation](https://learn.microsoft.com/en-us/dotnet/standard/data/sqlite/async),
[PSSQLite](https://github.com/RamblingCookieMonster/PSSQLite).
Microsoft.Data.Sqlite async methods perform synchronous I/O; run calls on workers,
use short transactions, and evaluate WAL. Native asset packaging and runtime
compatibility are prototype gates, not settled facts.

### 4. Prototype chart libraries before adding a dependency

**Decision**: Compare OxyPlot.Wpf and ScottPlot.WPF in a one-series PowerShell/WPF
prototype; choose only after package/runtime compatibility, maintenance, licensing,
pan/zoom, high-DPI, and representative performance checks. Keep the selected renderer
behind a narrow chart-update abstraction.

**Rationale**: Both are MIT-licensed candidates with imperative WPF usage that is
more approachable from PowerShell than a binding-heavy framework. The sources do not
establish which has the best fit for this repository's precise runtime and data volume.

**Alternatives considered**: LiveCharts2; viable but brings SkiaSharp/native assets
and greater binding/package complexity to validate. Commercial chart packages; not
evaluated because licensing and cost were not established.

**Sources**: [OxyPlot](https://github.com/oxyplot/oxyplot),
[OxyPlot license](https://github.com/oxyplot/oxyplot/blob/develop/LICENSE),
[ScottPlot](https://github.com/ScottPlot/ScottPlot),
[LiveCharts2](https://github.com/Live-Charts/LiveCharts2).
Verify release cadence and stable package targets before adoption.

### 5. Retain the 2D map; gate 3D on a tested prototype and data rights

**Decision**: Keep the existing 2D map as a complete fallback. Defer selecting
native WPF 3D, HelixToolkit, or WebView2/CesiumJS until a time-boxed prototype meets
hardware, accessibility, offline, startup, performance, and terms gates.

**Rationale**: Embedded web provides rich globe tooling but adds WebView2 runtime,
JavaScript bridge, imagery/terrain terms, and distribution work. Native WPF/Helix is
lighter but requires custom globe rendering and may have scaling/performance limits.

**Alternatives considered**: Ship a 3D library based on a demo; rejected without
marker-count/load tests and content rights. Remove the 2D view; rejected because it
would reduce access on unsupported hardware.

**Sources**: [WebView2 WPF setup](https://learn.microsoft.com/en-us/microsoft-edge/webview2/get-started/wpf),
[WebView2 distribution](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution),
[CesiumJS license](https://raw.githubusercontent.com/CesiumGS/cesium/main/LICENSE.md),
[Cesium ion terms](https://cesium.com/legal/terms-of-service/),
[HelixToolkit](https://github.com/helix-toolkit/helix-toolkit).

### 6. Gate event sources by source-specific policy

**Decision**: Start evaluation with existing USGS, NASA EONET, and GDACS feeds, plus
NWS for US weather, GDELT for attributed broad news context, and CISA KEV for known
exploited vulnerabilities. Carry provenance and location precision. Do not add a feed
until retention, display, attribution, and user-facing interpretation are reviewed.

**Rationale**: Public government/open feeds are the lowest-risk starting candidates,
but availability does not establish a universal license, accuracy, or market-impact
signal. Market relevance must remain an estimate, not causation.

**Alternatives considered**: ACLED; defer pending legal review because its terms
restrict redistribution and substitute products and prohibit some ML/LLM uses.
Open-Meteo free tier; defer because it is non-commercial. AISStream; defer because a
desktop-embedded key and direct browser connection conflict with its documented
server-side use pattern. OpenSky, ReliefWeb, and infrastructure/outage feeds require
additional commercial-use and quota review.

**Sources**: [USGS API](https://earthquake.usgs.gov/fdsnws/event/1/),
[NASA EONET v3](https://eonet.gsfc.nasa.gov/docs/v3),
[NWS API](https://www.weather.gov/documentation/services-web-api),
[GDELT terms](https://www.gdeltproject.org/about.html),
[CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog),
[ACLED usage terms](https://acleddata.com/contentusage),
[Open-Meteo terms](https://open-meteo.com/en/terms),
[AISStream docs](https://aisstream.io/documentation).
Verify the full terms and rate limits before release.

### 7. Keep AI generation optional, provider-neutral, and bounded

**Decision**: Do not select a model for the 2.0 release. Define an opt-in provider
boundary with a user-visible input preview, per-report cost estimate and limit,
source-linked evidence, output validation, and no portfolio data by default. Select a
vendor only after retention and data-processing terms are approved.

**Rationale**: Pricing and retention differ by provider and change frequently. A
generic input/output and evidence contract lets the product defer the vendor decision
without exposing user data or binding the core dashboard.

**Alternatives considered**: Always-on generation; rejected because it obscures cost
and sharing. Include portfolio data in default prompts; rejected by the privacy
requirements. Current OpenAI and Anthropic API pricing/privacy pages report no training
by default and approximately 30-day default retention with exceptions/approval paths;
verify endpoint-specific eligibility, agreements, and rates at procurement.

**Sources**: [OpenAI pricing](https://developers.openai.com/api/docs/pricing),
[OpenAI data controls](https://developers.openai.com/api/docs/guides/your-data),
[Anthropic pricing](https://platform.claude.com/docs/en/about-claude/pricing),
[Anthropic retention](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data),
[Azure OpenAI data privacy](https://learn.microsoft.com/en-us/azure/foundry/responsible-ai/openai/data-privacy).

### 8. Keep responsive and detachable views in one dashboard session

**Decision**: The default remains a single window. Detachable views are created in the
existing application session on the existing WPF dispatcher and share app-wide view
state and refresh coordination. Responsive reflow/collapse is required independently
of detachment. Initially, only the market overview, historical charts, economic
calendar, and portfolio views are detachable; all other views remain in the main
window. Do not start a second dashboard process or give each window its own provider
polling loop.

**Rationale**: A shared dispatcher and refresh owner preserve state consistency and
prevent identical requests from multiplying with each open window. The responsive
single-window layout remains useful on systems with one small display. Limiting the
initial detachable set to the overview and Tier 1 views keeps the window lifecycle
scope focused while leaving every other view available in the main window.

**Alternatives considered**: Launch a second dashboard process for each detached
view; rejected because it duplicates polling and creates split state. Use detached
windows as unrelated copies of the view; rejected because selections, freshness, and
refresh results can diverge.

### 9. Restore window placement against the current monitor topology

**Decision**: Persist each detached view's stable view ID, saved bounds, show state,
monitor identity, DPI, and saved monitor/work-area geometry in a single documented
coordinate space. On restore and after display-topology changes, re-enumerate active
monitors and validate the saved rectangle against each monitor's work area. If the
original display is missing or the view would be unreachable, resize and clamp it
inside a visible work area before showing it. Do not rely on automatic off-screen
window correction alone, and do not retain monitor handles across topology changes.

**Rationale**: Windows documents multi-monitor work areas as separate rectangles in
virtual-screen coordinates, which can include negative coordinates. Window placement
coordinates have different semantics from WPF device-independent units; mixing
coordinate systems causes restore drift. A saved monitor identity and DPI allow a
deliberate conversion and fallback.

**Alternatives considered**: Persist raw `Left`/`Top` values only; rejected because
the target monitor may be removed, moved, or use another DPI. Trust the windowing
system to correct every off-screen position; rejected because documented automatic
correction does not guarantee that a partly visible window is reachable.

**Sources**: [EnumDisplayMonitors](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-enumdisplaymonitors),
[MONITORINFO work areas](https://learn.microsoft.com/windows/win32/api/winuser/ns-winuser-monitorinfo),
[multi-monitor positioning](https://learn.microsoft.com/windows/win32/gdi/positioning-objects-on-multiple-display-monitors),
[SetWindowPlacement](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-setwindowplacement),
[WINDOWPLACEMENT coordinates](https://learn.microsoft.com/windows/win32/api/winuser/ns-winuser-windowplacement).

### 10. Treat mixed-DPI support as a host compatibility gate

**Decision**: Prototype mixed-DPI behavior early in the actual `pwsh.exe` host.
Determine the process DPI-awareness context before creating WPF windows; never assume
an in-script awareness change will succeed after the host has initialized windowing.
Use WPF DPI scale information for conversion between physical work-area rectangles and
device-independent window dimensions. Do not depend on a WPF .NET Framework
configuration switch until it is verified with the supported PowerShell/.NET runtime.

**Rationale**: Microsoft documents that process DPI awareness is fixed early and
recommends declaring it in the process manifest. A PowerShell script does not own the
`pwsh.exe` manifest, and this research did not verify the awareness context shipped by
the target PowerShell host. WPF API/configuration guidance also differs across .NET
Framework and modern .NET.

**Alternatives considered**: Call a process-DPI API from the script unconditionally;
rejected because the host may already have set awareness and the call can fail or be
too late. Assume system-DPI scaling is adequate; rejected until mixed-DPI tests
establish that the 150%/200% requirements are met. If the host cannot meet them, a
separate manifest-owning host is a possible escalation, not a current commitment.

**Sources**: [High-DPI desktop development](https://learn.microsoft.com/windows/win32/hidpi/high-dpi-desktop-application-development-on-windows),
[DPI awareness declaration](https://learn.microsoft.com/windows/win32/hidpi/declaring-managed-apps-dpi-aware),
[process DPI-awareness API](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-setprocessdpiawarenesscontext),
[WPF VisualTreeHelper.GetDpi](https://learn.microsoft.com/dotnet/api/system.windows.media.visualtreehelper.getdpi),
[WM_DPICHANGED](https://learn.microsoft.com/windows/win32/hidpi/wm-dpichanged).

The PowerShell host's shipped DPI-awareness setting and the applicability of the
documented WPF .NET Framework configuration switch to the target .NET runtime remain
unverified. Validate these in a Windows STA prototype before selecting a deployment
or host strategy.

## Credential Storage

**Decision**: Retain the three existing credential backends behind one internal
`CredentialStore` boundary. Keep Windows Credential Manager as the default and
recommended backend. Preserve SecretManagement for users who already selected and
configured a vault, and preserve the current Windows DPAPI-protected CLIXML backend
as an explicit user choice. Never silently switch backends when a selected backend is
unavailable.

**Rationale**: The dashboard already implements Windows Credential Manager through
Win32 interop, optional SecretManagement, and a CLIXML map of `SecureString` API-key
values. Preserving these options avoids breaking saved user preferences or credentials.
Credential Manager remains the recommended default because it is OS-managed and
requires no installed PowerShell vault modules. The existing CLIXML approach is
appropriate for this Windows-only application when its payload remains limited to
secure-string values and non-secret lookup keys: Windows `Export-Clixml` protects
`SecureString`/credential values with DPAPI, but does not encrypt arbitrary object
fields and is not encrypted on non-Windows platforms.

Microsoft currently describes SecretManagement and SecretStore as feature complete
and no longer actively developed. Retain this backend as an optional compatibility
choice, but do not make new installations depend on it. If the selected module or
registered vault is missing, show a clear configuration error rather than returning
an empty value or silently changing storage backends.

**Alternatives considered**:

- Replacing all backends with Credential Manager alone: rejected for this release
  because it would break users with existing SecretManagement or CLIXML credentials.
- A custom `ProtectedData`-encrypted XML/JSON blob: not selected because the existing
  secure-string CLIXML backend already meets the user's fallback need without a new
  serialization/key-management layer. Reconsider only if the stored values exceed the
  Credential Manager limit and runtime/package behavior is separately verified.
- Plain XML, JSON, or configuration-file storage: rejected because encoding or file
  format alone does not provide at-rest protection.

**Migration and security constraints**: Preserve existing Credential Manager target
names (`CountdownDashboard_<service>`) and the CLIXML path/key format unless a
versioned migration is necessary. A migration must verify the new secure entry before
removing the old one. The current dashboard also contains a legacy path that reads
plaintext API keys from preferences and assigns stored keys to ordinary text controls;
Phase 0 must migrate those values without exposing them in controls and remove them
from preferences only after secure storage and read-back verification succeeds. If
the migration fails, report a safe actionable error and do not silently discard the
only copy. Use masked entry controls and a configured/not-configured indicator rather
than displaying saved keys. These backends protect against offline disclosure and
other Windows users, not malicious code running as the same user.

Keep credential metadata as an opaque reference. Do not log, export, cache, or include
secrets in exceptions. Minimize secret lifetime in memory. Prefer authentication
headers; if a provider requires a key in a query parameter, permit it only for that
provider and ensure diagnostics, exceptions, and request tracing never retain the
secret-bearing URI. On missing, corrupt, or inaccessible credentials, show a
configuration/re-entry state and stop retrying authentication failures. Do not erase
a corrupt credential until the user chooses to replace or remove it.

**Validation**: Test Credential Manager round-trip operations and target cleanup on
Windows; validate size limits, the current P/Invoke structure, Unicode handling, and
errors on the minimum supported `pwsh` host. Test the CLIXML map's secure-string
round-trip, malformed-file recovery, and Windows-only guard. Test SecretManagement
with a mock or throwaway registered vault and missing-module/vault cases. Add
fixtures for legacy plaintext preference migration and prove preferences are scrubbed
only after successful secure-store read-back. Use fake secrets and verify UI,
diagnostics, exceptions, URLs, and exports do not disclose them; never use production
API credentials in automated tests.

**Sources**: [CredWriteW](https://learn.microsoft.com/en-us/windows/win32/api/wincred/nf-wincred-credwritew),
[CREDENTIAL structure](https://learn.microsoft.com/en-us/windows/win32/api/wincred/ns-wincred-credentiala),
[Export-Clixml](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/export-clixml?view=powershell-7.5),
[DPAPI in .NET](https://learn.microsoft.com/en-us/dotnet/standard/security/how-to-use-data-protection),
[SecretManagement and SecretStore overview](https://learn.microsoft.com/en-us/powershell/utility-modules/secretmanagement/overview?view=ps-modules).

## Cross-Cutting Engineering Decisions

- Use Pester with a pinned runner version in CI; tests should mock HTTP, clock, and
  persistence boundaries, and use saved fixtures instead of API credentials.
- Keep WPF UI tests STA and Windows-only; keep domain logic and parsers runnable
  without WPF.
- Store absolute event instants and UTC observation timestamps; preserve source-local
  time zones for display and exchange schedules.
- Use Pearson correlation over aligned period returns as the default. Label fewer
  than 30 paired observations insufficient; show interval, count, gaps, and sources.
- Use FIFO for realized portfolio P/L, preserve fees when entered, reject sales beyond
  owned quantity in the initial long-only model, and do not represent results as tax
  advice.
- Treat provider quota, licensing, price, latency, correction policy, and SLA as
  versioned source-register fields. Unverified fields block release use, not planning.

## Unresolved Procurement Checks (Not Design Clarifications)

These are explicit release gates rather than user-scope ambiguities:

1. Obtain written display, caching, commercial-use, and redistribution decisions for
   the actual historical and calendar plans.
2. Confirm per-symbol quotas and supported instruments/intervals for each selected
   provider; perform a measured latency/missing-data pilot.
3. Verify SQLite package/native asset loading on every supported PowerShell version
   and Windows architecture before pinning the dependency.
4. Recheck chart/globe package releases and licenses, WebView2 runtime distribution,
   and third-party imagery terms before selecting a renderer.
5. Recalculate AI cost and retention at procurement; do not store credentials or
   private portfolio data in prompts by default.

## Research Provenance

Official or project-maintained provider and platform documentation was checked on
2026-11-13; workspace monitor/DPI and credential-storage references were checked on
2026-11-14. Some pricing/terms pages were blocked, dynamic, or incomplete; the
affected values are marked unverified and must be checked manually. No uptime
guarantee is inferred from API availability. The research is planning guidance, not
legal or financial advice.
