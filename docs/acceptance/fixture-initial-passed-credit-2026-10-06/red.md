# Initial passed credit: executed baseline

October 6, 2026. Product source `52a1238f`; packaging HEAD `6f52a52a` plus
test registration only. AppContainer blob `ead2d6daf29f3550f28a952cf800fa886cfff0f2`,
new test `e3b1279af138b869910364297b41d5a76e4ead7b`,
project `7ecfa6d9259b407c55bbb5558e344671fdb21403`.

## Exact result

Root session 41536 exited 65. From 21:39:37.310 to 21:40:28.557 UTC,
one method / two persona executions failed with twelve expectation issues;
zero passed, skipped or expected failures. Both ordinary activeMidLevel and
emptyQueues reached the actual Progress reader. Each had the same sixteen
Guru-or-higher assignments without passed dates; passed membership and four
represented level/type counts disagreed with the corresponding passed tiles.
The failure is behavioral, not a compile, launch or setup error.

The complete nine-line [quiet log](red-build-test.log), [result summary](red-summary.json)
and [test tree](red-tests.json) were read and preserved. The summary's one
representative failure is not the full issue count; the tree contains all twelve.
This supports the independent visible contradiction reported during the separate
52a manual walkthrough. Its final manual packet has not yet been reviewed here.

Device 67109B9F-D2FE-42FD-83E0-92AAE86306DD, WaniKani Platform Gate 20260924,
iPhone 17 / iOS 26.0.1 (23A8464). Root held the sole expensive lane after QA's
explicit release. No manual interaction is attributed to this automated run.

Exact command from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=initial-passed-credit-red-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/initial-passed-credit-red-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureInitialPassedCreditTests -quiet test > .local/project-ops/initial-passed-credit-red-20261006.log 2>&1
```

## Technical Analysis

The initial dashboard assignment seed supplies nil permanent passed markers at
Guru or beyond, whereas Progress item state falls back to current stage. The
level summary uses permanent markers. Fix fresh synthetic initial values and
explicit revision admission, not the real Progress rule or restored account dates.
Accepted transition/regression behavior, other personas and full parity remain
separate requirements; this initial-state contract does not establish them.

Before any later install, the actual installed 52a app was resolved and copied to
ignored `.local/project-ops/preserved-manual-product-52a1238f-20261006/WaniKani.app`.
Original and copied dylib hashes both
`75426adf5e063f9b5f0d7efe8b59353d21eb136a078935449482d591b8f93324`.
QA647's PID38171, namespace and device remain untouched. No owner-account mutation,
credential access, main/parked-guardrails changes, push or inventory promotion.
