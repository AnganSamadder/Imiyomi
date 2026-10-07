# New-user shared readers — executed baseline

October6,2026. Product source17124a1e, packaging5a75f9c5 plus two
project-registration lines (`e336ff2c5ebbbe16e8a870c15132826de4690d69`).
Test blob `007cea455a937b19e34563c36dfaa1dd08c50a4b`.
Root session6199 exited65. Run22:20:43.105–22:21:50.563UTC.

**One method / one execution failed with twelve recorded issues.**
Zero passed, skipped or expected failures. Two actual root constructions each
lack accountProjection and studyProfile; four load/refresh reader rounds each
report Today radicals0/18 and kanji0/18 instead of the declared empty catalog.
The summary's “4 runs” insight describes repeated failure occurrences, not
four independent test executions.

Root read the full [quiet log](red-build-test.log), [summary](red-summary.json)
and [tree](red-tests.json); the retained log matches the original exactly.
The intended actual factories and independent reader assertions were reached;
no compiler, launch or setup failure substitutes for this baseline.
Nonnil account/profile-dependent checks remain conditional and were not reached.
Nil restoration equality is not shared-account acceptance. Other recorded
assertions produced no issues, not a whole new-user parity pass.

## Technical Analysis

The existing declared no-work newUser fixture still routes legacy readers.
Progress/catalog contain no subjects or assignments, while Today falls back to
static eighteen-item category targets. A shared checked, versioned seed/profile
must drive these actual readers and preserve nil full-sync time.
Old namespaces must be preserved/refused, not silently reinterpreted.
Implementation has not started.

This test does not specify a real newly registered WaniKani account's initial
Lesson queue or catalog. AUTH-012, TODAY-013 and PROGRESS-010 remain partial;
first-lessons, onboarding, website/manual comparison and all other gates stay open.
This is unit/integration evidence, not manual Simulator interaction.

Device67109, WaniKani Platform Gate20260924/iPhone17/iOS26.0.1(23A8464),
three guards and parallel testing disabled. Exact command from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=new-user-account-coherence-red-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/new-user-account-coherence-red-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureNewUserAccountCoherenceTests -quiet test > .local/project-ops/new-user-account-coherence-red-20261006.log 2>&1
```

QA647's17124 installed product/PID50437/fresh passed-credit namespace were
untouched. Before the job, root resolved the installed bundle and preserved a
recoverable app copy with matching5e1dfc31e6eafe9c68ed5f85ffa3f1c158209616ea347b1d364a77759fab6278
dylib hash. No full clean build/suite, inventory promotion, owner-account mutation,
credential read, main/guardrails edit or push occurred in this slice.
