# Active seed and routed study clock: expected-red evidence

Partial; implementation and manual acceptance remain pending. Supporting IDs: TODAY-001/003/007/008, LESSON-025/026/029, REVIEW-020/021/023/025, SUBJECT-005/029/034, PROGRESS-005/007/012/013/014/016/017. No inventory verdict or appearance/accessibility gate is promoted.

Acceptance criteria and declared identities are in the [active seed plan](../active-account-projection-2026-10-06/plan.md) and [clock boundary plan](../fixture-clock-coherence-2026-10-06/plan.md). Actual root factories must expose one 51-subject/29-assignment level-4 account, preserve identity and freshness on read/refresh/restoration, and publish confirmed Lesson/Review activity at the account study date. Operational retry deadlines must remain separate. Existing namespaces and frozen mutation dates must not be rewritten.

## Reproduced result

2026-10-06, 18:18:35.313–18:20:43.441 UTC; owned run `active-seed-clock-red-20261006`, exit65. Base `1eff29d0c1b509cf48c544e01b736a7d8e0b8cf3`, uncommitted selected-test registration in project blob `be3b521b93ca6239a53cc773b61637a89eb4a309`; AppContainer blob `225fe9ea4523bd86fbe292bbb6b442dda0cf05fc`. Optional ViewModel study-clock interfaces were not integrated; the new pure future-subject helper was not wired into root composition.

Three methods/four executions failed, zero passed/skipped/expected failures. The parameterized routed clock method ran both Lesson and Review cases. All 59 detailed failure messages and complete quiet/structured outputs were read. These are behavioral failures, not compiler or test-host failures.

- Active readers return 18 subjects instead of 51 and unrelated generated assignments instead of the 29 declared identities. Detail metadata and catalog membership disagree with Today/Reviews; initial SRS counts are unrelated. Refresh manufactures an extra Review event and advances full-sync freshness without a mutation.
- The active transition contract cannot find assignment10 in Progress before confirmation; that missing canonical seed is the failure, not an accepted transition.
- The actual workload Lesson8000 picker/quiz/correct-answer/continue path publishes a host-date start in October2026 rather than January15,2025. Today's Lesson activity stays zero; populated study days increase from two to three.
- The actual Review1000 grade/Next path retains the host date in its attempt and restored receipt. Today remains18 instead of19 completed Reviews; all-time activity remains32 instead of33; populated study days increase to three.

Exact [summary](red-summary.json) and [test tree](red-tests.json) preserve individual assertions. Local `.local/project-ops/active-seed-clock-red-20261006.log` and `.xcresult` are retained, not final manual evidence.

## Execution boundary

StrictFixtureAudit on isolated Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, WaniKani Platform Gate20260924, iPhone17/iOS26.0.1(23A8464). Explicit fixture/deny-all/run-ID guards; unique results; parallel testing disabled. Selected only `activeAccountReadersShareCanonicalSeedAndFreshness()`, `activeAccountConfirmedStudyTransitionsShareReadersAndRestoration()`, and `highWorkloadStudyFactoriesShareAccountClock(kind:)`.

This run is automated integration evidence, not manual Simulator interaction or rendered website comparison. The preserved QA Simulator/app/accounts were untouched. No production credentials or live account writes; nothing pushed. The new future-subject helper's two tests were not selected or credited in this run. Full suite, final clean build, new product acceptance, clock migration and operational-deadline checks remain unverified.

## Technical Analysis

Problem: ordinary active screens compose unrelated seeds; routed study ViewModels use wall time while account activity uses a fixed date. The expected-red contracts expose both through actual root factories. Root-owned canonical composition and narrowly injected study timestamps are the proposed repair; this packet does not claim that repair exists or passes.
