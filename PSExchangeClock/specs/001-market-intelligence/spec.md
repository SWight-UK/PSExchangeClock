# Feature Specification: Global Market Intelligence Release

**Feature Branch**: `001-market-intelligence`

**Created**: 2026-11-13

**Status**: Draft

**Input**: User description: Create a comprehensive next-major-release specification and roadmap for PSExchangeClock, covering repository-informed priorities, market intelligence features, user stories, risks, and planning deliverables.

## Clarifications

### Session 2026-11-14

- Q: Which dashboard views should users be able to detach in the initial release? → A: Market overview plus Tier 1 views: charts, calendar, and portfolio.
- Q: What minimum participant count should SC-008 require for its 90% usability threshold? → A: At least 20 participants.
- Q: What should count as a primary dashboard workflow for SC-011? → A: The primary workflow for each of the ten in-scope user stories.
- Q: Should the usability study require each participant to complete all four main workflows, including portfolio tracking? → A: Yes; at least 90% of participants must complete all four P1 workflows without assistance.
- Q: Should chart and calendar coverage be defined by a reviewed provider capability list rather than promising every instrument and time interval? → A: Yes; expose verified capabilities only, and require at least one instrument in each of the four chart asset classes before the chart release gate passes.
- Q: Should economic-event impact use the provider's published rating, with an explicit "Unknown" when no reliable rating exists? → A: Yes; normalize documented provider ratings without guessing impact, and explicitly label missing or pending values.
- Q: Should the briefing spending limit apply to each individual report or to cumulative monthly usage? → A: Each individual report; block generation when a safe upper cost bound cannot be kept within the user's limit.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Review global market activity (Priority: P1)

A market-monitoring user opens the dashboard to see which exchanges are open, where
activity is concentrated, and whether displayed information is live, delayed, cached,
or unavailable.

**Why this priority**: It extends the existing exchange dashboard and provides an
immediate view of global market conditions.

**Independent Test**: Use representative exchange/session/activity records and verify
market state, activity, source, and freshness without other new features.

**Acceptance Scenarios**:

1. **Given** supported exchange information is available, **When** the user opens the
   overview, **Then** each exchange has a visible session state and activity value.
2. **Given** an activity source is delayed or unavailable, **When** the overview is
   displayed, **Then** the affected item remains identifiable and is not presented as
   live.
3. **Given** the user selects an exchange, **When** its details are shown, **Then** the
   user can identify its local time, state, activity, source, and freshness without
   relying on colour alone.

### User Story 2 - Inspect historical market movement (Priority: P1)

A user selects a currency pair, cryptocurrency, commodity, or market index, chooses a
time range, and compares historical movement.

**Why this priority**: Historical context supports market monitoring and later
correlation, alerts, and briefings.

**Independent Test**: Use known history for one instrument in each required asset
class and verify range selection, displayed values, navigation, gaps, and stale-data
indicators.

**Acceptance Scenarios**:

1. **Given** history exists for an instrument, **When** the user selects it and a
   period, **Then** the displayed period, interval, instrument, currency, and source
   are clear.
2. **Given** a selected instrument is represented by a proxy, **When** its history is
   displayed, **Then** the proxy is identified and is not presented as the underlying
   index or commodity.
3. **Given** data is missing, stale, unavailable, or restricted, **When** the user
   requests it, **Then** the limitation is explained and eligible cached values are
   offered with their age.

### User Story 3 - Prepare for economic releases (Priority: P1)

A user reviews upcoming and recent economic events, filters by country, currency,
category, or impact, and sees event times in a chosen local time zone.

**Why this priority**: Scheduled releases add context to price movement and support
later calendar alerts and briefings.

**Independent Test**: Use events across multiple time zones and verify sorting,
filtering, severity, revisions, and daylight-saving transitions.

**Acceptance Scenarios**:

1. **Given** events exist in the selected period, **When** the user opens the
   calendar, **Then** each event shows its name, location or currency, time, category,
   impact, source, and available actual/forecast/previous values.
2. **Given** the user changes filters or display time zone, **When** the view updates,
   **Then** the event set and displayed times reflect those choices.
3. **Given** an event is revised, cancelled, or unavailable, **When** it is viewed,
   **Then** the changed or cached state is visible.

### User Story 4 - Track a personal portfolio locally (Priority: P1)

A user records holdings and transactions, reviews allocation and profit/loss in a
chosen base currency, and can access saved information offline.

**Why this priority**: Persistent user-owned holdings deliver direct value and provide
a foundation for relevant alerts and summaries.

