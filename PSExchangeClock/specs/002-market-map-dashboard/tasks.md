# Tasks: Sustainable Global Market and Infrastructure Dashboard

**Input**: Design documents from `specs/002-market-map-dashboard/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`

**Tests**: The specification includes independent test criteria and measurable
acceptance scenarios, so focused Pester and usability validation tasks are included.
Keep automated tests fixture-based; do not require live providers or production
credentials.

**Organization**: Tasks are grouped by user story. All four stories are P1; US1 is
the first independently deliverable increment.

## Phase 1: Setup

**Purpose**: Retain the existing PowerShell module, source policy, provider/refresh
architecture, and Pester 5 test harness. No project initialization or new runtime
dependency is required.

## Phase 2: Foundational

**Purpose**: Keep source-rights decisions explicit and consistent before enabling
data in any user story.

- [X] T001 Review source provenance for `Data/exchange-data.json`, `Data/overlays/tz-boundaries.json`, and the initial market/news feeds; update evidence-backed attribution, reuse terms, quotas or update expectations, and separate display/cache/retention/redistribution approvals in `Data/data-source-register.json`. Use only the terms states “unreviewed”, “reviewed”, or “restricted”; replace unsupported provenance where needed, keep unverifiable uses denied, and add focused validation in `Tests/Unit/SourceRights.Tests.ps1`.

**Checkpoint**: Source eligibility is documented; unresolved sources remain unavailable
rather than bypassing `Private/Domain/SourcePolicy.ps1`.

---

## Phase 3: User Story 1 - Check global market activity (Priority: P1)

**Goal**: Preserve all currently supported exchanges and show accurate local state and
the next expected opening or closing without overstating schedule or holiday coverage.

**Independent Test**: With deterministic exchange and holiday fixtures, verify open,
closed, holiday, weekend, and daylight-saving cases; confirm local next-open/close
times and clear uncertainty when schedule data is not approved or verified.

### Tests for User Story 1

- [X] T002 [P] [US1] Extend `Tests/Unit/ExchangeSession.Tests.ps1` to verify every existing exchange identifier remains present and unique, and to cover next-boundary behavior across open, closed, holiday, weekend, and DST cases; preserve the data-model constraint “Required and unique; retain existing identifiers.”

### Implementation for User Story 1

- [X] T003 [US1] Update `Private/Application/ExchangeSessionService.ps1`, `Private/Domain/ExchangeSession.ps1`, `Private/Application/MarketOverviewService.ps1`, `Data/holidays.json`, and `Data/data-source-register.json` to calculate the next actual session boundary across weekends and verified holidays; represent missing or unverified holiday coverage as unknown instead of assuming the exchange is open. Preserve the constraints “Required and resolvable on the supported platform” for `timeZoneId`, “Valid local times; preserve existing break times where present,” and session states “open”, “closed”, “pre-market”, “break”, “holiday”, or “unknown”.
- [X] T004 [US1] Render the next expected local open or close and schedule uncertainty in `Views/MarketOverview.xaml` and `Private/Presentation/MarketOverview.ps1`; cover the displayed state and time in `Tests/UI/MarketOverview.Tests.ps1`.

**Checkpoint**: Supported exchanges remain listed and their displayed state, next
boundary, and uncertainty can be validated independently.

---

## Phase 4: User Story 2 - Review market information (Priority: P1)

**Goal**: Keep available index, forex, cryptocurrency, commodity, and news information
useful and accurately labelled while relying only on approved source uses.

**Independent Test**: With mocked successful and failed providers, verify each market
category and news feed identifies its source and freshness, labels reference rates and
proxies accurately, and shows an explicit unavailable state when no eligible source is
available.

### Tests for User Story 2

- [X] T005 [P] [US2] Extend `Tests/UI/MarketRefresh.Tests.ps1` to prove an approved FX provider remains usable when an alternate provider is unreviewed, and that no unapproved provider is called.

### Implementation for User Story 2

