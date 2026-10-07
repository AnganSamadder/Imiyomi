# Parallel parity wave: platform admission and account-coherence failure

Source `1244b8a0863e8b56208160d7c1486200cb5f7f66`, containing product `6f84b17e098f89dcd869511329c0e258d928a080`. This wave resumed separate platform, Today/Progress, Lessons, Reviews, Subjects/Search, Extra/Settings/Auth, Community and independent QA audits. It does not certify any whole inventory item. No product code changed in this evidence packet.

## Focused platform execution

Two existing positive integration checks passed under StrictFixtureAudit on a new isolated iPhone 17 Simulator, iOS 26.0.1, build 23A8464, device `67109B9F-D2FE-42FD-83E0-92AAE86306DD`:

- `HermeticFixtureRootAdmissionTests/strictHostIsFixtureBeforeExplicitRuntimeConstruction()`
- `RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()`

Exact result: exit 0, 2 passed, 0 failed, 0 skipped, 0 expected failures. Start timestamp 1790225809.461; finish timestamp 1790225927.796, September 24, 2026 at 04:58:47.796 UTC. Full quiet log, summary and test tree were read. Local result: `.local/project-ops/platform-positive-20260924.xcresult`; log has the matching base name. Command used the existing WaniKani-LocalLegacyAudit scheme, StrictFixtureAudit configuration, explicit two-test selection, disabled parallel testing and `WANIKANI_UI_TEST_RUN_ID=parallel-platform-positive-20260924` as a build setting.

The first check inspects its real host fixture boundary and strict build. The second constructs and exercises all 31 registered root dependencies, requires fixture credential access, and rejects real credential/external request evidence. This is active-mid-level root admission, not every scenario/route combination. Source inspection identified 28 scenario families; their presence is not fresh behavior proof. The production-dependency array alone is not instrumentation; construction guards and real graph execution supply the relevant evidence. The external process sampler missed the short-lived test host, so no separate runtime argv/environment capture is claimed. Afterward, neither the requested namespace nor native-unit-tests violation marker was present. The negative transport test was not rerun in this wave.

The new device took 2 minutes 26 seconds to complete first boot and migration. No shared service reset or old-device change was needed. The retained Extra Study device and namespace were preserved.

## Manual Today/Reviews observation

TODAY-003/004; September 24, 2026, approximately 05:01 to 05:04 UTC. Light/Default, portrait, same new device. The installed and built product debug dylibs matched SHA256 `e879522e7b2956c5950a1d4292a29a869033e6822a7153430e5d61dd11cc9c59`.

