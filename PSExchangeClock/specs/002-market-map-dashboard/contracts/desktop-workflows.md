# Desktop Workflow Contract

This feature adds no web service or new public PowerShell command. It defines
user-visible behavior for the existing desktop application and its external data.

## Shared Behavior

- Existing countdown, exchange, market/news, map, preference, and notification
  workflows remain available unless a specific feature is deliberately retired with
  a maintenance or user-value reason.
- Each displayed external value identifies its source and update time, or clearly
  reports unavailable information. Delayed, proxy, partial, and cached values are not
  presented as live.
- A failure or rate limit from one source does not block unrelated data or controls.
  Cached values retain their original source timestamp and visible stale status.
- No paid data subscription or continuously operated service is required for the
  core workflows.
- Status is understandable without colour alone; existing keyboard and contrast
  behavior is preserved.

## Workflows

| Workflow | User action | Visible result |
|---|---|---|
| Exchange status | Review supported global exchanges | Open/closed state, local time, next expected open/close, and source-backed uncertainty where schedules are incomplete |
| Market overview | Review indices, forex, cryptocurrencies, commodities, and news | Available information with source and freshness; reference rates and proxy instruments are labelled accurately |
| Initial map | View or toggle exchange, financial-centre, and time-zone layers | Each layer is independently selectable and identifies relevant source, coverage, update time, and accuracy limits |
| Source failure | Continue using the dashboard after a provider fails or is rate-limited | Unrelated views remain usable; eligible cached results remain labelled, otherwise a clear unavailable state is shown |
| Future map growth | Consider infrastructure or regional-economic overlays | Optional later work only; no first-delivery behavior depends on these layers, and each requires source-rights and maintenance review |

## Data Source Contract

- Each source has a stable identifier and documented capability, attribution,
  applicable terms, usage limits, and permitted uses in the existing source register.
- A source is not enabled for a use that is unreviewed, restricted, or not approved.
- Provider results distinguish source time from retrieval time and identify live,
  delayed, cached, partial, or unavailable status.
- Provider errors are sanitized before display or logging; secrets never appear in
  diagnostics.
- Automated tests use fixtures or mocked responses, not live public providers.
