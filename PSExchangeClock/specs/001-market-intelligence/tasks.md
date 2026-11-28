# Tasks: Global Market Intelligence Release

**Input**: Design documents in `specs/001-market-intelligence/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`,
and `quickstart.md`.

**Tests**: Included because the specification and constitution require feature testing
guidance, offline/error-path checks, and responsiveness validation. Write story tests
before the corresponding implementation and verify they fail for the intended missing
behavior.

**Organization**: Tasks are grouped by the ten user stories in `spec.md`; every task
maps to a story label or to shared setup/foundation/polish work.

## Phase 1: Setup

**Purpose**: Establish repeatable local test commands and contributor guidance.

- [X] T001 [P] Create a Pester 5 test runner using `New-PesterConfiguration`, validate the installed major version, and run a selected test path in `Tests/Invoke-Tests.ps1`
- [X] T002 [P] Document Windows, PowerShell 7, STA UI-test, fixture, and no-live-API conventions in `Tests/README.md`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Establish the shared module, data, refresh, cache, credential-storage,
source-rights, logging, and test foundations. No user-story implementation starts
before this phase passes.

- [X] T003 [P] Add regression coverage for the exported functions `New-StockExchangeCountdownDashboard`, `Get-StockExchangeData`, and alias `Start-PSExchangeClock` in `Tests/Unit/ModuleCompatibility.Tests.ps1`
- [X] T004 [P] Test source status transitions, sanitized errors, and states `live`, `delayed`, `cached`, `partial`, and `unavailable` in `Tests/Unit/SourceStatus.Tests.ps1`
- [X] T005 Implement `SourceStatus` and `DataSource` records in `Private/Domain/SourceStatus.ps1`; record source identity, API/capability class, attribution, quota policy, terms-review status/date, approved display/cache/retention uses, and credential reference (never the secret); preserve status values `live`, `delayed`, `cached`, `partial`, and `unavailable`, last attempt/success, sanitized error category, retry time, and affected instruments/event types; a source without approved rights is not eligible for display or persistence
- [X] T006 [P] Test instrument identity, supported asset classes, currency/unit, proxy identity, and source references in `Tests/Unit/Instrument.Tests.ps1`
- [X] T007 Implement `Instrument` in `Private/Domain/Instrument.ps1` with these exact constraints: “`instrumentId`: Required; unique within normalized catalog”; “`symbol`: Required; retain provider symbol separately when it differs”; “`displayName`: Required; user-facing identity”; “`assetClass`: `forex`, `crypto`, `commodity`, `index`, `equity`, or supported extension”; “`quoteCurrency`: Required when meaningful; `unit` covers non-currency measures”; “`unit`: Required for non-currency quantities, such as troy ounce or index points”; “If proxy-backed, identify it and never label it as the underlying”; and “`sourceIds`: References eligible sources and their capabilities/rights”
- [X] T008 [P] Test observation timestamp, interval, OHLC, volume, adjustment, and freshness validation in `Tests/Unit/MarketObservation.Tests.ps1`
- [X] T009 Implement `MarketObservation` in `Private/Domain/MarketObservation.ps1` with these exact constraints: “Unique per source/instrument/time/interval/value revision”; “`instrumentId`, `sourceId`: Required”; “`observedAtUtc`: Source event/period timestamp; not retrieval time”; “`retrievedAtUtc`: When the application fetched the record”; “`interval`: Tick, minute/day period, or source-specific interval; must be explicit”; “At least one value; OHLC values satisfy high >= low and encompass open/close”; “Volume unit and interval must be known before comparisons”; “`currency`, `unit`: Preserve source meaning and display precision”; “`adjustmentBasis`: Required when adjusted price series are provided”; and “Freshness and proxy identity are explicit; a stale value retains its original timestamps”
- [X] T010 [P] Test provider capability declarations, normalized success/partial results, rights checks, cancellation, and distinct failure outcomes in `Tests/Integration/ProviderAdapter.Tests.ps1`
- [X] T011 Implement the common provider adapter boundary and normalized result validation in `Private/Providers/ProviderAdapter.ps1`, following `specs/001-market-intelligence/contracts/provider-adapters.md`
- [X] T012 [P] Test refresh deduplication, cancellation, throttling, timeout, and dispatcher isolation in `Tests/Integration/RefreshCoordinator.Tests.ps1`
- [X] T013 Implement the bounded worker/runspace refresh coordinator in `Private/Application/RefreshCoordinator.ps1`; workers return plain records and never access WPF controls
- [X] T014 [P] Test cache-key identity, expiry, bounds, stale fallback, and rights enforcement in `Tests/Integration/CacheStore.Tests.ps1`
- [X] T015 Implement the bounded cache envelope and persistence boundary in `Private/Persistence/CacheStore.ps1`, preserving source, fetched time, source timestamp, expiry, rights decision, payload version, and freshness
- [X] T016 [P] Test Credential Manager round-trip with a unique test target and teardown, the explicitly selected SecretManagement backend, and the existing CLIXML `SecureString` map including unavailable/corrupt-backend errors in `Tests/Integration/CredentialStore.Tests.ps1`
- [X] T017 [P] Test legacy plaintext preference migration and settings behavior; verify keys are not repopulated into visible text controls and preference fields are removed only after secure-store read-back succeeds in `Tests/Integration/CredentialMigration.Tests.ps1` and `Tests/UI/CredentialSettings.Tests.ps1`
- [X] T018 Implement `CredentialStore` in `Private/Application/CredentialStore.ps1` with `Get`, `Set`, and `Remove` operations; preserve Credential Manager target names, SecretManagement selection, and the CLIXML `SecureString` map/path; report selected-backend failures explicitly and never silently switch backends
- [X] T019 Integrate the credential store into settings and migrate legacy plaintext API keys in `Private/Presentation/CredentialSettings.ps1`, `Views/Settings.xaml`, and `Public/New-StockExchangeCountdownDashboard.ps1`; use masked entry controls and configured-state indicators, verify secure read-back before scrubbing preferences, preserve recovery on failure, and redact provider-required query keys from diagnostics
- [X] T020 [P] Test that diagnostics redact credentials, secret-bearing URLs, and portfolio values in `Tests/Unit/Diagnostics.Tests.ps1`
- [X] T021 Implement structured, sanitized diagnostics in `Private/Application/Diagnostics.ps1`; reject secret and transaction fields before writing records
- [X] T022 [P] Test source approval for display, cache, retention, commercial use, attribution, and redistribution in `Tests/Unit/SourceRights.Tests.ps1`
- [X] T023 Create the versioned source and rights register with only reviewed fields and unapproved-by-default status in `Data/data-source-register.json`
- [X] T024 Implement the source-policy decision helper in `Private/Domain/SourcePolicy.ps1`; unknown or denied rights must disable the affected display, persistence, export, and briefing use
- [X] T025 Load internal `Private/` modules without changing the existing public exports or alias in `PSExchangeClock.psm1`
- [X] T026 Add a fixture-backed 15-minute responsiveness test with five concurrent refreshes every 30 seconds, 100 normalized records per refresh, and two active map overlay layers with 100 markers each; assert p95 under 250 ms and no stall over one second in `Tests/Performance/RefreshResponsiveness.Tests.ps1`
- [X] T027 [P] Add Windows STA layout tests for 800×500, 1366×768, and 3440×1440 work areas and 150%/200% display scaling in `Tests/UI/ResponsiveLayout.Tests.ps1`; verify primary controls remain reachable and side panels collapse or move instead of clipping
- [X] T028 [P] Prototype monitor work-area discovery and the `pwsh.exe` DPI-awareness context before creating WPF windows; record coordinate-space, host compatibility, and fallback decisions in `Tests/Prototypes/WorkspaceDpiSpike.ps1` and `docs/decisions/dpi-awareness.md`
- [X] T029 Implement the shared responsive dashboard shell and document the existing visual system in `Views/DashboardShell.xaml`, `Private/Presentation/ResponsiveLayout.ps1`, and `docs/decisions/visual-system.md`; apply consistent spacing, colour palette, typography, and dark-mode-first defaults to every feature view, and reflow/collapse panels at 800×500 without shrinking or clipping controls

