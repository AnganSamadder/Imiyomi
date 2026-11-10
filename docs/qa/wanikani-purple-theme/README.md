# WaniKani purple theme

The WaniKani preset uses the selected middle shade of dark purple, with lighter charcoal-purple cards and moderate borders. Light mode uses a pale background, white cards and deeper purple headers. Existing pink accents, other presets, semantic subject/SRS/grading colors, geometry and study behavior are preserved.

WaniKani Dark accent metric tiles use neutral card backgrounds so actions carry the strongest color. Dashboard, Progress and Review secondary buttons retain native bordered fills, pressed/disabled behavior and sizing. A non-interactive outline adds definition in WaniKani Dark. Native material and input fields retain their platform rendering; the HTML proposal was a color study rather than a pixel-exact native specification.

## Verification

Production and test source: `59c74a5`, based on accepted main `60f355e`.

- RED01 executed the new card/page-separation regression against the former palette and failed both standard and increased-contrast assertions. Unit02 then passed all 24 selected XCTest methods: seven palette/contrast, fourteen theme-persistence and three rendered-foreground tests. The separation threshold is a visual hierarchy regression, not a WCAG requirement for decorative cards.
- UI03 passed four actual UI methods, with focused minima 0 unit / 4 UI: Review/Wrap Up/History/draft restoration, Today Light, Today Dark and Today Accessibility XXXL. Times were 20.523, 90.201, 80.016 and 126.026 seconds respectively. No review answer was submitted by these journeys.
- Both successful wrappers passed executed-count, result-bundle, denied-transport and runtime-warning checks. Results are `apps/ios/build/MidPurpleUnit02.xcresult` and `apps/ios/build/MidPurpleUI03.xcresult`. These focused checks do not establish a broad-suite pass.
- Changed-line SwiftLint and the adaptive foreground audit passed for seven Swift files. Independent correctness/specification review and native visual/integration review approved the actual diff without actionable findings.
- STANDARD Debug Simulator build04 passed at the same source. Manual checks used an isolated, denied-transport synthetic account on the owned iPhone SE Simulator, iOS 26.

## Native captures and manual acceptance

- [Today, dark](today-dark.png): page, header, neutral metric tiles, pink links and native tabs.
- [Today, light](today-light.png): the approved light palette and pink metrics/links.
- [Secondary actions, dark](extra-study-actions-dark.png): active Recent Lessons/Recent Mistakes and disabled Burned Items; modest corners and moderate outlines.
- [Increase Contrast, dark](extra-study-increased-contrast-dark.png): stronger boundaries with the disabled state retained.
- [Level details, dark](progress-dark.png): View level details navigated to selected Level 4; subject-colored progress bars remain distinct.
- [Heatmap, dark](heatmap-dark.png): activity intensity, legend, detail totals and prominent-button foreground remain readable.

Extra Study opened from Today. Display mode changed through Appearance settings. Forecast periods were hidden only in the synthetic namespace to reach lower action rows for focused captures; no phone layout was edited. Increase Contrast was enabled for inspection and restored. Simulator appearance, text size and contrast were restored to Light/Large/disabled, and the driver session was closed. The manual namespace had no denied-transport violation marker.

Manual QA made no live study, study-material, account or Community writes. No personal phone images are included. Separately observed pressed animation, spoken VoiceOver, iOS 17 runtime, landscape, iPad and physical performance were not tested. Phone installation and ordinary foreground-launch receipts are recorded separately.
