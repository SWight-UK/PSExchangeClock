# Research: Sustainable Market and Infrastructure Dashboard

**Date**: 2026-11-21

## Decisions

### Existing application and source controls

**Decision**: Extend existing providers, source-rights policy, refresh coordinator,
catalogs, and map presentation. Do not introduce a new provider framework or hosted
service. Treat the current source register as authoritative; do not enable a source
for display, caching, or retention until its applicable terms and permissions have
been reviewed.

**Rationale**: The repository already has provider result/capability helpers,
source-specific use approvals, refresh coordination, and offline fixtures. The current
[data-source register](../../Data/data-source-register.json) marks most listed market
and map sources unreviewed; the [source policy](../../Private/Domain/SourcePolicy.ps1)
denies unreviewed or unapproved uses. Preserving that gate prevents a free endpoint
from being mistaken for permission to display or retain its data.

**Alternatives considered**: Replacing all providers or bypassing source-rights checks
would increase maintenance and licensing risk without improving the user workflow.

### Exchange schedules and market data

**Decision**: Preserve the existing 20-exchange catalog and calculate session state
from curated local schedules. Verify schedule data against exchange-published
information and keep unknown or unverified schedules visibly uncertain. Add exchange
coverage only when a reliable, reusable schedule source is available.

Use the existing provider adapters for market categories. Treat Frankfurter and ECB
rates as reference FX data, not live quotes. Keep index and commodity proxies
explicitly labelled as proxies. Any other market feed remains conditional on its
source-specific display, cache, retention, attribution, and quota review.

**Rationale**: The [exchange catalog](../../Data/exchange-data.json) already contains
20 exchanges, while the repository's design notes report that holiday data is
incomplete. The reviewed Frankfurter documentation describes rates from central-bank
and other official sources and explicitly says they are reference rates, not live
market quotes. Its sources update once or a few times per day.

Official pages reviewed:

