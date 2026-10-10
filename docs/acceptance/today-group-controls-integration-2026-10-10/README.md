# Today group controls on protected main

Candidate branch publish/today-group-controls-main-20261010, source9c9979e9,
assembled evidence db6023fd, root project registration178265f9, base916cc2a8/PR144.
TODAY-018 and bounded TODAY-017 remain partial. Two focused tests passed and eight
fresh manual originals document a bounded label/movement/restoration check.
Official comparison, last-boundary recheck and spoken VoiceOver remain unverified.

## Acceptance criteria

Use ordinary no-work newUser in a fresh isolated namespace on owned iPhone17,
iOS26.0.1/build23A8464,67109B9F-D2FE-42FD-83E0-92AAE86306DD. Inspect complete
horizontal labels at Default and vertical labels at Accessibility Medium in
Light and Dark. First Earlier and last Later must be disabled; do not force
them. Move the first group Later once, inspect changed order, use Done, then
same-namespace relaunch and reopen to prove saved placement. Use actually exposed
Form scrolling to reach the last boundary; retain any provider failure.

The accepted source keeps callbacks, identifiers, ordering and boundary logic.
Explicit decorative Image plus independently sized Text repairs compressed
labels; Default uses the existing horizontal adaptation and larger portrait
text can use the existing vertical one. Retained original baseline and two failed
repairs are not replaced by later passing evidence.

## Automated verification

XcodeGen generation exits0. Normal Debug focused01 exits65 before either selected
test executes. The complete663-line log is retained: legacy normal-target tests
lack account-transition types, duplicate AuthenticationRecoveryViewModelTests,
and reference missing ReviewsViewModel. No normal-suite pass or repair is claimed.

One targeted assembly change registers the unchanged DashboardHomeViewModelTests
file and its existing repository/notification mocks in the strict fixture target,
selecting only the two existing movement/persistence methods. No assertion is
weakened or normal test deleted/skipped. Strict02 exits0: two methods/two executions
passed, zero failures, skips or expected failures. Complete quiet log, summary and
test tree were read; see [log](strict02.log), [summary](strict02-summary.json) and
[tree](strict02-tests.json). Exact methods are
`test_moveWidget_whenMovingEarlierAndLater_updatesPersistedOrderAndHonorsBoundaries()`
and `test_moveWidgetAcrossGroupsAndMoveGroup_whenReconstructed_preservesPlacement()`.
UTC start19:48:18.524, finish19:50:51.396. Strict fixture host namespace
`today-group-controls-strict-host-20261010`, both admission guards enabled.
No full suite, final clean build, XCUITest or accessibility audit ran.

## Manual verification

Committed app178265f9, product source9c9979e9, owned iPhone17/iOS26.0.1/build23A8464
above. Built and installed dylib SHA-256 both
`48d99726ad58d0a7f3ed4a9254b12a51da908cbb1f8d6c4021075d9f2e961d27`.
Ordinary hermetic `newUser`, fresh namespace
`today-group-controls-manual-20261010-1951`; no reset or namespace deletion.
Actual PID/argv and ONLY `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`,
and the matching `WANIKANI_UI_TEST_RUN_ID` were checked in a completed separate
response before each input, appearance change, termination or launch. PID43986
uses Accessibility Medium; same namespace PID44368 uses Default. Both launches
use `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario newUser`. No production credential/account was used.

Expected: full names, first Earlier disabled, one Later move changes order and
survives relaunch, then enabled Earlier reverses it. Computer Use actions used
fresh native AX controls; Form Scroll Down was an exposed secondary action.

