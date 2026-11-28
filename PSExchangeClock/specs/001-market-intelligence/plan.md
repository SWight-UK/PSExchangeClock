# Implementation Plan: Global Market Intelligence Release

**Branch**: `001-market-intelligence` | **Date**: 2026-11-14 | **Spec**:
[spec.md](spec.md)

**Input**: Umbrella release specification for global market monitoring and intelligence.

## Summary

Extend the existing Windows PowerShell 7+ WPF dashboard in incremental, independently
testable slices while preserving its public commands and existing countdown/map
behavior. The current dashboard already offers Windows Credential Manager,
SecretManagement, and DPAPI-protected CLIXML backends; Phase 0 hardens and extracts
that existing capability rather than introducing credential storage for the first
time. First establish a tested background-refresh, source-provenance, cache,
credential-vault, and error-status foundation and make every feature view usable in a
responsive single window. Then deliver charts, the session heatmap, economic calendar,
and local portfolio for the proposed 2.0 milestone. Follow with alerts, detachable
views, and correlations. Initially, only the market overview, historical charts,
economic calendar, and portfolio are detachable. Gate the globe, market-impact
estimates, and AI briefings on demonstrated performance, data rights, privacy, and
cost.

Use internal provider adapters and normalized data contracts, not provider-specific
logic in WPF handlers. Use SQLite for the local portfolio ledger and JSON for
preferences and user-controlled import/export. Keep UI control updates on the WPF
dispatcher, but perform network and database work off the UI thread. Do not select or
ship a chart, globe, or market-data dependency until its compatibility, license, and
target-runtime checks pass.

## Technical Context

**Language/Version**: PowerShell 7+; current manifest floor is 7.0. Windows-only WPF.

**Primary Dependencies**: WPF/.NET and PowerShell module APIs already used by the
application. Keep Windows Credential Manager as the default secrets backend; extract
and test the existing Win32 interop. Preserve the existing optional SecretManagement
and DPAPI-protected CLIXML backends behind the same internal boundary, with explicit
status when a selected backend is unavailable. Keep chart and globe libraries
unselected until the scoped prototypes in [research.md](research.md) pass. If SQLite
is adopted, prototype the version and packaging of Microsoft.Data.Sqlite against the
supported PowerShell runtime matrix before pinning it. Use the platform's per-monitor
work-area information and WPF DPI scale APIs for workspace recovery; the DPI-awareness
context of the `pwsh.exe` host must be verified before a mixed-DPI strategy is selected.

**Storage**: SQLite for the local portfolio transaction ledger and related migrations;
JSON for preferences, workspace layout, static catalogs, and explicit import/export.
Keep Windows Credential Manager as the default credential backend; retain the user's
explicit SecretManagement or CLIXML backend selection. The existing CLIXML format
stores a map of `SecureString` API-key values, protected by Windows DPAPI. Do not
silently switch backends when the selected one is unavailable. Never store new
credentials in preferences, cache, or portfolio data. Cache is bounded and separate
from credentials, workspace preferences, and portfolio data. User data remains local
unless the user explicitly consents to a separately specified external feature.

**Testing**: Pester 5.x for unit, parser/adapter fixture, calculation, persistence, and
module tests; Windows-only STA/WPF smoke, responsive-layout, mixed-DPI, detached-window,
monitor-recovery, and accessibility checks; repeatable concurrent-refresh and
overlay-load measurements. The repository currently has no application test suite;
Pester is installed in the inspected environment.

**Target Platform**: Windows desktop with PowerShell 7+ and WPF. Preserve the current
`PowerShellVersion = '7.0'` manifest floor unless compatibility testing and maintainer
approval justify a deliberate support change.

**Project Type**: PowerShell module and desktop GUI. Existing public commands remain
the compatibility boundary.

**Performance Goals**: Meet spec SC-001: during a 15-minute fixture-backed profile,
run five concurrent refreshes every 30 seconds with 100 normalized records per
refresh while rendering two map overlay layers with 100 markers each. Keep p95
navigation/input response below 250 ms and no stall over one second; no network call
may occur inside render work. Multiple windows displaying the same
provider/instrument must share a refresh and must not multiply polling.

**Constraints**: Do not run network or database work on the WPF UI thread. Preserve
source attribution, data freshness, offline behavior, credential privacy, keyboard
accessibility, text scaling, high contrast, and the 2D map fallback. The default
workspace is one window; detachable views remain in the same dashboard session and
share its refresh coordination and data. Persist placements safely and recover windows
to a visible work area when monitor topology changes. Responsive behavior applies to
all feature views at the 800×500 minimum supported work area. Display, caching,
retention, commercial use, and redistribution require source-specific rights approval.
Avoid introducing unverified native/package dependencies.

**Scale/Scope**: One local desktop user; four chart asset classes; global exchange
sessions; source-limited events/news; local user-owned transactions; ten user stories
as defined in the specification. This plan covers one umbrella release and does not
add brokerage execution, cloud accounts, or a public API.

## Constitution Check

### Pre-Design Gate

