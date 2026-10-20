# Content beneath the native tab bar

Source: `46dbce1`, iPhone 17 Simulator, iOS 26.0, portrait. The account and counts in these images are synthetic.

The tab bar now uses its system material. Today no longer paints an opaque bottom safe-area overlay. Navigation-bar styling, top protection, content padding and study behavior are unchanged.

## Verification

- `make -C apps/ios generate`, Swift frontend parsing, added-line SwiftLint and `git diff --check` passed.
- The app-only `xcodebuild build` passed with one compilation job and isolated DerivedData.
- Direct Simulator interaction scrolled Today beneath the tab bar in dark and light appearance. Forecast text and colors remain visible beneath the glass; the tab labels remain readable.
- Opened Settings, changed Dark to Light, returned to Today, and scrolled again. Increased the device text size to Accessibility Medium, then changed Light to Dark in Settings and returned to Today. Scrolling and tab navigation worked in both appearances at the larger size.
- The running app had `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, a task-specific run ID, and explicit authenticated fixture/scenario launch arguments. Its isolated container had no network-policy violation markers after the interactions.
- Independent source and history review found no actionable defect in the three-line change.

These are build and manual checks. The preliminary cold UI-test build was cancelled before tests ran; no automated test pass is claimed. Hardware, VoiceOver, landscape and older iOS versions were not exercised. No phone installation was performed.

The public [WaniKani dashboard guide](https://knowledge.wanikani.com/widgets/how-to-customize-dashboard/) was rendered for reference. The floating tab bar remains a native adaptation, following [Apple’s Liquid Glass guidance](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass).

## Rendered states

[Dark](dark.png), [light after scrolling](light.png), and [dark with larger text after returning from Settings](dark-large-text.png).
