# Imiyomi · First external beta

**Private draft. Keep Build 1 internal.** No submission, invitation, link or post is authorized. The numbers below are proposals. Clear each HOLD with the owner before taking that step. Keep decisions and evidence private. Never paste a HOLD into a live field.

## Before TestFlight App Review

- [ ] **HOLD · Build and devices.** Confirm the next unused version and build (proposed 1.0 (2)), source revision and signed export for `com.angansamadder.imiyomi`. Follow [release preparation](../imiyomi-release-preparation.md) for signing, privacy manifests, export compliance and upload approval. Before upload, check automatic assignments, notifications and existing links. Keep the candidate eligible for external testing but initially assign it only to the owner.
- [ ] Verify a clean install and an in-place update from Build 1 with isolated synthetic data. Check account changes, interrupted writes, Saved Work, relaunch and reconnect. Require evidence of no lost work, cross-account data or automatic resubmission. Get owner acceptance of the processed TestFlight build on iPhone. Record actual device and OS coverage. The project targets iOS 17 or later. Limit invitations to verified combinations and hold iPad until tested.
- [ ] In the connected app, open Community from Today and Settings. Check Cancel, return to the same tab, and the official forum URL in a browser on an approved test device. The app must not preload real posts. Confirm the fictional sample discussion works without an external link.
- [ ] **HOLD · Rights.** Verify permission for study content, screenshots and branding. Check the [data credits](../imiyomi-release-preparation.md#third-party-data), pinned KanjiVG diagrams and adaptation notices. Confirm automated HTML extraction and both pitch dictionaries remain disabled.
- [x] **Contact and feedback.** Confirmed delivery to the tagged Gmail inbox, the configured TestFlight contact and receipt of a text-only report from 1.0 (1) on macOS. The website form recorded a separate test report.
- [x] **Website.** Verified the [product page, support form and privacy policy](../beta-site/README.md) on `imiyomi.angan.dev` while signed out. App Store Connect returned the same website and privacy URLs for the English (US) TestFlight listing.
- [ ] **HOLD · Processed build.** Test the in-app links, feedback and fallback on the proposed build. Compare the policy with actual storage, network requests, deletion and feedback handling. Keep private review contact details out of Git. Retain support messages and attachments only as needed to investigate and reply. Honor removal requests for developer-held correspondence. Keep only a redacted bug note when useful.
- [ ] **HOLD · Review access.** Confirm Apple accepts the proposed access method. Verify the fresh sample account with no credentials. Complete a lesson and a review, inspect Progress, open the example discussion, switch themes, exit and verify that reopening resets the examples. Record which connected features remain outside the sample.
- [ ] Complete the [TestFlight fields and private review checklist](testflight.md). Check every claim against the accepted build. Review the invitation preview separately. Apple can pull imagery from an approved App Store version. The shots below are for the Community post.

## Rollout decisions

1. **HOLD · Review.** With owner approval, create an empty external group, select only the accepted build, add What to Test and leave **Automatically notify testers** off. Submit for [TestFlight App Review](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/). Verify approval for that exact build before manual distribution. An internal install alone does not clear this step.
2. **HOLD · Private trial.** Keep public enrollment off. Use the owner’s existing internal installation to test the sample, larger text, support and TestFlight feedback. Keep real study data out of reports. No email invitations or unsolicited messages.
3. **HOLD · Link.** With owner approval, use **Filter by Criteria** for the tested devices and OS versions. Start with a **public link** limit of five. Anyone can forward it. Hold posting until the owner has confirmed that a willing external tester can join, install and reach the sample. Check first sync and empty queues only with the tester’s own permission. Count all joins against the limit. Disable the link if a check fails.
4. **HOLD · Post.** Obtain approval for the exact [Community draft](community.md), URLs and cleared images. With owner approval, raise the limit to 25. Recheck the warning in preview, link capacity, build expiry and group membership. Allow for moderation. Keep the support page current even if the topic is delayed.
5. **HOLD · Expansion.** Triage reports over the first 48 hours by build, device, OS, action and severity. Raise the link limit to 50 only with owner approval, successful independent installs, useful feedback and no unresolved high-impact issues.

## Community shots

From a fresh welcome screen, open **Try a sample → Explore sample account**. Use only fictional data and block external transport. Keep the sample label visible. If the app is already signed in, use a separate test installation. Never sign out or clear Saved Work just to get a screenshot. Show the accepted UI with fictitious data. Label the set “Example screens with sample data.” Use the captions below as alt text if they match the final images.

| Screen | Capture |
| --- | --- |
| Today | Lesson and review counts for a sample day |
| Review | A reading prompt before typing, with the answer field visible |
| Lesson | The sample word 川 before the lesson quiz |
| Subject | A search result opened to its meaning and reading |
| Appearance | Theme choices in Settings with Classic visible |

Check compact and large layouts, light and dark, and larger text before choosing frames. Inspect full-size exports and metadata. Reject personal captures, even blurred ones. Exclude tokens, identifiers, notes, keyboard suggestions, notifications, forum content, official artwork and uncleared material. Recapture or omit any doubtful image.

## Stop and respond

- [ ] **Pause invitations and expansion** for a login loop, repeat crash, inaccessible primary action or broken feedback route. Disable any active public link while investigating.
- [ ] **Stop new access immediately** for suspected lost work, duplicate or unexpected writes, mixed accounts or credential exposure. Escalate to the owner, halt invitations and automatic distribution, and disable every affected group link under the approved incident procedure. Verify the resulting state.
- [ ] Disabling a link stops new joins through it. It leaves existing testers in place. Warn testers through approved channels, including a public status update for people who joined anonymously. Have the owner assess [expiring the build](https://developer.apple.com/help/app-store-connect/test-a-beta-version/stop-testing-a-build/), which prevents further internal and external installs. Never assume an installed copy is safe.
- [ ] Tell affected testers to pause study, keep the app installed and stay signed in. Avoid repeating uncertain actions. If a token was exposed, revoke it on WaniKani and report suspected unauthorized account access to WaniKani. Never request the token or a live reproduction.
- [ ] Keep only redacted timing, build, OS, device model, action and observed state in a restricted incident record. Reproduce with synthetic data. Verify recovery, account separation and submission counts on a corrected higher build. Repeat internal acceptance, applicable Apple review and a small trial before the owner reopens enrollment.
