# First passed-credit repair: mixed result

October6,2026. Packaging base `8d9bfe47`; tested candidate preserved as
[the exact two-file diff](first-candidate.patch). AppContainer
`a20da66f2206fa4c56e6f225243387162cc2e54c`, helper
`3886caf6bee85bde6a91a67f219a45bd3779967e`, unchanged profile test
`d508dcfd3018339ee67b50891669e20dacba5d78`.

Session35650 exited65,21:46:32.843–21:48:10.084UTC. Fourteen methods/twenty-one
executions: thirteen methods/twenty executions passed; one method failed with
five issues. No skips or expected failures. Full nine-line [quiet log](first-build-test.log),
[summary](first-summary.json) and [tree](first-tests.json) were read. Log matches
the original bytes. Device/scheme/guards match the preceding baseline.

Both actual initial-credit and revision-refusal personas passed. Empty account
read/refresh/reconstruction, missing-envelope/preserved-domain refusal, original
empty Review agreement, pure helper, strict root factory graph and active reader/
accepted-transition neighbors passed. This is not a green gate or manual pass.

## Technical Analysis and required corrections

The failed `routedLessonReaderRefusesOldBytesBeforeQuarantiningThem` injects corrupt
Lesson bytes **after** constructing the ordinary active root. The new constructor
has already admitted a valid revision/profile; the reader therefore reaches its
existing corruption quarantine instead of old-profile refusal. The five issues
preserve the actual error, changed keys, moved bytes and quarantine. Independent
review confirms this setup no longer represents pre-admission legacy bytes.
Move that legacy setup before the throwing constructor and require exact whole-
domain preservation, no projection creation and no quarantine. Separately retain
actual admitted-profile corrupt-session quarantine/repeated-refusal coverage.
Do not reinterpret the mixed run as a pass or simply expect successful loading.

Independent review also found synthetic passed dates were introduced in the
shared `dashboardAssignments` builder, which serves diagnostic/fault profiles
without new revision admission. Limit synthesis to the canonical active/empty
fresh raw-seed assembly; preserve already supplied markers. The focused passes
above do not excuse this scope finding. Neither correction is included in this
tested candidate. No production behavior or restored date migration is authorized.

Exact invocation from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=passed-credit-shared-reader-first-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/passed-credit-shared-reader-first-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureInitialPassedCreditTests -only-testing:WaniKaniIntegrationTests/FixturePassedCreditRevisionAdmissionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueSeedAdmissionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueAccountProjectionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueEnvelopeLossTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueuesAgreementTests -only-testing:WaniKaniIntegrationTests/HermeticEmptyQueueAccountSeedTests -only-testing:WaniKaniIntegrationTests/FixtureStudyProfileAdmissionTests '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/activeAccountReadersShareCanonicalSeedAndFreshness()' '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/activeAccountConfirmedStudyTransitionsShareReadersAndRestoration()' -quiet test > .local/project-ops/passed-credit-shared-reader-first-20261006.log 2>&1
```

Manual failure and22PNG remain on52a, not this uncommitted candidate. Prior
products/namespaces preserved; no owner-account writes, credentials, main/parked
guardrails changes, push or inventory promotion in this run.