**Independent Test**: Enter a small transaction history with known quantities, prices,
fees, and exchange rates, then verify balances, valuation, profit/loss, and offline
access.

**Acceptance Scenarios**:

1. **Given** a user records a purchase or sale, **When** the portfolio is reopened,
   **Then** its transaction details remain available.
2. **Given** current price and conversion information is available, **When** the
   portfolio is viewed, **Then** total value, allocation, and realized/unrealized
   profit/loss are shown with their freshness.
3. **Given** price or conversion data is stale or unavailable, **When** the portfolio
   is viewed, **Then** a last-known value is labelled with its age and is not
   represented as current.

### User Story 5 - Configure market and event alerts (Priority: P2)

A user configures price, percentage-movement, volume, exchange-session, news, or
economic-event alerts and receives a notification when a condition is met.

**Why this priority**: Alerts reduce the need to watch every dashboard panel
continuously.

**Independent Test**: Evaluate each alert type against deterministic market,
schedule, news, and calendar records; verify persistence, deduplication, notification,
and history.

**Acceptance Scenarios**:

1. **Given** an enabled rule has not fired, **When** its condition is met, **Then** one
   notification includes the rule, observed value, source, and time.
2. **Given** a condition remains true during its quiet period, **When** it is checked
   again, **Then** duplicate notifications are suppressed.
3. **Given** the needed information is stale or unavailable, **When** the condition
   cannot be evaluated, **Then** the rule is reported as not evaluated.

### User Story 6 - Compare market relationships (Priority: P2)

A user compares historical returns for suggested or custom pairs, such as gold and
the US dollar, oil and an equity index, Bitcoin and Nasdaq, or two currency pairs.

**Why this priority**: Comparisons are valuable after reliable historical data is
available, but are not required for the initial market overview.

**Independent Test**: Use deliberately correlated and uncorrelated data and verify the
relationship, period, observation count, and data-gap disclosure.

**Acceptance Scenarios**:

1. **Given** both instruments have sufficient overlapping history, **When** the user
   selects a period, **Then** the comparison and its supporting period and sources are
   shown.
2. **Given** the user defines a supported custom pair, **When** it is saved, **Then**
   it can be reopened.
3. **Given** observations are missing or incompatible, **When** the comparison is
   calculated, **Then** the limitations are disclosed rather than overstating the
   result.

### User Story 7 - Detach selected views (Priority: P2)

A user detaches the market overview, historical charts, economic calendar, or
portfolio view into a separate window for an additional display, then reattaches it or
restores the saved workspace later.

**Why this priority**: Detachment is optional for users with more screen space. The
default remains a single window, and responsive behavior is required across all
feature views independently of whether a view is detached.

**Independent Test**: Detach and reattach one of the supported views, restart with the
saved layout, remove a saved display, and close a detached view while the main
dashboard is open.

**Acceptance Scenarios**:

1. **Given** the dashboard is opened, **When** the user has not detached any views,
   **Then** all feature views remain available in the default single window.
2. **Given** the market overview or a Tier 1 view is detached, **When** it is displayed
   in another window, **Then** it shows the same current data without launching
   another dashboard instance or causing duplicate updates; reattaching preserves its
   selection and filters.
3. **Given** the user saves a workspace layout, **When** the application is restarted,
   **Then** available views return to their saved placements; if a saved display is no
   longer available, the view appears within a currently visible work area.
4. **Given** a detached view is open, **When** the user closes that view, **Then** the
   main dashboard remains open and is not minimized.

### User Story 8 - Explore exchanges on a globe (Priority: P3)

A user explores exchange locations, time zones, market state, daylight, and selected
world events on an interactive globe, with an accessible map fallback.

**Why this priority**: It improves discovery and presentation but is not necessary for
accurate market monitoring.

**Independent Test**: Exercise rotation, selection, status layers, reduced motion, and
fallback behavior on supported and constrained display configurations.

**Acceptance Scenarios**:

1. **Given** the globe is available, **When** the user selects an exchange, **Then**
   its market details are available to mouse and keyboard users.
2. **Given** graphics capability or rendering performance is insufficient, **When**
   the user opens the globe, **Then** a usable map fallback is offered.
3. **Given** reduced motion is enabled, **When** the globe is displayed, **Then**
   automatic rotation and nonessential animation do not run.

### User Story 9 - Understand world-event context (Priority: P3)

A user views selected natural, geopolitical, weather, shipping, cyber, or
infrastructure events and sees the source, recency, confidence, and basis for any
estimated market relevance.

