# COMMUNITY-041 three relaunch-preparation calls — bounded source/spec review

2026-10-11. Root tree community-composer-integrated-20261011, working test delta against retained HEAD5d1fca06. Reviewed exactly3 added calls in RootFactoryScenarioIsolationTests.swift; no other code reviewed anew or edited. Skills: code-review/change-safety. No worker build/test/UI/network/cleanup.

## Verdict

Scoped CLEAR: no actionable weakening or stale-first-runtime use found in this3-line delta. Native correction result is still pending; source review is not acceptance.

## Technical Analysis

- Problem: retained native18 reply/editing crash stacks establish duplicate strict admission-ledger installation at the explicit second same-runID root construction. Topic contains the matching reconstruction path; its crash detail exposed only a signal trap.
- Solution: the three calls use the existing prepareFixtureProcessRelaunch API at the explicit process-reconstruction boundary. Its validated runID-only action removes the process-local ledger; it does not delete stored account/theme/navigation/script data, alter production construction, bypass deny-all, or weaken the duplicate-root guard.

## Exact material delta and lifecycle checks

- Current test:3784 adds prepare before reply's reconstructed container. First view model/recorder/isolation checks are completed before handoff. Afterward the test uses only reconstructed view model/container/recorder, plus the same UserDefaults handle to compare quarantined persisted bytes. That handle is a storage read, not use of the stale runtime. Quarantine survival, reset and zero mutation/external request assertions remain unchanged.
- Current test:4007 adds prepare before topic's relaunched container. After handoff only the relaunched topic model/recorder/isolation is used; frozenAttempt is an immutable captured expected value. The original request count assertion occurs before handoff; reconstructed requestCount==0 preserves no-redispatch intent.
- Current test:4043 adds prepare before editing's relaunched container. After handoff only the relaunched editor/recorder/isolation is used; frozenAttempt is retained for equality, not an old model call. Accepted post target and requestCount==0 remain asserted.
- RootAppRuntime.swift:2720–2725 API validates the explicit runID then removes its registry entry only. No disposeFixtureState call, reset flag, unconditional helper reset, scenario/selector change or assertion deletion.
- First runtime/model objects remain retained by local variables, so this emulates the admission boundary rather than a literal OS process teardown. No first-root execution after the boundary was found in these three paths. Do not claim a full process-relaunch UI guarantee from the tests.

## Checks and remaining gate

Read exact working diff, each changed function through its remaining statements, existing relaunch API, and git diff --check for the changed test (PASS). Diff is3 additions/0 deletions. Worker category test/hash unchanged; dirty root evidence and failed native bundle/log untouched.

Root owns commit and one fresh same18 native rerun. All18 execution/result names must be checked, with zero traps/failures/skips before crediting this correction. No test success claimed here.

