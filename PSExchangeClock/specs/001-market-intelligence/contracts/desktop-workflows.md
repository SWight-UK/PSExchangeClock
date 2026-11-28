# Desktop Workflow Contract

The existing module entry points remain compatible. This contract describes the
user-visible behavior of new dashboard workflows; it does not introduce public
PowerShell commands.

## Shared View Behavior

- Existing countdown, exchange list, map, settings, and notification workflows remain
  available when a new panel is disabled or its provider fails.
- Any external value exposes source, last successful update, freshness, and material
  delay/limitations. Cached values keep their original timestamps.
- Network and database work never runs in WPF event/render callbacks. The interface
  remains interactive while refreshes run and shows progress, partial success,
  completion, cancellation, or failure.
- New controls follow the dark visual system and provide keyboard operation,
  scalable text, high contrast, visible focus, meaningful tooltip and accessible
  name. Status and severity never rely on colour alone.
- The default presentation is a single main window. Every feature view remains
  reachable in that mode, with an 800×500 minimum supported work area; layouts
  collapse or move side panels rather than clipping or merely shrinking them.
- Initially, only the market overview, historical charts, economic calendar, and
  portfolio views can be detached; other views remain in the main window.
- Detached views are alternate presentations in the same dashboard session. They
  share current data and refresh coordination; they do not start a second dashboard
  instance or duplicate a provider/instrument refresh.

## Feature Workflows

| Workflow | User actions | Visible result and failure behavior |
|---|---|---|
| Historical charts | Select supported instrument, source, range, interval; zoom, pan, inspect values. | Show units/currency, period, source, freshness, gaps, proxy identity, and volume only where available. Explain restricted or unsupported history. |
| Session heatmap | Filter by region; select an exchange. | Show session state separately from activity/volume, local time, scale legend, source, and freshness. A proxy activity measure is labelled; table/details remain available. |
| Economic calendar | Select period, country/currency, category, impact, and display zone. | Show chronological events with local time, source, revision/cancel state, available actual/forecast/previous values, and cached/unavailable status. |
| Portfolio | Select base currency; enter/edit/remove dated buys/sells and optional fees; export/restore explicitly. | Show holdings, total and realized/unrealized P/L, allocation, and quote/FX freshness. Reject invalid quantities and show stale values as stale. No trade execution or brokerage connection. |
| Alerts | Create/edit/disable/remove a rule; review history. | Show rule state, observed input/source/time, quiet-period suppression, and not-evaluated status. Avoid duplicate alerts within configured quiet periods. |
| Correlation | Select two supported instruments, period, interval, or saved/custom pair. | Show aligned series, labelled measure, period, source, sample count, gaps, and insufficient-sample warning; never imply causality. |
| Workspace | Detach/reattach the market overview, charts, calendar, or portfolio; resize the main window; save/restore a layout. | Preserve selection and filters. Restore saved placements when possible; if a display is unavailable, show the view inside a visible work area. Closing a detached view leaves the main dashboard open and not minimized. |
| Globe and event layers | Select layers and an exchange/event; optionally rotate globe. | Keep 2D fallback with equivalent exchange/event details. Respect reduced motion and keyboard access. Display event confidence, location precision, and source separately from impact estimate. |
| AI briefing | Choose report type/data scope; review consent and estimated cost; generate or cancel. | Include source-linked evidence, freshness, generated-analysis label, actual usage, and validation warnings. Portfolio data is excluded unless separately consented. |

## Responsive Workspace Validation

- At 800×500, 1366×768, and 3440×1440 work areas, primary controls and workflows
  remain reachable. Validate that narrow layouts collapse or move side panels instead
  of clipping them.
- Repeat the layout checks at 150% and 200% display scaling; text and controls remain
  visible and keyboard accessible.
- Detaching a supported view does not create another dashboard session. Attached and
  detached copies of the same provider/instrument observe the same update result.
- Persist and restore panel placement and selection/filter state. When a saved monitor
  is absent, clamp/recover the window to a currently visible work area.
- Closing a detached view must not close or minimize the main dashboard.

## Responsive Refresh Lifecycle

1. User initiates or schedules an eligible refresh.
2. The view reports pending state; the request is cancellable and deduplicated.
3. A worker returns normalized data/status without touching controls.
4. The dispatcher applies the smallest required view-model/control update.
5. On failure, eligible cached values remain labelled with age; otherwise show a clear
   unavailable result. Never present an empty default as a successful refresh.
6. A refresh coordinator shares/deduplicates equivalent requests across every attached
   and detached view in the dashboard session.
