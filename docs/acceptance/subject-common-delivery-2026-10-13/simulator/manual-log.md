# Fresh delivery composition — manual log

Source `b8e839e2a0952713a6daa0e2e97ed0b2565235cf`, branch
`publish/subject-common-readers-20261013`. Owned Simulator only:
FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF, iPhone17/iOS26.0.1/23A8464, portrait,
English/en_US. The freshly built StrictFixtureAudit app is retained at
`.local/artifacts/SubjectCommonDelivery-current-20261013-01/WaniKani.app`.
Debug SHA256 `ae80656f044476021bce4db6cc02ea229d4bd693fe8bfa1a01992a052d1842f8`.
The build includes test support; this walkthrough launches the app directly,
without an XCTest injection or automated navigation. Strict fixture isolation
is compiled in. The focused run passed13methods/21expanded, but does not supply
manual evidence.

Fresh namespaces are delivery-subject-held-current-20261013-01,
delivery-common-active-current-20261013-01,
delivery-common-empty-current-20261013-01 and
delivery-common-workload-current-20261013-01. All launches use -UITesting
-FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario with the
selected persona, -AppleLanguages '(en)' -AppleLocale en_US and three actual
environment markers: UI_TESTING=1, NETWORK_DENY_ALL=1 and the exact run namespace.
Held additionally selects
read.subjectDetailAdjacent.initial.heldUntilReleased.fail-once-server-503.noPriorData
and -FixtureManualLoadingControl. No reset flag or existing store is reused.
Before any input, guards must pass marker, deny-all, namespace, owned executable
and selected arguments, and installed hash checks. Actual receipts are retained.

Default text is Simulator large; larger is accessibility-medium. Original fuller
appearance/reference packets retain their original source/date and are not
relabeled as this runtime. These entries will record new manual interactions and
captures only. Accessibility-tree inspection is not spoken VoiceOver. No live
mutation is permitted; all study/account state here is local synthetic data.

| Inventory IDs | Appearance/text | Steps and controls | Expected | Observed/result | Screenshot |
| --- | --- | --- | --- | --- | --- |

