# First reflow candidate: rendered failure, not accepted

Native/app commit `e85a72315cc03aeea766a97af385fb509a232f4b`, imported from
`3a5bdf94` after independent source review. The original pre-fix failure remains
in [the new-user baseline](../new-user-baseline-2026-10-08/README.md).

## Supporting automated check

Root's focused strict-audit result finished October 8, 2026, 02:29:43.932 UTC.
Three methods/three executions passed, zero failures/skips/expected failures:
the two unchanged `FixtureNewUserAccountCoherenceTests` and
`RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()`.
Root read the complete [log](executed-candidate/group-controls-green01.log),
[summary](executed-candidate/summary.json) and [test tree](executed-candidate/tests.json).
These protect fixture admission/shared readers/restoration, not rendered layout.
The existing WaniKaniTests movement selectors in the worker plan were not run:
they are not registered in the strict target, and no broader test target was
introduced for this presentation-only change. Manual movement remains pending.

```sh
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
WANIKANI_UI_TEST_RUN_ID=dashboard-group-controls-green-20261008-0230 \
xcodebuild -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' \
  -derivedDataPath .local/project-ops/critical-account-coherence-20261008/DerivedData \
  -resultBundlePath .local/project-ops/dashboard-group-controls-20261008/group-controls-green01.xcresult \
  -only-testing:WaniKaniIntegrationTests/FixtureNewUserAccountCoherenceTests \
  -only-testing:'WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -jobs 2 CODE_SIGNING_ALLOWED=NO -quiet test
```

Root alone reused its compatible strict DerivedData to avoid a second large
allocation on the nearly full disk. No worker build or simultaneous job ran.
This was incremental, not a fresh final clean build or full suite.

## Manual test log

`TODAY-018`, October 8 approximately 02:30–02:33 UTC. Owned iPhone 17
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1/build 23A8464, portrait,
Dark/Accessibility Medium. Ordinary `newUser`, fresh fixture namespace
`dashboard-group-controls-manual-20261008-0232`. Installed built strict product;
both dylib SHA-256 values match
`69754a22ab1fe59ae47f54830fca0815ff6a17f8eba7055c2725e76a1a0818e8`.
Actual PID 99069/argv inspected, then ONLY three process guards in a separate
completed response before input: UI_TESTING=1, NETWORK_DENY_ALL=1 and that exact
UI_TEST_RUN_ID (all prefixed WANIKANI_).

1. Inspect Today/0 lessons/0 reviews/no upcoming. Click visible Customize Today
   using a freshly resolved AX action. A half-height native sheet opens.
2. Invoke the actual Form's exposed Scroll Down twice, inspecting after each.
   At the former failure position, group buttons become narrow, tall pills:
   arrows are visible but no group text is visible. Expected complete readable
   group labels and a vertical fallback; observed a worse layout. AX still says
   Group Earlier (disabled) and Group Later (enabled), not Move Group Earlier/
   Later. Full AX labels do not establish pixel readability.
3. Preserve [original failure PNG](simulator/TODAY-018-candidate-labels-absent-dark-axm.png),
   captured 02:31:41 UTC, 1206×2622. One more exposed Scroll Down brings Add Group
   Above/Below and Remove Group into view; no group label was seen. No additional
   screenshot or successful group movement is claimed.
4. Click visible Done without changing any preference. Fresh AX confirms Today,
   unchanged visible 0/0/no upcoming, sheet closed.

Result: **partial / candidate failed**. No default-size, Light, movement,
reconstruction, spoken VoiceOver or final website comparison credit. No live
account write, credential exposure, unexpected external fixture request,
namespace clearing or device/service reset. Source worker received this concrete
failure for a bounded correction; the failed candidate and evidence remain.

## Technical Analysis

The horizontal row still won the fit selection, but with tall icon-only visible
buttons. The proposed cause is intrinsic sizing interacting with labels that
remain width-flexible; that is a source hypothesis, not measured layout internals.
The next candidate must give the horizontal labels intrinsic width while
allowing the fallback labels to wrap vertically. Passing account/isolation tests
cannot accept either presentation candidate.
