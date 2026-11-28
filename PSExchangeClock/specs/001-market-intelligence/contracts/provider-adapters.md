# Provider Adapter Contract

This is an internal application boundary between provider-specific acquisition and
normalized domain records. It does not expose a new public PowerShell command or
promise a provider's external API schema.

## Responsibilities

- Declare supported instruments/event types, history depth, intervals, quota policy,
  attribution text, and approved display/cache/retention rights.
- Accept a bounded request with an explicit symbol, period, interval, and cancellation
  signal.
- Perform HTTP, parsing, and validation outside the WPF dispatcher.
- Return normalized records and source status; never update WPF controls.
- Resolve credentials through the internal credential-store contract; adapters must
  not read credentials from preferences or know which vault backend is active. Prefer
  authentication headers. If a provider requires a key in a query parameter, keep
  the secret-bearing URI transient and redact it from logs, errors, traces, and
  settings exports. Never put secrets in cache, fixtures, or exception messages.

## Normalized Result

Every successful or partial response carries:

| Field | Requirement |
|---|---|
| `sourceId` | Stable provider identifier. |
| `sourceName` | Display name and required attribution. |
| `retrievedAtUtc` | Application retrieval instant. |
| `sourceTimestampUtc` | Observation/event timestamp, when available. |
| `freshness` | `live`, `delayed`, `cached`, `partial`, or `unavailable`. |
| `records` | Validated normalized observations/events; may be empty only with an explicit status. |
| `warnings` | Sanitized schema, partial-data, stale, or rights limitation. |

Market observations additionally identify `instrumentId`, provider symbol, interval,
currency/unit, OHLC/value, volume when available, adjustment basis, and proxy status.
Economic events additionally retain stable source ID, UTC instant, source time zone,
category, impact, actual/forecast/previous values, revision state, and source URL.
World events carry category, location precision, event time, source severity, and
confidence where provided.

## Failure and Concurrency Semantics

- Timeout, cancellation, rate limit, authentication failure, invalid payload, and
  unsupported instrument are distinct outcomes.
- A failed refresh may return an eligible last-known record, but it must retain its
  original source and observation timestamps and use `cached`/`partial` status.
- Empty results are not success-shaped defaults; return explicit unsupported, no-data,
  or unavailable status with a user-visible explanation.
- Enforce per-source concurrency and request budgets; deduplicate identical in-flight
  requests and cancel obsolete work.
- Retry only transient failures with bounded backoff. Do not retry expired credentials,
  invalid schema, denied terms, or unsupported products indefinitely.
- Apply source-specific rights before display, retention, export, or downstream
  briefing inclusion. Unknown rights mean disabled for the affected use.

## Validation Expectations

Adapter tests use saved fixture responses and verify parsing, units, timestamps,
attribution, deduplication, revisions, rate limits, redaction, and failure status.
Routine tests make no uncontrolled live API calls. Live smoke tests are optional,
manual, credential-safe, and restricted to a provider-approved plan.
