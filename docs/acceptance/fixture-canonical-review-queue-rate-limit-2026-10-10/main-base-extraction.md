# Review queue main-base extraction

Base: `1858b0cb3d5cda93c5cd93daf563b0c803bf1a80` (first-lessons #146).
Historical source: `1ce34ed1439b792b0c46b50f33c6a8549d09a1f0`.
This packet copies the three Review tests and all historical files in this
directory without changing their blobs. This map is the only new document.
No main-base compilation, test execution, manual observation or acceptance is
claimed. Historical RED/GREEN runs retain their individual source/configuration
scopes; their totals are not summed into an integration result.
The unchanged historical README links to the October8 plan, which is not present
on this base or included in the authorized October10-only packet. That plan
remains available at the historical source; its separate import is root-owned.

## Root-owned implementation boundary

Transplant the reviewed queue-only hunks from `88bced82` (operational clock and
attempt counter), `3b24d0db` (canonical admission and durable one-shot marker),
and `45e1375f` (validated-profile bootstrap override). Do not replace shared files
or merge the whole historical branch. The tests depend on those seams and are
not executable against this preparation-only base until root supplies them.

- Preserve main's `retainedActivityProbe` field, resolver, Progress repository
  wiring/calendar precedence, source registration and tests. The historical root
  predates that delivery and its whole-file versions would remove them.
- Preserve first-lessons seed/revision, strict selector admission, restored queue
  reconstruction and assignment-ID lesson-allowance deduplication. Queue-marker
  opt-in remains false for first-lessons and every other non-rate-limit account.
- Preserve critical statistics validation, study refusal, workload/script paths,
  existing account-envelope schema and all current project/scheme registrations.
- Adapt the historical active-seed aggregator to main using only activeMidLevel
  and ordinary rateLimited. Do not import separate lesson-submission or Review
  response-loss personas merely to satisfy patch context.
- Keep the marker separate from ReviewSession and account-envelope saves; require
  valid format/profile/revision before restored constructor writes. Never backfill
  a missing marker, reseed a preserved namespace or reset historical stores.
- Preserve Date() defaults, the separate fixed study timestamp, production graph,
  verified-token hold precedence and legacy/explicit-auth bootstrap behavior.

The narrow queue journey does not prove rateLimited lesson-completion allowance
restoration, concurrent-VM global deadlines, cross-process locking or crash-atomic
disk transactions. Registration and evidence-index edits remain root-owned.

## Exact primary selectors

Use the actual registered integration target and StrictFixtureAudit configuration;
inspect the result tree for execution, not only exit status.

```text
FixtureCanonicalReviewQueueRateLimitTests/test_rateLimited_queueStart_restoresDeadlineThenRetriesOnceWithoutAccountMutation
FixtureCanonicalReviewQueueRateLimitAdmissionTests/test_makeValidatedContainer_preservedQueueStartMarker_refusesBeforeAnyWrite
FixtureCanonicalReviewQueueRateLimitAdmissionTests/test_queueStart_twoIndependentRoots_consumeOnlyOne429WithoutAccountMutation
FixtureCanonicalReviewQueueBootstrapTests/test_legacyReviewRateLimitedRoot_bootstrapPreserves429WithoutCanonicalAdmission
RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph
```

Focused neighbors: ReviewSessionLoadRefusalTests; first-lessons coherence and
active-allowance restoration; critical coherence/statistics/refusal; retained-
activity reader/refresh/midnight/refusal controls; workload queue/clock/restoration;
AuthenticationFixtureRootStateTests/explicitSelectorBuildsExpectedFixtureRuntime
and /suspendedAuthenticationStatesRemainLocalAndCancellable. Separate response-loss
or script-adoption tests do not justify importing unrelated implementation.

## Next manual boundary

Use a new owned namespace with ordinary rateLimited, verified product hash and
UI-testing/deny-all/run-ID guards. Preserve it through cooldown, actual Retry and
relaunch. Capture the disabled three-second window and early Retry behavior if
observable; mark a missed window as automated-only, never extend the fixture.
After expiry, actual Retry must show twelve items/24 questions with a blank answer;
same-namespace relaunch must retain readiness without another429. Complete actual
Today navigation/return (three lessons/twelve reviews), unchanged freshness and
Progress reader checks where controls work. No answer, submission or live429.

Record appearance/text-size, keyboard, VoiceOver, orientation and rendered public
comparison independently. Historical eligible-Retry/relaunch captures do not
prove the disabled window or the blocked Today-tab action. AUTH-007/008 gain only
the bounded startup-stage compatibility result; whole AUTH-007/008 and
REVIEW-029/030 verdicts remain unchanged.

## Technical Analysis

Problem: historical queue tests require root-owned seams absent from main, and
whole-file import would remove delivered retained-activity/first-lessons work.
Solution: preserve exact test/evidence blobs as source preparation and identify
the narrow implementation and fresh validation boundary without executing it.