Actual manual process 32743 was checked before interaction: `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -UIPreferredContentSizeCategoryName UICTContentSizeCategoryL`; guards `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, run ID `parallel-today-active-manual-20260924`. This is a new synthetic namespace, not an owner account. No reset flag was used.

| Steps / expected behavior | Observed result | Evidence |
| --- | --- | --- |
| Launch the committed fixture; inspect Today counts and labels before tapping. Expected shared account availability. | Today shows 3 lessons and 12 reviews, with recommendation guidance beneath the two metric cards. | [TODAY-003-01](TODAY-003-01-active-light-default.png) |
| Manually tap the Reviews metric at device point 296,332. Expected native session for the displayed due account work. | Native Radical Meaning question for 言 opens, but shows 1 left rather than 12. No answer or submission. This is a fixture-coherence failure, not an accepted count contract. | [TODAY-004-02](TODAY-004-02-one-item-destination-light-default.png) |
| Attempt Today tab return; inspect before more input. | A fresh-system keyboard introduction appears during delayed focus. The first return attempt is not credited. | Diagnostic capture inspected locally; no durable screenshot claimed. |
| Select Continue on the keyboard introduction through Computer Use; explicitly toggle software keyboard with Cmd+K. Tap Today at 64,820. | Today returns with 3/12 unchanged. CUA exposes the Lessons label with value "3 available" and Reviews label with value "12 available", both with navigation hints. | Inline CUA screenshot/tree observed; no separate durable return capture. |

Only the above interactions were performed. Lessons metric, Refresh, empty/error variants, Dark/Default, Accessibility Medium, orientation and spoken VoiceOver were not completed in this journey. App AX was available through CUA on the new device; this is not a spoken VoiceOver pass. The direct Simulator bridge still returned an empty tree/invalid-dimensions screenshot error. Raw simctl screenshots and CUA screenshots worked; availability differs by tool/device. No screenshot is being presented as proof of an unperformed gesture.

## Official reference and comparison

At approximately 05:01 UTC, the public [Reviews widget guide](https://knowledge.wanikani.com/widgets/reviews/) was opened and inspected through rendered Helium Incognito. Its white article below the cyan knowledge header shows an illustrated Reviews card with a count badge, explanatory text and Start Reviews button. The guide describes a total due-item count and optional Apprentice priority count. No account prerequisite; no live Start Reviews action was performed. The screenshot was inspected inline; the documented app-control API provided no durable export, so this written record is retained.

The native count card and route preserve the broad count-to-session action, but the fixture's twelve-to-one mismatch prevents account-consistency acceptance. The guide illustration is not a live dashboard observation, nor proof of native visual equivalence. Native layout replaces the standalone illustrated card/button with an actionable metric in Session Summary; final visual and responsive acceptance remains open. The [level-progress reference note](website-level-progress.md) is separate discovery evidence, not a native Progress comparison.

## Technical Analysis

**Problem:** isolation and account-data coherence are different properties. The admitted active fixture combines a dashboard with twelve due kanji assignments and a separate one-radical review fixture. Fixture review acceptance is stored independently of the dashboard's immutable review summary.

**Solution status:** preserve the failure and block cross-feature count acceptance. The successor branch adds `activeAccountDashboardAndReviewsShareDueAssignments()`. Its first run exited 65 with 1 failed, 0 passed/skipped on September 24 at 05:08:05.720 UTC, in `.local/project-ops/account-coherence-red-20260924.xcresult`. Full log, summary and test tree were read. Four assertions failed for the intended reasons: assignment 51 versus 10 through 21, subject 151 versus 10 through 21, count 12 versus 1 before submission, and count 12 versus 0 after accepted fixture submission and dashboard refresh. The test's request-isolation assertion did not fail. This is an intentionally failing regression, not a passing gate. The regression is included alongside this packet; the app product is unchanged. The intended repair is shared fixture assignment/subject/submission data, not repeating one subject twelve times. No fix or passing regression is claimed here. Production behavior was not implicated by this fixture observation.

Other exact open gates from the bounded audits: malformed account-scenario selectors can silently choose activeMidLevel; production Community write-access families remain signed out with unwired authorization callbacks; uncertain production Review submissions are not proven recoverable by fixture reconciliation; cross-account clearing needs distinguishable A/B personas; fixture search ordering is not production ranking; silent audio fixtures cannot prove audible pronunciation. None is excluded or marked verified.

Independent report/image review found no privacy or evidence-claim blocker. The reviewer identified a meaningful regression gap: a future fix that cleared every queued review could satisfy the first version's post-submit count check. The test was strengthened to compare assignment-to-subject pairs and require the exact original queue minus only the accepted assignment.

The strengthened run also exited 65 with 1 failed, 0 passed/skipped, finishing at 05:15:09.079 UTC. Its local result is `.local/project-ops/account-coherence-strengthened-red-20260924.xcresult`; full log, summary and test tree were read. Three assertions failed: assignment/subject pair `[[51,151]]` versus twelve pairs `[[10,10],…,[21,21]]`, initial count 12 versus 1, and post-submission count 12 versus 0. The exact remaining-queue and request-isolation assertions did not fail. Neither coherence run has an external runtime process capture. No passing regression or fixed implementation is claimed.
