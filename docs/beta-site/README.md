# Imiyomi beta site · private handoff

The [product page](https://imiyomi.leisurelycream10.chatgpt.site/), [support and quick report](https://imiyomi.leisurelycream10.chatgpt.site/support) and [privacy policy](https://imiyomi.leisurelycream10.chatgpt.site/privacy) are public. The app links to these working destinations. Switch to `imiyomi.angan.dev` after DNS and certificate verification. Check both paths and submit a synthetic report on the new origin before changing the app or invitation copy.

The website lives in a separate Sites project. Keep the iOS repository, this handoff, [data audit](data-audit.md) and [rights review](rights.md) private. The [original support](public/support.html) and [privacy](public/privacy.html) HTML drafts describe the earlier build. They are archival drafts. Do not deploy them over the site.

## Feedback

- **Quick reports.** The [four-choice form](https://imiyomi.leisurelycream10.chatgpt.site/support#report) increments a count in the private Sites table `issue_counts`. Each row groups a UTC day, screen, symptom, device family and build. A successful report clears rows older than 89 days. No email or screenshot is attached. The hosting service processes web requests.
- **Email.** The [support contact](https://imiyomi.leisurelycream10.chatgpt.site/support#contact) opens a blank draft addressed to the developer’s tagged Gmail inbox. The website never sends mail automatically. The same address belongs in the app’s `ImiyomiFeedbackEmail` and Apple’s [Feedback Email](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/) field. Keep private review contact information separate.
- **TestFlight.** Use [Send Beta Feedback](https://testflight.apple.com/#giving-feedback) for detailed comments. Omit screenshots, tokens, logs and personal answers. Read the report on the matching build in App Store Connect. A successful email delivery does not prove TestFlight receipt.

### Verification on 13 December 2026

The developer received a delivery check in the tagged Gmail inbox. App Store Connect returned the same address for the English (US) TestFlight locale. A text-only check from Build 1 on macOS arrived against 1.0 (1) with zero screenshots. This verifies receipt for that build only.

Exclude two synthetic quick reports from tester totals for 13 December under Other, Something else, Other or unsure, Other or unsure. The second report returned HTTP 201 and increased the count from one to two. Leave the records intact.

## Acceptance

Check the sample answers, retries, reset and both feedback routes at phone and desktop widths. Open support and privacy signed out. Confirm the quick report receipt against the database and confirm invalid and oversized payloads write nothing. Check keyboard focus, large text and reduced motion. Reconcile the policy, signed app, provider terms and privacy declarations before public invitations. The site has no public TestFlight link.
