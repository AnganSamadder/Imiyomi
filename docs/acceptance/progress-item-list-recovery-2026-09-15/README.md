# Item List save recovery and rotation

Scope: PROGRESS-032, local Item List configuration failure/retry. The committed candidate passes the manual recovery, appearance, rotation, cancellation and persistence checks recorded below. The whole inventory item remains **partial**. Automated accessibility-query verification is blocked, spoken VoiceOver is unverified, and no live configuration was changed.

## Source and safety

Baseline: `77f30a0413e6a08111336b7d46f406c39920de1d`. Its installed app was built from `7aa3cefded8d1b714465701052ca7f9bc554ed1f`; the intervening changes were evidence-only and did not change product source. Baseline dylib SHA256: `fb7913e6940958ced7321474469a93c48abd5854749c1ccc829002b7f40b561e`.

Candidate: `461ea316a7e1bff92341e9615e733b33c74f5ec8`. Only `ProgressOverviewView.swift` and the existing focused UI test changed. The view resolves recovery bounds and viewport size together, preserves a previously visible recovery on resize, and refreshes that observation after lifecycle/modal changes. Deliberate scrolling away, explicit navigation and open modals suppress restoration. The existing error announcement is not repeated on rotation. Persistence, retry intent, account construction, networking and shared `AppScreen` are unchanged.

The candidate `StrictFixtureAudit` app build passed, followed by a successful committed-source no-op build; both complete quiet logs were empty. Built and installed dylib SHA256: `3476b96302f5884486b491a1090eb71272106bf18be55cfd4a84c4507d3d70af`. This is not a clean-build/full-suite claim.

All manual rows use the owned iPhone17 Simulator, iOS26.0.1/build23A8464. The fixture selects authenticated synthetic `criticalItems`, duplicate Item Lists, 18-item overflow and a local save that fails once. Primary starts as Critical Items/Blood and Matcha; secondary starts as Critical Items/Pastel Prophecy. The fixture models independent local configuration, not synchronization of dashboard settings to the website.

Launch arguments:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-UITestingInitialProgress -FixtureAccountScenario criticalItems
-FixtureProgressItemListsDuplicate -FixtureProgressItemListOverflow
-FixtureProgressItemListSaveFailureOnce
```

Default adds `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL`; larger text uses `UICTContentSizeCategoryAccessibilityM`. Every accepted manual launch explicitly sets and verifies the actual process fields `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and its isolated `WANIKANI_UI_TEST_RUN_ID`. Fresh namespaces avoid reset flags; relaunch retains the same namespace without reset.

| Manual partition | Process IDs | Source |
| --- | --- | --- |
| `canonical-item-list-recovery-default-20260915` |37527, relaunch39486 |Baseline |
| `canonical-item-list-recovery-axm-20260915` |40309 |Baseline |
| `canonical-progress-rotation-final-default-20260915` |49204, relaunch52075 |Candidate |
| `canonical-progress-rotation-final-axm-20260915` |52898 |Candidate |

The final two namespaces had no network-policy violation marker when checked against the freshly resolved app data container at01:47UTC. No live owner lesson, review, setting, account or Community mutation was performed. No real token or private endpoint was used. An unrelated read-only Git identity check printed the configured email in tool output; the user was informed. Its value is not reproduced in this packet or commits, and subsequent commits use the repository's public noreply identity. Do not infer a blanket zero-incidental-identity-exposure claim.

## Official website observation and comparison

