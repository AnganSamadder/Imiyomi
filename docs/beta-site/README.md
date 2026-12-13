# Imiyomi Build 2 handoff · private

**Hold publication.** The two [support](public/support.html) and [privacy](public/privacy.html) drafts work from disk. Only those two HTML files belong on an approved host. Keep this handoff, the [data audit](data-audit.md), the [rights review](rights.md) and the repository private.

The evidence covers release source `629007738dde6c9d6953e3488f085d995d08c6f9` on 13 December 2026. It predates Build 2 integration. No public URLs, mailbox, provider retention promises or release approval are assumed.

## Before publishing

1. **Owner** — choose a monitored public support and privacy address. Add a visible address and working email link next to the TestFlight instructions on support and to the privacy request paragraph. Keep TestFlight as a fallback. Confirm the same destination in the app and the [beta feedback field](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/). Someone who cannot open TestFlight still needs [real contact information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/).
2. **Owner** — approve two stable public HTTPS URLs and the site operator. Document what the host, mail service and developer retain, who can access it, why, when copies are removed, and how to request access or deletion. Include server logs, support messages, attachments, exported beta reports and backups. Put the agreed details, operator contact and effective date in the policy. Apple’s one-year feedback window applies to Apple’s copy only.
3. **Release engineer** — resolve [data rights](rights.md) or remove the affected loaders, cached results and claims. Check the merged app against the [data audit](data-audit.md), including any updated credential recovery, sample mode, settings and feedback routes. Remove descriptions of absent features in the final build. Match the policy to the signed archive, privacy report and actual service practices before choosing disclosures. See [Apple’s privacy guidelines](https://developer.apple.com/app-store/review/guidelines/#privacy).
4. **After separate approval** — deploy the two files side by side with their current names, or update both relative links. Serve UTF-8 HTML without injected scripts, third-party assets, analytics, directory listings or a login. Verify both URLs in a signed-out browser and from onboarding and Settings. Confirm that no private file is reachable. Check mail and TestFlight routing with authorized nonpersonal test content before inviting testers.

## Local acceptance

Open either HTML file directly. Check both navigation links, the support link to the disconnect section, keyboard focus, text at twice the default size and both color schemes from 320 px through desktop. A fresh offline load must remain readable without network requests. The only intentional external destinations are ordinary HTTPS links. WaniKani token management requires a separate website sign-in. Never supply credentials during link checks.
