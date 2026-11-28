# Implementation Plan: Sustainable Global Market and Infrastructure Dashboard

**Branch**: `002-market-map-dashboard` | **Date**: 2026-11-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification for a sustainable, solo-maintained market and
infrastructure dashboard.

## Summary

Evolve the existing desktop dashboard without a rewrite. Preserve its exchange
countdowns, current market/news workflows, preferences, notifications, and useful map
behavior. The first map increment focuses on exchange locations, financial centres,
and time zones. Keep current exchange coverage, and add exchanges only when free,
reliable schedule data is available. Additional infrastructure and economic overlays
remain optional later work.

Use the existing provider, source-rights, refresh, and presentation boundaries. Prefer
existing and public data sources, surface provenance and freshness, isolate source
failures, and do not enable a source for display or persistence until its applicable
reuse terms are reviewed and approved. No paid provider or operating service is
required for core workflows.

## Technical Context

**Language/Version**: PowerShell 7.0 minimum per module manifest; Windows desktop UI
uses WPF.

**Primary Dependencies**: Existing PowerShell module, WPF, internal provider adapter
and refresh coordinator; no new runtime dependency is planned. Pester 5.x is used for
tests.

**Storage**: Existing JSON catalogs under `Data/`; local application preferences and
cache. No database or hosted service is required.

**Testing**: Pester 5.x; unit and integration tests use deterministic fixtures and
mocked HTTP. WPF tests run on Windows in STA. The existing real responsiveness profile
is a release regression gate.

**Target Platform**: Windows desktop with PowerShell 7+ and WPF.

**Project Type**: Existing single-project desktop application and PowerShell module.

**Performance Goals**: Preserve the existing responsiveness gate: p95 interaction
latency below 250 ms and maximum latency below one second in the documented
fixture-backed workload. External data freshness is provider-dependent and must be
shown honestly rather than guaranteed by a new service-level target.

**Constraints**: Solo-maintainer scope; no paid or continuously operated dependency
for core use. Reuse, attribution, display, caching, and retention rights must be
reviewed before enabling each source. Network work must not block UI interaction.

**Scale/Scope**: Single-user desktop application. The current exchange catalog contains
20 entries. Preserve its supported coverage and existing core workflows. Initial map
scope is exchanges, financial centres, and time zones; later overlays are conditional
on public data and maintainer capacity.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- **Incremental evolution — PASS**: Extend existing module boundaries and preserve
  implemented workflows; no rewrite or broad replacement is proposed.
- **Simplicity and solo maintenance — PASS**: Reuse existing catalogs and refresh
  mechanisms. No paid provider, new server, or dedicated operations is required.
- **Data reliability and honesty — PASS**: Retain source, freshness, cached/partial/
  unavailable state, and isolate failures. Do not promise source-independent
  real-time delivery.
- **Open and attributed mapping — PASS**: Start with existing exchange and time-zone
  data, add financial-centre context, and gate source use on documented rights and
  coverage. Later overlays remain optional.
- **Accessibility and security — PASS**: Preserve keyboard/contrast behavior and
  secure credential handling; add no account or personal-portfolio scope.
- **Proportionate validation — PASS**: Use focused fixture-backed Pester tests and the
  existing UI responsiveness gate; no formal audit or team review process is added.

No constitution violations or exceptions are required.

**Post-design recheck — PASS with release gates**: The design adds no paid service,
runtime dependency, or dedicated operations. Existing time-zone boundary data and
other bundled overlays have incomplete source-rights records; they must remain
unapproved until provenance, attribution, and permitted use are confirmed. If a
source cannot be approved, use a suitable permitted alternative rather than bypassing
the source policy.

## Project Structure

### Documentation (this feature)

```text
specs/002-market-map-dashboard/
├── plan.md
├── research.md
├── data-model.md
├── contracts/
│   └── desktop-workflows.md
├── quickstart.md
└── tasks.md              # Created later by /speckit-tasks
```

### Source Code (repository root)

```text
PSExchangeClock.psd1
PSExchangeClock.psm1
Public/
├── *.ps1
Private/
├── Application/
├── Domain/
├── Persistence/
├── Presentation/
└── Providers/
Data/
├── data-source-register.json
├── exchange-data.json
└── overlays/
Views/
├── *.xaml
Tests/
├── Fixtures/
├── Integration/
├── Performance/
├── UI/
└── Unit/
```

**Structure Decision**: Continue using the current single PowerShell module and its
`Public/`, `Private/`, `Data/`, `Views/`, and `Tests/` boundaries. Source eligibility
continues through the existing source-rights register and policy; refresh work uses
the current coordinator and fixture-based provider contracts. Phase 1 adds only
feature documentation contracts and validation scenarios. No new application project
or runtime service is introduced.