- **Reliability and responsiveness — PASS WITH PHASE GATE**: Current synchronous
  provider work can execute from dispatcher callbacks. Phase 0 must move acquisition
  off the UI thread and prove responsiveness before dependent features ship.
- **Modular design and maintainability — PASS**: Add cohesive internal provider,
  domain, persistence, application, and presentation boundaries incrementally; retain
  the two existing public functions and alias.
- **Offline resilience and transparency — PASS**: The plan requires bounded cache,
  explicit source/freshness/error states, and stale-data behavior.
- **Visual consistency and accessibility — PASS**: New views must use the existing
  spacing, colour palette, typography, and dark-mode-first conventions; every control
  must provide a meaningful tooltip and accessible name, keyboard access, scalable
  text, and high contrast.
  Responsive behavior is release-wide; every feature view must remain usable in the
  single-window layout, including at the 800×500 minimum work area.
- **Performance and security — PASS WITH PHASE GATE**: No secret enters source,
  general settings, logs, cache, or default exports. Phase 0 must extract and test the
  existing credential backends, make backend failures explicit, secure legacy-key
  migration, and prevent stored secrets from being displayed in settings controls.
  Concurrent refresh, map rendering, error paths, credential recovery, and load tests
  gate release.
- **Existing behavior — PASS**: Countdown, map, preferences, and notification behavior
  remain available when a new source or feature is unavailable.

No constitutional exception is proposed. The pre-existing ratification-date TODO in
the constitution is governance metadata and is not changed by this feature plan.

### Post-Design Gate

The proposed contracts and model keep I/O out of the WPF presentation path, preserve
provenance and local-first user data, and make rights/consent explicit. Provider
credentials use a dedicated backend boundary while preserving existing backend
choices, explicit error states, and no plaintext export path. Workspace windows remain
in one application session, share data and refresh coordination, and restore safely
when a monitor is missing. Responsive layouts and detached-window behaviors have
explicit validation scenarios. The architecture is incremental and retains a usable
2D fallback. **PASS**, contingent on the Phase 0 credential-hardening, responsiveness,
and provider-rights release gates.

## Design Decisions and Release Gates

1. **Refresh lifecycle**: Use a bounded runspace/worker abstraction. Workers accept
   immutable request data and return plain normalized records; only the dispatcher
   applies minimal UI changes. Add cancellation, deduplication, per-source throttling,
   timeouts, and visible failures. Do not access WPF controls from workers.
2. **Data normalization**: Require stable instrument/source identity, units, UTC
   timestamps, retrieval time, freshness, and attribution before any view consumes
   provider values. A source without approved display/cache rights is disabled.
3. **Portfolio persistence**: Use a local SQLite ledger with parameterized statements,
   schema migrations, short transactions, and backup/recovery. Prototype the provider,
   native assets, and loading behavior on the minimum supported PowerShell runtime.
   JSON is for preferences and explicit import/export, not the authoritative ledger.
4. **Market/chart providers**: Keep adapters replaceable. Evaluate Frankfurter/ECB for
   reference FX, Twelve Data for cross-asset history only at a tier authorized for
   dashboard display, and venue/aggregate crypto sources only after terms review.
   FRED/EIA are complementary public data sources, not substitutes for a licensed
   global consensus calendar. Confirm calendar coverage, quotas, and rights before
   selecting a production source.
5. **Chart rendering**: Time-box a one-series WPF prototype comparing OxyPlot and
   ScottPlot; select only after PowerShell runtime compatibility, stable package,
   license, pan/zoom, high-DPI, and representative data performance are verified.
   Keep chart creation/update behind a small presentation boundary.
6. **Globe and market impact**: Defer selection to a Tier 3 prototype. Keep the 2D map
   complete and authoritative. Treat WebView2/Cesium as a candidate, not an approved
   dependency; require runtime distribution and imagery/terrain rights review.
   Exclude event feeds with unresolved terms, including ACLED/AISStream candidates,
   until written permission and security decisions are documented.
7. **AI briefings**: Provider-neutral, disabled by default, explicit pre-generation
   consent and cost limit, source-linked evidence, and no portfolio input by default.
   Select a model only after data processing/retention terms, cost, and user-data
   controls are approved.
8. **Verification**: Pin the Pester test runner in CI; use fixture-based tests without
   live credentials. Gate feature release on SC-001 and data-rights checks, not on
   successful requests to an unapproved provider.
9. **Credential storage**: Put secret operations behind an internal
   `CredentialStore` boundary and retain the existing selectable backends:
   Windows Credential Manager (default), SecretManagement with a registered vault,
   and DPAPI-protected CLIXML. Preserve existing Credential Manager target names and
   the `CountdownDashboard_*` CLIXML keys when upgrading; any format or target-name
   migration must verify the new entry before removing the old one. Do not silently
   switch backends when one is unavailable. Keep only opaque credential references
   in source configuration. The CLIXML backend may contain only `SecureString` secret
   values and non-secret lookup keys, never a general settings object. Keep its file
   under the existing per-user application data location unless a migration is
   explicitly designed. Settings must show whether a key is configured without
   repopulating a plain text control with the stored value. Legacy plaintext keys in
   preferences require a one-time migration: secure-store and verify each value,
   remove it from preferences only after success, and report a safe actionable error
   if migration fails. Never put secrets in cache, portfolio storage, diagnostics,
   exception messages, fixtures, or exports. Missing, unreadable, or corrupt
   credentials disable the affected source and show a re-entry/replacement action
   without crashing or repeatedly retrying. Do not delete a corrupt entry until the
   user chooses to replace or remove it. Minimize secret lifetime in memory and clear
   temporary buffers where practical. Prefer authentication headers; when a provider
   requires a key in a query parameter, keep the URI transient and redact the key from
   all logs/errors. Validate the existing Win32 interop, credential size, each
   configured backend, and recovery behavior on the minimum supported PowerShell
   runtime.
