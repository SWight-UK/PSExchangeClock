<!--
Sync Impact Report
Version change: 2.0.0 -> 2.1.0
Modified principles:
  Small, Maintainable Features -> Incremental, Maintainable Evolution
  Reliable, Honest Data -> Informational, Reliable Market Data
  Open, Attributed Geospatial Data -> Open Geospatial Data and Useful Maps
  Accessible, Consistent Interface -> Accessible, Consistent Interface (expanded)
  Practical Quality and Security -> Practical Quality and Security (expanded)
Added sections: none
Removed sections: none
Follow-up TODOs: Confirm the original ratification date.
-->
# PSExchangeClock Constitution

## Core Principles

### I. Incremental, Maintainable Evolution
PSExchangeClock is an established application with substantial completed feature,
architecture, and bug-fix work. Changes MUST build on and stabilize that work, preserve
useful existing functionality, and avoid restarting or replacing the application.
Retire or replace a feature only when it creates an unreasonable maintenance burden or
clearly fails user needs. Prefer small, reversible steps over broad rewrites.

Evaluate each proposed feature against its maintenance cost, development effort, API
reliability, long-term sustainability, and value to users. Choose the simplest approach
that provides meaningful value; decline scope that creates ongoing work without a
proportionate benefit.

### II. Informational, Reliable Market Data
The application is informational and educational, not a comprehensive financial
platform. Prefer freely available market data and APIs when practical. Clearly identify
sources and freshness, distinguish cached, estimated, or incomplete data from current
observations, and keep the interface responsive when services are slow or unavailable.
The project does not require institutional-grade accuracy, auditing, or detailed
financial reporting.

### III. Open Geospatial Data and Useful Maps
Expand map layers incrementally where they add user value. Possible overlays include
stock exchanges, major financial hubs, datacentres, undersea cables, power and other
energy infrastructure, communications infrastructure, transportation networks, and
time zones. Prefer public, open geospatial datasets and free services, with common
formats and existing project patterns; no layer or paid provider is mandatory.

For each source, record practical attribution or reuse terms, coverage, update timing,
and important accuracy limits. Respect provider terms and usage limits, keep layers
optional when their data is unavailable, and avoid infrastructure that requires
dedicated operational support.

### IV. Accessible, Consistent Interface
New controls MUST follow existing visual patterns and remain usable with keyboard
navigation and scalable text. Preserve readable contrast and do not use colour as the
only way to communicate status. Keep the application stable, enjoyable, and useful
without making it a comprehensive financial platform or adding interaction complexity
that does not serve a clear user need.

### V. Practical Quality and Security
Use focused tests and checks proportionate to each change, especially for affected
behavior, failure paths, data handling, and UI responsiveness. Do not hardcode
credentials or secrets; use the project's secure credential storage. Prefer clear
errors, actionable documentation, and straightforward code that one contributor can
diagnose and maintain.

## Product Constraints

PSExchangeClock is a PowerShell desktop application. Core workflows MUST remain useful
without any one external service. Prefer free APIs, public datasets, and publicly
available services; avoid paid APIs, premium plans, and expensive infrastructure unless
their value and ongoing cost are clear and acceptable to the maintainer. Features MUST
NOT depend on dedicated operations or continuous support.

Financial and operating reports, when useful, MUST remain lightweight and use freely
available data and tools where practical. Institutional-grade precision, audits,
regulatory compliance programs, detailed financial reporting, and formal financial
controls are outside the project's requirements.

## Development Workflow

Make changes incrementally and preserve existing behavior unless a deliberate change is
necessary. Before adding a feature or service, consider its maintenance cost, effort,
reliability, sustainability, and user value. Run focused, repeatable checks for changed
behavior. Keep documentation simple and actionable; note material limitations or
follow-up work alongside the relevant change.

## Governance

The solo maintainer makes project and amendment decisions; no team, committee, board,
or external approval process is required. For a material amendment, record its reason
and update this constitution's version and date. Keep governance and review effort
proportionate to a side project.

Use semantic versioning: MAJOR for incompatible changes to principles or governance,
MINOR for new principles or material expansions, and PATCH for clarifications and
editorial changes. The maintainer performs a practical self-review and runs relevant
checks for each meaningful change. State the rationale for intentional exceptions or
known gaps; do not require formal compliance reviews or processes designed for teams.

**Version**: 2.1.0 | **Ratified**: TODO(RATIFICATION_DATE): confirm original adoption date | **Last Amended**: 2026-11-21
