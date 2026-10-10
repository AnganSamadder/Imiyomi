# First-lessons shared account: focused GREEN

Source `5ed7d9b9`, root execution 26880, exit 0. October 8, 2026,
start 03:33:51.460 UTC, finish 03:34:23.950 UTC; observer 14.198 seconds.
Thirteen methods / eighteen executions passed; zero failures, skips or expected
failures. Root read the complete [log](executed-green/allowance-green02.log),
[summary](executed-green/summary.json) and [tree](executed-green/tests.json).

The initial reader now preserves the opaque account envelope across empty Reviews
loading, refresh and reconstruction. One accepted first lesson preserves the
`15 → 14 → 14` allowance, exact restored projection and receipt, without duplicate
acceptance. Pure seed, fresh/refused admission, unchanged no-work newUser, actual
strict root construction and Review load-refusal neighbors pass.

Both previously unregistered recovery methods actually ran and passed:

- `test_fixtureRoot_acceptedFinalizationScriptFailsOnceThenFinishesLocallyAfterRelaunch()`
  — real fixture-session finalization fails once locally, then retries after
  relaunch, clears and reconstructs without a remaining session/journal.
- `test_fixtureRoot_reviewRecoveryConcurrentPartialWriteIsNeverOverwritten()`
  — a real seeded session clears while a concurrent partial journal stays protected.

Run ID `first-lessons-allowance-green-20261008-0334`; owned iPhone 17 Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1 (23A8464).
StrictFixtureAudit, compatible existing DerivedData, serial destination, jobs 2,
signing disabled and deny-all transport. Local result:
`.local/project-ops/first-lessons-initial-20261008/allowance-green02.xcresult`.
The selectors are the eight-method campaign in [allowance-red.md](allowance-red.md),
plus `ReviewSessionLoadRefusalTests` and the two named root recovery methods above.
This was an incremental check, not a clean full suite or XCUITest.

Earlier [RED](allowance-red.md) and [failed first repair](repair-check01.md) remain
unchanged. Automated results do not prove manual interactions or official content
parity. Those limits and the distinct manual walkthrough are recorded in
[manual-result.md](manual-result.md). No live owner mutation or publishing occurred.

## Technical Analysis

Restored first-lessons starts must be counted through their acceptance ledger,
not counted again as seeded history. Empty Reviews loading also must not rewrite
an unchanged account: nil-session clear and zero-removal queue prune now leave
the envelope intact. Real-session clearing and removal semantics remain covered
by the two executed recovery neighbors. Other personas' allowance restoration
is a separate, still-unexecuted regression candidate.
