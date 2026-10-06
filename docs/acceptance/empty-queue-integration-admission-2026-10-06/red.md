# Empty-account admission: executed baseline

October 6, 2026. Source `89383786`, plus test-only project registration. No
shared fixture repair was present. This result supplements the earlier actual
zero-due mismatch; it does not replace it or provide manual/website acceptance.

Session3020 exited65. Test interval21:10:29.497–21:11:24.414 UTC. Two methods /
three executions failed, seven failure messages, zero passed/skipped/expected
failures. The summary counts parameterized methods; its device row and complete
tree show three executed cases. Root read the complete quiet log, summary fields
and full failure tree, including the synthetic container dump.

Both preserved-domain cases returned a container instead of throwing. Each added
`WaniKani.Fixture.Subject.StudyMaterialMutation.v1.clockWallTimeAnchor` to the
domain; sentinel bytes remained intact, but key/value preservation failed.
The returning-account journey failed its first nonnil projection requirement.
Its later profile, history, forecast, Progress, Lesson and restoration assertions
were not reached and receive no credit.

Artifacts: [summary](red-summary.json), [complete tree](red-tests.json),
[complete quiet output](red-build-test.log). All account values are synthetic;
local Simulator attachment paths in the failure dump are not durable screenshots.

Device67109B9F-D2FE-42FD-83E0-92AAE86306DD, WaniKani Platform Gate20260924,
iPhone17/iOS26.0.1(23A8464), strict fixture scheme, parallel testing off.
The production-construction trap and deny-all fixture environment were retained.
No QA647 interaction, live account mutation, credential access or push occurred.

Exact invocation from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=empty-account-admission-red-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/empty-account-admission-red-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueSeedAdmissionTests -only-testing:WaniKaniIntegrationTests/FixtureEmptyQueueAccountProjectionTests -quiet test > .local/project-ops/empty-account-admission-red-20261006.log 2>&1
```

## Technical Analysis

Problem: ordinary empty accounts reach constructor metadata writers without
pre-write namespace admission, and remain independent legacy reader seeds.
The actual baseline confirms both behaviors. Solution is still pending: admit
fresh revision/profile envelopes before writers, refuse preserved ambiguity
unchanged, restore compatible projections without transforming them, and derive
readers from the shared returning account. No inventory verdict changes.
