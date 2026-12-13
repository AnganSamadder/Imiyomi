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

## First TestFlight build

Use Imiyomi with the [approved vertical icon](brand/README.md). The app ID is `com.angansamadder.imiyomi` and the embedded framework ID is `com.angansamadder.imiyomi.core`. Swift module names stay stable for model type identity. The app registers `imiyomi://` and `com.angansamadder.imiyomi.subject-navigation`. Leave the old scheme with WaniKani. Continue to recognize supported official WaniKani URLs.

1. Confirm the paid team, role, agreements, explicit ID, existing app records and build history. Use the matching record if present. Only consider rebinding an unused record after verifying its history, audience and SKU. [Apple locks the bundle ID after upload and the SKU at creation](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/). For a new record, check availability of SKU `imiyomi-ios`. Confirm version 1.0 and build 1 are unused before upload.
2. Verify the signed archive and distribution export against that team, profile and ID. Check that there are no shared Keychain groups, app groups or associated domains. Expect a fresh login and separate storage. Leave WaniKani and Imiyomi Preview installed with their own Saved Work. Never export existing credentials.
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