- [X] T006 [US2] Update `Private/Application/DashboardMarketRefresh.ps1` and `Public/New-StockExchangeCountdownDashboard.ps1` so each category checks the rights of the provider actually selected, permits an eligible fallback without requiring approval for an unused alternative, and keeps independent category refreshes isolated. Preserve the data-model constraint “Proxy identity must be explicit; never label a proxy as its underlying.”
- [X] T007 [P] [US2] Keep only news feeds suitable for headline-and-link display in `Data/market-news-feeds.json` and `Data/data-source-register.json`; preserve each publisher destination and expose source, publication/retrieval time, and unavailable status through `Public/New-StockExchangeCountdownDashboard.ps1`, with regression coverage in `Tests/UI/NewsRefresh.Tests.ps1`. Follow the data-model constraints “Required for display; link must retain publisher destination” and “publication time may be unknown.”

**Checkpoint**: Each supported category and news feed works with eligible data or
clearly reports why it is unavailable; no paid source is required.

---

## Phase 5: User Story 3 - Explore markets and geography on the map (Priority: P1)

**Goal**: Add independently selectable exchange-location and financial-centre layers
to the existing map and make the time-zone layer's provenance and limitations clear.

**Independent Test**: In fixture mode, independently show and hide exchange locations,
financial centres, and time zones; verify source/coverage information and confirm an
unapproved layer is unavailable without blocking other layers.

### Tests for User Story 3

- [X] T008 [P] [US3] Add `Tests/UI/MarketMap.Tests.ps1` fixture cases for independent initial-layer toggles, valid exchange and financial-centre markers, attribution, and denied time-zone data; use synthetic sources only and assert “Visibility of one layer does not control unrelated layers.”

### Implementation for User Story 3

- [X] T009 [P] [US3] Create `Data/overlays/financial-centres.json` as a small curated subset of existing exchange cities, with stable IDs, coordinates, associated exchange IDs, and source attribution. Enforce the data-model constraints “Required and unique”, “Coordinates are valid geographic points”, “Each ID references an existing exchange”, and “Required; disclose curated or derived status.”
- [X] T010 [US3] Add independently selectable exchange-location and financial-centre markers and source/coverage details to `Public/New-StockExchangeCountdownDashboard.ps1`, using `Data/exchange-data.json` and `Data/overlays/financial-centres.json`; enforce “Source use and reuse terms reviewed before distribution”, “Coordinates and geometry must be valid”, “Show material limitations; never imply full coverage without evidence”, and “Visibility of one layer does not control unrelated layers.”
- [X] T011 [US3] Gate time-zone boundary rendering in `Public/New-StockExchangeCountdownDashboard.ps1` on approved rights for `Data/overlays/tz-boundaries.json`; show attribution, coverage limits, or an unavailable state, and keep schedule time-zone calculations independent of polygon availability. If polygon rights remain unverified, retain only a permitted time-zone visualization. Preserve “Source use and reuse terms reviewed before distribution”; the initial layer categories remain “exchange, financial centre, and time zone.”

**Checkpoint**: The three initial map layers are independently usable, provenance is
visible, and a denied or failed layer does not disable unrelated layers.

---

## Phase 6: User Story 4 - Keep using the dashboard through data problems (Priority: P1)

**Goal**: Preserve unrelated views during provider failures and label cached,
partial, and unavailable information honestly.

**Independent Test**: Fail one mocked market, news, or map source at a time; verify
other available views remain usable, cached data retains its last successful timestamp,
and failures do not expose credentials or appear current.

### Tests for User Story 4

- [X] T012 [P] [US4] Add fixture-backed cross-view failure regressions in `Tests/UI/DashboardSourceResilience.Tests.ps1` for isolated provider failure, rate limiting, eligible cached data, unavailable data, and sanitized diagnostics; assert “a failed refresh never advances the source observation timestamp” and do not make network requests.

### Implementation for User Story 4

- [X] T013 [US4] Use the new regressions to close any cross-view failure gaps in `Private/Application/DashboardMarketRefresh.ps1`, `Private/Application/MapFeedRefresh.ps1`, `Private/Application/RefreshCoordinator.ps1`, and `Public/New-StockExchangeCountdownDashboard.ps1`; preserve the rule “A failed refresh transitions to eligible cached data or an unavailable state” and never advance the last successful source timestamp.

**Checkpoint**: A provider failure affects only its own data, preserves eligible cached
timestamps, and leaves unrelated dashboard controls usable.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Keep source and test guidance actionable, validate the integrated
workflows, and check the usability outcomes in the specification.

