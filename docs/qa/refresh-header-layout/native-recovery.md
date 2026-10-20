# Compact study headers and refresh

This change starts from accepted wanikani-mobile main `4db1f0f482366b512f1136b74d69663947d920ee`.
It adapts the header and refresh behavior from wanikani-app PR #6, feature commit
`1f12bc4793493baec24771add702a8a6393d82a5`, with the preserved
`f4b0ef68` header evidence as historical reference. Necessary patches, screenshots
and requirements are archived offline under the correct project's ignored ops area;
this change no longer depends on an old checkout or live wrong-repository PR.
The old validation results do not certify this candidate. No baseline, Android,
or CI changes were imported.

## Behavior and acceptance

- Progress has no refresh button or empty navigation row. Opening the tab,
  returning from the background, or pulling down reads Progress again.
- Lessons hides its empty navigation bar during study. The bar remains visible
  throughout the quiz so the meaning-to-reading transition keeps its geometry
  and the Kana Chart stays available.
- Today puts its 44-point customization control inside the pink header.
  Loading, failure, retry, retained content, and customization save errors remain
  available. A failed refresh has a retry control; a successful load needs no
  permanent refresh button or standalone status card.
- AppScreen constructs its content when the observing parent updates, so a
  refreshed snapshot can change visible values. Its native refresh control
  attaches to the containing scroll view and cancels only its own task.
- Cancelled Today reads cannot publish late results or reconcile notifications.
  Reentry joins the previous read, then retries if that owner was cancelled.
  Cancelling a waiter leaves the request owner alone.

## Reference comparison

