# Data Model: Global Market Intelligence Release

This is a logical model for the feature; storage is not prescribed for every entity.
Use SQLite for the local portfolio ledger. Provider cache records may use SQLite or a
bounded file cache after measurement. Never persist credentials with these records.

## Entity Definitions

### Instrument

| Field | Type | Rules |
|---|---|---|
| `instrumentId` | stable string | Required; unique within normalized catalog. |
| `symbol` | string | Required; retain provider symbol separately when it differs. |
| `displayName` | string | Required; user-facing identity. |
| `assetClass` | enum | `forex`, `crypto`, `commodity`, `index`, `equity`, or supported extension. |
| `quoteCurrency` | ISO currency code | Required when meaningful; `unit` covers non-currency measures. |
| `unit` | string | Required for non-currency quantities, such as troy ounce or index points. |
| `isProxy` / `proxyFor` | boolean / instrument reference | If proxy-backed, identify it and never label it as the underlying. |
| `sourceIds` | collection | References eligible sources and their capabilities/rights. |

### Data Source and Source Status

`DataSource` records source identity, API/capability class, attribution, quota policy,
terms-review status and date, approved display/cache/retention uses, and credential
reference (never the secret itself). A source without approved rights is not eligible
for display or persistence.

### Credential Reference

`CredentialReference` is non-secret metadata that identifies a provider credential
through an opaque application key, such as a source ID and credential purpose. The
reference may be stored with provider configuration; the secret value, username when
sensitive, and vault payload must not be stored in `DataSource`, preferences, cache,
portfolio records, logs, fixtures, or exports. The secret itself lives in Windows
Credential Manager by default, an explicitly selected SecretManagement vault, or the
existing Windows DPAPI-protected CLIXML map of `SecureString` values. A missing,
inaccessible, or corrupt credential is a configuration state that requires user
action, not an empty or successful secret.

`SourceStatus` records source ID, `live`/`delayed`/`cached`/`partial`/`unavailable`,
last attempt, last success, last error category, retry time, and affected instruments
or event types. Error details must be sanitized.

### Market Observation

| Field | Type | Rules |
|---|---|---|
| `observationId` | stable ID | Unique per source/instrument/time/interval/value revision. |
| `instrumentId`, `sourceId` | references | Required. |
| `observedAtUtc` | UTC instant | Source event/period timestamp; not retrieval time. |
| `retrievedAtUtc` | UTC instant | When the application fetched the record. |
| `interval` | enum/string | Tick, minute/day period, or source-specific interval; must be explicit. |
| `open`, `high`, `low`, `close`, `value` | decimal values | At least one value; OHLC values satisfy high >= low and encompass open/close. |
| `volume` | decimal, nullable | Unit and interval must be known before comparisons. |
| `currency`, `unit` | string | Preserve source meaning and display precision. |
| `adjustmentBasis` | enum/string, nullable | Required when adjusted price series are provided. |
| `freshness`, `isProxy` | enum/boolean | A stale value retains its original timestamps; proxy identity is explicit. |

### Exchange and Exchange Session

`Exchange` has stable exchange ID, name, region, IANA time-zone ID, source, and
supported instruments. `ExchangeSession` has exchange/date, absolute open/close
instants, local session label, state (`open`, `closed`, `pre-market`, `break`,
`holiday`, `unknown`), exception/holiday source, and retrieval/update timestamps.
Intervals may cross midnight; daylight-saving transitions must resolve via the zone
identifier, not fixed UTC offsets.

### Economic Event

| Field | Type | Rules |
|---|---|---|
| `eventId` | stable source ID or generated composite | Required and deduplicated with source identity. |
| `sourceId`, `sourceUrl` | reference/string | Required for provenance. |
| `name`, `country`, `currency` | string | Name required; country/currency may be absent but must not be inferred silently. |
| `category`, `impact` | enum/string | Category normalized; retain original source classification. |
| `scheduledAtUtc` | UTC instant | Required when scheduled; preserve source zone when supplied. |
| `actual`, `forecast`, `previous` | decimal/string, nullable | Preserve units and source-provided values. |
| `revisionState` | enum | `scheduled`, `revised`, `cancelled`, `released`, `unknown`. |
| `updatedAtUtc`, `retrievedAtUtc` | UTC instants | Distinguish source update from application retrieval. |

### Portfolio, Transaction, Lot, and Valuation

`Portfolio` stores ID, name, base currency, local-only setting, and creation/update
times. A portfolio has many transactions and valuations.