- [X] T014 Update `Tests/README.md` and `specs/002-market-map-dashboard/quickstart.md` with the final fixture commands, source-rights release gate, initial map-layer checks, and any remaining data-coverage limitations.
- [X] T015 Run the two-minute exchange-status and map-layer usability checks from SC-001 and SC-004 with at least 10 intended users; record only aggregate results and anonymized issues in `Tests/README.md`.
- [X] T016 Run the focused fixture suite and the documented responsiveness regression from `specs/002-market-map-dashboard/quickstart.md`; fix feature-related failures and confirm no live provider or production credential is required.

---

## Phase 8: T015 Feedback Follow-Up

**Purpose**: Address the reported cached-data labeling, missing news, map-image
disclaimers, and unavailable map overlays without bypassing source-rights checks.

- [X] T017 [US2] Enable eligible EIA and Federal Reserve headline feeds in `Data/data-source-register.json`, `Data/market-news-feeds.json`, and `Public/New-StockExchangeCountdownDashboard.ps1`; verify feed selection in `Tests/UI/NewsRefresh.Tests.ps1`.
- [X] T018 [US3] Gate cached imagery and enable reviewed Natural Earth, WRI, and USGS layers in `Private/Presentation/MarketMapLayers.ps1`, `Public/New-StockExchangeCountdownDashboard.ps1`, and `Data/data-source-register.json`; retain unverified cable data as disabled and cover source gating in `Tests/UI/MarketMap.Tests.ps1` and `Tests/UI/MapFeedRefresh.Tests.ps1`.
- [X] T019 [US2] Show the ECB publication date separately from local retrieval time in `Public/New-StockExchangeCountdownDashboard.ps1`; cover missing and valid publication dates in `Tests/UI/MarketRefresh.Tests.ps1`.
- [X] T020 Update source and usability guidance in `Tests/README.md` and `specs/002-market-map-dashboard/quickstart.md`; run the documented full suite, correct the affected footer expectation, and verify all unit, integration, and UI tests.
- [X] T021 [US2] Review CoinGecko keyless API and Twelve Data Basic terms, record blocked display eligibility in `Data/data-source-register.json`, distinguish restricted from unreviewed decisions in `Private/Domain/SourcePolicy.ps1`, and cover cleared-cache messaging in `Tests/Unit/SourceRights.Tests.ps1` and `Tests/UI/MarketRefresh.Tests.ps1`.

---

## Phase 9: Feed and Map Blocker Follow-Up

**Purpose**: Restore useful approved feeds and map layers, make map controls work in
both projections, and replace the overlays flyout's concatenated legal text with
concise status and per-control detail.

- [X] T022 [P] [US2] Add regression coverage for BOM-prefixed RSS, source-specific failure categories, feed eligibility, and visible failure summaries in `Tests/UI/NewsRefresh.Tests.ps1`.
- [X] T023 [US2] Add reviewed ECB and SEC headline/link feeds, preserve the SEC request identity, and expose sanitized per-feed failures in `Data/market-news-feeds.json`, `Data/data-source-register.json`, `Public/New-StockExchangeCountdownDashboard.ps1`, and `Tests/UI/NewsRefresh.Tests.ps1`.
- [X] T024 [US3] Add a map-only approximate city-location catalog and validate its independence from exchange schedule permissions in `Data/overlays/exchange-locations.json`, `Data/overlays/financial-centres.json`, `Data/data-source-register.json`, and `Tests/UI/MarketMap.Tests.ps1`.
- [X] T025 [US3] Use the map-only catalog for exchange and financial-centre markers, enable reviewed Blue Marble caching, and restore map controls with projection-aware styles and concise unavailable status in `Public/New-StockExchangeCountdownDashboard.ps1` and `Tests/UI/MarketMap.Tests.ps1`.
- [X] T026 Update source guidance and validate the news/map blocker fixes in `specs/002-market-map-dashboard/research.md`, `specs/002-market-map-dashboard/quickstart.md`, `Tests/README.md`, and the focused fixture suites.

---

## Phase 10: User-Selected Crypto Provider and Datacenter Layer

**Purpose**: Add the user-approved free-key crypto source and a reviewed, clearly
scoped U.S. datacenter overlay without weakening source-rights or credential controls.