**Checkpoint**: Existing public commands remain compatible; a failed/slow source cannot
block the UI; cached data is never labelled live; source rights and errors are visible;
the credential backends and legacy-key migration are safe and tested; the responsive
shell and DPI host strategy are validated before feature views are added.

---

## Phase 3: User Story 1 - Review global market activity (Priority: P1) — MVP

**Goal**: Show exchange state and source-backed activity with local time, provenance,
freshness, region filtering, and a non-colour-only legend.

**Independent Test**: Use representative exchange/session/activity records and verify
market state, activity, source, and freshness without other new features.

### Tests for User Story 1

- [X] T030 [P] [US1] Add unit fixtures for exchange session states, local time, holidays, and daylight-saving transitions in `Tests/Unit/ExchangeSession.Tests.ps1`
- [X] T031 [P] [US1] Add a fixture-driven WPF smoke test for exchange selection, region filtering, status text, and failure display in `Tests/UI/MarketOverview.Tests.ps1`

### Implementation for User Story 1

- [X] T032 [US1] Implement `Exchange` and `ExchangeSession` in `Private/Domain/ExchangeSession.ps1`; preserve these rules: “Exchange has stable exchange ID, name, region, IANA time-zone ID, source, and supported instruments”; session state is `open`, `closed`, `pre-market`, `break`, `holiday`, or `unknown`; sessions have absolute open/close instants and local labels; “Intervals may cross midnight; daylight-saving transitions must resolve via the zone identifier, not fixed UTC offsets”
- [X] T033 [US1] Implement schedule, holiday, local-time, and daylight-saving evaluation using `Data/exchange-data.json` and `Data/holidays.json` in `Private/Application/ExchangeSessionService.ps1`
- [X] T034 [US1] Implement activity normalization in `Private/Domain/MarketActivity.ps1`; preserve source, value, unit, interval, and freshness, label derived proxies, and never describe activity as comparable liquidity without evidence
- [X] T035 [P] [US1] Create the accessible region-filter, exchange-tile, detail, and text/table fallback layout in `Views/MarketOverview.xaml`; use the shared responsive shell so every control remains reachable at 800×500
- [X] T036 [US1] Bind exchange sessions, activity, source status, local time, and non-colour state cues in `Private/Presentation/MarketOverview.ps1`
- [X] T037 [US1] Integrate the market overview with the existing dashboard while preserving countdown, map, preferences, and notification behavior in `Public/New-StockExchangeCountdownDashboard.ps1`

**Checkpoint**: A user can identify exchange state, activity, local time, source, and
freshness; source failure leaves the exchange identifiable and not falsely live.

---

## Phase 4: User Story 2 - Inspect historical market movement (Priority: P1)

**Goal**: Display supported forex, crypto, commodity, and index history with truthful
instrument/proxy identity, ranges, navigation, cached reuse, and source limitations.

**Independent Test**: Use known history for one instrument in each required asset class;
verify range selection, values, pan/zoom/inspection, gaps, and stale-data indicators.

### Tests for User Story 2

- [X] T038 [P] [US2] Test all common ranges, custom-range eligibility, gaps, cache reuse, source restrictions, and proxy identity in `Tests/Unit/HistoricalSeries.Tests.ps1`
- [X] T039 [P] [US2] Add a fixture-driven chart control test for timestamp inspection, zoom, pan, units, interval, and stale state in `Tests/UI/HistoricalChart.Tests.ps1`

### Implementation for User Story 2

- [X] T040 [US2] Compare OxyPlot.Wpf and ScottPlot.WPF in a one-series PowerShell/WPF spike and record compatibility, package version, license, high-DPI, pan/zoom, and load results in `Tests/Prototypes/ChartControlSpike.ps1` and `docs/decisions/chart-control.md`
- [X] T041 [US2] Implement approved historical provider adapters and instrument capability checks in `Private/Providers/MarketHistoryProvider.ps1`; do not issue display requests for sources without approved rights
  - Progress: Added fixture-tested direct ECB SDMX coverage discovery and bounded date-range CSV retrieval for directly published EUR-base daily FX pairs, with strict series/date/rate validation, cancellation checks, date-only provenance, and display/persistence rights enforcement. ECB reuse remains conditional on attribution and unchanged data/metadata. The Frankfurter adapter remains separately gated on Frankfurter service approval; no live requests were made.