**Why this priority**: Cross-domain context is valuable but depends on data rights,
source quality, and cautious interpretation.

**Independent Test**: Use event records with missing coordinates and conflicting
updates; verify mapping, provenance, severity, and uncertainty.

**Acceptance Scenarios**:

1. **Given** an event has a supported category and location, **When** its layer is
   enabled, **Then** the event is shown with its source, time, category, and severity
   basis.
2. **Given** its market relevance is uncertain, **When** the estimate is displayed,
   **Then** it is labelled as an estimate and not as proven causation or advice.
3. **Given** one event source fails, **When** the map is refreshed, **Then** other
   available layers remain usable and the failed source is identified.

### User Story 10 - Read an attributed market briefing (Priority: P3)

A user requests a morning, closing, overnight, or weekly briefing summarizing selected
market movement, headlines, futures, and scheduled economic events, with links to
underlying information.

**Why this priority**: Briefings combine other data features and are most useful once
source quality, freshness, and rights are established.

**Independent Test**: Use a fixed set of attributed inputs and verify source links,
missing-data disclosure, privacy choices, and cost controls.

**Acceptance Scenarios**:

1. **Given** eligible information exists for a report period, **When** the user
   requests a briefing, **Then** the report includes relevant sections and source
   links.
2. **Given** a required input is missing or stale, **When** the report is generated,
   **Then** that limitation is disclosed and unsupported figures are not invented.
3. **Given** the user has not enabled external generation, **When** the panel is
   opened, **Then** no personal portfolio information is shared externally.

### Edge Cases

- An information source is slow, rate-limited, unavailable, changes its response, or
  returns partial information.
- An exchange has a holiday, daylight-saving transition, lunch break, overnight
  session, or exceptional schedule.
- A proxy is available but the underlying index or commodity is not.
- Portfolio transactions include fees, partial sales, fractional quantities, invalid
  values, or missing conversion rates.
- Historical series have gaps, different trading calendars, or corrected values.
- A user changes the system time zone while the calendar is open.
- An event has magnitude but no verified market impact or precise location.
- Saved information is corrupt, full, or older than the source's retention period.
- A user closes the application or navigates away while an update is pending.
- Accessibility preferences or display scaling constrain animation or visualization.
- A saved detached view's display is disconnected, its available work area changes, or
  its display scaling differs from the main dashboard.
- A detached view is closed while the main dashboard remains in use, or the same
  information is visible in both a detached and an attached view.
- The usable display area is below the initial 800×500 supported target; the
  application must not restore a window entirely off-screen, but this smaller area is
  not part of the initial support guarantee.

## Product Scope and Roadmap

### Executive Summary

The next major release improves global market awareness while preserving an attractive,
responsive, maintainable desktop experience. Its default remains one window, with
layouts that adapt to smaller work areas and optional detachable views for users with
more screen space. It first establishes reliable freshness and source transparency,
then delivers historical charts, a market-session heatmap, an economic calendar, and
local portfolio tracking. Alerting and correlation follow once those foundations are
dependable. The globe, market-impact estimates, and AI briefings are later-stage
features gated on performance, data rights, privacy, and user consent.

This specification covers one umbrella release feature with independently testable
feature slices. The accompanying [design notes](design-notes.md) contain the
repository audit, provider research, architecture recommendations, candidate tasks,
cost estimate, and technical planning details requested in the input.

### Feature Prioritisation

Scores are planning estimates, not measured implementation facts. User value is
scored from 1 (low) to 10 (high). Complexity, performance impact, technical risk, and
maintenance cost are scored from 1 (low) to 10 (high). Rank follows the requested
tiers, with higher-value items first inside each tier.

| Rank | Tier / feature | User value | Complexity | Performance impact | Technical risk | Maintenance cost |
|---:|---|---:|---:|---:|---:|---:|
| 1 | Tier 1 - Historical charts | 9 | 7 | 6 | 6 | 6 |
| 2 | Tier 1 - Market session heatmap | 9 | 6 | 5 | 5 | 5 |
| 3 | Tier 1 - Economic calendar | 9 | 6 | 4 | 5 | 5 |
| 4 | Tier 1 - Portfolio tracker | 8 | 7 | 4 | 7 | 8 |
| 5 | Tier 2 - Alert engine | 8 | 6 | 5 | 5 | 6 |
| 6 | Tier 2 - Detachable workspace panels | 8 | 5 | 3 | 5 | 5 |
| 7 | Tier 2 - Market correlation viewer | 6 | 7 | 6 | 6 | 6 |
| 8 | Tier 3 - AI market briefing | 8 | 8 | 7 | 8 | 8 |
| 9 | Tier 3 - 3D interactive globe | 7 | 8 | 9 | 7 | 8 |
| 10 | Tier 3 - Market impact overlay | 6 | 8 | 6 | 8 | 8 |