- [X] T027 [US2] Add CoinMarketCap Basic latest-listings support with a user-supplied secure credential, source attribution, and a 15-minute request interval in `Data/data-source-register.json`, `Private/Application/DashboardMarketRefresh.ps1`, `Public/New-StockExchangeCountdownDashboard.ps1`, `Views/Settings.xaml`, `Private/Presentation/DashboardAccessibility.ps1`, and `Tests/UI/MarketRefresh.Tests.ps1`.
- [X] T028 [US3] Bundle the ODbL IM3 U.S. point/campus subset and add an independently selectable, rights-gated datacenter map layer in `Data/overlays/datacenters.json`, `Data/data-source-register.json`, `Private/Presentation/MarketMapLayers.ps1`, `Public/New-StockExchangeCountdownDashboard.ps1`, and `Tests/UI/MarketMap.Tests.ps1`.
- [X] T029 Update source, coverage, key-storage, and quota guidance in `specs/002-market-map-dashboard/research.md`, `specs/002-market-map-dashboard/quickstart.md`, and `Tests/README.md`; run focused and fast unit/integration/UI suites.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No initialization work; retain the existing module and test
  infrastructure.
- **Foundational (Phase 2)**: T001 establishes source decisions and blocks all
  user-story work.
- **User Stories (Phases 3-6)**: Start after T001. Each story can be implemented and
  tested as an independent increment, subject to the within-story dependencies below.
- **Polish (Phase 7)**: T014-T016 follow the story work; usability checks depend on
  US1 and US3, and final validation follows all implementation changes.

### User Story Dependencies

- **US1 (P1)**: Starts after T001; no dependency on another story.
- **US2 (P1)**: Starts after T001; no dependency on another story.
- **US3 (P1)**: Starts after T001; its curated locations reuse the existing exchange
  catalog, not US1's presentation work.
- **US4 (P1)**: Starts after T001; validates the existing independent refresh paths
  and any changes made by US1-US3.
- **T015 feedback follow-up**: T017-T019 are feature fixes; T020 completes
  documentation and validation after those changes.
- **Phase 9**: T022 precedes T023; T024 and T023 both update the source register and
  are sequential; T025 follows T024, and T026 validates and documents both US2 and
  US3 fixes.
- **Phase 10**: T027 and T028 both update the source register and are sequential;
  T029 follows both implementations and owns final documentation and validation.

### Within Each User Story

- **US1**: T002 tests precede T003 schedule/holiday behavior, which precedes T004 UI.
- **US2**: T005 rights/fallback tests precede T006 provider selection. T007 news-feed
  work is independent of T005-T006.
- **US3**: T008 fixture tests and T009 curated data can proceed in parallel; T010
  rendering follows both, then T011 adds the time-zone rights gate.
- **US4**: T012 regression tests precede T013 failure-path fixes.

### Parallel Opportunities

- After T001, the first test/data tasks T002, T005, T007, T008, T009, and T012 touch
  separate files and can proceed independently.
- **US1**: T002 is intentionally completed before T003 and T004; no parallel
  implementation tasks within this story.
- **US2**: T005 and T007 can proceed in parallel; T006 follows T005.
- **US3**: T008 and T009 can proceed in parallel; T010 and T011 follow in order.
- **US4**: T012 is independent after T001; T013 follows its regression coverage.

## Parallel Example: User Story 3

```text
# After T001, prepare the independent map test and curated data in parallel:
Task: "T008 Add fixture tests in Tests/UI/MarketMap.Tests.ps1"
Task: "T009 Create Data/overlays/financial-centres.json"

# Integrate the UI only after both are ready:
Task: "T010 Add exchange and financial-centre layers in Public/New-StockExchangeCountdownDashboard.ps1"
```

## Implementation Strategy

### MVP First

1. Complete T001 so unverified sources remain safely disabled.
2. Complete US1 (T002-T004) as the first independently testable increment.
3. Add US3 (T008-T011) before treating the distinctive initial map direction as
   delivered.
4. Validate each story with its independent fixture criteria before moving on.

### Incremental Delivery

1. Deliver exchange status and next local opening/closing times.
2. Make eligible market/news sources and fallback behavior explicit.
3. Add the initial exchange, financial-centre, and time-zone map layers.
4. Verify cross-view resilience and finish documentation/usability checks.
5. Keep later infrastructure and economic overlays out of this delivery unless
   suitable public data and maintainer capacity justify a separate increment.

## Notes