- [X] T042 [US2] Implement range/interval selection, cache reuse, gap normalization, and source/proxy labeling in `Private/Application/HistoricalSeriesService.ps1`
- [X] T043 [P] [US2] Create the chart, instrument selector, range controls, and value-inspection layout in `Views/HistoricalChart.xaml`; adapt controls to the shared responsive shell at 800×500
- [X] T044 [US2] Implement the selected chart renderer behind a replaceable interface in `Private/Presentation/HistoricalChart.ps1`; verify representative series do not block dispatcher input
- [X] T045 [US2] Integrate chart selection and refresh into the dashboard in `Public/New-StockExchangeCountdownDashboard.ps1`; support 1 day, 1 week, 1 month, 3 months, 6 months, 1 year, 5 years, and custom range where available
  - Progress: Added the Historical Data tab with explicit Refresh/Cancel controls, asynchronous ECB acquisition through the shared runspace coordinator, custom UTC date pickers, visible source/freshness/errors, and cached delayed daily history. The approved ECB EUR/USD series is currently the only live instrument; fixture mode shows clearly synthetic data without provider requests.

**Source gate**: The direct ECB statistics endpoint is reviewed and approved for
display/persistence subject to attribution and unchanged data/metadata. Frankfurter's
hosted-service use and quota/SLA remain unreviewed and unapproved; its adapter must
remain blocked. The direct ECB adapter is fixture-tested, and no live requests were
made. Fixture data must remain clearly synthetic.

**Current capability**: The dashboard can display direct ECB EUR/USD daily history,
including approved-source attribution, date-only timestamps, gaps, cache state, and
range restrictions. Other asset classes remain unavailable until their source rights
and adapters are approved; see T117 for the full historical-chart release gate.

---

## Phase 5: User Story 3 - Prepare for economic releases (Priority: P1)

**Goal**: Display categorized upcoming/recent events with impact, filtering, local time,
revision state, and available actual/forecast/previous values.

**Independent Test**: Use events across multiple time zones; verify sorting, filtering,
severity, revisions, and both daylight-saving transition directions.

### Tests for User Story 3

- [ ] T046 [P] [US3] Test required event fields, category, impact, UTC instant, source, and revision-state validation in `Tests/Unit/EconomicEvent.Tests.ps1`
- [ ] T047 [P] [US3] Test country/currency, category, impact, date, and time-zone filters using revised/cancelled fixtures in `Tests/Integration/EconomicCalendar.Tests.ps1`

### Implementation for User Story 3

- [ ] T048 [US3] Implement `EconomicEvent` in `Private/Domain/EconomicEvent.ps1` with these exact rules: “Required and deduplicated with source identity”; “Source ID and source URL are required for provenance”; “Name required; country/currency may be absent but must not be inferred silently”; category and impact are normalized while retaining the original source classification; scheduled time is a UTC instant with source zone preserved; actual/forecast/previous values preserve units and source-provided values; revision state is `scheduled`, `revised`, `cancelled`, `released`, or `unknown`; and source update and retrieval times remain distinct
- [ ] T049 [US3] Implement fixture-verified adapters for an approved economic calendar and FRED release-date complement in `Private/Providers/EconomicCalendarProvider.ps1`; expose unavailable forecast/actual fields rather than inventing them
- [ ] T050 [US3] Implement event deduplication, revision handling, filtering, chronological ordering, and time-zone conversion in `Private/Application/EconomicCalendarService.ps1`
- [ ] T051 [P] [US3] Create the agenda/week view, date/country/category/impact filters, and time-zone selector in `Views/EconomicCalendar.xaml`; keep the filters and event details reachable through responsive reflow at 800×500
- [ ] T052 [US3] Bind event values, source links, local-time display, revision state, and cache status in `Private/Presentation/EconomicCalendar.ps1`
- [ ] T053 [US3] Integrate the calendar into the dashboard and preserve absolute event instants across display-zone changes in `Public/New-StockExchangeCountdownDashboard.ps1`

**Checkpoint**: Required supported event categories display correct local instants,
filters work, and revisions, missing values, and cached states are visible.

---

## Phase 6: User Story 4 - Track a personal portfolio locally (Priority: P1)

**Goal**: Persist user-entered holdings/transactions locally and show FIFO profit/loss,
base-currency valuation, allocation, and offline state.

**Independent Test**: Enter known buys, a partial sale, fees, and FX rates; verify
balances and P/L before and after restart and offline launch.

### Tests for User Story 4

- [ ] T054 [P] [US4] Test FIFO realized/unrealized P/L, fees, fractional quantities, invalid values, oversells, and currency conversion in `Tests/Unit/PortfolioCalculator.Tests.ps1`
- [ ] T055 [P] [US4] Test ledger migrations, transaction round-trip, recovery, backup/restore, and restart persistence with a temporary database in `Tests/Integration/PortfolioStore.Tests.ps1`

### Implementation for User Story 4

- [ ] T056 [US4] Prototype SQLite package/native asset loading on the minimum supported PowerShell runtime and Windows architecture; record the selected provider/version or a blocker in `Tests/Prototypes/SqliteRuntimeSpike.ps1` and `docs/decisions/sqlite-provider.md`
- [ ] T057 [US4] Implement `Portfolio`, `PortfolioTransaction`, and `PortfolioValuation` in `Private/Domain/PortfolioTransaction.ps1` with these exact constraints: portfolio stores ID, name, base currency, local-only setting, and creation/update times; each transaction contains ID, portfolio ID, and instrument ID; transaction side is `buy` or `sell`; transaction time, currency, positive quantity, positive unit price, and creation/update times are required; fees and fee currency are optional; source/note are retained; a sell cannot exceed available owned quantity; invalidating later sells must be rejected or require a dependent-transaction correction flow; a valuation records valuation time, instrument quantity, price observation ID, FX observation ID when needed, base currency, market value, realized/unrealized P/L, freshness, and calculation version; it must not be presented as live when either input is stale/unavailable
- [ ] T058 [US4] Implement SQLite schema creation, versioned migrations, parameterized CRUD, short transactions, and local recovery in `Private/Persistence/PortfolioStore.ps1`; never persist credentials or write transaction details to diagnostics
- [ ] T059 [US4] Implement FIFO lot consumption and fee-aware P/L in `Private/Domain/PortfolioCalculator.ps1`; preserve the exact rules “`CostLot` is derived from buys and sells using FIFO, not an independently editable source of truth”; “Realized P/L consumes oldest open lots first”; “Fees are included in cost/proceeds when entered and converted with a timestamped rate”; and “Rounding occurs at display precision, not while accumulating ledger quantity/value”
- [ ] T060 [US4] Implement base-currency valuation and freshness-aware price/FX conversion in `Private/Application/PortfolioService.ps1`; retain the observation IDs and timestamps used for each valuation
- [ ] T061 [P] [US4] Create holding summary, transaction editor, allocation/table alternative, and explicit backup/restore controls in `Views/Portfolio.xaml`; preserve access to all primary actions in the responsive 800×500 layout
- [ ] T062 [US4] Bind portfolio workflows and integrate local-only persistence into `Private/Presentation/PortfolioView.ps1` and `Public/New-StockExchangeCountdownDashboard.ps1`; do not add brokerage access or trade execution