`PortfolioTransaction` contains ID, portfolio ID, instrument ID, side (`buy`/`sell`),
transaction time, positive quantity, positive unit price, currency, optional fee and
fee currency, source/note, and creation/update time. A sell cannot exceed available
owned quantity in the initial long-only scope. Edits/deletions that would invalidate
later sells must be rejected or require a clear dependent-transaction correction flow.

`CostLot` is derived from buys and sells using FIFO, not an independently editable
source of truth. Realized P/L consumes oldest open lots first. Fees are included in
cost/proceeds when entered and converted with a timestamped rate; rounding occurs at
display precision, not while accumulating ledger quantity/value.

`PortfolioValuation` records valuation time, instrument quantity, price observation
ID, FX observation ID when conversion is required, base currency, market value,
realized/unrealized P/L, freshness, and calculation version. It must not be presented
as live if either price or conversion data is stale/unavailable. Do not log or export
transactions by default; export is an explicit user action.

### Alert Rule and Evaluation

`AlertRule` stores ID, type, scope/instrument/event filter, operator, threshold or
condition parameters, active state, optional quiet period, and created/updated times.
Types include price, percent movement, volume spike, open/close, breaking news, and
economic event. Values carry units; a volume rule records its comparison baseline.

`AlertEvaluation` stores rule ID, evaluation time, `fired`/`suppressed`/`notEvaluated`
state, input observation/source IDs, observed value, reason, and optional notification
ID. Evaluation inputs that are stale, missing, or rights-ineligible result in
`notEvaluated`, not a successful no-match.

### World Event and Market-Relevance Estimate

`WorldEvent` stores source ID, category, event/update/retrieval time, coordinates and
precision, source severity, confidence where supplied, attribution, and update state.
`MarketRelevanceEstimate` is separate and stores method/version, affected market,
score, rationale, uncertainty, evidence IDs, and generated time. It is labelled as an
estimate and never as proven causation.

### Briefing, Evidence, and Cache Record

`Briefing` stores type, period, input categories, generation time, provider/model,
estimated and actual usage/cost, consent record, validation status, and retention
expiry. `BriefingEvidence` links a claim/evidence ID to source record, URL, timestamp,
and freshness. The initial default excludes portfolio data.

`CacheRecord` wraps a normalized record with cache key, source, fetched time, source
timestamp, expiry, rights decision, payload version, and status. Cache size and
retention are bounded; expired or unlicensed records are not presented as current or
reused outside their permitted purpose.

### Workspace Layout and View Placement

`WorkspaceLayout` stores the user's last saved arrangement, a schema version, and save
time. It contains the main-window placement and one `ViewPlacement` per supported
detachable view. Initially, these are the market overview, historical charts,
economic calendar, and portfolio views; other views remain in the main window. Store
workspace settings with user preferences, not in the portfolio ledger or market-data
cache.

`ViewPlacement` identifies a stable view ID, whether it is attached or detached,
saved window bounds and show state, coordinate-space identifier, monitor identity,
DPI at save time, and the monitor/work-area geometry used for the placement. It may
also retain view-specific selection/filter state required by the desktop workflow.
It must not contain provider credentials, market records, or portfolio transactions.

On restore, ignore unsupported view IDs and validate placement against the currently
available work areas. If a saved display is unavailable or the stored placement is
outside all visible work areas, move the view into a visible work area before showing
it. A layout schema change must be versioned and migrated or replaced by the safe
default layout; invalid placement data must never leave a window unreachable.
Persisted bounds must use one documented coordinate space and be converted using the
target display's scale; do not combine WPF device-independent dimensions with raw
physical-pixel monitor rectangles.

## Relationships and State

- One `Instrument` may have many observations and source-specific symbols.
- One `Exchange` has many dated sessions; session times use the exchange's time zone.
- One `EconomicEvent` belongs to one source and may have a revision history.
- One `Portfolio` has many transactions and valuations; each valuation references the
  price and conversion observations used in its calculation.
- One `AlertRule` has many evaluations; one fired evaluation may create one
  notification, subject to quiet-period deduplication.
- One `WorldEvent` may have zero or more independent relevance estimates.
- One `Briefing` has many evidence links and an explicit consent/cost context.
- One `WorkspaceLayout` has one main-window placement and many view placements.
- A `ViewPlacement` belongs to one workspace layout and exactly one supported
  detachable view.
- Source status transitions are attempt -> live/partial, or attempt -> cached/
  unavailable. Stale data never transitions to live without a successful refresh.
- Alert rules transition enabled -> disabled or removed; evaluations remain auditable
  for the configured retention period.
- A view transitions between attached and detached without creating a new dashboard
  session; closing a detached view does not close or minimize the main window.
