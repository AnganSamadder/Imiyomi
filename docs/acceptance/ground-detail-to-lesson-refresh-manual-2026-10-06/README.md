# Ground Detail-to-loaded-Lesson refresh — manual fix acceptance

The repaired directional boundary passed: one accepted fixture-only clear in Ground Detail was visible on the first direct return to the already-loaded Ground Lesson, before subject navigation, Refresh, editor reopening or process reconstruction. Empty material also survived subsequent navigation and relaunch. This is bounded evidence for SUBJECT-013/032/033 and LESSON-040/042, not whole-ID parity or live save/delete verification.

The earlier failure remains preserved in [the 80835d5d packet](../ground-shared-material-manual-2026-10-06/README.md), evidence commit `fc1c1124`. No previous namespace was reopened or repaired on this product.

## Product, fixture and safety boundary

- Product commit: `7160dba703e9140da04ccf3b59f4e58671836a5c`. Evidence plan: `551c9c96` / [plan.md](plan.md).
- Installed `WaniKani.debug.dylib` independently matched SHA256 `2592b3ac3d1123c3bb73d82fb22c0596d8e1161a40b2e1518f9da7e0c3e539c1` after installation. No further install occurred in this journey.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 build 23A8464, portrait. Screenshots are original 1206×2622 Simulator captures, reopened individually before commit; review previews were resized, not quantitative pixel measurements.
- Fresh ordinary `activeMidLevel` namespace: `ground-detail-to-lesson-refresh-manual-20261006`. Ground radical 一 is subject 100 / assignment 42, Study 1/3. Its synthetic defaults were meaning note `Picture the ground beneath the line.`, synonym `Floor`, and no reading note. Fixture dates remain January 15, 2025; observation dates below are October 6, 2026 UTC.
- The integrator preserved the old 80835d5d binary before this install. QA terminated owned PID 20442 only to install/launch the new product. Prior failed/accepted-empty namespaces, other devices and all earlier artifacts remained intact.
- The only accepted write was clearing the synthetic Ground note and Floor through Detail's native editor. No lesson quiz, review grading, further save, live account interaction, token access, browser configuration change or push occurred.

Actual argv was checked before input for each process:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario activeMidLevel
-UIPreferredContentSizeCategoryName <category below>
```

Only the three named environment guards were inspected; no full environment was printed:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=ground-detail-to-lesson-refresh-manual-20261006
```

| PID | UTC verification | Appearance / actual category | Result |
| --- | --- | --- | --- |
| 27177 | approximately 21:00:50 | Light / `UICTContentSizeCategoryL` | Expected argv and all three guards present before input |
| 28310 | 21:05:23 | Dark / `UICTContentSizeCategoryL` | Same namespace, expected argv and guards present |
| 28588 | 21:06:23 | Dark / `UICTContentSizeCategoryAccessibilityM` | Same namespace, expected argv and guards present |

## Official website observed through Computer Use