**Checkpoint**: Known ledgers match to displayed currency precision; saved holdings
survive restart/offline use; stale price or FX data is never represented as current.

---

## Phase 7: User Story 5 - Configure market and event alerts (Priority: P2)

**Goal**: Create and manage price, movement, volume, session, news, and calendar rules
with deduplication, notifications, and an evaluation history.

**Independent Test**: Replay deterministic data for every rule type and verify
persistence, one notification per quiet period, and `notEvaluated` for unavailable data.

### Tests for User Story 5

- [ ] T063 [P] [US5] Test rule types, units, thresholds, active state, optional quiet period, and volume comparison baseline in `Tests/Unit/AlertRule.Tests.ps1`
- [ ] T064 [P] [US5] Test fired/suppressed/not-evaluated transitions, cooldown deduplication, and evaluation history in `Tests/Integration/AlertEvaluation.Tests.ps1`

### Implementation for User Story 5

- [ ] T065 [US5] Implement `AlertRule` and `AlertEvaluation` in `Private/Domain/AlertRule.ps1`; record rule ID/type, scope, operator, threshold/condition, enabled state, optional quiet interval, and created/updated times; support price, percent movement, volume spike, open/close, breaking news, and economic events; record volume comparison baseline, evaluation time/state, input observation/source IDs, observed value, source freshness, reason, and optional notification ID; use states `fired`, `suppressed`, and `notEvaluated`
- [ ] T066 [US5] Implement deterministic condition evaluation and quiet-period deduplication in `Private/Application/AlertService.ps1`; stale, missing, or rights-ineligible inputs must return `notEvaluated`
- [ ] T067 [US5] Implement alert rule/evaluation persistence and retention in `Private/Persistence/AlertStore.ps1` without recording secrets or full portfolio transaction details
- [ ] T068 [US5] Route fired evaluations through existing desktop notification behavior with source, observed value, and time in `Private/Presentation/AlertNotification.ps1`
- [ ] T069 [US5] Create rule configuration/history views and integrate alerts into the dashboard in `Views/AlertRules.xaml` and `Private/Presentation/AlertRules.ps1`; make rule actions and history reachable in the shared responsive layout

**Checkpoint**: Every supported fixture produces at most one alert per configured
quiet period; unavailable inputs appear as not evaluated, not as a no-match.

---

## Phase 8: User Story 6 - Compare market relationships (Priority: P2)

**Goal**: Compare suggested or custom pairs using aligned historical returns and
clearly disclosed sample/data limitations.

**Independent Test**: Use correlated, uncorrelated, gapped, stale, and insufficient
fixtures; verify coefficient, period, observation count, and limitations.

### Tests for User Story 6

- [ ] T070 [P] [US6] Test Pearson coefficients, aligned returns, missing intervals, and fewer-than-30 observations in `Tests/Unit/CorrelationCalculator.Tests.ps1`
- [ ] T071 [P] [US6] Test saved/custom pairs, selected periods, source labels, and insufficient-sample UI in `Tests/UI/CorrelationViewer.Tests.ps1`

### Implementation for User Story 6

- [ ] T072 [US6] Implement aligned-period return correlation in `Private/Domain/CorrelationCalculator.ps1`; use Pearson by default, display the interval/sample count, label fewer than 30 paired observations insufficient, and never imply causality
- [ ] T073 [US6] Implement supported standard pairs, custom pair validation, and historical observation alignment in `Private/Application/CorrelationService.ps1`
- [ ] T074 [US6] Persist user-defined pairs and display preferences in `Private/Persistence/CorrelationPairStore.ps1`; do not duplicate market history
- [ ] T075 [P] [US6] Create paired-series, period/interval, coefficient, sample-count, and gap-warning layout in `Views/CorrelationViewer.xaml`; use responsive reflow so controls and warnings remain reachable at 800×500
- [ ] T076 [US6] Bind correlation results and integrate saved/custom pair selection into `Private/Presentation/CorrelationViewer.ps1` and `Public/New-StockExchangeCountdownDashboard.ps1`

**Checkpoint**: The selected relationship measure, interval, sample count, source, gaps,
and insufficient-data warning are visible for standard and custom pairs.

---

## Phase 9: User Story 7 - Detach selected views (Priority: P2)

**Goal**: Detach and reattach the market overview, historical charts, economic
calendar, and portfolio views within one dashboard session; preserve view state and
placement, recover from missing monitors, and keep the main dashboard open when a
detached view closes.

**Independent Test**: Detach and reattach each of the four supported views; verify
selection and filters are preserved, no second dashboard instance starts, equivalent
provider/instrument requests are shared per refresh cycle, saved layouts recover with
and without the original monitor, and closing a detached view leaves the main window
open and not minimized.

### Tests for User Story 7

- [ ] T077 [P] [US7] Test workspace/view placement validation, the supported market-overview, historical-chart, economic-calendar, and portfolio view identities, attachment state, and schema-version fallback in `Tests/Unit/WorkspaceLayout.Tests.ps1`; assert “A layout schema change must be versioned and migrated or replaced by the safe default layout; invalid placement data must never leave a window unreachable”
- [ ] T078 [P] [US7] Add Windows STA workflow tests for detaching and reattaching each supported view, preserving per-view selection and filters, one dashboard process, 100-cycle refresh deduplication, saved-display loss, visible-area recovery, and closing a detached view without minimizing the main window in `Tests/UI/WorkspaceWindows.Tests.ps1`

### Implementation for User Story 7

