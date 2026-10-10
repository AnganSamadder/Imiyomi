# No-work new user: refreshed manual acceptance, with open gaps

October 8, 2026, approximately 02:05–02:20 UTC. App source
`004e775b0b256c1be8e86f360f4dd0a73501be9c`, evidence HEAD `793d189d`.
Owned iPhone 17 `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1/build
23A8464, portrait. Already-built strict-audit product installed; built/installed
dylib SHA-256 both `145f5491e8aff97a0ec3b210a32d18144bfe830f0c61f11ed185d922792fe501`.
No new build, automated run or product change was needed for this packet.

This is **no-work** ordinary `newUser`, not the missing initial first-lessons
persona. The previously published `9393e03c` repair is present; the canonical
older twelve-issue RED is historical, not a new current failure. The
[October 7 contract](../fixture-new-user-account-coherence-2026-10-07/README.md)
and its older manual evidence remain separate.

## Acceptance and process admission

Primary `AUTH-012`, `TODAY-013`; supporting visible entry/empty/return controls
`TODAY-001/002/003/004/016/017`, `LESSON-024`, `REVIEW-019`, plus the newly
observed label gap under `TODAY-018`. Expected: zero queues/no future work,
genuine empty study routes, native returns without accepted account results,
unchanged visible counts after same-namespace relaunch, readable text in each
appearance. Not expected: twenty-five initial radicals from this persona.

Fresh namespace `new-user-manual-light-20261008-0206`, retained across all three
launches. Before each input, actual PID/argv was read, then ONLY the following
three guards in a separate completed tool response. No broad environment dump
was emitted:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario newUser
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=new-user-manual-light-20261008-0206
```

| PID | Appearance/text flags | Account namespace |
| --- | --- | --- |
| 91957 | `-darkModeEnabled NO`, `UICTContentSizeCategoryL` | Fresh Light/Default |
| 92937 | `-darkModeEnabled YES`, `UICTContentSizeCategoryL` | Same namespace, Dark/Default |
| 93383 | `-darkModeEnabled YES`, `UICTContentSizeCategoryAccessibilityM` | Same namespace, Dark/Accessibility Medium |

Text flag name is `-UIPreferredContentSizeCategoryName`. Only owned app processes
were terminated between launches. No erase, uninstall, namespace clearing,
production credential/persistence use or unrelated-device action occurred.

## Manual interaction log

All entries use the source/device/namespace above. Native visible actions were
resolved from a fresh full AX tree before each click. Subsequent tool calls
matched exactly one currently exposed button; this avoided stale numeric IDs.
These are Computer Use interactions, not XCUITest or screenshot-only testing.
Each capture is an original 1206×2622 PNG. Times below are UTC capture times.

| ID/state and time | Exact steps, expected and observed result | Screenshot |
| --- | --- | --- |
| AUTH-012 startup, Light/Default; 02:06:23 | Inspect fresh Today. Expected/observed 0 Lessons, 0 Reviews, 0 recommended/Advanced, No upcoming reviews. No inherited active-account workload visible. | [Startup](simulator/AUTH-012-startup-light-default.png) |
| TODAY-016 refresh, Light/Default; 02:06:42 | Click visible Refresh. Expected same no-work values; observed unchanged counts/no upcoming. No transient loading state was captured. | [After Refresh](simulator/TODAY-016-refresh-light-default.png) |
| LESSON-024 empty, Light/Default; 02:07:25 | Click visible Today's Lessons card. Expected/observed Lessons, 0 lessons/0 quiz questions, No lessons available, full explanation and Return to Today. No placeholder study queue. | [Empty Lessons](simulator/LESSON-024-empty-light-default.png) |
| REVIEW-019 empty, Light/Default; 02:07:48 | Click Lesson Return to Today; confirm Today/0/0/no upcoming through fresh AX. Click visible Reviews card. Expected/observed No reviews are ready yet, full explanation, Return to Today; Wrap Up disabled/Last Answers available. | [Empty Reviews](simulator/REVIEW-019-empty-light-default.png) |
| TODAY-013 round trips, Light/Default; 02:08:47 | Click Review Return to Today. Expected/observed actual Today, 0/0/no upcoming, same recommendation guidance. Both study entry/return paths were manually used. | [After both returns](simulator/TODAY-013-round-trip-light-default.png) |
| AUTH-012 relaunch, Dark/Default; 02:10:02 | Terminate only 91957; relaunch same namespace as 92937, verify argv/guards before input. Expected/observed Dark Today with preserved no-work counts/no upcoming. This is account read restoration, not prior-tab restoration. | [Dark relaunch](simulator/AUTH-012-relaunch-dark-default.png) |
| LESSON-024 empty, Dark/Default; 02:10:26 | Click visible Lessons card. Expected/observed same genuine empty route, full explanation/Return to Today on dark surfaces. | [Dark Lessons](simulator/LESSON-024-empty-dark-default.png) |
| REVIEW-019 empty, Dark/Default; 02:10:49 | Click Lesson Return to Today; inspect Today/0/0/no upcoming. Click visible Reviews. Expected/observed same empty route, full explanation and return control. | [Dark Reviews](simulator/REVIEW-019-empty-dark-default.png) |
| TODAY-013 round trips, Dark/Default; 02:11:33 | Click Review Return to Today. Expected/observed actual Dark Today/0/0/no upcoming. No accepted Lesson/Review mutation. | [Dark returns](simulator/TODAY-013-round-trip-dark-default.png) |
| AUTH-012 relaunch, Dark/AXM; 02:12:07 | Terminate only 92937; relaunch same namespace as 93383, verify argv/guards. Expected/observed larger text, same no-work values/guidance. Refresh partly covered by tab bar and not invoked. | [Larger relaunch](simulator/AUTH-012-relaunch-dark-axm.png) |
| LESSON-024 empty, Dark/AXM; 02:12:22 | Click visible Lessons card. Expected/observed larger heading/zero quiz count/full multiline explanation; Return to Today fits above tab bar without clipping. | [Larger Lessons](simulator/LESSON-024-empty-dark-axm.png) |
| REVIEW-019 empty, Dark/AXM; 02:13:04 | Click Lesson Return to Today; confirm 0/0/no upcoming. Click visible Reviews. Expected/observed larger heading/full explanation; Return to Today fits without overlap or truncation. | [Larger Reviews](simulator/REVIEW-019-empty-dark-axm.png) |
| TODAY-013 round trips, Dark/AXM; 02:14:07 | Click Review Return to Today. Expected/observed actual larger-text Today/0/0/no upcoming. No forced tab or offscreen control. | [Larger returns](simulator/TODAY-013-round-trip-dark-axm.png) |
| TODAY-018 customization labels, Dark/AXM; 02:16:51 | Click visible Customize Today. Sheet opens at half height. Its actual Form exposes Scroll Down/Up; invoke Scroll Down twice, inspecting after each. Group 1/Session Summary and movement controls become visible. Expected readable labels; observed Group Earlier splits within Group and truncates Earlier; Group Later splits Group too. Full AX labels do not excuse the visual failure. | [Label mismatch](simulator/TODAY-018-customization-group-labels-dark-axm.png) |
| TODAY-013 customization dismissal, Dark/AXM; 02:19:34 | Click visible sheet Done without changing any toggle/layout/widget/group setting. Expected/observed sheet dismisses, Today/0/0/no upcoming returns. No preference-result or reordering success is claimed. | [After Done](simulator/TODAY-013-customization-dismissed-dark-axm.png) |

