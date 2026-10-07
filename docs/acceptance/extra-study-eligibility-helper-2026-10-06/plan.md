# Pure Extra Study eligibility preparation

October 6, 2026. Base `1c6abbbb`. Owned changes: new pure app-layer helper, new dedicated Swift Testing file, and this plan. No AppContainer, ViewModel, production repository, project configuration or existing tests changed. This preparation is not routed and does not establish a passing integration or manual parity result.

## Reference and failing-before evidence

Read the complete manual report at commit `33697e6e`, `docs/acceptance/confirmed-study-clock-manual-2026-10-06/README.md`. W3 records the October 6 19:20 UTC read-only Helium observation of `https://knowledge.wanikani.com/widgets/extra-study/`: Recent Lessons contains learned, not-yet-Guru items rather than a fixed age window; regular Review mistakes qualify for 24 hours unless a subsequent correct regular Review removes them; Extra Study practice does not affect SRS. Burned membership changes after resurrection, which was observed only in the guide, never performed. This worker did not use Computer Use; the report is parent-supplied pre-implementation evidence, not a final comparison.

Root's existing failing-before packet is `docs/acceptance/extra-study-account-clock-2026-10-06/red-integration.md` at `1c6abbbb`: one actual-root method, two account executions, ten failures because both factories returned diagnostic prefix queues. It stopped before practice and proves no practice/restoration success. New helper tests were authored before helper implementation but are unexecuted because root owns the Xcode lane; no local red/green claim is made.

## API and root integration boundary

New source: `apps/ios/WaniKani/AppFlow/FixtureSupport/HermeticExtraStudyEligibility.swift`.

`HermeticExtraStudyEligibility.snapshot(account:studyDate:callerNow:) -> ExtraStudySnapshot` accepts a validated `HermeticFixtureAccountProjection` value. It owns no persistence, Keychain, singleton, repository, client, transport, mutation recorder or clock. The caller supplies both dates. The account validates unique subjects/assignments and Review identity coverage; this helper does not invent a second seed validator.

For admitted ordinary profiles only, root should read `accountProjection.snapshot()` inside the existing fixture Extra Study repository's fetch path and call the helper with `studyProfile.studyDate` and that fetch's supplied `now`. Both Today availability and Extra Study factories must use the same account-derived branch. Leave diagnostic selector queues/failure scripts under their existing explicit policy. Do not invoke the helper merely because a scenario has a familiar name or a projection exists without an admitted study profile. No production dependency is needed.

The helper preserves current production rules: visible started assignments at stages 1...4, in input assignment order, become Recent Lessons; visible stage-9 assignments become Burned Items without an extra started-date prerequisite. For Recent Mistakes, Review history is filtered at the inclusive `studyDate - 24h` lower bound, sorted newest first, deduplicated by subject before checking incorrect answers, and resolved to subject snapshots. It adds neither a future-date upper bound nor a hidden-assignment filter absent from the existing production implementation. Equal timestamps retain the sort's existing stable input order; no official tie-breaking policy is inferred.

`translatedDeadline(_:studyDate:callerNow:)` returns `callerNow + (sourceDeadline - studyDate)`, or nil for no deadline. It preserves positive, zero and negative lifetimes without clamping. A boundary mistake can therefore remain in the inclusive membership result while its count is immediately stale. Do not turn that into an artificial positive freshness period. The existing VM's operational cooldown and five-minute freshness cap remain unchanged. Re-reading the frozen account renews observation freshness, not account study time or `lastFullSyncDate`.

## Focused contracts and acceptance

New test: `apps/ios/WaniKaniTests/FixtureSupport/HermeticExtraStudyEligibilityTests.swift`.

1. `assignmentEligibilityPreservesOrderWithoutInventingALessonAgeWindow`: proves old-but-Apprentice lessons remain eligible, input assignment order wins over reversed subject order, unstarted/Guru/hidden assignments are excluded from Lessons, hidden Burned is excluded and visible stage 9 is included. Empty mistakes retain nil deadline.
2. `latestCorrectExcludesEarlierMistakeAndWindowBoundaryRemainsExpired`: unsorted histories exercise newest-first membership, latest-correct exclusion, one second outside versus exactly on the inclusive 24-hour lower bound, and zero translated freshness. Includes a hidden assignment's mistake solely to preserve the existing production scope—not as a claim of official hidden-item parity.
3. `deadlineTranslationPreservesRemainingLifetime`: four parameterized cases, nil/-1/0/+300 seconds, with widely separated study and caller clocks. The translator may not substitute source wall dates or extend an expired window.

Three methods / six intended executions. Root must register the new app/test source paths as required, compile and run these tests, then rerun the actual-root failing contract after factory wiring. Source inspection and `git diff --check` are the only worker verification. No new test runner or project edit is included.

This supports EXTRA-001/002/003/004/021. Practice-local state, saved embedded queues, exact cursor/feedback restoration, rollover and account-envelope invariance remain the existing VM/root contract's responsibility. Root must retain that real interaction coverage and perform the manual journey and final Helium/native comparison before any parity promotion. Existing legacy sessions must not be rewritten or silently discarded when new-session eligibility changes.

## Technical Analysis

**Problem:** Ordinary fixture Extra Study selects browser-prefix subjects, not shared assignment/Review eligibility; direct fixed-study expiry dates would also be misinterpreted by an advancing reader clock.

**Solution:** Prepare a pure, read-only projection with explicit date inputs and deadline translation. Production membership scope is preserved, including its existing hidden-history and boundary limitations. Integration, compilation, execution, manual Simulator verification and final visual comparison remain unverified. No live account activity, credential access, network call, push or prior-work cleanup occurred.