### Ranked Release Roadmap

| Milestone | Scope and exit condition | Dependencies |
|---|---|---|
| Phase 0 - Reliability foundation | Freshness states, non-blocking updates, bounded caching, diagnostic logging, provider/rights register, and baseline tests. Slow or failed sources cannot prevent dashboard interaction. | Existing dashboard behavior and provider inventory. |
| 2.0 / Responsive layout baseline | All feature views remain usable in one window at the minimum supported work area, on a typical laptop, and on a widescreen display, including high-DPI scaling. Side panels collapse or move rather than merely shrink. | Phase 0; representative layouts and accessibility review. |
| 2.0 / Tier 1A - Historical charts | Forex, cryptocurrency, commodity, and index history with truthful labeling, useful ranges, navigation, caching, and source-specific eligibility. | Phase 0; a permitted source for each class. |
| 2.0 / Tier 1B - Session heatmap | Exchange session state plus activity/volume and comparability/freshness labels. | Phase 0; exchange calendar and eligible activity source. |
| 2.0 / Tier 1C - Economic calendar | Upcoming/recent events, categories, impact, filters, and local-time display. | Phase 0; calendar coverage and rights decision. |
| 2.0 / Tier 1D - Portfolio tracker | Local transactions and holdings, base-currency valuation, profit/loss, and allocation. | Phase 0; supported symbol and conversion coverage. |
| 2.x / Tier 2A - Alert engine | Market, event, news, and session rules with deduplication, quiet periods, and history. | Phase 0; market, calendar, and news status. |
| 2.x / Tier 2B - Correlation viewer | Standard and user-defined comparisons with aligned historical returns and disclosed limitations. | Historical charts and data foundation. |
| 2.x / Tier 2C - Detachable workspace panels | Users detach and reattach supported views; placements persist and recover when a display is unavailable; all windows share current data without duplicate updates. | Responsive layout baseline and shared view state. |
| 12-24 months / Tier 3A - AI briefing | Optional attributed reports with usage/cost limits and privacy controls. | Stable news/calendar/history inputs, source rights, and consent. |
| 12-24 months / Tier 3B - Market impact overlay | Selected world-event layers with provenance, uncertainty, and market-relevance estimates. | Provider review, geographic data rights, and methodology. |
| 12-24 months / Tier 3C - 3D globe | Interactive globe with a tested 2D fallback and motion controls. | Performance baseline, accessibility review, and library decision. |

## Requirements *(mandatory)*

### Functional Requirements

#### Release-wide

- **FR-001**: The dashboard MUST remain usable when any one information source is
  slow, limited, or unavailable.
- **FR-002**: Users MUST be able to navigate and use existing countdown features while
  updates are in progress.
- **FR-003**: Every externally sourced view MUST identify its source, last successful
  update, freshness state, and material delay or limitation.
- **FR-004**: A failed update MUST retain eligible last-known information with its
  original timestamp; stale values MUST NOT be labelled live.
- **FR-005**: Users MUST be able to request an update and see progress, partial
  success, completion, or failure.
- **FR-006**: Credentials and personal portfolio information MUST NOT be exposed in
  general preferences, diagnostics, or public-facing links. Credentials MUST use
  secure per-user storage; preserve the user's selected backend and do not silently
  switch when it fails. Show configured/missing status, never a stored secret in an
  entry control. An upgrade MUST verify the securely stored replacement before
  removing a legacy secret or reference; failed migration MUST preserve recoverability
  and show an actionable, sanitized error. Missing, inaccessible, or corrupt
  credentials MUST disable the affected source and offer explicit re-entry,
  replacement, or removal without deleting the original or repeatedly retrying.
  Secrets MUST NOT enter preferences, market caches, portfolio records, diagnostics,
  persisted URLs, fixtures, or exports. Only the intended provider's authenticated
  request may receive its credential; secret-bearing request details MUST remain
  transient and be redacted from errors and logs.
- **FR-007**: A data source MUST be used only in ways permitted by its applicable
  display, retention, commercial-use, and redistribution terms. "Eligible" means
  the source's current reviewed rights permit the specific intended operation.
  "Supported" means an eligible source capability is listed in the reviewed coverage
  catalog and verified by adapter fixtures and an approved provider coverage check.
  The catalog MUST identify source-specific instruments or event categories, symbol
  mappings, units, available history bounds, intervals, quotas, and review date.
  An unverified capability MUST NOT be advertised as supported.
