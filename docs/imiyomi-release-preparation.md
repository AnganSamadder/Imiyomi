# Imiyomi release preparation

## App Store copy

| Field | Draft |
| --- | --- |
| Name | Imiyomi |
| Subtitle | Unofficial WaniKani client |
| Promotional text | Know the meaning. Remember the reading. |
| Marketing URL | [Imiyomi](https://imiyomi.angan.dev/) |
| Support URL | [Support and quick reports](https://imiyomi.angan.dev/support) |
| Privacy Policy URL | [Privacy](https://imiyomi.angan.dev/privacy) |
| Version and build number | 1.0 (2) in source. Recheck the signed archive and current upload history. |

**Description**

Imiyomi is an unofficial, third-party iPhone client for WaniKani.

Connect an existing WaniKani account to study radicals, kanji and vocabulary. Check what is due, work through lessons and reviews, and look up study subjects. Lessons and reviews require an internet connection.

WaniKani study content comes from Tofugu LLC through the WaniKani API. Stroke diagrams use KanjiVG by Ulrich Apel. Imiyomi is independent of WaniKani and Tofugu.

**What's New for an update**

Try a sample lesson and review before connecting a WaniKani account. Follow the first sync as it loads your subjects and assignments. Imiyomi checks for unfinished study before replacing an API token. Find privacy information, support and TestFlight feedback in Settings → About Imiyomi.

For a first release, use the description and the final screenshot set. For TestFlight, ask testers using synthetic accounts to check the Home Screen label, welcome and connection, About, and the existing online-only recovery path. Keep real credentials and activity out of screenshots, feedback and logs.

## Third-party data

| Source | Use and release evidence |
| --- | --- |
| [WaniKani API](https://docs.api.wanikani.com/20170710/) | Tofugu LLC provides account and study content. Follow [WaniKani's branding rules](https://docs.api.wanikani.com/20170710/#branding-rules) for all public copy and visuals. |
| [10ten Japanese Reader](https://github.com/birchill/10ten-ja-reader) | Disabled in Build 2. Keep the JPDict revision unset and old caches unused until [data provenance and terms](beta-site/rights.md) are resolved. |
| [Kanjium](https://github.com/mifunetoshiro/kanjium) | Disabled in Build 2. Preserve the earlier credits in the private rights review. No production fallback or reuse of the old cache. |
| [KanjiVG](https://kanjivg.tagaini.net/#licence) | © 2009–2026 Ulrich Apel. Imiyomi resized, centered, restyled and animated the paths. Original diagrams and adaptations use [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). [Pinned revision](https://github.com/KanjiVG/kanjivg/tree/9b39713b8901dbd8ac7fc69d27935168e3e44553/kanji). |

## Privacy review

The app and its first-party Core framework declare app-local UserDefaults reason CA92.1. The app uses it for onboarding and account-scoped preferences. Core uses it for app settings and local lesson-session persistence. The reasons do not settle privacy policy or App Store data disclosures. [Apple required reason guidance](https://developer.apple.com/documentation/BundleResources/describing-use-of-required-reason-api)

Review app-owned file metadata reads for cache validation and local Community state against Apple’s API list and the actual Release archive. Audit the linked binaries for other required reason APIs and confirm each applicable manifest is in the owning bundle. Validate the archive's privacy report against the real data flows before choosing App Store privacy answers.

Document what goes to WaniKani API and Community, what is read from external media and enrichment sources, what stays in local storage, and how sign-out and account removal behave. Verify those flows and the published policy and support URLs before filling the store record. Review data handling and the shipped asset and dependency inventory with the owner.

## TestFlight Build 2

Use Imiyomi with the [approved vertical icon](brand/README.md). The app ID is `com.angansamadder.imiyomi` and the embedded framework ID is `com.angansamadder.imiyomi.core`. Swift module names stay stable for model type identity. The app registers `imiyomi://` and `com.angansamadder.imiyomi.subject-navigation`. Leave the old scheme with WaniKani. Continue to recognize supported official WaniKani URLs.

1. Match the existing Imiyomi app, SKU `imiyomi-ios`, paid team and Build 1. [Apple fixes the bundle ID after upload and the SKU at creation](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/). Confirm build 2 remains available and stop on an identity mismatch.
2. Match the signed archive and distribution export to Build 1. Compare the effective application identifier, Keychain access, entitlements, framework versions and URL handling. Test an in-place upgrade with synthetic Saved Work. WaniKani and Imiyomi Preview have separate storage. Leave those installs alone and never export existing credentials.
3. Inspect automatic distribution, including internal groups and any active public links. Stop if uploading would reach testers. Validate and [upload](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) via TestFlight & App Store. Leave [TestFlight Internal Only](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/) off for later external testing. Keep the build number fixed. Save the receipt and check processing, compliance and build status separately. Do not submit for review or add testers during upload.

## Before inviting the community

- With separate approval, install the processed build through TestFlight on an iPhone. Verify the title, icon, fresh account state, sign-out, settings, appearance, reminders and `imiyomi://subject/kanji/302`. Check iPad too while it remains a supported device family.
- Verify offline study stays unavailable and reconnect never replays old answers using isolated fixtures. Tell testers that online lessons and reviews can change their WaniKani progress. Start with browsing and appearance. Make any real submission a deliberate choice.
- Provide working privacy and support pages, a monitored feedback contact, rights notices, and a short tester checklist. Exclude tokens and personal screenshots from feedback. Confirm beta review access requirements without sharing a personal account.
- After approval to distribute, start with a small [external group and TestFlight review](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/). Test the invitation link from another eligible device before posting.

## Candidate sign-off

- Verify synthetic iPhone screenshots in compact and large layouts, VoiceOver, larger Dynamic Type, and light and dark appearance. Confirm which device families the archive supports and supply the required screenshot sizes. Use only the approved icon, including default, dark and tinted appearances where supported.
- Confirm content rights, record metadata, privacy and support destinations, and separate-install behavior before approving signing.
- Archive the approved SHA as Imiyomi.xcarchive and record its build number, bundle identity and artifact checksum. Check the actual app and embedded framework manifests and effective entitlements in that archive.
- Run local archive checks. Use Organizer validation against the approved record only after separate approval. Keep upload and release separate.