- [Frankfurter](https://frankfurter.dev/): no key required; reference rates, with
  source-specific publication cadence.
- [Alpha Vantage support](https://www.alphavantage.co/support/#api-key): the free
  service documents request limits, and real-time or 15-minute-delayed US market data
  is premium-only. Any use remains subject to its terms and data rights.
- [CoinGecko API documentation](https://docs.coingecko.com/): the Demo API has limited
  endpoints and rate limits; exact suitability and reuse terms require a separate
  review before enabling it.
- [CoinMarketCap API quick start](https://coinmarketcap.com/api/documentation/guides/quick-start/):
  the latest-listings endpoint accepts one currency conversion per request and uses
  the `X-CMC_PRO_API_KEY` header.
- [CoinMarketCap Basic plan comparison](https://coinmarketcap.com/academy/article/best-free-crypto-api-in-2026-free-tier-comparison):
  the 2026 free Basic plan lists 15,000 monthly credits and a 50-request/minute limit.
  Its published commercial-use permission does not allow standalone data resale or
  redistribution.

**Follow-up decision**: Use CoinMarketCap Basic only when the user supplies a key,
stored through the existing credential backend. The dashboard makes at most one
current-listings request per 15 minutes while running (up to 96/day continuously),
labels the source, retains no history, and does not redistribute provider data.
CoinGecko's keyless endpoint remains disabled for scheduled polling.

**Alternatives considered**: A universal real-time free quote feed is not assumed.
Exchange-licensed data, unofficial scraping, and mandatory user-supplied paid keys
conflict with the project's cost and maintenance constraints.

### Financial news

**Decision**: Preserve the existing curated news-feed catalog and show source,
publication time, and link. Review reuse rights for each feed before display or
retention; do not depend on republishing full article text.

**Rationale**: Feed terms differ by publisher. GDELT describes its database as free
and open, but its broad event/news metadata is not a substitute for publisher
headlines, and its raw archive is unnecessarily large for the initial desktop
workflow.

**Alternatives considered**: A centralized paid news provider or downloading the
complete GDELT archive would add cost and operational complexity without a required
user benefit.

### Initial map layers

**Decision**:

1. Keep map-only, approximate city-level exchange coordinates in
   `Data/overlays/exchange-locations.json`, separate from exchange schedule rights.
2. Represent initial financial centres as a small, project-curated subset of those
   cities; do not import paid ranking scores or imply exact venue locations.
3. Use the existing time-zone boundary catalog only after its data provenance,
   attribution, and redistribution terms are recorded and approved. Keep time-zone
   rules for schedule calculations separate from boundary visualization.
4. Do not fetch a hosted basemap or map tiles on every dashboard refresh.

**Rationale**: This meets the clarified first-delivery scope with little new data
collection. The [Natural Earth terms](https://www.naturalearthdata.com/about/terms-of-use/)
state that its map datasets are public domain. NASA's [Blue Marble SVS page](https://svs.gsfc.nasa.gov/73909/)
provides its NASA/GSFC and Reto Stockli credit; NASA media guidance requires source
acknowledgement and no implied endorsement. The [timezone-boundary-builder
repository](https://github.com/evansiroky/timezone-boundary-builder) identifies its
code as MIT-licensed and builds boundaries from OpenStreetMap data; the code license
does not replace the data license. The [OpenStreetMap copyright page](https://www.openstreetmap.org/copyright)
states that OSM data is ODbL, requires attribution, and that OSM does not provide a
free third-party tile service. Existing bundled timezone geometry is not yet listed
in the source-rights register, so its specific provenance is a release gate.

**Alternatives considered**: Importing a financial-centre ranking would add uncertain
reuse terms and ongoing updates. Treating a map-data repository's code license as the
license for its generated data would be incorrect. Depending on free public tiles
would not be a sustainable service assumption.

### Later infrastructure and economic overlays

**Decision**: Keep later layers optional and independently review each dataset before
addition. Consider OSM-derived transport, power, and datacentre data only with
attribution, ODbL obligations, coverage limitations, and provider usage limits
documented. Do not bundle or redistribute internet-exchange or undersea-cable data
until its applicable terms are verified. Evaluate regional economic indicators as
country-level or regional data only when a suitable public source and update cadence
are confirmed.

**Rationale**: Public mapping coverage varies materially by region. OSM data can be
copied and adapted with attribution and share-alike conditions, but public OSM tile
servers are not a free application backend. The available research did not verify
reuse terms for PeeringDB bulk data, TeleGeography cable data, or every existing
bundled power/cable record. These are not safe assumptions for core features.

**Alternatives considered**: Delivering every layer at once, making live public
Overpass calls part of every refresh, or bundling datasets with unverified terms would
increase data, legal, performance, and maintenance risk.

**Follow-up decision**: Add a U.S.-only datacenter layer from the
[IM3 Open Source Data Center Atlas](https://www.osti.gov/biblio/3017294), published
by PNNL and derived from OpenStreetMap. The source documents point, building, and
campus records, incomplete crowdsourced coverage, and the Open Database License
(ODbL) 1.0. Bundle only point and campus centroids, omit building records to reduce
map clutter, preserve ODbL attribution and license metadata, and disclose that the
layer is U.S.-only and incomplete. The database license is not a license for the
application code.

## Existing Project Boundaries to Preserve

- `Private/Providers/ProviderAdapter.ps1` expresses source capabilities and normalized
  results with source and retrieval timestamps, freshness, warnings, and failure
  states.
- `Private/Domain/SourcePolicy.ps1` applies review and use approvals.
- `Private/Application/RefreshCoordinator.ps1` and existing market/map refresh
  services isolate background work from UI updates.
- `Data/data-source-register.json`, `Data/exchange-data.json`, and
  `Data/overlays/` remain the existing source/catalog locations.
- Pester 5 tests use deterministic fixtures and mocked HTTP; live provider requests
  are not part of routine tests. The documented 15-minute responsiveness test remains
  the performance regression gate.

No new runtime dependency, public command, server, or data-export format is required
for the initial scope.
