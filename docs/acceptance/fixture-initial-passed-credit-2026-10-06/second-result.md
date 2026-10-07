# Corrected scope/admission tests: second mixed result

October6,2026. Session11135 exited65,21:51:22.394–21:52:36.435UTC.
Eighteen methods/twenty-eight executions: seventeen methods/twenty-seven
executions passed; one workload Review method failed with two count issues.
No skips or expected failures. Full [summary](second-summary.json), [tree](second-tests.json)
and nine-line [quiet log](second-build-test.log) were read; log matches original bytes.
The run named `passed-credit-shared-reader-final` was an attempted final gate,
**not a passing final result**.

Corrected AppContainer `419961cedb1e168caff88b5168141264c8eec22c`, helper
`3886caf6bee85bde6a91a67f219a45bd3779967e`, profile test
`66bb69b8030294196c851f8400665a6325649171`, existing root test
`b10996d366d910e41afe9800626b6b4aa9790374`. Packaging base9ed4e19b;
59731425 changed evidence/index only during the frozen run.

Both ordinary initial-credit and revision-refusal personas passed, along with
empty readers/restoration/admission/loss, pure helper, preconstruction legacy
Lesson refusal and valid-profile exact quarantine/repeated blocking. The strict
root factory graph, four legacy relationship probes, active accepted restoration
and workload Lesson neighbor passed. The earlier scope finding was corrected:
shared diagnostics builder unchanged, permanent markers only in canonical fresh
raw-seed assembly; independent review cleared this correction and test boundary.

## Technical Analysis

`acceptedReviewFinalizationCacheProjectionIsSharedAndRestored` indexes daily
activity with `Calendar.current`, while the admitted workload profile and Progress
use Gregorian UTC. Its `reviewDay` is New York midnight rather than the stored UTC
day. Both executions at the unchanged exact `originalReviewCount + 1` assertion
therefore find nil. Stage/all-time/one-submission/replay/queue/future/freshness
checks produced no issues.

Independent review approves using the required profile calendar for this single
lookup, retaining all original assertions. High-workload product paths are not
changed by this initial-credit diff. This is a source-level mismatch, not a claim
about an unexecuted pre-change run. Preserve this mixed result before correction.

Device67109/iPhone17/iOS26.0.1/strict scheme/three guards/parallel-off as preceding
packets. Exact invocation from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=passed-credit-shared-reader-final-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/passed-credit-shared-reader-final-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureInitialPassedCreditTests -only-testing:WaniKaniIntegrationTests/FixturePassedCreditRevisionAdmissionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueSeedAdmissionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueAccountProjectionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueEnvelopeLossTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueuesAgreementTests -only-testing:WaniKaniIntegrationTests/HermeticEmptyQueueAccountSeedTests -only-testing:WaniKaniIntegrationTests/FixtureStudyProfileAdmissionTests -only-testing:WaniKaniIntegrationTests/CanonicalActiveAccountAdmissionTests '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/activeAccountReadersShareCanonicalSeedAndFreshness()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/activeAccountConfirmedStudyTransitionsShareReadersAndRestoration()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/acceptedLessonCacheProjectionIsSharedAndRestored()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/acceptedReviewFinalizationCacheProjectionIsSharedAndRestored()' -quiet test > .local/project-ops/passed-credit-shared-reader-final-20261006.log 2>&1
```

No committed repaired-app manual interaction yet. The22PNG failure remains on52a;
prior products/accounts preserved. No full clean build/suite, whole-ID promotion,
owner-account mutation, credential access, main/guardrails edit or push.
