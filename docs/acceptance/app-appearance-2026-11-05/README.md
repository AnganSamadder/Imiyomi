# App appearance verification

This feature is implemented and remains a draft. The final native acceptance gate has not passed.

Settings → Appearance separates System, Light and Dark display mode from four app color themes: WaniKani, Matcha, Sakura and Ink. Presets update backgrounds, controls, headers, decorative artwork and activity intensity together. Preview content is inert. Restore defaults resets only appearance to WaniKani and System.

Subject types, SRS stages, grading and chart categories retain their semantic colors. Widget layout, selected content and study behavior remain intact. Legacy widget color values remain stored for rollback, while their old controls and visible palette names are removed. Preferences stay on this device and do not change WaniKani.com.

## Source and environment

- Implementation checkpoint: `7c2f730`, with test-helper extraction in `0b581a9`.
- Accepted main `c5f68bd` is integrated through `7a9c312`. Native glass tabs, compact related-subject cards, Saved Work in History and the Submit surround behavior are preserved.
- Xcode 26.0.1, iPhone 17 Simulator, iOS 26.0.1. Synthetic accounts use isolated storage and denied external transport. No owner account or phone was used.
- Native runs resumed November 5, 2026. Earlier source reviews and diagnostics occurred October 20–21.
- [PR #196](https://github.com/AnganSamadder/wanikani-mobile/pull/196).

## Passing evidence

At source `efc07ef`, `integration18.xcresult` executed 29 unit methods and 15 UI methods. All 29 unit methods and 13 UI methods passed. The complete run failed on the lesson-reference accessibility audit and a review fixture journal collision. This is not a full-wrapper pass.

The passing UI cases cover all five original Appearance methods, existing display-mode persistence, Extra Study, Item List save recovery, three themed Submit background checks, dark related-definition navigation and larger-text Saved Work navigation. Appearance coverage includes preset changes, navigation, relaunch, appearance-only reset, signed-out surfaces, largest text, actual rendered System light/dark changes, explicit mode override, Today, Progress, open customization sheets and Community. Extra Study and Item List recovery exercise both landscape rotations.

The journal collision was isolated to test storage. Giving the review test a fresh run ID lets its complete submission and details journey pass in follow-up runs 19 and 20, including hit-region, description, clipping and trait audits with no filter. This test change is retained. The audit exposed a real small synonym-action hit target; its 44-point frame and content shape now sit inside the label.

Unit coverage includes persistence, legacy display-mode migration, unknown/future/wrong-type values, fixture isolation and resets. Palette checks cover all 16 theme/mode/contrast combinations, activity-bin boundaries, intensity ordering and readable text/filled-control contrast. The selected classes are `ThemeControllerTests`, `AppColorThemeTests`, `ForecastPresentationTests` and `ProgressSnapshotTests`.

The focused helper's cancellation regression passes four methods covering 13 cases. Swift parsing, diff checks and changed-line SwiftLint pass, covering 29 changed Swift files. Independent feature and integration reviews found no additional actionable source defect; they did not approve native readiness.

## Remaining gate

The full Lesson journey converts `gakkou` to `がっこう` correctly and reaches answered-side reference content. Its full accessibility audit reports incomplete Dynamic Type support on the reference sheet's Done button. A native-text-button probe did not resolve that finding. A checkmark probe produced an unidentified element-detection finding. Those control experiments were reverted; the historical Done control remains.

The audit also identified a concrete contrast defect in the Ground subtitle. The sheet now uses the contrast-tested secondary text role, global background, navigation background and tint. A short reference-sheet regression records the rendered surface, accessibility hierarchy and any audit issue, without suppressing findings. The restored final source and that diagnostic capture still need a native run. The complete Lesson save-recovery/completion journey has no final passing result.

Final manual acceptance remains open for increased contrast in light and dark appearances, the dark Add Item List menu and largest-text reference dismissal/restored feedback. The current source must pass the affected native checks before the PR becomes ready.

## Preview contrast audit scope

The separate Matcha dark preview contrast audit passes after geometry assertions prove the entire preview and reset explanation clear navigation and tab bars. Every visible or unclassified issue fails.

XCTest also reports synthesized whole-card preset StaticText behind opaque navigation chrome. The filter requires the exact preset button, equal nonempty labels, finite matching frames, a negative top edge, a bottom edge wholly above the navigation bar's bottom and matching descendant ownership. Predicate checks reject visible, partially visible, unrelated, missing, mismatched, infinite, wrong-type and non-contrast reports. Run 18 excluded two such labels, WaniKani and Matcha.

Apple recommends investigating and narrowly filtering audit false positives in [Perform accessibility audits for your app](https://developer.apple.com/videos/play/wwdc2023/10035/). This evidence covers an unobscured preview with that exception, not an unfiltered full-screen accessibility pass. The lesson-reference audit retains all audit types and no exception.

## Synthetic screenshots

These captures come from the passing Appearance cases at `efc07ef`. The later source changes affect the lesson reference sheet and test organization, which these captures do not show. Each image was visually inspected.

| State | Capture |
| --- | --- |
| Ink selected, light appearance | [Appearance settings](appearance-ink-light.png) |
| Matcha dark preview and reset | [Preview](appearance-matcha-dark-preview.png) |
| Ink dark Progress | [Progress](progress-ink-dark.png) |
| Ink dark Community | [Community](community-ink-dark.png) |
| Ink at Accessibility XXXL, scroll position near preview | [Largest text](appearance-ink-largest-text.png) |

## Reproduction and limits

From `apps/ios`, use `Scripts/test-appearance.sh` with an owned Simulator and isolated DerivedData, result, fixture-store and run-ID paths. Its default selection expects 29 unit methods and seven UI methods, including the new reference regression. Explicit selectors must set both focused minimum-count variables. Logs and results are retained under the ignored `.local/appearance/` directory.

The broad unit target cannot compile untouched tests referring to retired types such as `AccountTransitionParticipant`. The helper temporarily selects four unit files, retains all production and UI-test sources, runs the existing safety wrapper, and restores canonical generation after the child drains. No broad-suite or final-candidate pass is claimed.

Spoken VoiceOver, physical-device behavior and other device sizes remain untested. Rotation evidence is limited to the selected Extra Study and Item List recovery journeys. No performance claim is made from Simulator or interrupted host timing. This branch has not been installed on the owner's phone.