10. **Workspace and windows**: Keep one dashboard session and one refresh coordinator.
    Treat detachable windows as alternate presentations of shared view state, not as
    additional dashboard instances. Store workspace layout separately from portfolio
    records; validate restored window bounds against currently available work areas
    before showing them. The initial detachable set is the market overview, historical
    charts, economic calendar, and portfolio; other views remain in the main window.
    Use responsive reflow/collapse for the single-window baseline rather than scaling
    fixed-width panels down.
11. **Mixed-DPI compatibility**: Before relying on per-monitor scaling, verify the
    DPI-awareness context of the supported `pwsh.exe` host before WPF creates windows.
    Convert monitor work-area rectangles and WPF window dimensions using the selected
    coordinate-space/DPI contract. Do not change process DPI awareness late in startup;
    if the host cannot meet SC-012, treat a separate host executable as an explicit
    deployment decision rather than silently accepting clipped or blurred content.

## Milestones and Dependency Order

1. **Phase 0 — Reliability foundation**: Establish a Pester baseline and representative
   performance measurements; extract/test normalized source status and provenance;
   move network work off the dispatcher; add cancellation, bounded cache, diagnostics,
   hardened credential backends, and a rights register. Prototype monitor enumeration
   and determine the supported `pwsh.exe` DPI-awareness context before committing to
   a mixed-DPI implementation. Exit when a slow/failed source cannot block interaction,
   stale values are consistently identified, credential storage/recovery tests pass,
   legacy plaintext migration is safe, and the DPI host strategy is documented.
2. **2.0 — Responsive layout baseline**: Make the main window and all feature views
   usable at 800×500, 1366×768, and 3440×1440, including 150% and 200% display
   scaling. Side panels collapse or move instead of being clipped or merely squeezed.
   Exit against SC-011 and SC-012 before the Tier 1 feature views ship.
3. **2.0 Tier 1 — Core intelligence**: Build historical charts, session heatmap,
   economic calendar, and local portfolio on the Phase 0 boundaries. Provider and
   SQLite/chart dependencies remain subject to the compatibility and rights gates.
   Exit against the relevant specification criteria, including DST and offline
   portfolio fixtures.
4. **2.x Tier 2 — Alerts, detachable views, and correlation**: Reuse normalized
   history, calendar, session, and news status. After the responsive baseline, allow
   detachment of the market overview, historical charts, economic calendar, and
   portfolio; keep other views in the main window. Share data/refresh state and verify
   persistence, monitor recovery, and independent close behavior. Exit when
   deterministic fixtures prove quiet-period behavior, unavailable-input reporting,
   aligned returns, and workspace SC-013 through SC-015.
5. **12–24 months Tier 3 — Innovation**: Prototype globe, market-impact estimates,
   and AI briefings independently. Each requires explicit hardware/license, source
   provenance, privacy/consent, and cost gates; otherwise retain the 2D map and omit
   the unapproved capability.

## Project Structure

### Documentation (this feature)

```text
specs/001-market-intelligence/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── provider-adapters.md
│   ├── credential-store.md
│   ├── desktop-workflows.md
│   └── briefing-privacy.md
└── tasks.md              # Created by /speckit-tasks, not by this plan
```

### Source Code (repository root)

```text
PSExchangeClock.psd1
PSExchangeClock.psm1
Public/
  Get-StockExchangeData.ps1
  New-StockExchangeCountdownDashboard.ps1
Private/                   # Add incrementally; keep logic out of the UI entry point
  Application/
    CredentialStore.ps1    # Existing secure backends behind a tested boundary
    Workspace.ps1          # Shared window lifecycle, workspace state, refresh ownership
  Domain/
  Persistence/
  Presentation/
  Providers/
Views/                      # Focused responsive WPF view/XAML definitions as extracted
Data/                      # Existing catalogs and reference data
Tests/                     # New Pester suite
  Unit/
  Integration/
  UI/                       # STA layout, DPI, detach, persistence, and monitor recovery
en-US/                     # Existing module help
```

**Structure Decision**: Retain the current module root and public function surface.
Introduce `Private/`, focused `Views/`, and `Tests/` only as needed for the new
responsibility boundaries. Do not move or rewrite the 5,148-line dashboard in one
change. Store runtime workspace preferences, portfolio data, and cache under the
user's local application-data directory, not in the repository's `Data/` catalogs.

## Complexity Tracking

No constitution violations are proposed; no exception table is required.