| SUBJECT-043; TODAY-001/003 | Light/default | Launch fresh held account. Pass all five admission guards for PID44293. Inspect Today. | Shared3Lessons/12Reviews. | Pass: counts3/12; no study started. | SUBJECT-043-delivery-held-today-light-default-01.png |
| SUBJECT-043 | Light/default | First intended Settings tap at window610,1545 instead activated Release Fixture Loads; AX changed to Release Next. Second tap610,1568 opened Settings. Three owned margin swipes24,750→250 revealed Subjects; tap visible Subjects and Room. | Preserve primary subject through local error; record pre-release rather than claim held loading. | Pass only for primary/error: Room identity,503,Retry and meaning content retained. Release was queued before the read; no initial-loading credit. | SUBJECT-043-delivery-released-error-light-default-02.png |
| SUBJECT-043 | Light/default | Tap visible Retry. Do not release. | Retry holds; primary content remains usable. | Pass: Loading adjacent subjects, Room/meanings/reading retained. | SUBJECT-043-delivery-retry-held-light-default-03.png |
| SUBJECT-043 | Dark/default | Switch owned appearance to Dark while Retry remains held. | Loading and identity remain readable. | Pass for loading family; no release. | SUBJECT-043-delivery-retry-held-dark-default-04.png |
| SUBJECT-043 | Dark/Accessibility Medium | Increase owned text size while held. | Loading wraps and remains readable. | Pass for loading family; jump strip scrolls horizontally and release overlay covers lower meaning content. | SUBJECT-043-delivery-retry-held-dark-axmedium-05.png |
| SUBJECT-043 | Light/Accessibility Medium | Switch Light while retaining larger text/held state. | Same loading hierarchy. | Pass for loading family; overlay limit retained. | SUBJECT-043-delivery-retry-held-light-axmedium-06.png |
| SUBJECT-043/031 | Light/default | Restore default text. An attempted old-index65 click after full AX reset was refused offscreen; no action credited. Tap freshly observed release6. | Second released attempt recovers without error. | Pass: Next Kitchen, primary retained; loading/error removed. | SUBJECT-043-delivery-recovered-light-default-07.png |
| SUBJECT-031 | Light/default | Tap visible Next Kitchen; never release child. | Independent Kitchen identity and held adjacency. | Pass: Kitchen/だいどころ and loading. | SUBJECT-031-delivery-kitchen-held-light-default-08.png |
| SUBJECT-031 | Light/default | Tap Kitchen native Back to Room. | Recovered parent remains recovered. | Pass: Room/Next Kitchen retained; no loading/error. | SUBJECT-031-delivery-back-room-light-default-09.png |
| SUBJECT-043/042 | Light/default | Terminate only owned app and relaunch identical namespace/args. Re-admit PID46384 before GUI. | Room route reconstructs held read. | Pass: Room at top/loading. No scroll-offset restoration claim. | SUBJECT-043-delivery-cold-room-held-light-default-10.png |
| SUBJECT-014/034/037; SUBJECT-043 | Light/default | CUA horizontal drag was inert; first owned swipe at y486 did not reveal jumps. Swipe345,524→75,524 reveals Related; tap Related, visible Part; same horizontal swipe reveals Part Progress, tap it. Never release child. | Explicit Burned Part/dates, no fabricated history. | Pass: Burned/date, no next review/accuracy/streak. Resurrect/official links untouched. | SUBJECT-034-delivery-part-burned-light-default-11.png |
| SUBJECT-043 | Light/default | Native Part Back to retained Room. Three reverse margin swipes24,250→750 reveal card. | Canceled cold view-owned read exposes Interrupted/Retry. | Pass: Adjacent subject loading interrupted, primary retained. This is not a claim that button-created Retry cancels on push. | SUBJECT-043-delivery-cold-interrupted-light-default-12.png |
| SUBJECT-043/031 | Light/default | Tap visible Retry, observe held loading; tap currently visible Release Fixture Loads. | Consumed503 must not rearm after cold reconstruction/cancellation. | Pass: direct Next Kitchen recovery, no503. | SUBJECT-043-delivery-cold-recovery-light-default-13.png |
| SUBJECT-043; TODAY-001/003/016 | Light/default | Back to Catalog, Done. Inspect Today and tap visible Refresh. | Shared queues survive read recovery/relaunch. | Pass:3Lessons/12Reviews unchanged. No prior-tab or scroll restoration credit. | TODAY-016-delivery-held-refresh-light-default-14.png |
| PROGRESS-006/013; SUBJECT-043 | Light/default | Progress tab-label tap was inert under diagnostic overlay. Six owned margin swipes down reveal Today View critical items; tap it. | Cautious no-statistics copy instead of measured account-health claim. | Pass: No retained review statistics are available to identify Critical Items. Heatmap32Reviews/29Lessons visible. The scripted account’s AX records3Days; ordinary personas are separately tested. Tab tap not credited. | PROGRESS-006-delivery-held-critical-light-default-15.png |
| TODAY-001/003/016 | Light/default | Terminate only owned app. Fresh ordinary active namespace launch, no script/control/reset. Re-admit PID48966, inspect3/12 then tap visible Refresh. | Ordinary counts unchanged. | Pass:3Lessons/12Reviews, no overlay. | TODAY-016-delivery-active-refresh-light-default-16.png |
| PROGRESS-013/016/036 | Light/default | Tap actual Progress icon, then visible Refresh Progress. Two down margin swipes reach Days. | Retained days do not invent account origin. | Pass:2Recorded Days, account start date unavailable; study streak unavailable. | PROGRESS-036-delivery-active-days-light-default-17.png |
| PROGRESS-007 | Light/default | Reverse margin swipe24,250→650,0.3s from Days to Activity. | Period-backed events remain coherent. | Pass:18/14reviews,91%/95%; retained-history caveat visible. | PROGRESS-007-delivery-active-activity-light-default-18.png |
| PROGRESS-005 | Light/default | Same reverse swipe again reaches Item Spread. | Assignment-backed counts agree with ordinary account. | Pass:10/12/3/1/0; kanji/vocabulary split visible. | PROGRESS-005-delivery-active-spread-light-default-19.png |
| PROGRESS-006 | Light/default | Four down margin swipes from Item Spread reach Critical footer. | No statistics means no measured-health inference. | Pass: cautious no-retained-statistics copy;32Reviews/26Lessons heatmap. | PROGRESS-006-delivery-active-critical-light-default-20.png |
| SUBJECT-005/034 | Light/default | Settings icon, three down margin swipes, visible Subjects once. | Unassigned references stay Locked in ordinary account. | Pass:9of23unlocked; Part302/Room301/Roof303Locked. Catalog first entry correct. | SUBJECT-005-delivery-active-catalog-light-default-21.png |
| SUBJECT-034/037 | Light/default | Tap visible Part302; horizontal swipe345,515→75,515 reveals Progress; tap it. | No assignment or lifetime-history fabrication. | Pass: not yet unlocked; no dates, next-review, accuracy/streak. External link untouched. | SUBJECT-037-delivery-active-part-unassigned-light-default-22.png |
| SUBJECT-042 | Light/default | Cold same ordinary namespace/argv; admit PID51401 before GUI. | Restored Part identity, not scroll position. | Pass: Part at top. | SUBJECT-042-delivery-active-cold-part-light-default-23.png |
| SUBJECT-034/037/042 | Light/default | Repeat horizontal jump swipe, fresh full AX, tap observed Progress15. | Unassigned state survives reconstruction. | Pass: unchanged not-unlocked/no-history presentation. | SUBJECT-037-delivery-active-cold-unassigned-light-default-24.png |
| TODAY-001/003; SUBJECT-042 | Light/default | Native Back to Catalog, observed Done. | Same ordinary queues after cold detail/dismissal. | Pass:3Lessons/12Reviews. Tab/scroll restoration not claimed; full Progress cold readback not repeated in this extraction. | TODAY-003-delivery-active-cold-counts-light-default-25.png |
| TODAY-001/003/013/016 | Light/default | Fresh emptyQueues namespace after owned terminate; admit PID52073. Inspect Today, tap visible Refresh. | Empty current queues, future availability retained. | Pass:0/0, next review in1hour, no script/overlay. | TODAY-013-delivery-empty-refresh-light-default-26.png |
| PROGRESS-005/016 | Light/default | Actual Progress icon; observed Refresh127; one down margin swipe. | Empty queues do not erase assignment population. | Pass:10/12/3/1/0. | PROGRESS-005-delivery-empty-spread-light-default-27.png |
| PROGRESS-036 | Light/default | Short down swipe24,650→250,0.3s reaches Days. | Retained days/no inferred account origin. | Pass:2Recorded Days, start unavailable. Activity count labels are above this viewport, not a clipping defect claim. | PROGRESS-036-delivery-empty-days-light-default-28.png |
| PROGRESS-007 | Light/default | Reverse short swipe24,300→510,0.3s brings count labels into view. | Retained period values coherent. | Pass:18/14reviews,91%/95%,days2 below. | PROGRESS-007-delivery-empty-activity-light-default-29.png |
| PROGRESS-006 | Light/default | Three down margin swipes reach Critical footer. | No inferred lifetime health. | Pass: cautious no-statistics message;32Reviews/26Lessons heatmap. | PROGRESS-006-delivery-empty-critical-light-default-30.png |
| SUBJECT-005/034 | Light/default | Settings icon, three margin swipes; visible Subjects once. | Empty lessons remove Lesson-reference assignments, not catalog availability semantics. | Pass:6of23unlocked; Part/Room/Roof and former Lesson references Locked. | SUBJECT-005-delivery-empty-catalog-light-default-31.png |
| SUBJECT-034/037 | Light/default | Tap Part302; horizontal swipe345,515→75,515; fresh observed Progress63. | No fabricated assignment/date/history. | Pass: not yet unlocked, no dates/next-review/accuracy/streak; external link untouched. | SUBJECT-037-delivery-empty-part-unassigned-light-default-32.png |
| SUBJECT-042 | Light/default | Cold same empty namespace/argv; admit PID53877 before GUI. | Restored Part identity, not scroll position. | Pass: Part at top. | SUBJECT-042-delivery-empty-cold-part-light-default-33.png |
| SUBJECT-034/037/042 | Light/default | Horizontal jump swipe, fresh AX, observed Progress63. | Unassigned state survives reconstruction. | Pass: not-unlocked/no-history unchanged. | SUBJECT-037-delivery-empty-cold-unassigned-light-default-34.png |
| TODAY-001/003; SUBJECT-042 | Light/default | Native Back, observed Done54. | Empty queues/future timing retained after cold detail. | Pass:0/0, next in1hour. No tab/scroll restoration credit; complete Progress cold readback not repeated here. | TODAY-003-delivery-empty-cold-counts-light-default-35.png |
| TODAY-001/003/016 | Light/default | Fresh ordinary workload namespace after owned terminate; admit PID54571. Inspect Today then tap Refresh. | Recommendation limit distinct from full Lesson availability. | Pass:15recommended/80Advanced/200Reviews unchanged. | TODAY-016-delivery-workload-refresh-light-default-36.png |
| PROGRESS-005/016 | Light/default | Actual Progress icon; observed Refresh124; one down margin swipe. | Assignment-backed workload spread. | Pass:240Apprentice radicals, other groups0; level1radicals0/320. | PROGRESS-005-delivery-workload-spread-light-default-37.png |
| PROGRESS-007 | Light/default | Short down swipe24,550→300,0.3s exposes count/percentage grid. | Period-backed retained history remains distinct from queue size. | Pass:18/14reviews,86%/93%. | PROGRESS-007-delivery-workload-activity-light-default-38.png |
| PROGRESS-036 | Light/default | Down swipe24,650→250,0.3s reaches Days. | No inferred account origin. | Pass:2Recorded Days, account start unavailable; streak unavailable below. | PROGRESS-036-delivery-workload-days-light-default-39.png |
| PROGRESS-006 | Light/default | Three down margin swipes reach Critical footer. | No lifetime-statistics inference. | Pass:cautious copy;32Reviews/240Lessons heatmap. | PROGRESS-006-delivery-workload-critical-light-default-40.png |
| SUBJECT-005/034 | Light/default | Settings icon, three margin swipes; visible Subjects once. | Declared workload catalog ownership. | Pass:320of320unlocked; first rows In Reviews. Synthetic content explicitly not official. | SUBJECT-005-delivery-workload-catalog-light-default-41.png |
| SUBJECT-034/037 | Light/default | Tap visible1000; visible Progress61. | Correct type/stage and supplied dates, no lifetime history. | Pass:Radical/Apprentice2, Jan13unlocked/Jan14lessons/Jan15next, no accuracy/streak. No external official URL exists for synthetic1000. | SUBJECT-037-delivery-workload-radical-progress-light-default-42.png |
| SUBJECT-042 | Light/default | Cold same workload namespace/argv; admit PID56624 before GUI. | Restored1000identity, not scroll position. | Pass:Radical1000at top. | SUBJECT-042-delivery-workload-cold-radical-light-default-43.png |
| SUBJECT-034/037/042 | Light/default | Tap visible Progress again. | Assignment survives reconstruction without invented history. | Pass:Apprentice2/same three dates, no accuracy/streak. | SUBJECT-037-delivery-workload-cold-progress-light-default-44.png |
| TODAY-001/003; SUBJECT-042 | Light/default | Native Back to320catalog, observed Done54. | Queues and recommendation limit unchanged. | Pass:15recommended/80Advanced/200Reviews. No Tab/scroll credit; full Progress cold readback not repeated here. | TODAY-003-delivery-workload-cold-counts-light-default-45.png |

No state is accepted from a screenshot or automated test alone. Current read-only
Helium comparison must also be recorded before delivery. Exact capture timestamps
and hashes will be retained in metadata; this log does not invent action times.

The bounded delivery walkthrough contains45newmanualcaptures:held15,ordinary
active10,empty10,workload10. Light/default42,Dark/default1,Dark/AccessibilityMedium1,
Light/AccessibilityMedium1. Only the held Retry-loading family was repeated in
four modes here. The imported broader four-mode packets retain their original
commits and limits. This extraction does not newly prove all appearances for
Today, Progress, catalog or progression. No automated navigation, live study,
note/synonym/settings/resurrection, Community write or owner-account operation
was performed. AX labels were inspected where returned; no spoken VoiceOver,
measured contrast/targets, keyboard journey or alternate orientation/device
was verified in this bounded delivery walkthrough.