- [ ] T079 [US7] Implement `WorkspaceLayout` and `ViewPlacement` in `Private/Domain/WorkspaceLayout.ps1`; preserve the exact rules “It contains the main-window placement and one `ViewPlacement` per supported detachable view”; “Initially, these are the market overview, historical charts, economic calendar, and portfolio views; other views remain in the main window”; “It must not contain provider credentials, market records, or portfolio transactions”; and “invalid placement data must never leave a window unreachable”
- [ ] T080 [US7] Implement versioned JSON persistence, migration, and validation in `Private/Persistence/WorkspaceLayoutStore.ps1`; persist stable IDs only for the market overview, historical charts, economic calendar, and portfolio views, plus attached/detached state, bounds, coordinate-space identifier, monitor identity, DPI, monitor/work-area geometry, and permitted selection/filter state; keep workspace data separate from portfolio records and cache
- [ ] T081 [P] [US7] Implement current-monitor/work-area validation, DPI-aware coordinate conversion, and visible-area clamping in `Private/Presentation/MonitorPlacement.ps1`; follow the approved `docs/decisions/dpi-awareness.md` outcome and never reuse monitor handles after display topology changes
- [ ] T082 [US7] Implement the single-session workspace controller in `Private/Application/Workspace.ps1`; coordinate attach/detach lifecycle and shared view state without launching another dashboard instance
- [ ] T083 [P] [US7] Create accessible detach/reattach controls and the detached-view host for the market overview, historical charts, economic calendar, and portfolio in `Views/DetachedView.xaml`; preserve keyboard navigation, focus, selection, and filters
- [ ] T084 [US7] Integrate workspace persistence and the four supported views, monitor recovery, shared refresh ownership, and detached-window close behavior into `Public/New-StockExchangeCountdownDashboard.ps1`; closing a detached view must not close or minimize the main dashboard

**Checkpoint**: Supported views detach and reattach without starting a second
dashboard session; layout restores safely, identical requests are shared, and closing
a detached view leaves the main dashboard open.

---

## Phase 10: User Story 8 - Explore exchanges on a globe (Priority: P3)

**Goal**: Add a 3D exchange/time-zone/daylight view only if its prototype passes; retain
the 2D map as a complete fallback.

**Independent Test**: Exercise rotation, exchange selection, reduced motion, and
fallback on supported and constrained display configurations.

### Tests for User Story 8

- [ ] T085 [P] [US8] Test keyboard exchange selection, reduced-motion behavior, and equivalent 2D fallback details in `Tests/UI/GlobeFallback.Tests.ps1`

### Implementation for User Story 8

- [ ] T086 [US8] Prototype native WPF/HelixToolkit and WebView2/Cesium options; record package/runtime, imagery terms, hardware, startup, marker-load, and fallback results in `Tests/Prototypes/GlobeSpike.ps1` and `docs/decisions/globe-renderer.md`
- [ ] T087 [US8] Implement the selected renderer only if the documented license/runtime/performance gates pass; otherwise record the no-go and retain the map in `Private/Presentation/GlobeRenderer.ps1`
- [ ] T088 [P] [US8] Create globe controls with visible rotation/reduced-motion options and keyboard-accessible selection in `Views/MarketGlobe.xaml`; preserve the responsive 2D fallback when 3D is unavailable
- [ ] T089 [US8] Bind exchange sessions, time zones, daylight boundary, and selected exchange details into the globe/fallback view in `Private/Presentation/MarketGlobeView.ps1`
- [ ] T090 [US8] Integrate the globe behind a feature availability check while preserving equivalent 2D map access in `Public/New-StockExchangeCountdownDashboard.ps1`

**Checkpoint**: Unsupported hardware, unavailable WebView2, reduced motion, or a failed
license/performance gate cannot remove exchange status access.

---

## Phase 11: User Story 9 - Understand world-event context (Priority: P3)

**Goal**: Show approved world-event layers with provenance, location precision, severity,
confidence, and a separate non-causal relevance estimate.

**Independent Test**: Use missing-coordinate, conflicting-update, and one-source-failure
fixtures; verify unaffected layers remain usable and estimates are qualified.

### Tests for User Story 9

- [ ] T091 [P] [US9] Test world-event source, time, category, severity, location precision, confidence, and conflicting updates in `Tests/Unit/WorldEvent.Tests.ps1`
- [ ] T092 [P] [US9] Test relevance uncertainty, rationale, and rejection of causal/advice wording in `Tests/Unit/MarketRelevance.Tests.ps1`

### Implementation for User Story 9

- [ ] T093 [US9] Implement `WorldEvent` and `MarketRelevanceEstimate` in `Private/Domain/WorldEvent.ps1`; preserve source ID, category, event/update/retrieval times, coordinates/precision, source severity, confidence where supplied, attribution, update state, affected market, score, method/version, rationale, uncertainty, evidence IDs, and generated time
- [ ] T094 [US9] Implement adapters only for sources with approved rights in `Private/Providers/WorldEventProvider.ps1`; retain attribution, source updates, and location precision, and keep one failed adapter from suppressing other layers
- [ ] T095 [US9] Define and review a versioned, non-causal market-relevance method with evidence and uncertainty criteria in `docs/decisions/market-impact-method.md`; do not enable estimates until the method has an approved validation set
- [ ] T096 [US9] Implement the approved method as a separately versioned service in `Private/Application/MarketImpactService.ps1`; when no method is approved, show source events without an impact score
- [ ] T097 [US9] Add selectable event layers and keyboard-reachable source/detail panels to the existing 2D map in `Private/Presentation/WorldEventLayer.ps1`; keep event controls reachable in the shared responsive layout

**Checkpoint**: Source events remain distinct from estimates; one source failure does
not hide other layers; every estimate is attributed, uncertain, and non-causal.

---

## Phase 12: User Story 10 - Read an attributed market briefing (Priority: P3)

**Goal**: Produce opt-in, source-linked briefings with visible input scope, privacy
controls, missing-data disclosure, and bounded cost.

**Independent Test**: Use fixed attributed market/news/calendar inputs; verify links,
missing-data disclosure, separate portfolio consent, and spending limits.

### Tests for User Story 10

- [ ] T098 [P] [US10] Test consent gating, default portfolio exclusion, provider failure, and cost-limit rejection in `Tests/Unit/BriefingPrivacy.Tests.ps1`
- [ ] T099 [P] [US10] Test evidence linking, stale/conflicting inputs, report types, and invalid claim rejection in `Tests/Integration/BriefingService.Tests.ps1`

### Implementation for User Story 10

