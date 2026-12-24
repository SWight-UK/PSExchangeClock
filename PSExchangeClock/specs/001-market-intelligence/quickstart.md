# Quickstart: Feature Validation

This historical specification describes planned validation scenarios, including
features not shipped in the current release. For current release checks, use
[Tests/README.md](../../Tests/README.md) and the root [README](../../../README.md).

## Prerequisites

- Windows with a supported PowerShell 7+ installation and WPF.
- Pester 5.x (pin the test-runner version in CI rather than relying on whichever
  version is installed globally).
- Run desktop smoke tests in an STA session. Use mock providers/fixtures for routine
  tests; provider keys are not required.
- SQLite provider and native assets, if added, must be loaded and tested on the
  declared minimum PowerShell runtime and Windows architecture.

## Run the Test Layers

From the module root (`PSExchangeClock` inside the repository):

```powershell
pwsh -NoLogo -NoProfile -Command "Import-Module .\PSExchangeClock.psd1 -Force; Invoke-Pester .\Tests\Unit -Output Detailed"
pwsh -NoLogo -NoProfile -Command "Import-Module .\PSExchangeClock.psd1 -Force; Invoke-Pester .\Tests\Integration -Output Detailed"
pwsh -STA -NoLogo -NoProfile -Command "Import-Module .\PSExchangeClock.psd1 -Force; Invoke-Pester .\Tests\UI -Output Detailed"
```

Unit tests use fixed clocks and
provider fixtures; integration tests use temporary local storage and mocked HTTP; UI
tests are Windows/STA-only. No ordinary test run should contact a live provider.

## End-to-End Validation Scenarios

1. **Responsive refresh**: For 15 minutes, run five concurrent fixture-backed refreshes
   every 30 seconds, each processing 100 normalized records, while two map overlay
   layers each display 100 markers. Keep navigating the exchange view. Pass when p95
   input/navigation latency is under 250 ms and no stall exceeds one second (SC-001).
2. **Offline fallback**: Load known cached values, disable network access, and refresh.
   Pass when cached values retain source/time/age labels or the panel clearly reports
   unavailable; no stale item is labelled live (SC-002).
3. **Chart provenance**: Load fixture history for forex, crypto, commodity, and index
   instruments, including one proxy and one data gap. Verify period, interval, units,
   source, gap, stale, and proxy labels.
   The dashboard's Historical Data tab currently supports the reviewed ECB EUR/USD
   daily series. Selecting a range and pressing Refresh is user-triggered; startup
   performs no ECB requests. Custom ranges use UTC dates and are rejected when outside
   verified pair coverage. `-UseFixtureData` displays clearly synthetic offline chart
   values and keeps provider refresh disabled.
4. **Calendar time zones**: Load event fixtures spanning at least five time zones and
   both daylight-saving transition directions. Compare displayed local instants to
   known UTC values (SC-004).
5. **Portfolio ledger**: Add buys, a partial sale, fees, and a cross-currency
   valuation. Restart and disconnect the app; verify FIFO realized P/L, remaining
   quantity, offline record availability, and stale quote/FX labels (SC-005).
6. **Alert/correlation fixtures**: Replay each alert type through its quiet period and
   an unavailable-input case. Verify one notification maximum and explicit
   `notEvaluated`; verify correlation coefficient, interval, observation count, gaps,
   and fewer-than-30-observation warning.
7. **Accessibility/fallback**: Navigate new workflows by keyboard, test text scaling
   and high contrast, disable 3D/reduced-motion, and verify all exchange status remains
   reachable from the 2D view (SC-008, SC-010).
8. **AI consent/cost**: With a fake provider, verify preview and opt-in gate, spending
   limit per report, claim/evidence validation, no default portfolio fields, and
   surfaced provider failures. Check billing currency and the cost upper bound;
   unknown/over-limit bounds must block submission, and retries must share the same
   report budget (SC-009).
9. **Responsive workspace**: Exercise the main window at 800×500, 1366×768, and
   3440×1440, then repeat at 150% and 200% display scaling. Verify the primary
   workflow for each of the ten in-scope user stories remains reachable; for gated
   features, include the unavailable or fallback state. Side panels must collapse or
   move instead of clipping.
   Detach and reattach the market overview, historical charts, economic calendar, and
   portfolio views; confirm selection/filter state is retained, no second dashboard
   instance starts, and 100 equivalent refresh cycles produce only one provider poll
   per provider/instrument/cycle. Save and restart with the original display
   connected, then disconnect it and verify detached windows return fully inside a
   visible work area. Close a detached view and confirm the main dashboard remains
   open and is not minimized (SC-011 through SC-015).
10. **Credential storage and recovery**: With fake provider secrets, verify
    Credential Manager save/read/replace/remove and clean up each unique test target.
    Test the explicitly selected SecretManagement backend with a throwaway vault and
    test the CLIXML backend's `SecureString` map round-trip on Windows. Verify backend
    selection is preserved and unavailable backends do not trigger silent switching.
    Exercise legacy plaintext preference migration and confirm values are scrubbed
    only after successful secure-store read-back. Test masked entry controls, missing
    and corrupt entries, user-visible re-entry, and URL/log/exception/settings/export
    redaction. No test may contact a live provider or use production credentials.
11. **P1 usability study**: After exchange, chart, calendar, and portfolio workflows
    are available, have at least 20 market-monitoring desktop users attempt all four
    SC-008 tasks using the same fixture data, instructions, and orientation. Record
    environment, experience, and each task result. Count a participant as successful
    only when all four tasks are correct without assistance; incomplete and assisted
    attempts fail. Require at least 90% successful participants, not an average of
    individual task scores.

## Manual Provider Smoke Test (Optional)

Only after a provider plan and its display/cache rights are approved, use one supported
instrument and a conservative request budget. Record latency, errors, quota use,
missing/corrected observations, source timestamps, and attribution. Do not paste keys
into commands or logs. Disable the source and verify the feature remains usable with
cached or unavailable status before accepting the source.

See [provider-adapters.md](contracts/provider-adapters.md),
[credential-store.md](contracts/credential-store.md),
[desktop-workflows.md](contracts/desktop-workflows.md),
[briefing-privacy.md](contracts/briefing-privacy.md), and
[data-model.md](data-model.md) for the corresponding contracts and entities.
