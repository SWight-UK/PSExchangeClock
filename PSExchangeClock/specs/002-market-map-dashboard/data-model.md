# Data Model: Sustainable Market and Infrastructure Dashboard

This is a logical model for the first delivery. It extends current catalogs and
provider results; it does not prescribe a new database or require persistence beyond
the existing local cache and source register.

## Entities

### Exchange

| Field | Meaning | Validation |
|---|---|---|
| `exchangeId` | Stable exchange identifier, currently based on the exchange code | Required and unique; retain existing identifiers |
| `name`, `symbol` | Display name and short label | Name required; symbol may be absent |
| `country`, `city`, `region` | Geographic and display grouping | Country required; do not infer missing values |
| `timeZoneId` | Exchange's civil time-zone identifier | Required and resolvable on the supported platform |
| `openTimeLocal`, `closeTimeLocal` | Regular session schedule | Valid local times; preserve existing break times where present |
| `latitude`, `longitude` | Exchange location | Optional pair; latitude -90..90 and longitude -180..180 |
| `sourceId` | Schedule provenance | Must reference a reviewed source permitted for display |

The existing catalog contains 20 exchange entries and remains the baseline. New
identifiers or schedules do not replace existing entries without a justified
maintenance decision.

### Exchange Session

A calculated, time-specific view of an exchange schedule.

| Field | Meaning |
|---|---|
| `exchangeId`, `sessionDate` | Exchange and local trading date |
| `state` | `open`, `closed`, `pre-market`, `break`, `holiday`, or `unknown` |
| `timeZoneId`, `localTime` | Local display context |
| `openAtUtc`, `closeAtUtc` | Resolved session instants, nullable when unknown |
| `sourceId`, `sourceAttribution` | Schedule provenance |

Session state is derived from the schedule, time zone, and available holiday
information. Daylight-saving transitions use the time-zone rules, not a fixed UTC
offset. Missing or unverified schedules produce `unknown`; they are not treated as
confirmed open or closed states.

### Market Instrument and Observation

An instrument identifies an item the dashboard can summarize. An observation records
one source's value or status at a particular time.

| Field | Meaning | Validation |
|---|---|---|
| `instrumentId` | Stable instrument identity | Required and unique within the supported catalog |
| `symbol`, `displayName`, `category` | User-facing identity and class | Category is forex, cryptocurrency, commodity, or index |
| `currency`, `unit` | Meaning of the value | Preserve the source's currency and unit |
| `isProxy`, `proxyFor` | Whether the observation represents a related product | Proxy identity must be explicit; never label a proxy as its underlying |
| `sourceId` | Source of the observation | Must reference an eligible source |
| `value`, `change` | Reported values | Preserve provider precision; do not invent missing values |
| `sourceTimestampUtc`, `retrievedAtUtc` | Observation time and fetch time | Keep distinct; timestamps are instants |
| `freshness` | `live`, `delayed`, `cached`, `partial`, or `unavailable` | Match the provider result; cached data retains its original source time |

Observations reference one instrument and one source. A source may return observations
for multiple instruments. FX reference rates remain distinguishable from live quotes.

### News Item

| Field | Meaning | Validation |
|---|---|---|
| `sourceId` | Publisher/feed identity | Must reference a reviewed source |
| `title`, `url` | Headline and link | Required for display; link must retain publisher destination |
| `publishedAt`, `retrievedAtUtc` | Publisher time and fetch time | Keep separate; publication time may be unknown |
| `freshness` | Current, cached, partial, or unavailable feed state | Do not imply feed completeness after failure |

Retain only the content permitted by the feed's terms; the initial workflow needs
headlines and links, not copied article text.

### Financial Centre

| Field | Meaning | Validation |
|---|---|---|
| `centreId` | Stable identity | Required and unique |
| `name`, `country`, `latitude`, `longitude` | City-level place shown on the map | Coordinates are valid geographic points |
| `exchangeIds` | Associated supported exchanges, when applicable | Each ID references an existing exchange |
| `sourceId` | Provenance for location or classification | Required; disclose curated or derived status |

For the first delivery, financial-centre markers may be a curated subset of existing
exchange cities. This avoids an additional ranking feed and does not imply a
comprehensive financial-centre ranking.

### Map Layer

| Field | Meaning | Validation |
|---|---|---|
| `layerId`, `category` | Stable layer and category identity | Unique layer ID; initial categories are exchange, financial centre, and time zone |
| `sourceId`, `attribution` | Dataset provenance and credit | Source use and reuse terms reviewed before distribution |
| `geometry` | Point, line, or boundary used for visualization | Coordinates and geometry must be valid |
| `coverage`, `accuracy`, `dataAsOf` | Known scope, uncertainty, and vintage | Show material limitations; never imply full coverage without evidence |
| `visibility`, `status` | User selection and load state | Visibility of one layer does not control unrelated layers |

Later infrastructure and regional-economic categories are optional and are not initial
delivery dependencies.

### Data Source and Source Status

Reuse the current source-register shape: unique `sourceId`, name, capability class,
attribution, quota policy, terms-review status/date, approved uses, and optional
credential reference. A credential reference is metadata only; secret values do not
belong in this entity.

Each source has a status of `unreviewed`, `reviewed`, or `restricted` for terms, and
each use (display, cache, retention, redistribution) is separately allowed or denied.
The existing source policy remains authoritative. Provider status uses `live`,
`delayed`, `cached`, `partial`, or `unavailable`; failures retain sanitized
diagnostics and do not become successful empty results.

## Relationships and Lifecycle

- An exchange has a regular schedule and may produce one session state per local date.
- Instruments have source-specific observations; sources can support many instruments.
- News items belong to one feed/source and remain linked to their publisher.
- A financial centre may group one or more exchanges.
- A map layer references one source and is independently selectable.
- A source must pass its terms review and use approvals before data is displayed,
  cached, retained, or redistributed.
- A failed refresh transitions to eligible cached data or an unavailable state; a
  failed refresh never advances the source observation timestamp.

No portfolio, trading, user-account, or transaction entities are in scope.
