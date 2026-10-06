# Passed-credit revision admission: executed baseline

October 6, 2026. App source remains `52a1238f`; packaging HEAD `21d88ad4` plus
two registration lines. Test blob `4b5723990796b679b9074aa80a2af556df11dd84`,
project `d2cab9b85050c5c5d784b18a1a9ee86038bec2e2`.

Root session 34385 exited 65. From 21:42:11.723 to 21:43:18.876 UTC,
one method / two executions failed with two recorded issues: both legacy active
nil-revision and empty revision1 envelopes were admitted. Subsequent full-domain
and exact-byte assertions produced no issues. This proves missing rejection,
not a rewrite observed in these particular second constructions.

Zero passed, skipped or expected failures. Full nine-line [quiet log](red-build-test.log),
[summary](red-summary.json) and [tree](red-tests.json) were read and retained;
the preserved log matches the original byte-for-byte. The actual factory was
reached; no compile, launch or setup failure substitutes for the intended result.

Same strict 67109B9F-D2FE-42FD-83E0-92AAE86306DD, WaniKani Platform Gate 20260924,
iPhone17 / iOS26.0.1 (23A8464), parallel-off and three guards as the separate
[initial-credit baseline](../fixture-initial-passed-credit-2026-10-06/red.md).
QA647 and its installed product/namespace remained untouched. This is automated
contract evidence, not manual Simulator validation.

Exact invocation from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=passed-credit-revision-admission-red-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/passed-credit-revision-admission-red-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixturePassedCreditRevisionAdmissionTests -quiet test > .local/project-ops/passed-credit-revision-admission-red-20261006.log 2>&1
```

## Technical Analysis

Changing fresh fixture passed markers requires explicit initial-seed compatibility.
Reject incompatible preserved envelopes before constructor metadata writes;
never repair dates or receipt state in decoded accounts. The compatibility setup
changes only revision metadata and proves equality of other decoded values. Exact
byte preservation is assessed after that setup, not across JSON reserialization.

Matching new-revision restoration and existing study/interruption neighbors are
subsequent gates. No implementation or manual pass, owner-account mutation,
credential access, main/parked-guardrails edit, push or inventory promotion here.