| UTC / ID | Exact steps and controls | Observed result / original screenshot |
| --- | --- | --- |
|19:52:46 / TODAY-018|Dark/AX Medium43986: Today → Customize Today → Form Scroll Down twice.|Full vertical Move Group Earlier disabled / Move Group Later enabled, Session Summary first. [PNG](TODAY-018-01-first-group-dark-axm.png).|
|19:53:00 / TODAY-018|Change owned appearance to Light without leaving the open form.|Same complete vertical labels and boundary; no ellipsis/intra-word split. [PNG](TODAY-018-02-first-group-light-axm.png).|
|19:53:28 / TODAY-017|Tap visible Move Group Later for Session Summary once, inspect changed group, tap Done.|Upcoming now first, Session Summary second; 0 lessons/0 reviews/no upcoming unchanged. [PNG](TODAY-017-03-moved-light-axm.png).|
|19:56:21 / TODAY-017|Terminate only guarded43986; relaunch same namespace Light/Default44368; inspect Today.|Upcoming remains first and Session Summary second. Saved placement survives root/app reconstruction, not sheet restoration. [PNG](TODAY-017-04-restored-light-default.png).|
|19:56:41 / TODAY-018|Customize Today → Form Scroll Down once.|Complete horizontal Group Earlier disabled / Group Later enabled on first Upcoming. [PNG](TODAY-018-05-first-group-light-default.png).|
|19:56:54 / TODAY-018|Change owned appearance to Dark on same open form.|Same complete horizontal names and AX boundary. Disabled native styling varies; no measured contrast pass. [PNG](TODAY-018-06-first-group-dark-default.png).|
|19:57:21 / TODAY-017|Two further exposed Form Scroll Down actions → visible Session Summary Group Earlier; tap once.|Session Summary returns first, Upcoming second; form now shows Upcoming's enabled movement controls. [PNG](TODAY-017-07-reversed-dark-default.png).|
|19:57:43 / TODAY-017|Last-boundary attempt `scroll(88,'down',3)` fails; inspect unchanged state, then tap visible Done87.|Scroll provider returns `Computer Use server error -10005: noWindowsAvailable`; no movement/retry/rescue credited. Done returns Today with default first-two ordering and 0/0 unchanged. [PNG](TODAY-017-08-returned-dark-default.png).|

All eight originals are unedited simctl captures, 1206×2622 portrait. The table
times are UTC capture times. [SHA manifest](screenshots.sha256) maps originals.
No keyboard is relevant to this control family. Inspecting the Simulator Features
menu exposed appearance/text-size/contrast/location commands but no VoiceOver
command; none was activated. Escape was attempted to dismiss it, but AX reported
no change, so menu dismissal is not asserted. No spoken VoiceOver proof exists.
No orientation change was made; the retained historical reverse-portrait mismatch
remains open. At AX Medium the underlying Today guidance extends below the visible
viewport; these group-control observations are not a whole-dashboard clipping pass.

## Official comparison

Read-only Computer Use in existing public Helium Incognito navigated to
https://knowledge.wanikani.com/widgets/item-lists/ at about19:44–19:45UTC,
October10,2026. Settled title Item Lists | WaniKani Knowledge and requested URL
match; pixels show uniformly blank body and AX only browser chrome. No reload,
settings/extension repair, account login, live customization or owner write.
Cause unknown; no rendered-content/semantic/visual comparison credit. The native
Computer Use API has no documented durable screenshot export here, so the dated
URL/title/body observation records that capture limitation without a website PNG.
Post-manual recheck at about19:58UTC shows the same URL/title/blank pixels; no
content comparison is possible. Historical rendered references remain historical,
not a current pass. Exact group controls are a native extension; no rendered
official equivalent was observed. Compare native labels with the retained
[baseline and failed repairs](../dashboard-group-controls-2026-10-08/manual-result.md):
this source retains arrow meaning, action order, callbacks, full AX button names
and horizontal/vertical adaptation while avoiding split/arrow-only text.

## Remaining gaps

Fresh last-boundary check is blocked by the recorded provider failure; historical
last-boundary evidence is not relabeled as fresh. Full customization,
reverse-portrait contract, spoken VoiceOver, measured contrast/hit regions and
official comparison remain required open checks. First move/restoration, reverse
move and four portrait appearance/text combinations have bounded direct evidence.
Reverse move was not relaunched again. No exclusion or whole inventory verdict
changes. Only two isolated fixture group preference writes occurred; no live
owner mutation, credential exposure or unexpected outbound request was observed
in this slice. Other fixture namespaces and original MVP/guardrails were untouched.

Independent read-only source/artifact review was CLEAR: all eight originals were
opened individually at original resolution; hashes, dimensions and capture times
matched. The reviewer checked the raw test tree/logs and the bounded claims above.
No worker UI interaction or build/test witness is implied.

## Technical Analysis

The product change addresses compressed group labels without altering movement
or persistence behavior. This main-base check separates test-target assembly
failure from product behavior and will retain only actual candidate results.
