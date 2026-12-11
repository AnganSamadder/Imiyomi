# Imiyomi release preparation

## App Store copy

| Field | Draft |
| --- | --- |
| Name | Imiyomi |
| Subtitle | Unofficial WaniKani client |
| Promotional text | Know the meaning. Remember the reading. |
| Support URL | Pending an owner-approved public support destination. |
| Privacy Policy URL | Pending a reviewed policy at an owner-approved public destination. |
| Version and build number | Use the values from the approved archive after checking the existing App Store Connect record. |

**Description**

Imiyomi is an unofficial, third-party iPhone client for WaniKani.

Connect an existing WaniKani account to study radicals, kanji and vocabulary. Check what is due, work through lessons and reviews, and look up study subjects. Lessons and reviews require an internet connection.

WaniKani study content is provided through the WaniKani API by Tofugu LLC. Pitch accents use JPDict data from 10ten Japanese Reader or Kanjium data by Uros O. Stroke-order diagrams use KanjiVG by Ulrich Apel.

**What's New for an update**

Look for Imiyomi and the blue 意味 / いみ icon on your Home Screen. The new default theme pairs warm paper with deep teal. Meaning prompts use amber and Reading prompts use indigo. You can change themes in Settings → Appearance. The original pink and purple theme is now called Classic.

For a first release, use the description and the final screenshot set. For TestFlight, ask testers using synthetic accounts to check the Home Screen label, welcome and connection, About, and the existing online-only recovery path. Keep real credentials and activity out of screenshots, feedback and logs.

## Third-party data

| Source | Use and release evidence |
| --- | --- |
| [WaniKani API](https://docs.api.wanikani.com/20170710/) | Tofugu LLC provides account and study content. Follow [WaniKani's branding rules](https://docs.api.wanikani.com/20170710/#branding-rules) for all public copy and visuals. |
| [10ten Japanese Reader](https://github.com/birchill/10ten-ja-reader) | The primary pitch loader is configured for the project's JPDict word data. Check availability and the exact dataset notices and terms at the revision the release uses. The extension's source license alone does not establish dataset terms. |
| [Kanjium](https://github.com/mifunetoshiro/kanjium#kanjium---the-ultimate-kanji-resource) | Imiyomi parses and caches pitch-accent positions from the fallback dataset. Kanjium credits Uros O. and identifies its additions under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Review applicable data notices and share-alike obligations for the release. |
| [KanjiVG](https://kanjivg.tagaini.net/#licence) | Stroke-order SVGs come from KanjiVG by Ulrich Apel under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Review the attribution and any adaptation notices against the final rendering and assets. |

## Privacy review

The app and its first-party Core framework declare app-local UserDefaults reason CA92.1. The app uses it for onboarding and account-scoped preferences. Core uses it for app settings and local lesson-session persistence. The reasons do not settle privacy policy or App Store data disclosures. [Apple required reason guidance](https://developer.apple.com/documentation/BundleResources/describing-use-of-required-reason-api)

Review app-owned file metadata reads for cache validation and local Community state against Apple’s API list and the actual Release archive. Audit the linked binaries for other required reason APIs and confirm each applicable manifest is in the owning bundle. Validate the archive's privacy report against the real data flows before choosing App Store privacy answers.

Document what goes to WaniKani API and Community, what is read from external media and enrichment sources, what stays in local storage, and how sign-out and account removal behave. Verify those flows and the published policy and support URLs before filling the store record. Review data handling and the shipped asset and dependency inventory with the owner.

## Installed app identity

Keep the existing bundle ID for an in-place update. Match the prior signed artifact's App ID prefix, team and entitlements. Use an isolated prior build seeded with synthetic tokens, preferences, local SwiftData records and pending review recovery. Check clean install and in-place update with transport denied and compare state after relaunch. Check the legacy URL scheme and reminders. Preserve the prior signed build and leave the personal install in place.

If a new bundle ID is chosen, first verify the App Store Connect record and uploaded-build status. A record with a prior upload keeps its bundle ID. A different ID then needs a separate record. Test the two installs side by side with separate storage and Keychain access. Treat saved work in the old app as resident there unless an explicitly approved migration is proven. Never export the personal Keychain or seed from the live account. [Apple App Store Connect bundle ID rules](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/) · [Apple Keychain access groups](https://developer.apple.com/documentation/Security/sharing-access-to-keychain-items-among-a-collection-of-apps)

## Candidate sign-off

- Verify synthetic iPhone screenshots in compact and large layouts, VoiceOver, larger Dynamic Type, and light and dark appearance. Confirm which device families the archive supports and supply the required screenshot sizes. Use only the approved icon, including default, dark and tinted appearances where supported.
- Confirm content rights, record metadata, privacy and support destinations, and the exact compatible upgrade path before approving signing.
- Archive the approved SHA as Imiyomi.xcarchive and record its build number, bundle identity and artifact checksum. Check the actual app and embedded framework manifests and effective entitlements in that archive.
- Run local archive checks. Use Organizer validation against the approved record only after separate approval. Keep upload and release separate.