- [ ] T100 [US10] Implement `Briefing` and `BriefingEvidence` in `Private/Domain/Briefing.ps1`; record report type, period, input categories, generation time, provider/model, estimated/actual usage and cost, consent, validation status, retention expiry, claim/evidence IDs, source IDs/URLs/timestamps, and freshness
- [ ] T101 [US10] Select a provider only after documenting data-processing terms, retention, current prices, cost controls, and portfolio exclusion in `docs/decisions/ai-provider.md`
- [ ] T102 [US10] Implement a provider-neutral briefing adapter that accepts normalized evidence and returns report sections, evidence links, usage/cost, generation time, and warnings in `Private/Providers/BriefingProvider.ps1`
- [ ] T103 [US10] Implement report input aggregation, consent/cost checks, evidence validation, redaction, and retention in `Private/Application/BriefingService.ps1`; do not submit portfolio data without separate consent
- [ ] T104 [US10] Create and integrate the briefing scope/consent/cost preview and attributed report panel in `Views/BriefingPanel.xaml` and `Private/Presentation/BriefingPanel.ps1`; make consent and cost controls reachable in the responsive layout

**Checkpoint**: No report is sent without opt-in; costs are bounded; factual claims
link to supplied evidence; portfolio information is absent by default.

---

## Phase 13: Polish & Cross-Cutting Concerns

**Purpose**: Validate the complete release against the constitution, performance
budgets, accessibility, provider rights, and operator documentation.

- [ ] T105 [P] Update module help with supported features, data freshness, offline behavior, credential safety, and source limitations in `en-US/about_PSExchangeClock.help.txt`
- [ ] T106 [P] Document source owners, approved uses, attribution, plan/quota, review date, retention, and release status in `docs/source-rights-register.md`
- [ ] T107 [P] Add keyboard, tooltip, scalable-text, high-contrast, non-colour status, consistent spacing/palette/typography, and dark-mode-first checks across all release views in `Tests/UI/Accessibility.Tests.ps1`
- [ ] T108 Re-run the SC-001 15-minute profile with five concurrent 100-record refreshes every 30 seconds and two 100-marker map overlay layers; assert p95 under 250 ms with no stall over one second in `Tests/Performance/RefreshResponsiveness.Tests.ps1`
- [ ] T109 Run and correct all implementation scenarios in `quickstart.md`; record pass/fail evidence and environment in `Tests/Quickstart.Tests.ps1`
- [ ] T110 [P] Expand responsive layout regression coverage to the primary workflow for each of the ten in-scope user stories at 800×500, 1366×768, and 3440×1440 work areas and at 100%, 150%, and 200% scaling; include unavailable/fallback states for gated features and verify SC-011 and SC-012 in `Tests/UI/ResponsiveLayout.Tests.ps1`
- [ ] T111 Conduct a structured usability study with a minimum of 20 participants, each attempting all four P1 workflows; record standardized conditions, cohort, per-task results, and participant-level pass/fail evidence for SC-008's 90% all-four-workflow success threshold and SC-010's equivalent exchange information in the globe fallback in `Tests/Usability/SC-008-SC-010-Study.md`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No source dependencies; T001 and T002 can run in parallel.
- **Foundational (Phase 2)**: Depends on Setup; blocks all user stories. Data models,
  credential storage and migration, provider/refresh boundaries, and source-rights
  handling must exist before story-specific views are integrated.
- **User stories (Phases 3–12)**: Depend on the completed foundation and its source
  rights, caching, and worker guarantees.
- **Polish (Phase 13)**: Depends on all stories selected for the release; the full
  ten-story release requires all story checkpoints and procurement gates to pass.

### User Story Dependencies

- **US1 (P1)**: Foundation only; MVP story.
- **US2 (P1)**: Foundation plus a chart package spike and at least one approved
  historical source per displayed instrument.
- **US3 (P1)**: Foundation plus an approved calendar source; FRED alone is not a
  consensus calendar substitute.
- **US4 (P1)**: Foundation plus SQLite runtime/package approval and supported
  price/FX sources.
- **US5 (P2)**: Foundation and the session, price/volume, calendar, and news inputs
  needed by each configured alert type; may be implemented by rule category.
- **US6 (P2)**: Foundation and US2's normalized historical observations.
- **US7 (P2)**: Foundation, US1's market overview, US2's charts, US3's calendar,
  US4's portfolio, and the responsive baseline; the `pwsh.exe` DPI-awareness
  prototype must pass before detached-window integration.
- **US8 (P3)**: Foundation and US1's exchange/session data; 3D is conditional on
  renderer, runtime, hardware, and imagery-rights gates. 2D fallback is independent.
- **US9 (P3)**: Foundation and individually approved event sources; does not depend
  on the 3D globe.
- **US10 (P3)**: Foundation, historical/calendar/news inputs from US2/US3 or existing
  verified feeds, and an approved model/privacy/cost decision.

### Dependency Graph

```text
Setup -> Foundation -> US1
                    -> US2 -> US6
                    -> US3 -> US5
                    -> US4
       US1 ----------------> US5
       US1 + US2 + US3 + US4 -> US7
       US1 ----------------> US8
       Foundation + rights -> US9
       US2 + US3 + news ----> US10
All selected stories -> Polish/release validation
```

### Parallel Opportunities

- **US1**: T030 and T031 test files can be authored in parallel; T035's XAML can be
  built independently after the view contract is agreed.
- **US2**: T038 and T039 fixture suites can be authored in parallel; implementation
  waits for T040's chart-control decision.
- **US3**: T046 and T047 tests can be authored in parallel; provider parsing and XAML
  can proceed independently after the event contract is fixed.
- **US4**: T054 and T055 can be authored in parallel; calculator and persistence
  implementation can proceed separately after T056 approves the SQLite runtime.
- **US5**: T063 and T064 can be authored in parallel; the evaluator and persistence
  work can be separated after the rule model is fixed.
- **US6**: T070 and T071 can be authored in parallel; the pair store is separate from
  the pure correlation calculation.
- **US7**: T077 and T078 tests can be authored in parallel; after the DPI prototype,
  T081 monitor recovery and T083 detached-view XAML are independent of persistence.
- **US8**: The fallback test can be prepared while T086 evaluates the renderer; do not
  begin a 3D implementation until that decision passes.
- **US9**: T091 and T092 can be authored in parallel; provider adapters and the
  relevance-method review are separate workstreams.
- **US10**: T098 and T099 can be authored in parallel; provider selection in T101 is a
  gate before any live external generation.
- **Foundation**: T016 and T017 tests can be authored in parallel; T018 implements
  the backend boundary, followed by T019 settings and migration integration.
- Across stories, US1–US4 can proceed in parallel after Phase 2 when staffing permits.
  US5/US6/US8/US9/US10 must respect the story dependencies above.

