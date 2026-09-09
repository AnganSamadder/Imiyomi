# Application development changes

This index follows focused publication PRs. Original implementation, integration and verification dates stay distinct from publication dates. Each row contributes to a capability; merging one row does not promote the overall product requirement.

| Change | Original history | Publication | Scope and validation |
| --- | --- | --- | --- |
| Calculate due counts and hourly review workload | `18940736b5bbac01a809286566cb1d5ae3e35d7e`, implemented August 11, 2026 at 15:49 EDT and integrated at 17:24 EDT | [PR 7](https://github.com/AnganSamadder/wanikani-mobile/pull/7), squash `75792032` | Summary decoding, exact current-time boundaries and inclusive 24-hour forecast. Six native XCTest cases pass against this extracted tree. |
| Use the Kana Chart with typing hints and Backspace | Converter added February 26; chart introduced August 13; Backspace, hint and visual corrections integrated September 9, 2026 | [PR 8](https://github.com/AnganSamadder/wanikani-mobile/pull/8), squash `5320eb13` | Existing chart and converter with a small sheet owner. GitHub iOS build, 11 unit tests and one UI test pass. Manual checks passed on September 9 for insertion, Backspace, Done/reopen, dark appearance and maximum accessibility text. |
| Verify API tokens with isolated requests | Verification added August 11; retry timing and fixture safeguards added August 20 through 28, 2026 | [PR 9](https://github.com/AnganSamadder/wanikani-mobile/pull/9), squash `00f3b976` | Typed user verification with synthetic HTTP and denial tests. Eleven neighboring XCTest cases and 28 sandboxed transport cases pass. New extraction fixes isolate session storage, reject redirects and bound numeric reset conversion. |
| Preserve credential state when storage fails | Keychain added January 25; failure-aware transactions introduced August 26, 2026 | [PR 10](https://github.com/AnganSamadder/wanikani-mobile/pull/10) | Explicit read, cleanup, save and delete outcomes. Twenty-one synthetic credential cases pass on macOS under OS network denial; iOS compilation passes. iOS Keychain runtime remains unverified. |

The chart can run before connected account flows because its only dependencies are SwiftUI and the converter. This publication order differs from original development, where basic Reviews preceded the chart. It does not claim that Review sessions are delivered. The first chart publication includes the existing pending-n, label-contrast and disabled-Backspace corrections; those bugs are not restored to create extra fix PRs.

[changes.json](provenance/changes.json) maps the specific source commits, requirement contributions, PRs and accepted squash commits. REVIEW-035/044/045 retain their original inventory verdicts even though the later source includes chart additions.

PR 7 contributes to TODAY-001, TODAY-003, TODAY-005, TODAY-006, TODAY-007 and the empty-data behavior underlying TODAY-013. Those requirement verdicts remain unchanged. The historical implementation also had UI verification; that result does not certify a newly extracted UI.

The fixed intake is `63aeb0432b56f3cdef9d7bb3591e39c833785724`. [PR 4](https://github.com/AnganSamadder/wanikani-mobile/pull/4) remains preserved during reconciliation. Its remaining source is being decomposed into behavior-sized changes, and its original blanket requirement links are historical intake records rather than final publication ownership. The [archive mappings](provenance/commits.json) preserve the complete original history.