- Every implementation task has a sequential ID, an exact checklist format, and
  repository file paths.
- `[P]` marks only work that can proceed independently in different files.
- User-story labels map directly to `spec.md`; no task adds a new public command,
  paid service, or hosted runtime dependency.
- Source approval is evidence-based. Public availability alone does not grant display,
  caching, retention, or redistribution rights.

## Phase 11: Convergence

- [X] T030 CRITICAL Align dashboard countdown cards, exchange rows, map status, and notifications in `Public/New-StockExchangeCountdownDashboard.ps1` with source-rights and verified-holiday decisions from `Private/Application/MarketOverviewService.ps1`; expose uncertain or unavailable status instead of confirmed results for unapproved schedules, and add production-path regressions in `Tests/UI/DashboardSourceResilience.Tests.ps1` and `Tests/UI/ExchangeKeyboard.Tests.ps1` per FR-005 and T001 (contradicts).
- [X] T031 CRITICAL Restore supported exchange coverage in the Market Overview using an evidence-reviewed, permitted schedule source or curated replacement in `Data/data-source-register.json`, `Data/exchange-data.json`, and `Private/Application/MarketOverviewService.ps1`; preserve uncertainty where holiday coverage is unverified and verify the actual default register with `Tests/Unit/ExchangeSession.Tests.ps1` and `Tests/UI/MarketOverview.Tests.ps1` per FR-002 and US1/AC1 (missing).
- [X] T032 Review provenance and permitted uses for `Data/overlays/conflict-zones.json`, record the decision in `Data/data-source-register.json`, and gate the existing layer in `Public/New-StockExchangeCountdownDashboard.ps1` until display and redistribution are approved; show an unavailable reason and add rights tests in `Tests/UI/MarketMap.Tests.ps1` per plan: source-rights gate (contradicts).
- [X] T033 Show available active exchange locations on the initial map without requiring users to discover an unchecked layer control, while preserving independent hide/show behavior and preferences; cover startup and toggling in `Public/New-StockExchangeCountdownDashboard.ps1` and `Tests/UI/MarketMap.Tests.ps1` per US3/AC1 and FR-009 (partial).
- [X] T034 Isolate catalog loading and rendering failures for each map layer in `Public/New-StockExchangeCountdownDashboard.ps1`, report the affected layer as unavailable, and prove malformed or missing exchange-location, financial-centre, and datacenter catalogs do not prevent unrelated layers from rendering in `Tests/UI/MarketMap.Tests.ps1` per FR-012 and US3/AC5 (partial).
- [X] T035 Preserve and display CoinMarketCap quote observation timestamps separately from retrieval time, explicitly mark missing or stale provider timestamps, and test fresh, stale, and missing timestamps in `Public/New-StockExchangeCountdownDashboard.ps1` and `Tests/UI/MarketRefresh.Tests.ps1` per FR-004 and FR-005 (partial).
- [X] T036 Move exchange refresh network work off the WPF dispatcher and prevent startup cache expiry from blocking the interface; use the existing refresh infrastructure and add deterministic slow-source UI regressions in `Public/New-StockExchangeCountdownDashboard.ps1`, `Public/Get-StockExchangeData.ps1`, and `Tests/UI/DashboardTimers.Tests.ps1` per plan: nonblocking network work (contradicts).
- [X] T037 Expose concise, accessible map-layer source, reuse, coverage, snapshot or update timing, and accuracy limitations for the initial layers and datacenter overlay, and make any advertised marker details reachable by pointer or keyboard; validate actual rendered controls in `Public/New-StockExchangeCountdownDashboard.ps1` and `Tests/UI/MarketMap.Tests.ps1` per FR-011 and US3/AC4 (partial).
- [X] T038 Obtain or conduct the T015 two-minute usability checks with at least 10 intended users and record aggregate participant counts, successful completion counts for both workflows, and anonymized issues in `Tests/README.md`; report unavailable evidence honestly rather than inferring success from feedback per T015, SC-001, and SC-004 (partial).
- [X] T039 Make the index and commodity unavailable states explain that Twelve Data Basic is not approved for display instead of suggesting that entering a Basic key will enable them; verify no-key and configured-key cases in `Public/New-StockExchangeCountdownDashboard.ps1` and `Tests/UI/MarketRefresh.Tests.ps1` per FR-015 and US2/AC4 (partial).
