# Settings category icons

Source: `c0cb633b`, based on main `05356753`. Screens use an isolated synthetic account on an iPhone 17 Simulator with iOS 27.2 and denied external transport.

Appearance now uses the same row layout as the other categories. Its palette represents color themes and display mode. Study uses a graduation cap, Data and Account uses an account card, and Community uses conversation bubbles. Audio, Notifications, and Help retain the speaker, bell, and question mark. Decorative icons stay at 20 points within their 24-point columns so larger text cannot overlap the labels.

- [Light](light.png) and [dark](dark.png): all seven icons render and align.
- [Larger text](dark-larger-text.png) and [lower rows](dark-larger-text-bottom.png): labels wrap and the icon column stays clear.
- Manually opened Appearance, changed display mode, returned to Settings, and opened Study, Data and Account, and Community. No live account writes.
- Initial focused run passed four UI tests: Settings recovery in light/dark/largest accessibility text and Appearance persistence across relaunch. After the size correction, one larger-text rerun failed finding a recovery control after the Study tap; an unchanged fresh-store rerun passed. The intermittent lookup failure remains recorded, without weakening assertions.
- Swift parsing, added-line SwiftLint, adaptive foreground audit, and Simulator Debug build passed. Focused wrappers checked network transport and xcresult runtime warnings.

The initial device-discovery issue recovered once the Simulator booted. VoiceOver, landscape, and phone installation were not checked.