On 2026-10-16, the T3 browser rendered the public
[customization guide](https://knowledge.wanikani.com/widgets/how-to-customize-dashboard/)
and [first lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/).
The customization guide describes widget groups, visibility, arrangement, and
restoring defaults. Its embedded website images place customization in the
account menu. This client keeps its native customization sheet and puts the
entry control beside Today's title. The lessons guide shows separate study and
quiz phases; this change preserves the client's quiz tools.

The public [dashboard](https://www.wanikani.com/dashboard) redirected to login.
No credentials were entered and no live account writes were made. Comparison
with a signed-in website dashboard remains unavailable. Current native screen
comparison belongs to the coordinated parent Simulator lane.

## Regression checks

Tests were supplied to the parent before production changes for a run on the
accepted base. Runtime failure-before and pass-after results must come from that
lane; this worktree has not run native builds or Simulator tests.

- `AppScreenRefreshTests/test_publishedContentChangeUpdatesRetainedScreen` hosts
  a screen, changes its observed value, and checks that the native label updates.
- `DashboardRefreshOwnershipTests` covers late initial and refresh responses,
  notification ownership, reentry after cancellation, independent waiter
  cancellation, and recovery when Upcoming is hidden.
- `ProgressRouteEntryTests/reentryAfterInitialFailureRetriesWithoutToolbarButton`
  catches the failed-state idle guard that otherwise prevents another read.
- `StudyHeaderUITests` covers light/dark headers, largest text, customization
  sheet access, native pull and foreground refresh, retained Today values after
  failure, retry, and stable quiz navigation with Kana Chart access.
- The existing Today recovery UI scenario now pulls down instead of tapping
  the removed refresh button.

Local `swiftc -frontend -parse` checks and `git diff --check` passed. SwiftLint
reported existing file-size and legacy violations; the committed changed-line
lint check is recorded with the implementation handoff.

## Commands for the parent lane

Use the lane's existing destination, DerivedData, fixture store, and result
bundle settings. Regenerate with `make -C apps/ios generate` so the new tests and
DashboardFetchCompletion source enter the generated project.

```sh
apps/ios/Scripts/test-unit.sh \
  -only-testing:WaniKaniTests/AppScreenRefreshTests \
  -only-testing:WaniKaniTests/DashboardRefreshOwnershipTests \
  -only-testing:WaniKaniTests/ProgressRouteEntryTests \
  -only-testing:WaniKaniTests/DashboardHomeViewModelTests \
  -only-testing:WaniKaniTests/ProgressOverviewViewModelTests

apps/ios/Scripts/test.sh \
  -only-testing:WaniKaniUITests/StudyHeaderUITests \
  -only-testing:WaniKaniUITests/WaniKaniUITests/test_todayRecovery_retriesInitialFailureAndRetainsContentWhileRefreshing \
  -only-testing:WaniKaniUITests/WaniKaniUITests/test_lessonInitialStudy_keepsHeroHeaderVisible \
  -only-testing:WaniKaniUITests/WaniKaniUITests/test_lessonsFixture_completionRefreshesTodayWithoutManualRefresh \
  -only-testing:WaniKaniUITests/WaniKaniUITests/test_todayProgressSummaries_openNativeProgressDetails
```

Candidate rendering, gesture behavior, accessibility audit, orientation, and
manual recovery remain unverified until the parent runs them. No phone install
or hardware claim is part of this change.

## Correctness follow-up

Foreground events now stay pending while a request is held. Both screens observe
`isFetching` through the whole request, including Today's extra-study work, and
consume one coalesced foreground intent after completion. Opening a hidden
screen can satisfy its pending intent with the ordinary entry read.

`AppForegroundRefreshIntentTests` checks inactive, hidden, busy, and one-time
consumption decisions. Today and Progress tests hold both initial and refresh
reads, simulate repeated background/foreground intent, and require exactly one
follow-up read. The duplicate-load test now waits for a registered joiner instead
of expecting it to finish before release. Cancellation tests observe registered
waiters with bounded deadlines and verify one repository read while held.

StudyHeaderUITests keeps the runner's fixture run ID and explicitly resets
fixture state on each launch. The largest-text scenario also checks reachable
Progress controls and the Lessons quiz entry. Native results remain owned by
the parent lane; add `-only-testing:WaniKaniTests/AppForegroundRefreshIntentTests`
to its focused unit command.


The parent reported three Dashboard cancellation tests failing on accepted main
for the expected old behavior. The direct AppScreen native-label check passed
on that baseline, so it does not demonstrate a freshness regression. Current
Dashboard card/count updates and native pull/spinner/cancellation behavior still
need the parent's candidate checks. The Today recovery UI scenario now also
keeps the factory run ID and resets fixture state. Progress cancellation/reentry
waits for registered joiners and checks cancellation completion before releasing
the held owner, with two-second deadlines.

## Progress pull investigation

The parent reported that UI01's first pull left the sync label at its initial
value. Source inspection at `0b7601d` does not establish whether that gesture
started a read or whether the rendered values changed.

The exact launch includes `-FixtureProgressCorrectPercentage`. That dedicated
probe excludes ordinary canonical-account admission. Its Progress repository
therefore has no account projection supplying a fixed `lastFullSyncDate`.
The first read generates 32 reviews and a sync date five minutes before the
fixture clock. A later read generates 33 reviews and uses the fixture clock as
the sync date. Correct Percentage only seeds widget configuration; it does not
freeze repository reads.

`HeaderProgressFixtureRefreshTests` matches those launch flags and checks that
contract through the actual root and Progress route-entry method. This new
check is supplied for the parent lane and has not run here. Its result separates
a fixture-contract failure from the gesture/rendering investigation.

The bridge searches upward from the screen content background for the nearest
UIScrollView, installs its UIRefreshControl, and invokes Progress route entry on
valueChanged. Its attachment, actual gesture delivery, spinner lifetime, and
whether detachment cancels a request cannot be established by source alone.
No production change is justified yet. The existing UI expectation is retained
for the parent's manual pull inspection. Run the focused contract with
`-only-testing:WaniKaniTests/HeaderProgressFixtureRefreshTests`.

## Coordinated native results

The combined candidate passed 277 focused methods, zero failures/skips, in
`combined-unit03` through the complete `Scripts/test.sh` safety wrapper. That
selection includes Dashboard refresh ownership, foreground intent, Progress
route entry and the relevant view-model neighbors. An inherited Dashboard
forecast assertion fails identically with accepted-main model source; it remains
recorded separately. Two notification diagnostic methods require a normal host
and were not run under fixture flags. No full-suite pass is claimed.

`native-control01` passed six methods, zero failures/skips, through the same
wrapper. Its new `ProgressNativeRefreshControlTests` hosted the real screen,
found the containing scroll view's native control, sent `valueChanged`, observed
the actual request retaining its model snapshot, checked 32→33 reviews and sync-date
advancement, and verified the spinner stopped. The other methods rechecked the
canonical and explicit-reset fixture contracts. The earlier dedicated
`HeaderProgressFixtureRefreshTests` also passed in `fixture-green04`.

Manual foreground navigation on the isolated iPhone 17/iOS 26.0.1 Simulator
changed Progress's visible sync label from 10:55 AM to 11:00 AM after Home and
return. Its light appearance showed the compact Progress header. Computer Use
subsequently rejected coordinate/drag/scroll actions with
`-10005: noWindowsAvailable` while accessibility clicks and reads still worked;
that is not a manual pull-gesture pass. The independent UI foreground and pull
methods now run separately so one failure cannot hide the other.

The earlier combined UI run passed light/dark primary headers, Today foreground
refresh and Today refresh failure/retry. Other UI cases failed, including the
Progress pull assertion and fixture/navigation setup in neighboring slices.
Updated lesson setup and separate Progress checks are committed; their rerun
is pending. Hosted control behavior does not establish gesture delivery or
screen-removal cancellation, and no production bridge change is justified yet.

Independent review found the first hosted test did not assert rendered freshness
or spinner activity during the request. Tests-only `f70f85b` added a held fixture
read, UIKit accessibility-tree traversal and an in-flight spinner assertion.
In `native-control02`, that expanded test compiled and executed, but failed after
5.5 seconds while looking for the initial SwiftUI freshness label. It failed
before sending `valueChanged`, so the run does not establish a product freshness
regression or the expanded in-flight result. Public hosted AX traversal was not
reliable for this screen and has been removed without adding hooks or changing
the bridge.

The hosted test now covers the actual attached control, a registered held
request, `.loaded` state with `isFetching` and `isRefreshing`, the retained model
snapshot, an active spinner while held, 32→33 model reviews, sync-date advancement
and eventual spinner completion. At combined source `ce10cfc`,
`native-control03` passed that method through the complete safety wrapper with
zero failures/skips. The registered held read and active spinner were observed
before release.
It does not claim rendered content, gesture delivery or screen-removal cancellation.

`headers-ui02` executed seven methods with six passes and one test-locator
failure. Progress pull passed in 14.3 seconds and Progress foreground passed in
9.8 seconds; each independently checks the updated rendered freshness label.
Largest-text navigation passed in 53 seconds, light/dark primary headers passed,
and Today foreground and failure/retry passed. These UI results and the manual
foreground observation provide the rendered-freshness evidence separately from
the hosted control/model test. The remaining lesson test looked for a keyboard
Done toolbar; `2f16783` switches it to the pinned submit action, whose production
action already clears focus. That locator fix still needs its own runtime result.

## Today recovery source checkpoint

At the parent's `bc0a67e` validation, all seven StudyHeaderUITests passed. The
existing Progress-summary neighbor still expected Past 7 Days without adding
that period. Comparing current source with accepted `4db1f0f` found identical
blocks for its test method, UITestApplicationFactory.make, the fixture Progress
configuration loader, and ProgressWidgetConfiguration.default. The default at
line 1069 contains only Today. The neighbor at line 443 launches activeMidLevel
without `-FixtureProgressCorrectPercentage`; that flag is required for the
fixture loader at AppContainer.swift line 2463 to seed all periods. It never
adds Past 7 Days. This is an inherited test/setup mismatch for a fresh
configuration, not a new header requirement. A prior saved configuration can
change the result; no matched-baseline native result is claimed. The neighbor
and its assertions are unchanged.

The Today recovery neighbor did retry successfully, then failed to find the
`dashboard-refreshing` AX identifier after pulling. The supplied 31.15-second
video shows both the native refresh spinner and “Refreshing dashboard...” at
26 and 30 seconds, with 3/12 counts retained. The failed AX dump shows the
loaded counts without that identifier. These observations do not establish
that the pull failed to refresh. The exact relation between XCTest observation,
quiescence, and the later AX snapshot remains unresolved. The eight-second
fixture delay is retained; no short-lived-state explanation or bridge defect
is asserted from source alone.

`DashboardRecoveryRefreshControlTests/retryAfterInitialFailureKeepsCurrentNativeControlUsable`
is a tests-only checkpoint for the parent lane. It hosts the actual Dashboard
with the exact `-UITestDashboardRecovery` fixture, waits for its first offline
failure, dispatches the same Task/load action used by Retry, waits for its owner
to finish, and resolves the currently attached native control after the
error/loading/content transitions. It then sends valueChanged and checks that
a new refresh owner starts, state remains loaded, counts stay 3/12, the spinner
is active during the eight-second request, and both owner and spinner finish.
It checks for detached waiters before and after refresh. It does not synthesize
labels, inspect private AX, simulate a gesture, or claim a rendered-content or
button-tap pass. Twelve-second waits and a one-minute test limit bound it.
No product code or failing UI assertion changes at this checkpoint; native
execution is pending.

## Recovery control result and neighbor setup

At source `881eec8`, integrated as `05e0b2a`, `dashboard-control02` passed
`WaniKaniTests/DashboardRecoveryRefreshControlTests`: one Swift Testing method,
24.711 seconds, zero failures/skips, no runtime warnings, and complete
`Scripts/test.sh` exit 0. The current attached control started a refresh after
the eight-second initial failure and Retry, retained loaded 3/12 model counts,
kept its spinner active during the request, then finished without external
effects. This establishes control/model/lifecycle behavior, not rendered-label
or gesture coverage. The earlier method selector without `()` executed zero
tests; its wrapper correctly rejected the run with exit 2. Use the whole-class
selector above.

The Progress-summary neighbor now explicitly launches with
`-FixtureProgressCorrectPercentage` and `-FixtureResetPersistentState`.
The fixture loader seeds the expected comparison periods; reset removes
dependence on configuration left by an earlier test under the runner's shared
ID. The existing factory run ID and every navigation/content assertion remain
unchanged. The corrected neighbor subsequently passed in `headers-ui04`:
`WaniKaniUITests/WaniKaniUITests/test_todayProgressSummaries_openNativeProgressDetails`.

Today recovery's observation remains unresolved. `DashboardHomeView.swift`
lines 308–318 creates `ProgressView("Refreshing dashboard...")` with identifier
`dashboard-refreshing` only while state is loaded and `isRefreshing` is true.
The model sets that flag before its repository awaits and clears it after both
reads finish. The recovery fixture delays requests by eight seconds. The UI
test queries descendants of any type by the exact identifier, so its source
already avoids assuming a particular SwiftUI AX element type. No source evidence
supports broadening the query to a label or changing the bridge.

The preserved recovery03 manifest timestamps the synthesized pull event at
1792209745.001, the first saved failed-query description at 1792209754.551,
and the final AX hierarchy at 1792209758.687. The saved query chain explicitly
matches `"dashboard-refreshing" IN identifiers`; it does not contain an
in-flight hierarchy. These attachment times do not prove when the first query
began. Together with the video showing the indicator at 26 and 30 seconds and
the final hierarchy showing completed content, they support investigating
XCTest action/query scheduling before changing product behavior. The hypothesis
is that observation occurs after the refresh completes; it is not established
by the saved artifacts. The existing refresh, retained-content and completion
assertions are preserved for the parent's rerun.

## Final observation-window experiment

At combined source `185a12d`, `headers-ui04` passed all seven focused header
journeys and the seeded Today-to-Progress neighbor: eight of nine cases passed.
The retained TodayRecovery assertion again failed after XCTest waited through
the eight-second refresh before querying its transient label. This run exited
65 and is not a passing safety-wrapper result.

A bounded fixture-only experiment extended the third summary read to sixteen
seconds. Its three policy methods passed the complete wrapper, but the original
UI assertions still failed in `recovery-ui05` at `c3be20e`: postgesture idle
waiting ran from 24.29 to 41.84 seconds, and the first label snapshot started at
42.87 seconds. The fixture extension and its diagnostic tests were removed
because they did not solve observability. The ordinary fixture, assertions and
timeouts remain intact; the failed experiment is retained in Git and local
results. No bridge or product behavior was changed to satisfy the test.

Current evidence separates the layers: seven UI journeys pass, the seeded
navigation neighbor passes, Progress and Dashboard hosted native control checks
pass complete wrappers, and manual foreground navigation advances the visible
Progress sync date. The Today in-flight UI assertion remains a verification
blocker. Hosted checks and recorded video do not turn that failed assertion into
a pass. Spoken VoiceOver, orientation and hardware behavior remain unverified.

![Synthetic Progress after foreground refresh](progress-foreground-light.png)

## Accepted-main Today recovery comparison

`headers-today-baseline01` passed one UI case in 31.308 seconds through the full
safety wrapper with exit 0 and no runtime warnings. Product source was accepted
`4db1f0f482366b512f1136b74d69663947d920ee`; setup-only `46febb5` retained the
factory run ID and added namespace reset. The wrapper overlay was `fe2e613`.
The original Refresh-button action returned at 21.53 seconds and its first
refresh-label check at 22.56 observed the eight-second request in flight.
The retained-content and completion assertions passed. The current pull failure
cannot be classified as an inherited failure of that button-driven test.

The installed Xcode 26.0.1/17A400 public headers mark coordinate gestures and AX
snapshots as main-actor APIs. Apple's [coordinate gesture documentation](https://developer.apple.com/documentation/xcuiautomation/xcuicoordinate)
and [snapshot contract](https://developer.apple.com/documentation/xcuiautomation/xcuielementsnapshotproviding)
provide no documented way to make a snapshot interrupt a synchronous gesture's
idle wait. Earlier expectation registration alone does not establish that timing.

Two local distance probes retained the eight-second fixture, every assertion,
and all timeouts. Neither passed. The y=0.38 endpoint produced a short stretch
and snap-back without starting refresh, so it did not test in-flight observation.
The calibrated y=0.52 endpoint did start refresh. Its recording at 26 seconds
shows both spinners, "Refreshing dashboard...", and the retained 3 lessons and
12 reviews. XCTest waited for idle from 22.22 to 31.23 seconds, then began its
label wait after completion. That case failed in 36.933 seconds with wrapper
exit 65. The original y=0.75 gesture remains in the delivered test.

![Synthetic Today retains counts during the calibrated pull refresh](today-pull-inflight-light.png)

These recordings establish visible retained content during those requests.
They do not turn the failed in-flight XCTest assertion into a pass. At that stage the PR
remained draft for that observation blocker, resolved by the checkpoint below. No fixture delay, product bridge,
assertion or timeout was changed to manufacture a passing result.

## Rendered checkpoint closes the observation gate

At source `2a0035d`, the real pull test uses an explicitly enabled, DEBUG-only
fixture checkpoint. It captures the actual window while the native refresh
control is active, then retains that image through XCTest's synchronous idle
wait. The repository delay and original y=0.75 gesture are unchanged. The
checkpoint contains pixels and native-control state, never Dashboard counts.

After the gesture returns, Vision checks the captured image for the rendered
refresh label and the 3/12 values beneath their metric labels. A fresh capture
generation prevents reuse of an earlier frame. Initial failure, Retry, loading,
current counts, completion, error and denied-transport assertions remain.

Independent review found a possible false positive from the recommendation
footer. The added image regression reproduced that failure before the fix.
Number candidates now must be standalone observations in the metric column;
the footer-only negative case and genuine-value positive control both pass.
The follow-up independent review found no actionable issue.

`dashboard-rendered02`, combined source `47022a4`, passed all four selected cases
through the complete safety wrapper with exit 0, zero failures/skips and no
runtime warnings: the two image regressions, the real pull recovery journey
35.428 seconds, and the ordinary foreground-refresh neighbor 23.830 seconds.
The earlier focused unit, seven header journeys and seeded navigation evidence
remain valid for the unchanged product behavior. This resolves the local
observation gate without a model-only substitute or a waived failure.

![Actual rendered window captured during the real pull](today-rendered-checkpoint.png)

The image establishes one in-flight checkpoint, not continuous coverage of every
frame. Spoken VoiceOver, orientation and hardware checks remain unverified.
GitHub's requested automated review hit its quota; completed local independent
reviews and local verification do not represent that service as passing.
