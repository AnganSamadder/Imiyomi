# Spoken VoiceOver — installed environment limitation

October 6, 2026, approximately 20:08 UTC. Read-only documentation and installed-tool inspection; no Simulator interaction, accessibility-setting change or new accessibility pass.

Apple's [Performing accessibility testing for your app](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) directs iOS VoiceOver testing to a physical device because Simulator does not provide it. The canonical page was opened through web browsing; its linked Markdown could not be returned by that tool's content-type handler, so the official `.md` resource was read directly with curl. No WaniKani page or account was involved.

Installed `xcodebuild -version`: Xcode 26.0.1, build 17A400. Local `simctl help ui` exposes appearance, increase_contrast and content_size; `simctl help io` exposes ports, recording and screenshots. Neither exposes VoiceOver. A case-insensitive read-only search of the installed iPhoneSimulator XCTest and XCUIAutomation public headers found no VoiceOver/assistive entry. This is bounded installed-tool evidence, not a universal claim about future releases.

The existing manual tools expose tap, type, swipe, accessibility-tree inspection and screenshots, not observed iOS speech. Earlier manual Simulator menu inspection did not expose a usable VoiceOver toggle. No newer beta API or macOS VoiceOver substitute was installed or invoked. Apple's separate [screen inspection guide](https://developer.apple.com/documentation/accessibility/inspecting-the-accessibility-of-screens) describes Accessibility Inspector; hierarchy/navigation inspection still does not prove spoken iOS VoiceOver operation.

## Audit consequence

Keep spoken VoiceOver unverified for every affected screen/control family. Labels, traits, traversal inferred from AX, Dynamic Type and automated accessibility audits remain distinct evidence. The current Extra account/spacing walkthrough may finish those obtainable checks but must not call them a VoiceOver pass.

Physical-device iOS VoiceOver interaction is the remaining path identified by official guidance. No device installation, signing change, owner-phone access, credential use or scope exclusion is authorized by this note. A future device test needs an explicitly coordinated fixture-only setup and manual observation; unavailable speech is not a user-approved exclusion or full accessibility completion.

## Technical Analysis

The blocker is the installed Simulator's assistive-technology support, not an observed app VoiceOver defect. No app code changed. This note closes an environment investigation, not the parity requirement.