- **FR-008**: Existing exchange countdown, map, preferences, and notification behavior
  MUST remain available when new features are disabled or a source fails.
- **FR-009**: New and changed controls MUST support keyboard interaction, scalable
  text, and high contrast; every control MUST have a meaningful tooltip and an
  accessible name.

#### Historical charts

- **FR-010**: Users MUST be able to view historical data for supported forex pairs,
  cryptocurrencies, commodities, and indices.
- **FR-011**: A proxy MUST be distinguished from its underlying index or commodity,
  including its symbol and currency.
- **FR-012**: Users MUST be able to select common ranges of 1 day, 1 week, 1 month,
  3 months, 6 months, 1 year, and 5 years where available, and a custom range where
  supported. "Available" means the selected instrument's reviewed capability covers
  the requested start/end dates and interval; it does not guarantee gap-free history.
  Unsupported ranges MUST remain identifiable with a reason, not silently change
  the requested period. Custom dates MUST be validated against those same bounds.
- **FR-013**: Users MUST be able to zoom, pan, and inspect timestamped values; chart
  interval and measurement must be apparent. Selectable intervals MUST be the
  explicit interval list verified for the selected instrument and range, not an
  assumed cross-provider list. Use daily observations initially when available;
  otherwise show the supported interval in use. Changing an interval MUST NOT
  interpolate unavailable observations or silently substitute a different instrument.
- **FR-014**: Missing history, stale information, unavailable instruments, and
  source limitations MUST be represented explicitly.
- **FR-015**: The selected range MUST reuse eligible saved history and avoid requesting
  unnecessary detail.

#### Market session heatmap

- **FR-016**: Users MUST be able to view supported global exchanges with open, closed,
  pre-market, break, and holiday states when known.
- **FR-017**: The view MUST show a source-backed activity or volume measure where
  available; a derived proxy MUST be labelled and MUST NOT be described as comparable
  liquidity without evidence.
- **FR-018**: Users MUST be able to filter exchanges by region and select one for
  details and freshness.
- **FR-019**: Market state and activity MUST be distinguishable without colour alone,
  and a legend MUST explain the visual scale.

#### Economic calendar

- **FR-020**: The calendar MUST include supported CPI/inflation, interest-rate,
  employment, GDP, central-bank speech, and other high-impact events. These are the
  normalized category filters; retain the original source category in event details.
  The reviewed coverage catalog MUST specify the countries/currencies, date coverage,
  and category mappings supplied by the selected source. Fixtures MUST exercise all
  six category mappings and unsupported coverage; every production catalog entry
  requires verified coverage. Unsupported countries or periods MUST show a coverage
  limitation, not imply no events exist.
- **FR-021**: Events MUST show local time, country or currency, category, impact,
  source, and available actual, forecast, and previous values. Impact MUST use Low,
  Medium, High, or Unknown based on a documented mapping of the provider's published
  rating: Low denotes its lowest expected market-sensitivity band, Medium its
  intermediate band, and High its highest band, not a measured price effect or
  prediction. The legend MUST disclose this basis and event details MUST retain the
  original rating and source. Missing or unmappable ratings are Unknown and MUST NOT
  be guessed from the category. Missing actual/forecast/previous values MUST display
  "Not provided"; use "Pending" for an actual only when the source identifies a release
  as pending. Never substitute zero, an inferred consensus, or a retrieval timestamp
  for missing event data; preserve supplied units and distinguish reported zero.
- **FR-022**: Users MUST be able to filter by date range, country/currency, category,
  and impact, and choose a display time zone.
- **FR-023**: Time conversion MUST preserve the event instant through daylight-saving
  transitions and time-zone preference changes.
- **FR-024**: Revisions, cancellations, and stale or cached event lists MUST be
  identified.

#### Portfolio tracker

- **FR-025**: Users MUST be able to record, edit, and remove dated purchase and sale
  transactions with asset, quantity, unit price, currency, and optional transaction
  fees.
- **FR-026**: The portfolio MUST calculate current value, realized and unrealized
  profit/loss, and allocation in a chosen base currency when required quotes and
  conversion rates are available; realized profit/loss MUST use the stated FIFO cost
  basis.
- **FR-027**: Every valuation MUST expose price/conversion freshness and preserve a
  last-known value offline without presenting it as current.