W1, approximately 21:00 UTC before the native clear, and W2, approximately 21:08–21:09 UTC after native checks: Helium Incognito rendered [Unlocking Kanji Lessons](https://knowledge.wanikani.com/getting-started/unlocking-kanji/#kanji-lessons). No account prerequisite for this public guide. The existing public tab was selected throughout; inactive owner-tab titles were present in browser chrome, but those pages were not selected or captured. No email, token, subscription details or personal notes appeared in this slice's browser observations.

Both observations inspected the actual guide illustrations, not merely source text. The meaning illustration places Meaning Notes / Add Note and User Synonyms / Add Synonym below mnemonic/hint content. The article explains personal notes as memory aids. The separate reading illustration places Reading Notes / Add Note below the reading mnemonic and hint. The post-check used Page Down from the meaning section to the pink Ume reading illustration and its Reading Notes section. These are public instructional images, not an authenticated editable lesson session.

Sequential comparison: native Lesson and Detail keep personal material adjacent to meaning/mnemonic content. Native groups the fields beneath Your Study Material and opens one sheet with Meaning Note, User Synonyms, Save and Cancel. The website illustration exposes separate Add actions inline; native empty readers expose only the grouped Edit action, so empty field labels appear after opening the sheet. This is an explicit grouping/navigation adaptation, not exact label or layout identity. The Ground radical has no reading field; this journey does not validate kanji reading-note editing. The synthetic Ground mnemonic/default note is not claimed to reproduce official personal content.

Browser screenshots were viewed inline through Computer Use. No documented durable export was available for this native-app browser path, so this URL/time/structure record is the durable website reference. No live editor was opened, saved or deleted. Live mutation-dependent behavior remains **implemented and fixture-verified; live mutation intentionally not performed**. Official live cross-route invalidation, error/completion feedback and responsive/mobile editor behavior remain unverified here.

## Manual Simulator log

Every row uses the product/device/ordinary namespace above and W1/W2 comparison. Input was manual CUA native interaction or dedicated Simulator tap/swipe, not XCUITest. Screenshot capture itself used `simctl io`; it is not the interaction proof.

| IDs / UTC | Exact steps and controls | Expected → observed result | Evidence |
| --- | --- | --- | --- |
| LESSON-040/042; SUBJECT-013 — 21:01:23 | Fresh Today showed 3 lessons / 12 reviews. Open Lessons, confirm Ground Study 1/3, tap Name to inspect material; no Next/Previous. | Seed note/Floor visible → both correct; no reading note. | P1 |
| SUBJECT-032/033 — approximately 21:02–21:04; capture 21:04:11 | Settings → Search; hardware-type Ground, Search, open result 100. Confirm same defaults. Edit Study Material → select meaning note, Cmd+A and Backspace → Remove Floor → tap Save once. Inspect Notes area. | One accepted empty material → Study Material Saved / Your notes and synonyms were saved once; note and synonym absent. | P2 |
| LESSON-040/042 — 21:04:37 | Detail Back → Search Done → existing Lessons tab. Inspect first settled screen immediately. **No Next/Previous, Refresh, relaunch, subject change or editor opening intervened.** | Existing Ground reader updates → note and Floor absent, Edit remains; AX still Ground Study 1/3. | P3; decisive fixed-boundary pass |
| SUBJECT-013/032/033; LESSON-040/042 — 21:04–21:05 | Lessons → Today → Lessons. Today still 3/12; Lesson still Study 1/3 empty. Open Lesson Edit Study Material, inspect empty note/list, tap Cancel without typing/save. | No reseeding or count/session change → matched. Editor Cancel was visually tapped; editor toolbar buttons were not exposed in the returned AX tree. | Inline UI/AX observations; P3 corroborates empty reader, not this interaction alone |
| LESSON-040/042 — 21:05:40 | Terminate owned process, set device dark, relaunch same namespace Default text; inspect guards for PID 28310. Open Lessons and Name. | Persisted empty Ground → empty; Study 1/3 retained. | P4 |
| SUBJECT-013/032/033 — 21:06:07 | Settings → Search (Ground query/result retained) → result 100 → Notes. Open Detail editor, inspect empty fields, Cancel without typing/save. | Reconstructed Detail agrees with Lesson → empty, SRS Lesson, unlock Jan 15 fixture date. | P5; editor inspected inline |
| SUBJECT-032/033 — 21:06:47 | Relaunch same namespace Dark/Accessibility Medium, verify PID 28588 guards. Detail sheet restored; an attempted underlying Lessons-tab tap did not switch routes while the sheet was present. Tap Notes. | Empty detail at larger text → readable material action; progression date wraps. | P6 |
| SUBJECT-033 — 21:07:22 | Open Detail editor; focus meaning note and show actual software keyboard with Cmd+K. Tap empty note to observe caret; a swipe in the editor produced an AutoFill menu, not proven form scrolling. Focus empty synonym field; keyboard becomes Done. Tap Cancel. | Empty fields stay empty, keyboard/focus and cancellation work → observed; no new text or save. AutoFill disappeared on focus change, Cancel dismissed sheet/keyboard. | P7 |
| LESSON-040/042 — 21:08:05 | Detail Back → Search Done → Lessons → Name; swipe content upward to expose material action above fixed large-text navigation. Open Lesson editor, inspect empty fields and Cancel. | Empty reader/action remain reachable → matched. Study 1/3 unchanged. | P8; editor inspected inline |
| LESSON-042 — 21:08:35 | After Lesson Cancel, initial immediate Today tap left Lesson visible; repeat Today after observing that state. | Final Today 3/12 → matched, no study acceptance. | P9 |

## Capture index

| Ref | UTC | Screenshot |
| --- | --- | --- |
| P1 | 21:01:23 | [Light/Default seeded Lesson](simulator/LESSON-040-042-seeded-light-default.png) |
| P2 | 21:04:11 | [Light/Default accepted empty Detail](simulator/SUBJECT-032-033-detail-accepted-empty-light-default.png) |
| P3 | 21:04:37 | [Light/Default first direct Lesson return](simulator/LESSON-040-042-first-direct-return-empty-light-default.png) |
| P4 | 21:05:40 | [Dark/Default relaunched Lesson](simulator/LESSON-040-042-relaunch-empty-dark-default.png) |
| P5 | 21:06:07 | [Dark/Default reconstructed Detail](simulator/SUBJECT-032-033-relaunch-empty-dark-default.png) |
| P6 | 21:06:47 | [Dark/Accessibility Medium Detail](simulator/SUBJECT-032-033-empty-dark-accessibility-medium.png) |
| P7 | 21:07:22 | [Dark/Accessibility Medium Detail editor and keyboard](simulator/SUBJECT-033-editor-keyboard-dark-accessibility-medium.png) |
| P8 | 21:08:05 | [Dark/Accessibility Medium Lesson](simulator/LESSON-040-042-empty-dark-accessibility-medium.png) |
| P9 | 21:08:35 | [Dark/Accessibility Medium unchanged Today](simulator/LESSON-042-today-counts-unchanged-dark-accessibility-medium.png) |

## Appearance and accessibility limits

Light/Default covered seeded Lesson/Detail, Detail clear/accepted feedback, direct empty Lesson and empty Lesson editor cancellation. Dark/Default covered restored empty Lesson/Detail and empty Detail editor cancellation. Dark/Accessibility Medium covered empty Lesson/Detail readers, both empty editors/cancellation, Detail software keyboard/focus and final Today counts. This is sampled coverage, not every state in all three appearances. The accepted-save feedback and seeded values were not repeated in dark/large text because no further mutation was authorized.

Material labels/actions were readable and reachable in these sampled screens. The large-text Lesson required content scrolling above fixed navigation; its action was then fully visible. P7 shows scrolled content under the editor toolbar and explanatory text partly behind the keyboard; Cancel remained visible and worked. No claim of every editor line being simultaneously visible, successful manual form-scroll traversal, numerical contrast or measured touch-target size is made. AX exposed the material headings, labeled Edit controls, note-editor groups and synonym fields, but omitted sheet toolbar actions in these snapshots. Coordinate tapping proves reachability, not spoken accessibility.

Spoken iOS VoiceOver is **blocked-verification**: no physical iOS device was available, and Apple's [accessibility testing guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) directs VoiceOver testing to a device rather than Simulator. The integrator supplied that research for installed Xcode 26.0.1/17A400. No host VoiceOver substitute or new toolchain campaign was attempted. Other device sizes/orientations, reading-note editing, fault states and a full appearance cross-product remain outside this narrow repeat.

## Technical Analysis and handoff

The old failure was an existing-reader freshness defect: Detail accepted the clear while the already-loaded Lesson still displayed its seed material. P3 is direct evidence that the repaired route-entry boundary updates that reader; reconstruction evidence alone would not prove this. P4–P8 separately protect accepted-empty persistence and neighboring navigation. This packet changes no product source, project, inventory or requirement verdict.

The integrator reported committed Debug build 14324 exit 0 with complete empty quiet log read, and seven focused methods / nine executions passing including the strict fixture graph. Those are root-attributed automated results, not independently rerun by this manual QA. No XCUITest was executed or counted as manual evidence. Documentation verification consists of all nine PNGs reopened, exact scoped diff review and `git diff --cached --check`.

UI/Helium lease released at approximately 21:09 UTC before report writing. Final PID 28588 remained on Dark/Accessibility Medium Today in this fresh namespace, 3 lessons / 12 reviews, keyboard and editors dismissed. Ground remained ungraded Study 1/3. Helium remained on the public guide's Reading Notes illustration. No live account mutation or credential exposure occurred in this slice; nothing was pushed. The bounded stale-reader fix is fixture-verified, while the five parent inventory IDs remain partial pending their other states and the stated live/accessibility limits.