## Parallel Execution Examples

```text
US1: T030 + T031
US2: T038 + T039
US3: T046 + T047
US4: T054 + T055
US5: T063 + T064
US6: T070 + T071
US7: T077 + T078; T081 + T083 after the DPI spike
US8: T085 alongside T086 (fallback behavior remains the acceptance baseline)
US9: T091 + T092
US10: T098 + T099
```

## Implementation Strategy

### MVP First — User Story 1 Only

1. Complete Setup and the blocking reliability foundation.
2. Implement US1's exchange activity overview.
3. Validate US1 independently at the responsive 800×500 minimum with fixtures and
   confirm Phase 0's responsiveness and stale-data gates.
4. Demo the overview without requiring chart, calendar, portfolio, or AI providers.

### Incremental Delivery

1. Release the reliability foundation and US1 as the first usable increment.
2. Add US2, US3, and US4 independently after source/package approval; validate each
   against its own fixtures and user criteria.
3. Add US5 and US6 only after their source/input dependencies are complete.
4. Add US7 after US1–US4 and the responsive/DPI foundation; detach only the market
   overview, historical charts, economic calendar, and portfolio, within the same
   dashboard session.
5. Prototype US8–US10 separately; omit any feature whose licensing, privacy, hardware,
   or cost gate fails.
6. Run Phase 13 checks for the exact story set approved for release.

## Notes

- `[P]` means different files and no dependency on an incomplete task.
- `[US#]` maps a task to the corresponding user story in `spec.md`.
- Every task names its target file; model tasks quote field constraints from
  `data-model.md`.
- Test tasks are listed before their story implementation and should fail for the
  expected missing behavior until the implementation lands.
- Provider, runtime, licensing, or methodology uncertainty is a release gate; never
  silently substitute an unreviewed source or success-shaped fallback.

## Phase 14: Convergence

**Purpose**: Close verified gaps between the current implementation and the release
requirements, architecture decisions, and constitution.

- [X] T112 CRITICAL: Move every market/news provider request out of WPF dispatcher callbacks and rendering; integrate the bounded refresh coordinator with cancellation, deduplication, and visible failure/stale status, and test that slow or failed requests never block countdown interaction per Constitution I, FR-001–FR-005, plan: refresh lifecycle (contradicts)
  - Complete: Stock quotes, financial news, FX, crypto, indices, commodities, selected live map layers, and missing NASA imagery now use bounded background workers with captured completion callbacks and shutdown cleanup. Regressions cover dispatcher countdown updates under 250 ms while feeds and imagery wait, deduplication, cached timestamps, independent and partial source failures, asynchronous cancellation, obsolete-result rejection, empty successful feeds, shared market pacing, atomic validated image downloads, and rendered freshness/unknown-time indicators. Failed volcano feeds no longer invent static alerts. Unit/integration/UI fixture validation: 112 passed, zero failed or unrun. Live-source approval (T114) and the full SC-001 rendering/concurrency profile (T115) remain separate release gates.
- [ ] T113 CRITICAL: Add meaningful tooltips and accessible names to every included dashboard control, verify keyboard access, scalable text, and high contrast, and add accessibility regression coverage per Constitution IV, FR-009, T107 (contradicts)
  - Progress: Added a reusable accessibility boundary with explicit names/help for named main-window and credential controls, dynamic currency selectors, stock watchlist actions, and news filters. The overlay popup now takes focus, cycles Tab, and closes with Escape while returning focus. News articles, exchange map markers/clusters, countdown cards, and exchange websites use native keyboard-operable buttons. Focus outlines preserve existing status-color targets and rich tooltips. Cluster expansion focuses its first member and retains a center collapse control; redraws restore focus or use the map-reset fallback. Exchange details focus Close and support Escape with focus return. Automatic globe rotation pauses during map keyboard interaction. Shared HTTP/HTTPS link handling reports sanitized inline errors. Nineteen focused STA accessibility regressions (including dashboard-local command capture in a real module) and the full 131-test unit/integration/UI fixture suite pass. T113/T107 remain incomplete pending the remaining keyboard workflow audit, scalable-text layout, and release-wide high-contrast checks.
  - Contrast increment: Replaced low-contrast secondary text in the main shell, news/market panels, stock details, countdown cards, and exchange details with the existing muted foreground; brightened closed, pre-market, holiday, and imminent-close session colours without changing their state meanings. Seven new fixture cases measure the unrounded 4.5:1 threshold for all session colours on standard surfaces, actual card labels/hours, inherited exit/timestamp backgrounds, and rendered FX/crypto/index/commodity source footers. All 26 targeted accessibility/keyboard cases and the full 138-test unit/integration/UI fixture suite pass. T113/T107 remain open for scalable text, remaining workflows/views, Windows high-contrast mode, and imagery-overlay contrast.
  - Rendered table increment: Added reusable dark DataGrid row/header/cell styles and applied them to Market Overview without replacing native templates. New shown-window regressions exposed default white rows and selected-cell text contrast of 4.498861:1; the styled table now passes unrounded 4.5:1 for row/header and focused/unfocused selected-cell text, plus 3:1 for its keyboard-focus border. Wrapped text and automatic row heights preserve enlarged 18-DIP overview text with a visible legend at 800×500. All 151 unit/integration/UI tests pass, with zero failed or unrun. T113 remains open for remaining views/workflows, system text scaling, Windows high-contrast mode, and imagery-overlay contrast.
- [ ] T114 Enforce the fail-closed source-rights registry at every existing and new provider display, cache, retention, export, and briefing boundary; keep unreviewed sources disabled and test the dashboard integration per FR-007, plan: source-rights decision, T024 (contradicts)
  - Progress: Cache writes/reads now require both cache and retention approval. Dashboard market, news, stock, and live-map refreshes clear cached values and refuse requests when display/cache/retention rights are missing; briefing use also requires commercial-use approval. T114 remains open for the full boundary audit and remaining policy integration/verification.