- **FR-028**: Portfolio information MUST persist across restarts and support a
  user-controlled export and recovery path. Invalid quantities, prices, fees, or sales
  beyond owned holdings MUST be rejected with a reason and no ledger change; edits
  that invalidate later sales MUST require correction before saving. Missing conversion
  rates MUST show an incomplete valuation, not assume a rate of one. A corrupt or
  unreadable saved portfolio MUST show a recovery-required state without overwriting
  it or fabricating empty holdings. Offer restoration from a user-selected validated
  backup/export; validate before replacement, preserve the original for recovery, and
  require explicit confirmation. Failed restoration MUST leave the original untouched
  and show an actionable error; other dashboard views MUST remain usable.
- **FR-029**: The portfolio MUST NOT place trades, connect to brokerage accounts, or
  share holdings externally by default. Holdings and transactions MUST remain in
  dedicated local portfolio storage and user-requested portfolio backups/exports, not
  preferences, market caches, diagnostic payloads, or public links. Exports MUST require
  an explicit user action and disclose their personal content and protection status.
  Quote requests may send the selected symbol but MUST NOT send holdings, quantities,
  transaction history, or portfolio identity. Any external briefing use of portfolio
  data requires the separate, report-specific scope preview and consent in FR-046.

#### Alert engine

- **FR-030**: Users MUST be able to create, edit, disable, and remove price,
  percentage-movement, volume-spike, exchange-open/close, breaking-news, and
  economic-event rules for supported data.
- **FR-031**: A rule MUST include its scope, condition, active state, and optional
  quiet period.
- **FR-032**: Repeated conditions MUST NOT generate duplicate alerts during the
  configured quiet period; users MUST be able to review fired and skipped evaluations.
- **FR-033**: An alert MUST identify its condition, observed value, source, and time;
  unavailable information MUST be reported as not evaluated.

#### Market correlation viewer

- **FR-034**: Users MUST be able to select comparisons for gold/USD, oil/equity
  indices, Bitcoin/Nasdaq, and forex pairs and define custom pairs from supported
  instruments.
- **FR-035**: A comparison MUST identify its period, aligned interval, observation
  count, sources, and relationship measure. The initial measure MUST be Pearson
  correlation of aligned simple period returns, not price levels. A return is the
  current closing value divided by the previous closing value, minus one; each paired
  return MUST span the same normalized interval boundaries and timestamps; units and
  adjustment basis MUST be consistent within each series, not necessarily equal
  between different instruments. Use at least 30 valid paired returns.
- **FR-036**: Missing, stale, or insufficient observations MUST be disclosed and MUST
  NOT support an unqualified correlation claim. Exclude missing, duplicate-unresolved,
  incompatible, or non-finite observations and returns with a non-positive denominator;
  do not interpolate, forward-fill, or bridge missing intervals. Report exclusions and
  retained sample count. Fewer than 30 paired returns, or zero variance in either
  return series, MUST show "Insufficient data" with a reason and no coefficient.
- **FR-037**: Users MUST be able to view paired historical series and a relationship
  summary for the selected period.

#### Globe and market-impact features

- **FR-038**: The globe MUST show supported exchange locations, time zones, market
  state, and daylight boundary, with interactive selection and a map fallback.
- **FR-039**: Users MUST be able to disable auto-rotation and nonessential animation;
  the dashboard MUST remain usable without 3D support.
- **FR-040**: Market-impact layers MUST support selected geopolitical, earthquake,
  severe-weather, shipping, technology/cyber, and infrastructure events only where a
  vetted source and display right are available.
- **FR-041**: Each event MUST identify source, event time, category, severity basis,
  location precision, and confidence/freshness where provided.
- **FR-042**: Estimated market relevance MUST be labelled as an estimate, include
  rationale and uncertainty, and MUST NOT be presented as proven causation, investment
  advice, or a guaranteed prediction.

#### AI briefing panel

- **FR-043**: With explicit user opt-in, briefings MUST support morning, closing,
  overnight, Friday-close, Sunday-preview, and Monday-outlook report types.
- **FR-044**: Reports MUST cover applicable overnight moves, major headlines, futures,
  calendar events, winners/losers, and sector performance when inputs are available.
- **FR-045**: Material factual claims MUST link to supporting information; missing or
  conflicting data MUST be disclosed.
- **FR-046**: Users MUST be able to review data scope, estimated cost, and external
  sharing before generation; portfolio information MUST require separate consent
  before any external sharing. Consent MUST apply to the particular report and
  selected portfolio fields; it MUST NOT authorize sending credentials, private
  settings, or unrelated portfolio records.
