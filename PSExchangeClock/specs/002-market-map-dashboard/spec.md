# Feature Specification: Sustainable Global Market and Infrastructure Dashboard

**Feature Branch**: `002-market-map-dashboard`

**Created**: 2026-11-21

**Status**: Draft

**Input**: User description: Refocus PSExchangeClock as a sustainable desktop market and infrastructure dashboard, preserving useful existing features and prioritizing free data, reliability, and solo-maintainer sustainability.

## Clarifications

### Session 2026-11-21

- Q: Should the listed map overlays all be treated as goals for the first delivery, or should some be phased in later? → A: First deliver exchange locations, financial centres, and time zones; treat infrastructure and economic overlays as later work.
- Q: What minimum stock-exchange coverage should the first delivery guarantee? → A: Preserve current coverage and add exchanges incrementally as free, reliable schedules permit.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Check global market activity (Priority: P1)

An enthusiast checks whether major exchanges are open, sees local trading times and
upcoming closes or openings, and gets a quick visual sense of global market activity.

**Why this priority**: Exchange status and closing times are the application's core
purpose and provide value even when optional data sources are unavailable.

**Independent Test**: Review a representative set of supported exchanges during open,
closed, holiday, and daylight-saving periods and verify the displayed state and local
times against their published schedules.

**Acceptance Scenarios**:

1. **Given** supported exchange schedule data is available, **When** a user opens the
   market overview, **Then** each listed exchange shows its open or closed state and
   the next expected close or open in its local time.
2. **Given** an exchange schedule is uncertain or unavailable, **When** a user views
   that exchange, **Then** the uncertainty or missing status is clear rather than
   presented as a confirmed live state.
3. **Given** an exchange is open or closed, **When** a user checks its state, **Then**
   the distinction is understandable without relying on colour alone.
4. **Given** an exchange is currently supported, **When** the application is updated,
   **Then** its coverage remains available; additional exchanges are added only as
   free, reliable schedule data permits.

---

### User Story 2 - Review market information (Priority: P1)

A market observer reviews available major indices, forex, cryptocurrency, and
commodity information alongside financial news aggregated from free sources, without
needing a professional trading workflow.

**Why this priority**: A useful market snapshot complements exchange status while
keeping the product focused on observation and learning.

**Independent Test**: With representative available and unavailable sources, inspect
each supported market category and news list for understandable values, source
information, freshness, and clear unavailable states.

**Acceptance Scenarios**:

1. **Given** free-source data is available, **When** a user opens a market category,
   **Then** live or near-real-time information is shown where the source permits it,
   with its source and update time.
2. **Given** a source provides delayed, estimated, or cached information, **When** a
   user reviews it, **Then** its status is distinguishable from a current observation.
3. **Given** a market or news source is unavailable, **When** a user reviews other
   categories, **Then** unaffected information remains accessible.
4. **Given** information is displayed in a market or news view, **When** the user
   reviews it, **Then** its source and update time are shown or its unavailable status
   is explicit.

---

### User Story 3 - Explore markets and geography on the map (Priority: P1)

A user explores exchange locations, financial centres, and time zones on the map, with
infrastructure overlays considered for later increments.

**Why this priority**: A distinctive, informative map differentiates the application
and connects financial activity with its geographic context.

**Independent Test**: Select and clear available map layers, inspect representative
locations or regions, and confirm their source, coverage, and freshness are apparent.

**Acceptance Scenarios**:

1. **Given** exchange-location data is available, **When** a user opens the map,
   **Then** supported exchanges are shown at their geographic locations.
2. **Given** a map layer is available, **When** a user selects or clears it, **Then**
   that layer can be shown or hidden independently of other layers.
3. **Given** a layer has limited coverage, uncertain locations, or unavailable data,
   **When** a user inspects the map, **Then** the limitation is not represented as
   complete or exact coverage.
4. **Given** suitable data exists for an initial map category, **When** a user opens
   the layer selector, **Then** that category appears as an independently selectable
   overlay with practical source, reuse, coverage, update, and accuracy information.
5. **Given** no suitable public data exists for a category or a layer fails, **When**
   a user views the map, **Then** the category or layer is clearly identified as
   unavailable and unrelated layers remain usable.

---

### User Story 4 - Keep using the dashboard through data problems (Priority: P1)

A user continues using the dashboard when a provider is slow, rate-limited, or offline
and can tell which information is still current, cached, or unavailable.

**Why this priority**: Free sources have variable availability; isolated failures and
honest status keep the application useful without dedicated operational support.

**Independent Test**: Make one or more sample sources unavailable and verify that the
application remains usable, unaffected views continue to work, and affected data is
clearly identified.

**Acceptance Scenarios**:

1. **Given** one source fails or limits requests, **When** the dashboard refreshes,
   **Then** the failure is visible and unrelated sources remain usable.
2. **Given** previously retrieved data remains available after a failed update,
   **When** a user views it, **Then** it is identified as cached with its last known
   update time.
3. **Given** the application is updated, **When** an existing user returns to core
   workflows, **Then** useful established behavior remains available unless a specific
   removal has been justified by unreasonable maintenance cost or lack of user value.
4. **Given** a user relies on core workflows, **When** they use the application without
   a paid data subscription or continuous operational support, **Then** those workflows
   remain available using free sources or clear offline and unavailable states.