Computer Use in **Helium**, September15 2026,00:40–00:45UTC and01:09–01:10UTC: [official Item Lists guide](https://knowledge.wanikani.com/widgets/item-lists/). Public rendered documentation was used; no authenticated configuration action was taken.

Observed structure and behavior:

- The widget preview groups up to ten subject glyphs, colored by radical/kanji/vocabulary type, beneath a category heading and explanation, followed by Show All.
- One category is selected per widget, with multiple independent instances permitted. The customization illustration shows Recent Unlocks, Critical Items and Burned Items; themes are Blood and Matcha, Pastel Prophecy, Crab Candy and Vintage Cult. Themes apply to empty illustrations. Show Empty and Add Widget are visible.
- The three-instance illustration includes drag handles and Remove controls. Recent lists cover the last30days and sort newest first; critical items are below75% correct and sort lowest percentage first.
- Expanded examples show dated Burned Items and New Unlocks tiles, and percentage-labeled Critical Condition Items. The empty Recently Burned example has a heading, last-30-days explanation, themed illustration and encouragement.

Final sequential comparison at01:48–01:49UTC revisited the rendered multiple-instance/order and customization illustrations after the committed native walkthrough. The native secondary-only change preserves the category/theme distinction and independent configuration. Its rows retain type colors, subject identity and relevant dates/percentages. Native menus replace the website's variant/theme controls; a confirmation popover replaces immediate removal. Native previews show meanings and metadata in a vertical list rather than the website's compact glyph grid. This uses more space but keeps individual rows readable at larger text.

The live save-error state is not shown in the public guide. Recovery is **implemented and fixture-verified; live mutation intentionally not performed**, not live-verified. This packet does not audit actual responsive dashboard behavior, all empty illustrations, every theme/order combination or Show All navigation. These are not silently excluded. The browser's native-app capture API provided inline images but no file-save operation; the URL, timestamps and detailed rendered observations above are the durable website reference. The unrelated Restore pages popover remained open; obscured portions were not credited as observed.

## Acceptance criteria and baseline

Before implementation: a failed secondary change must reveal the complete error and Retry between navigation and tab bar without a rescue scroll; neither card may change until Retry succeeds. Retry must apply only the frozen secondary intent, preserve both themes and survive relaunch. A further save after relaunch must not rearm the fail-once fixture.

The baseline passed that portrait journey, but rotation from visible recovery at Accessibility Medium moved the viewport into the primary list and left the error above the screen. [Capture13](PROGRESS-032-13-light-axm-landscape-error-offscreen.png) is a failure, not acceptance. Returning to portrait restored the message; this was lost visible context, not lost persistence or proof that Retry was unreachable.

The added resize criterion preserves recovery only when it was visible immediately before resizing. Scrolling away, leaving the screen or opening a modal must not pull users back to an old error. Equal-geometry cancellation must not disable the next resize recovery.

All timestamps below are September15 2026 UTC capture times. Actions occur in the recorded sequence immediately before their captures. Every row maps to PROGRESS-032 and the official comparison above. These are manual interactions, not automated screenshots.

### Baseline manual log

| Evidence | UTC | Appearance/text | Navigation and controls | Expected / observed result |
| --- | --- | --- | --- | --- |
|[01](PROGRESS-032-01-light-default-primary.png) |00:48:20 |Light/Default |Launch Progress; scroll past level/SRS/activity/days/streak/heatmap to Item Lists. |Primary Critical Items/Blood and Matcha visible. |
|[02](PROGRESS-032-02-light-default-secondary-menu.png) |00:49:02 |Light/Default |Scroll to second card; tap Configure. |Secondary menu shows Critical Items and Pastel Prophecy selected. |
|[03](PROGRESS-032-03-light-default-auto-reveal.png) |00:49:38 |Light/Default |Select Recent Unlocks on secondary. |Full error and Retry automatically revealed; no rescue scroll. |
|[04](PROGRESS-032-04-dark-default-error.png) |00:49:54 |Dark/Default |Change Simulator appearance with error open. |Full message/Retry remain readable. |
|[05](PROGRESS-032-05-dark-default-tab-return.png) |00:50:34 |Dark/Default |Today → Progress. |Pending error and recovery context retained. |
|[06](PROGRESS-032-06-dark-default-secondary-unchanged.png) |00:50:58 |Dark/Default |Deliberately scroll to secondary. |Failed change rolled back: Critical Items/Pastel Prophecy unchanged. |
|[07](PROGRESS-032-07-dark-default-retry-primary.png) |00:51:48 |Dark/Default |Scroll back to existing Retry; tap once. |Error clears; primary remains Critical Items/Blood and Matcha. |
|[08](PROGRESS-032-08-dark-default-retry-secondary.png) |00:53:04 |Dark/Default |Scroll to secondary after Retry. |Only secondary becomes Recent Unlocks/Pastel Prophecy, with dates. |
|[09](PROGRESS-032-09-dark-default-relaunch-primary.png) |00:55:16 |Dark/Default |Relaunch same partition without reset; scroll to primary. |Primary configuration persists. |
|[10](PROGRESS-032-10-dark-default-relaunch-secondary.png) |00:56:03 |Dark/Default |Continue scrolling to secondary. |Recent Unlocks/Pastel Prophecy persists. |
|[11](PROGRESS-032-11-dark-axm-auto-reveal.png) |00:59:21 |Dark/Accessibility Medium |Fresh larger-text partition; scroll to secondary; Configure → Recent Unlocks. |Full recovery auto-reveals without rescue. |
|[12](PROGRESS-032-12-light-axm-error.png) |00:59:40 |Light/Accessibility Medium |Switch appearance with recovery open. |Full wrapped message and Retry remain visible. |
|[13](PROGRESS-032-13-light-axm-landscape-error-offscreen.png) |01:00:48 |Light/Accessibility Medium, Landscape Left |Device → Orientation → Landscape Left. |**Fail:** visible recovery moves above viewport; primary rows replace it. |
|[14](PROGRESS-032-14-light-axm-portrait-recovery-retained.png) |01:08:00 |Light/Accessibility Medium, Portrait |Attempted landscape gestures did not reliably scroll; one opened synthetic Accompany detail, then Back. Return Portrait. |Pending error/Retry still exists and becomes visible. Attempts are not successful reachability evidence. |

### Committed-candidate manual log

All rows15–38 use candidate `461ea316a7e1bff92341e9615e733b33c74f5ec8` and its verified installed hash. The initial Default trigger had an observation limitation: the first post-Configure image preceded menu animation; a second click at the same location selected its action. Subsequent Retry confirmed the intent was Recent Unlocks. That trigger is not credited as a fully observed label-specific menu selection. The larger-text repeat explicitly observes and selects the menu label.

| Evidence | UTC | Appearance/text | Navigation and controls | Expected / observed result |
| --- | --- | --- | --- | --- |
|[15](PROGRESS-032-15-light-default-committed-auto-reveal.png) |01:29:39 |Light/Default |Fresh launch; four full portrait swipes plus shorter swipe to secondary; Configure/action sequence described above. |Full local failure and Retry auto-reveal without rescue. |
|[16](PROGRESS-032-16-light-default-landscape-left-recovery.png) |01:30:13 |Light/Default, Landscape Left |Rotate from visible recovery. |Full error and Retry retained above tab bar. |
|[17](PROGRESS-032-17-dark-default-landscape-left-recovery.png) |01:30:31 |Dark/Default, Landscape Left |Switch appearance. |Same complete recovery remains readable. |
|[18](PROGRESS-032-18-dark-default-landscape-right-recovery.png) |01:30:57 |Dark/Default, Landscape Right |Select opposite orientation; then return Portrait. |Recovery remains visible in both transitions. |
|[19](PROGRESS-032-19-dark-default-removal-confirmation.png) |01:32:20 |Dark/Default, Portrait |Primary Configure; scroll menu; choose Remove Item List. |Confirmation opens over pending recovery. **Do not tap Remove.** |
|[20](PROGRESS-032-20-dark-default-landscape-after-cancel.png) |01:33:05 |Dark/Default, Landscape Left |Tap blank area outside popover to cancel; rotate with unchanged recovery geometry. |No removal; same error and primary retained; next resize still reveals recovery. |
|[21](PROGRESS-032-21-dark-default-deliberately-scrolled-away.png) |01:34:09 |Dark/Default, Portrait |Return Portrait; two forward touch swipes to secondary. |Secondary still Critical Items/Pastel Prophecy; recovery intentionally offscreen. |
|[22](PROGRESS-032-22-dark-default-rotation-no-snapback.png) |01:34:34 |Dark/Default, Landscape Left |Rotate after scrolling away. |No snap back to old error; list rows remain the current context. |
|[23](PROGRESS-032-23-dark-default-tab-return-no-snapback.png) |01:35:10 |Dark/Default, Landscape Left |Tap Today; confirm Today; tap Progress. |List context retained without old-error reveal. Row offset shifts slightly; pixel-identical restoration is not claimed. |
|[24](PROGRESS-032-24-dark-default-retry-primary-unchanged.png) |01:36:11 |Dark/Default, Portrait |Return Portrait; two reverse touch swipes to error; tap Retry once. |Error clears; primary remains Critical Items/Blood and Matcha. |
|[25](PROGRESS-032-25-dark-default-retry-secondary-applied.png) |01:36:48 |Dark/Default |Two shorter forward swipes to secondary. |Recent Unlocks/Pastel Prophecy, dated rows; only secondary intent applied. |
|[26](PROGRESS-032-26-light-default-retry-secondary-applied.png) |01:37:14 |Light/Default |Switch appearance after save. |Saved category, theme and dates remain readable. |
|[27](PROGRESS-032-27-light-default-relaunch-primary.png) |01:39:05 |Light/Default |Same-partition no-reset relaunch; verify actual guards; scroll to primary. |Critical Items/Blood and Matcha persists; no error. |
|[28](PROGRESS-032-28-light-default-relaunch-secondary.png) |01:39:24 |Light/Default |Continue to secondary. |Recent Unlocks/Pastel Prophecy persists. |
|[29](PROGRESS-032-29-light-default-next-save-no-rearmed-failure.png) |01:40:14 |Light/Default |Secondary Configure; inspect checked Recent Unlocks/Pastel; select Burned Items. |Next local save succeeds immediately; no rearmed failure. Secondary theme retained; fixture shows dated Burned Items, not an empty state. |
|[30](PROGRESS-032-30-dark-axm-secondary-menu.png) |01:42:28 |Dark/Accessibility Medium |Fresh guarded larger-text partition; eight portrait swipes to secondary; Configure; inspect menu. |Recent Unlocks label visible and individually selectable. Selected-state checkmarks were not visually confirmed at this size; parent labels establish initial configuration. |
|[31](PROGRESS-032-31-dark-axm-committed-auto-reveal.png) |01:42:55 |Dark/Accessibility Medium |Tap the visible Recent Unlocks label. |Full error/Retry automatically revealed with no rescue. |
|[32](PROGRESS-032-32-light-axm-committed-recovery.png) |01:43:12 |Light/Accessibility Medium |Switch appearance with pending error. |Wrapped message and Retry fit above tab bar. |
|[33](PROGRESS-032-33-light-axm-landscape-left-recovery.png) |01:43:48 |Light/Accessibility Medium, Landscape Left |Repeat the baseline's failing rotation. |**Pass:** full error and Retry remain visible without rescue. Compare baseline13. |
|[34](PROGRESS-032-34-dark-axm-landscape-left-recovery.png) |01:44:02 |Dark/Accessibility Medium, Landscape Left |Switch appearance. |Full message and action remain readable. |
|[35](PROGRESS-032-35-dark-axm-landscape-right-recovery.png) |01:44:35 |Dark/Accessibility Medium, Landscape Right |Rotate to opposite orientation. |Full recovery remains above tab bar. |
|[36](PROGRESS-032-36-dark-axm-landscape-retry-primary.png) |01:45:10 |Dark/Accessibility Medium, Landscape Right |Tap visible Retry in landscape. |Action works: error clears; primary remains Critical Items/Blood and Matcha. |
|[37](PROGRESS-032-37-dark-axm-retry-secondary-applied.png) |01:47:19 |Dark/Accessibility Medium, Portrait |Return Portrait; scroll three times to secondary. |Secondary becomes Recent Unlocks/Pastel Prophecy with wrapped subject metadata/dates. No recovery is reintroduced after clearance. |
|[38](PROGRESS-032-38-light-axm-retry-secondary-applied.png) |01:47:41 |Light/Accessibility Medium |Switch appearance after completed save. |Same saved category/theme and dates remain readable. |

Screenshots are unmodified; landscape files preserve raw Simulator image orientation. Native clicks, Simulator orientation controls and direct portrait touch swipes are manual interactions. A host-driven landscape drag did not scroll and is not credited. Keyboard/focus is not applicable to this menu/button-only flow. Visible recovery text wraps and Retry remains clear of the tab bar; no new measured contrast or spoken VoiceOver pass is claimed. The app accessibility tree was empty through the native Simulator interface even before a save failure, while Simulator chrome remained available. Its cause is unresolved; it is not assumed to be a product-only or harness-only defect.

### Independent manual check

A second operator repeated Light/Accessibility Medium on the same committed app at 01:50–01:55 UTC, using fresh namespace `canonical-progress-independent-axm-20260915`. The installed dylib matched the candidate hash. Actual process 55882 had the explicit fixture arguments and all three isolation fields verified before interaction; the namespace violation marker was absent in the freshly resolved data container at the end.

| Evidence | UTC | Manual action | Observed result |
| --- | --- | --- | --- |
| [I01](PROGRESS-032-I01-light-axm-secondary-before.png) | 01:51:48 | Launch Progress; six portrait swipes past primary, then two to secondary. | Primary Critical Items/Blood and Matcha; secondary Critical Items/Pastel Prophecy. |
| [I02](PROGRESS-032-I02-light-axm-configure-menu.png) | 01:52:10 | Tap secondary Configure; inspect menu before selecting. | Critical Items, Recent Unlocks, Burned Items and theme choices visible. |
| [I03](PROGRESS-032-I03-light-axm-failure-auto-reveal.png) | 01:52:25 | Tap visible Recent Unlocks label; no rescue scroll. | Full failure message and Retry auto-reveal above tab bar; primary unchanged. |
| [I04](PROGRESS-032-I04-light-axm-landscape-left-error.png) | 01:52:55 | Device → Orientation → Landscape Left. | Full recovery and Retry remain visible without rescue. |
| [I05](PROGRESS-032-I05-light-axm-landscape-right-error.png) | 01:53:18 | Select Landscape Right. | Full recovery and Retry remain visible without rescue. |
| [I06](PROGRESS-032-I06-light-axm-landscape-retry-cleared.png) | 01:53:40 | Tap Retry while in Landscape Right. | Error clears; primary stays Critical Items/Blood and Matcha. |
| [I07](PROGRESS-032-I07-light-axm-secondary-success.png) | 01:54:41 | Return Portrait; three touch swipes to secondary. | Secondary is now Recent Unlocks/Pastel Prophecy. |

These seven raw captures document a separate manual pass, not automated testing. The second operator did not check Dark, Default text, VoiceOver, cancellation, deliberate scroll-away or relaunch, and did not independently observe the website. Root's earlier checks and Helium observations provide only their separately stated coverage. The worker log remains in the ignored operational archive; all seven screenshots are preserved here unchanged.

## Focused automated evidence

Existing test: `WaniKaniUITests/test_progressItemListSaveFailure_revealsRecoveryAndRetriesOnlySecondary`. It retains strict error/Retry bounds, rollback and secondary-only Retry assertions, and adds both landscape rotations plus portrait return before Retry. No rescue gesture, tolerance relaxation or accessibility filter was added.

| Run | Product source | Exact result | What actually ran |
| --- | --- | --- | --- |
| `rotation-before.xcresult` |Baseline77f plus test-only rotation assertions |Exit65;1failed,0passed,0skipped;78.1362709999s; finished01:14:46UTC |Secondary Configure → Recent Unlocks. Failed initial portrait bounds predicate after error/Retry queries stopped resolving. No rotation or Retry reached. Actual process45157 had all three verified guards. |
| `rotation-after.xcresult` |Uncommitted first geometry candidate, before observation-ID correction; dylib `a3384a3bb750c237995905f23e549ff91f517e33c84f656ab8fcaf7e4d66ddfb` |Exit65;1failed,0passed,0skipped;60.2843059301s; finished01:19:42UTC |Same initial portrait predicate failure, before rotation/Retry. Process46706 had explicit fixture argv but exited before environment capture; runtime guard verification is not claimed for this run. |

The baseline recording at65seconds visibly shows the full recovery above the tab bar despite the failed accessibility query. The first candidate's debug attachment shows an Application node with no children. Complete quiet logs, result summaries/trees and all activity titles were read; attachments were exported and inspected where relevant. These observations do not prove the underlying cause and are not automated passes. The final observation-ID candidate was built and manually exercised, not subjected to another unchanged failing UI rerun. Existing ViewModel retry-intent tests were source-inspected, not rerun or added to pass totals.

Raw results and operational notes remain ignored under `.local/project-ops/item-list-save-recovery`. A build-only attempt using the test-only local audit scheme exited70 before compilation because it had no runnable buildables; the correct WaniKani/StrictFixtureAudit builds then passed. No generated-project, CI, protection or Simulator-service changes were made to work around it. A final full suite/clean build remains gated on the broader manual audit, not this slice.

## Review and remaining work

Independent source review found a real first-candidate issue: clearing a baseline did not force delivery of unchanged geometry. The committed observation-ID correction fixes that reset path; the reviewer found no remaining blocking source issue. Root manually exercised cancellation followed by rotation to check the corrected behavior.

Independent manual QA passed the seven-state Light/Accessibility Medium path above. A separate reviewer read the complete root packet and inspected all 38 root screenshots, finding no material evidence, privacy or UI issue; it confirmed the baseline/final rotation comparison and the limits on failed automation and AXM selection markers. The review did not independently re-observe the official website. No whole requirement verdict is promoted. Remaining work includes spoken VoiceOver/accessibility hierarchy, the blocked strict automated viewport check, repeated persistent-store failure beyond this fail-once fixture, actual responsive/live dashboard comparison, AXM selected-state menu markers, and the other configuration/empty/Show All combinations not re-audited here. There is no user-approved exclusion.

**Technical Analysis:** The old view issued a scroll command only when a new save error arrived. Rotation reflowed preceding content without a new recovery command. The repair observes recovery visibility and viewport size in one pass, restores only previously visible recovery, and refreshes its observation identity after resets so cancellation or repeated notifications cannot silently disable the next resize check.