- **FR-047**: Users MUST be able to set a spending/usage limit and disable automatic
  generation. The initial spending limit MUST apply to each report, in the displayed
  provider billing currency, and cover all provider-billed input, output, and other
  generation usage, excluding unrelated subscription charges. Show the price basis,
  estimate, and enforceable upper cost bound before consent; generation MUST be
  blocked if that bound is unknown or exceeds the limit. Record estimated and actual
  charged usage/cost when available, otherwise explicitly mark actual cost unknown.
  Retries MUST NOT bypass or reset the report's budget; no automatic retry may incur
  additional unapproved charges.

#### Responsive workspace

- **FR-048**: The default dashboard MUST use one main window; all feature views MUST
  remain available in that mode.
- **FR-049**: As a release-wide requirement, the main window and all feature views
  MUST adapt to work areas as small as 800×500; side panels MUST collapse or move
  instead of being merely squeezed or clipped.
- **FR-050**: Users MUST be able to detach the market overview, historical charts,
  economic calendar, and portfolio views into separate windows and reattach them
  without losing their current selection or filters; detaching a view MUST NOT launch
  another dashboard instance.
- **FR-051**: A detached view MUST share current data and updates with the main
  dashboard; showing the same provider and instrument in multiple windows MUST NOT
  cause duplicate provider polling during one refresh cycle.
- **FR-052**: The user's workspace layout and detached-window placement MUST be saved
  and restored across restarts; if a saved display is unavailable, the view MUST
  return within a currently visible work area.
- **FR-053**: Closing a detached view MUST NOT close or minimize the main dashboard.
- **FR-054**: Primary information and controls MUST remain visible and keyboard
  accessible at supported high-DPI display scaling.
- **FR-055**: New and changed views MUST use the dashboard's consistent spacing,
  colour palette, and typography, with a dark-mode-first default.

### Key Entities

- **Instrument**: A supported currency pair, cryptocurrency, commodity, index, or
  other market item with identity, currency/unit, and source coverage.
- **Observation**: A timestamped market value or interval measurement with instrument,
  source, unit, and freshness.
- **Exchange session**: An exchange's local trading state and schedule for a date.
- **Economic event**: A scheduled or completed release with source, location,
  category, time, impact, values, and revision state.
- **Portfolio transaction**: A user-owned dated acquisition or disposal with asset,
  quantity, price, currency, and optional fees.
- **Alert rule**: A user-defined condition, scope, state, quiet period, and evaluation
  history.
- **World event**: A sourced event with category, time, location, severity,
  confidence, and any separate market-relevance estimate.
- **Briefing**: A period- and type-specific summary linked to its supporting
  information and user cost/privacy settings.
- **Workspace layout**: The user's arrangement of attached and detached views,
  including saved display placement for restoring or safely relocating windows.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: During a 15-minute workload with five concurrent fixture-backed refreshes
  on 30-second cycles, each processing 100 normalized records, while two active map
  overlay layers each display 100 markers, 95% of user navigation and input actions
  complete within 250 ms, and no interaction stall exceeds one second.
- **SC-002**: Users can identify source and last successful update for every displayed
  externally sourced value; in fault-injection tests, 100% of failed-source views show
  a non-live state.
- **SC-003**: Users can reach historical data for all four required asset classes;
  100% of proxy-backed views identify the proxy and do not call it the underlying
  index or commodity. The chart release gate requires at least one verified
  instrument in each class, including an explicitly labelled proxy if necessary.
  Exercise every offered range/interval combination against its catalog bounds and
  a missing-history fixture; an unavailable provider keeps the gate unresolved,
  rather than counting an unavailable panel as successful chart coverage.
- **SC-004**: In test events spanning at least five time zones and both daylight-saving
  transition directions, all displayed event instants match expected local times.
- **SC-005**: Portfolio values and profit/loss match reviewed test ledgers to the
  displayed currency precision, and saved records remain available after restart and
  offline launch.
- **SC-006**: Each supported alert fixture produces no more than one notification per
  configured quiet period; unavailable-input fixtures are reported as not evaluated.
- **SC-007**: Correlation fixtures report the expected coefficient within 0.01 and
  identify period, observation count, and missing-data limitations. Include reviewed
  Pearson simple-return fixtures with exactly 30 valid pairs, fewer than 30 pairs,
  missing/incompatible intervals, and zero variance; the latter insufficient-data
  cases MUST NOT display a numeric coefficient.