5. **Given** a maintainer checks an active data source, **When** they consult the
   project's concise source information, **Then** they can find its reuse terms,
   coverage, update expectations, and important limitations.
6. **Given** a data source is no longer suitable, **When** the maintainer replaces or
   retires it, **Then** unrelated market categories and core workflows remain available.

### Edge Cases

- An exchange changes its schedule, observes a holiday, or crosses a daylight-saving
  boundary.
- A free source delays updates, returns partial information, or imposes a usage limit.
- Several sources fail at once, but others continue to provide information.
- A map source has incomplete geographic coverage, low location precision, or changed
  reuse terms.
- An instrument, region, or overlay has no suitable public data source.
- A displayed value is cached, estimated, or based on a proxy rather than a direct
  observation.
- The application starts without an internet connection.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The application MUST preserve useful existing core workflows, including
  exchange countdown and status, market views, news, maps, preferences, and
  notifications, unless a specific feature is deliberately retired for unreasonable
  maintenance cost or lack of user value.
- **FR-002**: Users MUST be able to review the open or closed state, local time, and
  expected next opening or closing for supported global exchanges. Existing exchange
  coverage MUST be preserved; new exchanges MAY be added incrementally when free,
  reliable schedule data permits.
- **FR-003**: The market overview MUST support available information for major indices,
  forex, cryptocurrencies, commodities, and aggregated financial news, with live or
  near-real-time information where a source makes it available.
- **FR-004**: Displayed external information MUST identify its source and update time,
  or clearly state when that information or its freshness is unavailable.
- **FR-005**: The application MUST distinguish current observations from delayed,
  estimated, proxy, and cached information.
- **FR-006**: The application MUST prioritize free data services and public datasets, respect
  their published usage limits and reuse terms, and MUST NOT require paid providers for
  core workflows.
- **FR-007**: A failure or rate limit affecting one source MUST NOT prevent users from
  accessing information from unrelated available sources. Replacing or retiring a
  source MUST NOT require removing unrelated market categories.
- **FR-008**: The initial map MUST support exchange locations, global financial
  centres, and time zones as user-selectable overlays.
- **FR-009**: Users MUST be able to show or hide each available map overlay without
  removing unrelated layers.
- **FR-010**: Later increments MAY add user-selectable overlays for major datacentres,
  internet exchange points, undersea cables, power infrastructure, transportation
  networks, and regional economic indicators when suitable public data and maintainer
  capacity justify them.
- **FR-011**: Each map data source MUST have clear practical attribution or reuse
  information and disclose relevant coverage, update timing, and accuracy limits.
- **FR-012**: Missing or unavailable map data MUST NOT be presented as comprehensive
  coverage, and failure of one layer MUST NOT make unrelated layers unusable.
- **FR-013**: Market state and data status MUST remain understandable without relying
  on colour alone.
- **FR-014**: Core workflows MUST NOT depend on dedicated operations, continuous
  support, or expensive infrastructure.
- **FR-015**: Documentation and user-facing status MUST be concise and actionable for a
  single maintainer and the intended users.

### Out of Scope

- Automated trading, brokerage connections, or professional trading workflows.
- Portfolio management or personal investment recommendations.
- Regulatory reporting, detailed financial reporting, institutional-grade analytics,
  or financial auditing.
- Enterprise user management or complex financial compliance features.

### Key Entities

- **Exchange**: A market venue with a name, geographic location, local time zone, and
  published operating schedule.
- **Market observation**: A market value or state with its subject, source, observation
  time, and freshness or availability status.
- **News item**: A financial headline with its publisher, publication time, and source
  reference.
- **Map overlay**: A geographic dataset or service with a subject category, coverage,
  source, update timing, and accuracy limits.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: At least 90% of a test group of 10 or more intended users can determine
  whether five representative currently supported exchanges are open or closed and
  identify their next expected open or close within two minutes.
- **SC-002**: Every displayed market or news item in a representative acceptance check
  shows a source and update time, or an explicit unavailable status.
- **SC-003**: When any one source is unavailable in a failure test, all unrelated
  available core views remain usable and affected information is clearly identified.
- **SC-004**: At least 90% of a test group of 10 or more intended users can enable or
  disable an available map overlay and identify its source within two minutes.
- **SC-005**: The initial map includes exchange locations, financial centres, and time
  zones; later infrastructure and regional-economic layers MAY be added only when
  suitable public data and maintainer capacity justify them. No core workflow requires
  a paid data subscription.
- **SC-006**: A maintainer can determine the source, reuse terms, coverage, and update
  expectations for every active external data source from concise project
  documentation within ten minutes.
- **SC-007**: Replacing or retiring one external data source does not require a paid
  provider or removal of unrelated core market categories.

## Assumptions

- The existing application is the starting point; this specification guides future
  work and does not call for a rewrite or removal of completed functionality.
- Existing project records and behavior define the exact baseline of currently
  implemented features; this specification preserves them where practical.
- Free market sources may be delayed, rate-limited, or incomplete, so real-time
  availability is not guaranteed for every instrument or category.
- Geographic coverage and detail depend on suitable public data, its reuse terms, and
  the data publisher's stated limitations.
- This specification sets the narrower direction for future planning; broader ideas
  in older planning documents are not commitments unless they fit this scope.