## Accessibility, layout and limitations

The loaded top dashboard and both empty study screens are readable in all three
combinations. Empty Lesson/Review actions and explanations fit at AXM; labels,
hints and disabled Wrap Up were inspected. The customization movement family
has a concrete larger-text label failure reserved for a separate Today/Progress
worker. No source repair is included here. Spoken iOS VoiceOver, measured
contrast and touch-region size remain unverified; AX observations are not
spoken VoiceOver proof. Light larger text and supported landscape are open.

Offscreen Today AX text exposes Level 1, zero category/history totals, empty
forecasts and disabled Extra modes. Those are **tree observations only**, not
manual visual inspection. Progress/Subjects/Extra Study were not entered.
Do not credit `PROGRESS-010/013`, `SUBJECT-028` or `EXTRA-005` from these reads.
The exposed Form Scroll Down worked; general dashboard scrolling/coordinate
input/tab actions remain unverified. No offscreen dashboard card was invoked.

Loading, failure/offline/429 retry, keyboard, full synchronization freshness,
sign-out/cross-account clearing and mutation-result states were not tested by
this no-work route. No account-domain byte-preservation conclusion is drawn
from visible zeros alone. Initial authenticated empty-account startup is not
onboarding/token-entry/authentication acceptance.

## Website and automated evidence

[Post-implementation Helium attempts](official-observation-attempts.md) reached
public First Lessons and Level 1 URLs/titles but initially both content areas
remained blank with no article/roster in AX. A later 02:28 UTC observation of
the same Level 1 tab rendered all twenty-five radical cards and official links;
the linked addendum preserves that changed state separately. No direct native
visual match is claimed. The missing first-lessons persona remains separate;
no twenty-five subjects were guessed or added. The roster alone does not supply
numeric IDs, lesson positions, mnemonics or the initial study queue.

The unchanged two `FixtureNewUserAccountCoherenceTests` methods passed in the
[focused eleven-method/thirteen-execution run](../review-permanent-refusal-2026-10-08/executed-green/README.md)
on this exact app source. They separately protect shared readers/refresh/root
reconstruction, refused legacy admission and account preservation. This packet
adds manual evidence, not new automated counts or a full-suite result.

All referenced IDs remain partial; no exclusion or whole-ID advancement.
The bounded empty entry/return behavior matches its fixture criteria while
the label mismatch and unavailable checks stay open. No live owner mutation,
credential exposure, external fixture request, push or system/service reset.
PID 93383 remains on Today, Dark/AXM; namespaces and older evidence are intact.

## Technical Analysis

The repaired no-work account reaches genuine empty routes and returns correctly
across appearances/relaunches. Source review found no new account defect and
did not recycle the old RED. Manual inspection did uncover a native layout
defect: horizontally compressible movement labels prevent the intended
larger-text fallback from preserving readable actions. That requires a narrow
presentation repair, not a changed account seed or weakened test.
