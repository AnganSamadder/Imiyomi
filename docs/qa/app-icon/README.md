# Study-book app icon

Accepted base `86b617e`, candidate `613e70a`, November 7, 2026.

The existing AppIcon catalog now supplies default, dark and tinted images of an original open-book and floating study-card mark. Magenta and plum follow the app's existing palette. The three images share a silhouette and have full square canvases without pre-rounded corners. Tinted is neutral grayscale so the system can apply the chosen color. [Artwork prompts and preparation](artwork-prompts.md) describe the built-in generation workflow.

Only the three catalog filenames, their PNGs and `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon` change. Bundle identifier `com.angansamadder.wanikani`, display name, team `39YTAJZTZ6`, Keychain and account storage settings are unchanged. This is not a public release or rename.

## Build and asset checks

`xcodebuild build -project WaniKani.xcodeproj -scheme WaniKani -configuration Debug -destination 'platform=iOS Simulator,id=D485290C-F62D-416F-8F8E-F46C9807EA17' -derivedDataPath build/RemediationDerivedData -resultBundlePath build/s14-icon-build-02.xcresult -jobs 2` succeeded at `613e70a`. Projects were generated with `make -C apps/ios generate`. No generated project was hand-edited.

All source images are 1024×1024 and opaque. Default/Dark are RGB, and Tinted is Gray. `assetutil --info` on the compiled Assets.car reports all three AppIcon renditions, including `UIAppearanceDark` and monochrome `ISAppearanceTintable`. The built Info.plist selects AppIcon for iPhone and iPad and retains the standard bundle identifier.

There are no asset-catalog or missing-image warnings. The initial build reported an unrelated AppIntents metadata extraction warning because the app has no AppIntents.framework dependency. An independent actual-diff review found no actionable correctness, catalog, identity, privacy or integration defect.

This icon-only slice runs build, asset and manual appearance checks. It does not claim a new unit/UI test pass or broad study regression suite.

## Home Screen acceptance

The build was installed in place on the owned iPhone 17 Simulator. Home Screen customization selected Default, Dark Always, Tinted Light and Tinted Dark. Each displayed the book/card mark, with the darker supplied art in Dark and system coloration in Tinted. The app icon appears at the right of the second row. The other WaniKani placeholder is the separately installed component-contract test bundle.

![Default Home Screen icon](home-default.png)
![Dark selected](home-dark.png)
![Tinted light selected](home-tinted-light.png)
![Tinted dark selected](home-tinted-dark.png)

The initial installed artifact used the same PNG/configuration values as `613e70a`; only catalog JSON whitespace was restored before the committed-source confirmation build. Home Screen customization was restored to Default and the device control session closed. No app data reset, live account action, physical phone installation or shared service restart was used.

The system UI reported an AX fallback; screenshots and settled appearance selection were used to verify the visible result. These Simulator captures do not certify physical display color, hardware behavior, iPad layout or every iOS appearance. Clear appearance uses system behavior and was not separately accepted here.

Reference: [Apple's asset-catalog app icon configuration](https://developer.apple.com/documentation/xcode/configuring-your-app-icon) describes 1024-pixel default/dark variations and grayscale tinted artwork. The existing catalog approach is retained.
