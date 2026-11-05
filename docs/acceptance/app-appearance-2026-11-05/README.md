# App appearance verification

Focused native verification passed at `fb9b8a26f46b54ec20bed6f83c686be5d43bd8b3`. This records the evidence and its limits for [PR #196](https://github.com/AnganSamadder/wanikani-mobile/pull/196).

Settings → Appearance separates System, Light and Dark display mode from four app color themes: WaniKani, Matcha, Sakura and Ink. Presets update backgrounds, controls, headers, decorative artwork and activity intensity together. Preview content is inert. Restore defaults resets only appearance to WaniKani and System.

Subject types, SRS stages, grading and chart categories retain their semantic colors. Widget layout, selected content and study behavior remain intact. Legacy widget color values remain stored for rollback; their old controls and visible palette names are removed. Preferences stay on this device and do not change WaniKani.com.

## Source and environment

- Accepted main `fd6b380` is integrated, including adaptive foregrounds from #199 and shared study labels from #202. Native glass tabs, compact related-subject cards, Saved Work in History and the Submit surround remain intact.
- Xcode 26.0.1, iPhone 17 Simulator, iOS 26.0.1. Synthetic accounts use isolated storage and denied external transport. No owner account or phone was used.
- Native acceptance used the T3 Device panel and its pinned agent-device CLI, hub 0.15.3 / agent 0.21.25. A guarded simctl launch supplied fixture environment variables, which that CLI version cannot supply. Actual process guards were verified before interaction and again afterward.
- Native runs resumed November 5, 2026. Earlier implementation reviews and diagnostics occurred October 20–21.

## Automated verification

`integration29.xcresult` passed the complete safety wrapper at `fb9b8a2`: **39 unit methods and nine UI methods, zero failures or skips**, with no runtime-warning or transport-policy failures. Canonical project generation was restored after the native process drained.

The nine UI methods cover:

- Global preset changes, navigation, relaunch and appearance-only reset.
- Accessibility XXXL layout, preview and reset reachability.
- Actual rendered System light/dark changes and explicit mode override.
- Dark Today, Progress, open customization sheets and Community.
- Global colors on the signed-out root.
- Reference-sheet background, accessibility audit, Done dismissal and restored feedback.
- Existing display-mode persistence across relaunch.
- Full Lesson study navigation, personal synonyms, kana conversion, correct/wrong answers, reference content, failed save, relaunch, status reconciliation, retry and completion.
- Full Review submission and details navigation, including unfiltered hit-region, description, clipping and trait audits.

The six unit classes are `ThemeControllerTests`, `AppColorThemeTests`, `ForecastPresentationTests`, `ProgressSnapshotTests`, `AdaptiveForegroundTests` and `StudyContentPresentationTests`. They cover durable appearance choices, legacy migration, unknown/future/wrong-type values, fixture isolation, appearance-only reset, activity bins and shared reading presentation. Palette checks cover all 16 theme/mode/contrast variants. Rendered action checks cover four themes, light/dark and enabled/disabled states at larger text. Enabled large-text labels meet 3:1; disabled controls use an ink-presence/difference regression, not a WCAG contrast claim for inactive controls.

Seven neighboring UI journeys passed in the earlier integration run at `efc07ef` and remain applicable: Extra Study, Item List save recovery, three themed Submit surrounds, related-definition navigation and larger-text Saved Work navigation. Extra Study and Item List recovery exercise both landscape rotations. That earlier run failed overall on reference accessibility and a review fixture journal collision; it is not reported as a full-wrapper pass. The review test now uses a fresh isolated run ID and passes in the final run.

Changed-line SwiftLint passes across 31 Swift files. The adaptive-foreground source guard passes. Four cancellation regression methods cover 13 cases. Independent implementation, integration and accessibility-evidence reviews found no remaining actionable defect in their reviewed scope.

## Manual acceptance

On the same compiled app, native control verified light and dark with Increase Contrast enabled, including selection markers and paired filled-action labels. Accessibility XXXL reference content remained scrollable; Done restored the disabled wrong-answer draft and exact feedback. Returning through Settings and Progress preserved that answer.

The Ink dark Add Item List menu has readable Critical Items, Recent Unlocks and Burned Items labels with both standard and increased contrast. Choosing Recent Unlocks added the correct independent list. Menu dismissal and tab navigation worked. The owned Simulator was returned to Large text and standard contrast; its synthetic lesson draft remained intact. No network-violation marker appeared.

## Accessibility audit boundaries

The Matcha dark preview contrast audit first proves that the preview and reset explanation clear navigation and tab bars. It accommodates only synthesized preset StaticText wholly behind opaque navigation. The classifier requires exact preset ownership, matching labels and finite frames, and rejects visible, partly visible, nil, unrelated, mismatched, infinite, wrong-type and non-contrast findings. Every visible or unclassified finding fails.

The full lesson-reference audit retains every audit type. It accommodates only `.dynamicType` on the uniquely identified, enabled, hittable Done button inside the known reference navigation bar, with matching finite geometry and full viewport containment. Negative checks reject missing elements, other roles/labels/IDs, duplicate owners, invalid geometry and other or composite audit types. Recheck this accommodation if the control changes.

The historical native Done control supports Large Content Viewer. A native long press at Accessibility XXXL produced the enlarged Done viewer in the [unaltered capture](reference-done-large-content.png). This proof comes from `a2fbb04`, before #202 renamed the reference title from Meaning Details to Name; the Done control is unchanged. Image SHA-256: `b633f88c3d59e6528888aa4d0df4d534230e96b1b2ac79fe709be3be551ac358`. Final-source manual dismissal and restored feedback were separately verified. Apple describes constrained system controls and their automatic viewer in [Get started with Dynamic Type](https://developer.apple.com/videos/play/wwdc2024/10074/).

Two nil-element text-detection findings remained after that accommodation. Grouping only the Answers and User Synonyms headings expanded their accessibility frames over their decorative quote icons, while retaining the exact labels. Both findings disappeared in the short regression and final full Lesson journey. No nil-element or element-detection finding was waived. Apple explains investigating narrow audit accommodations in [Perform accessibility audits for your app](https://developer.apple.com/videos/play/wwdc2023/10035/).

## Synthetic screenshots

The first five captures come from the passing final integration run at `fb9b8a2`. The next three come from native manual acceptance on that app. Each image was visually inspected. The separate Large Content Viewer proof and its earlier source are described above.

| State | Capture |
| --- | --- |
| Ink selected, light appearance | [Appearance settings](appearance-ink-light.png) |
| Matcha dark preview and reset | [Preview](appearance-matcha-dark-preview.png) |
| Ink dark Progress | [Progress](progress-ink-dark.png) |
| Ink dark Community | [Community](community-ink-dark.png) |
| Ink at Accessibility XXXL, near preview | [Largest text](appearance-ink-largest-text.png) |
| Ink light, increased contrast | [Light contrast](appearance-ink-light-increased-contrast.png) |
| Ink dark, increased contrast | [Dark contrast](appearance-ink-dark-increased-contrast.png) |
| Ink dark Add Item List menu | [Menu](progress-ink-dark-item-menu.png) |

## Reproduction and limits

From `apps/ios`, use `Scripts/test-appearance.sh` with an owned Simulator and isolated DerivedData, result, fixture-store and run-ID paths. The default selection expects 39 unit methods and seven UI methods. The final run added `test_lessonsFixture_completesQuizWithoutExternalTraffic` and `test_reviewsFixture_submitsReviewWithoutExternalTraffic`, with minimum counts 39 and nine. Explicit selectors must set both focused minimum-count variables. Logs and results remain under the ignored `.local/appearance/` directory.

The broad unit target cannot compile untouched tests referring to retired types such as `AccountTransitionParticipant`. The helper temporarily selects six unit files, retains all production and UI-test sources, uses the existing safety wrapper and restores canonical generation after the child drains. No broad-suite pass is claimed.

Spoken VoiceOver, physical-device behavior and other device sizes remain untested. The accessibility tree alone does not establish spoken order. Rotation evidence is limited to the selected Extra Study and Item List recovery journeys. No performance claim follows from Simulator timing. This branch has not been installed on the owner's phone; combined phone delivery is separately coordinated after all three slices merge.
