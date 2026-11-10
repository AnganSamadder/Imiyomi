# Remove duplicate Settings Search

Source: `ef532ded`, based on accepted main `8c9aed93`.

[Settings](search-removed.png) now contains Subjects and Extra Study under Study and Content. [Larger text](search-removed-larger-text.png) keeps both links reachable. Search remains in the Today header.

Manual checks used the same isolated iPhone 17 Simulator and an authenticated synthetic account with the custom Today layout that hides practice widgets:

- Opened the full Subjects catalog from Settings, then dismissed it.
- Opened Extra Study from Settings and saw its practice modes.
- Switched to Today, opened header Search, entered `room`, submitted with the keyboard, and received `1 result found for room` with the Room result.
- Dismissed Search, returned to Settings, and returned from Extra Study to the hub. Search was absent from Settings, with both retained links visible.
- Inspected dark mode and larger text. Shared row styling and the light appearance are covered by the preceding icon acceptance.

Simulator Debug build, Swift parsing, added-line SwiftLint, adaptive foreground audit, and diff checks passed. No new UI test duplicates this low-impact link removal; navigation was checked directly. VoiceOver, landscape, and phone installation were not checked. No live account changes.