- [X] T115 Replace the simulated-only responsiveness profile with a reproducible SC-001 workload that measures actual interaction latency and stalls while concurrent fixture refreshes and overlay rendering run per SC-001, T026 (partial)
  - Complete: Replaced the simulated clock with a shown WPF fixture, independently queued native exchange activations measured through the next rendered frame, production overlay/detail rendering, and five concurrent normalized-data workers on real 30-second cycles. Added regressions for actual worker overlap, explicit fixture failure, and dispatcher queue delay. Failed-worker teardown now disposes every invocation and the coordinator pool before surfacing aggregate errors. All 142 unit/integration/UI fixtures pass, with zero failed or unrun tests.
  - SC-001 evidence recorded 2026-11-15T06:20:46Z on Windows, PowerShell 7.7.0 / WPF 11.0.0.0: 900,049.9154 ms elapsed; 30 cycles; 150 completed requests; 15,000 normalized records; five overlapping workers; 100 markers per layer; 1,800 overlay redraws; 44,676 rendered frames; 4,493 completed interactions. Queue-to-render p95 was 44.249 ms, maximum 466.2201 ms, and maximum completion-heartbeat gap 615.4226 ms. The real performance test passed and verified window/coordinator cleanup. T108 remains the release-wide rerun after the remaining release features are implemented; this focused gate does not certify all workflows or host/DPI configurations.
- [ ] T116 Complete and test the P1 exchange activity overview, including session/holiday/DST states, source-backed activity and attribution, freshness/failure states, region filtering, and keyboard-accessible detail per US1/AC1–AC3, FR-003–FR-005, FR-016–FR-019 (partial)
  - Selection/provenance increment: Refreshes retain a valid region, selected exchange by stable ID, current grid column, and realized keyboard cell focus; arrow-key navigation continues after reordered rows arrive. Details update the selected session state/local time and activity value, unit, interval, freshness, proxy identity, original observation time, and original retrieval time. Missing exchanges clear stale details; disappearing regions recover to All regions. Activity counts no longer claim unavailable records are available. Six new cases cover continuity, disappearance/failure, native focus/navigation, cached provenance, and unavailable/missing activity. The full 148-test unit/integration/UI suite passed on rerun after one unrelated map request-start timing check exceeded 250 ms on the first run; that map suite also passed separately without changing its threshold. T116 remains open for approved-source acquisition/attribution, scale legend, and full dashboard integration; no provider has been enabled.
  - Legend increment: Added a visible, accessible text legend for all six session states and separate activity interpretation. It explicitly says there is no shared heat scale and warns against comparing liquidity across different units, intervals, sources, or proxies. T116 still requires approved-source activity acquisition/attribution and full dashboard integration; no new feed or synthetic activity scale is enabled.
- [ ] T117 Implement and test historical charts across the required asset classes, ranges, proxy identity, gaps, cache reuse, source restrictions, and responsive interactions per US2/AC1–AC3, FR-010–FR-015 (missing)
- [ ] T118 Implement and test the economic-event model, approved-source adapters, filters, time-zone conversion, revisions, missing values, and responsive calendar per US3/AC1–AC3, FR-020–FR-024 (missing)
- [ ] T119 Prototype and select a supported SQLite provider, then implement and test the local portfolio ledger, FIFO valuation, offline freshness, export, and recovery without brokerage access per US4/AC1–AC3, FR-025–FR-029, plan: portfolio persistence (missing)
- [ ] T120 Implement and test the versioned workspace store and single-session detach/reattach lifecycle for the four supported views, including shared refresh ownership, monitor-loss recovery, preserved view state, and independent close behavior per US7/AC1–AC4, FR-050–FR-053, SC-013–SC-015 (missing)
- [ ] T121 Verify actual arranged WPF layouts and primary workflows for each in-scope story at 800×500, 1366×768, and 3440×1440, with unavailable/fallback states and the established visual system per FR-048–FR-049, FR-055, SC-011, SC-016, T027, T029, T110 (partial)
- [ ] T122 Resolve the supported-host DPI strategy and validate actual control visibility and keyboard access at 150% and 200% scaling on real displays; keep any DPI-unaware-host fallback explicit and safe per FR-054, SC-012, plan: mixed-DPI compatibility, T028 (partial)
- [ ] T123 Conduct and record the specified usability study after the exchange, chart, calendar, and portfolio workflows are available; report cohort, standardized conditions, per-task outcomes, and participant-level all-four-workflow pass/fail for SC-008 and the equivalent-information fallback in SC-010 per SC-008, SC-010, T111 (missing)
- [ ] T124 Implement and test alert rule configuration, persistence, deterministic evaluation, quiet-period deduplication, notification details, and not-evaluated outcomes for unavailable inputs per US5/AC1–AC3, FR-030–FR-033 (missing)
- [ ] T125 Implement and test supported/custom market pairs, aligned-period returns, correlation limits, persisted selections, and disclosure of sample size, source, stale data, and gaps per US6/AC1–AC3, FR-034–FR-037 (missing)
- [ ] T126 Record the globe renderer's compatibility/rights/performance go-or-no-go decision and verify keyboard selection, reduced-motion behavior, and equivalent access through the 2D fallback per US8/AC1–AC3, FR-038–FR-039, SC-010, T085–T090 (partial)
- [ ] T127 Implement rights-approved world-event layers and separately qualified market-relevance estimates, or document a no-go that leaves unapproved layers disabled; test attribution, precision, confidence, uncertainty, and independent source failure per US9/AC1–AC3, FR-040–FR-042 (missing)
- [ ] T128 Implement the opt-in briefing workflow behind approved data-processing and cost gates, including scope preview, separate portfolio consent, cost limits, evidence links, missing-data disclosure, and a clear disabled state when no provider is approved per US10/AC1–AC3, FR-043–FR-047 (missing)
- [ ] T129 Add module help for supported capabilities, freshness, offline behavior, credential safety, and source limitations per plan: documentation, T105 (missing)
- [ ] T130 Complete the source-rights documentation with source owners, approved uses, attribution, plan/quota, review date, retention, and release status; keep unreviewed terms clearly gated per FR-007, plan: source-rights decision, T106 (missing)
- [ ] T131 Execute and record the quickstart implementation scenarios, correcting integration failures and preserving fixture-only/no-live-credential test behavior per plan: verification, quickstart.md, T109 (missing)

## Phase 15: Convergence

**Purpose**: Resolve additional gaps confirmed by dashboard testing after Phase 14.

- [X] T132 Fix module-private `Set-MarketOverviewData` lookup from the dashboard refresh callback and add an STA integration regression proving the callback renders the market overview status without a command-resolution error per US1/AC1–AC3, FR-003, FR-016–FR-019 (partial)
- [X] T133 Verify and fix solar/daylight-boundary refresh while the globe remains stationary; add deterministic regression coverage proving it advances without manual rotation per US8/AC1, FR-038 (partial)