- **SC-008**: Each member of a cohort of at least 20 market-monitoring desktop users
  MUST attempt all four P1 workflows: select an exchange and identify its state and
  freshness; select an instrument and chart period and inspect a timestamped value;
  filter an economic event and identify its chosen local time; and record a purchase
  and partial sale, reopen the portfolio, and identify remaining holdings and
  profit/loss freshness. Use the same reviewed fixture data, task instructions, and
  introductory orientation for every participant; no task-specific help is allowed.
  A participant succeeds only by completing all four workflows correctly without
  assistance. At least 90% of the entire cohort MUST succeed (at least 18 of 20 when
  the cohort is 20); incomplete or assisted attempts count as failures. Record cohort
  size, experience, environment, per-task results, and aggregate participant results.
- **SC-009**: Briefing tests link every factual market/event claim to its supporting
  information, exclude portfolio data without explicit consent, and remain within the
  user's configured per-report spending limit on the FR-047 cost basis. Unknown or
  over-limit upper bounds MUST block submission; include a retry fixture to verify
  that cumulative charges for one report do not bypass its limit.
- **SC-010**: Users retain access to exchange status when the globe is unavailable,
  and a usability test confirms the fallback exposes the same exchange information.
- **SC-011**: At work areas of 800×500, 1366×768, and 3440×1440, users can reach 100%
  of the primary workflow for each of the ten in-scope user stories without clipping;
  for a feature withheld by a release gate, its unavailable or fallback state remains
  reachable. Panels collapse or move when needed instead of merely shrinking.
  The primary control denominator is every navigation, selection, action, and result
  control needed for these sequences, including status details and confirmation
  dialogs: US1 region filter -> exchange selection -> state/activity/freshness;
  US2 instrument/range/interval -> value inspection; US3 event filters/time zone ->
  local-time/value details; US4 portfolio/base currency -> transaction entry/save ->
  holdings/profit/loss; US5 rule creation/enable -> evaluation history; US6 pair/period/
  interval -> series/coefficient or insufficient-data reason; US7 detach -> save layout
  -> reattach/restore -> detach again and close detached view; US8 motion control -> exchange selection
  -> equivalent map fallback; US9 layer/event selection -> provenance/relevance
  details; US10 report type/scope/budget -> consent -> generate/cancel -> attributed
  report or failure. The same control set is the SC-012 high-DPI denominator.
- **SC-012**: At 150% and 200% display scaling, 100% of primary information and
  controls for the ten in-scope user stories remain visible and keyboard accessible.
- **SC-013**: In 20 save-and-restore test runs, detached views return to their saved
  placement when the display is available and remain fully within a visible work area
  when it is not.
- **SC-014**: Across 100 refresh cycles with the same provider and instrument shown
  in attached and detached views, no duplicate provider polling occurs within a
  cycle.
- **SC-015**: In 20 detached-view close tests, the main dashboard remains open and is
  not minimized.
- **SC-016**: A visual consistency review finds that 100% of views included in the
  release use the dashboard's established spacing, colour palette, and typography,
  with dark mode as the default.

## Assumptions

- The primary user is an individual desktop user; cloud accounts, brokerage
  connectivity, and trade execution are out of scope.
- The existing dashboard is extended rather than replaced by a web or mobile product.
- The initial portfolio release uses FIFO cost basis for realized profit/loss, records
  transaction fees when entered, and is not a tax report; dividends, derivatives, and
  corporate actions are outside its initial scope.
- Free provider access is for evaluation unless current terms explicitly authorize the
  intended display and distribution.
- Market activity and liquidity are not interchangeable; activity proxies are
  explicitly labelled.
- Portfolio information is local by default. External briefing generation is disabled
  until the user opts in.
- Provider prices, quotas, rights, and scores are planning inputs and must be
  reconfirmed before release.
- The priority scores and phase durations are estimates to refine during planning and
  user research.
- The initial minimum supported work area is 800×500; work areas below that are not
  guaranteed in this release. The responsive validation matrix uses 1366×768 as a
  typical laptop size, 3440×1440 as a widescreen size, and 150% and 200% display
  scaling.
- The dashboard remains single-window by default. The market overview, historical
  charts, economic calendar, and portfolio views are the initial detachable set.
- The existing dashboard's spacing, colour palette, typography, and dark-mode-first
  appearance are the baseline visual system for new views.
- The SC-001 performance profile uses fixture data only: five concurrent refreshes
  every 30 seconds, 100 normalized records per refresh, and two map overlay layers
  with 100 markers each during the 15-minute measurement.
- No clarification items remain; where provider or licensing facts are not confirmed,
  planning must verify them rather than assume a value.
