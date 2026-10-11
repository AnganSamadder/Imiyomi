# COMMUNITY-032 reply discard confirmation

Current root checkpoint: committed sourcefe076397 built/installed with matching
hash. After human unlock, all four full-warning appearances, Keep, accessibility
dismissal, exact draft restoration and confirmed local deletion/relaunch were
observed. Default action contrast fails; styling follow-up is required.
See [manual-test-log.md](manual-test-log.md) and
[comparison.md](comparison.md); this is partial, not accepted. The worker
verification/intent below describes its source-only boundary8c442798.

## Observed failure and acceptance criteria

Written before implementation. Base: protected main `2f6b3c7de1f3ecddceb2d318bdb7169a026f7772`. Root's existing original captures `COMMUNITY-032-06-discard-confirm-light-axm.png` and `COMMUNITY-032-07-discard-confirm-dark-axm.png` omit the warning's final clause, “and must be reconciled.” The worker inspected both originals and default-size control `COMMUNITY-032-09-discard-confirm-light-default.png`, which includes that clause. Originals remain in the root-owned `community-reply-draft-manual-2026-10-11` acceptance packet; this packet does not duplicate or claim ownership of that manual evidence.

The reply confirmation must:

1. Present the complete local-draft removal warning and explicitly preserve the distinction between discarding a draft, cancelling a submitted reply, and reconciling an uncertain result.
2. Keep the complete warning and both Keep Draft / Discard Draft actions reachable in Light/Default, Dark/Default, Light/Accessibility Medium, and Dark/Accessibility Medium. Scrolling is allowed and must be exercised; no truncation or text-size cap is acceptable.
3. Keep the exact draft and destination after Keep Draft or interactive dismissal. Confirmed discard must still use the existing guarded discard operation and leave an empty draft after same-namespace relaunch.
4. Leave validation, submission, pending/ambiguous-result guards, draft persistence, and other composer families unchanged. No Community submission or live account mutation is part of this gate.
5. Support meaningful VoiceOver order for the warning and both actions. Source labels or AX-tree presence alone do not prove spoken VoiceOver usability.

Root owns the current committed build/install, manual interaction, four-mode captures, website comparison, and integration. Worker has no Xcode, Simulator, Helium, network, or publishing lease. The earlier keyboard-up editor-status reachability remains a separate unverified check, not a defect established by this confirmation finding.

## Implemented bounded change

Replaced only the reply composer's system confirmation popover with a native large confirmation sheet containing scrollable warning and actions. Editor focus is dismissed when opening it. The existing `discardReplyDraft()` guard and storage/mutation state are unchanged. Keep Draft and interactive sheet dismissal do not call discard; the explicit destructive button invokes the existing discard method. Added identifiers `community-reply-discard-keep` and `community-reply-discard-confirm` to the actual production controls, not test-only controls.

## Verification

Worker checks passed with exit 0: `git diff --check` and `xcrun swiftc -frontend -parse apps/ios/WaniKani/FeaturesApp/Community/Views/CommunityHubView.swift`. The complete source diff was inspected: only the reply composer's focus/presentation and confirmation view changed. Parse is not typecheck, build, or manual acceptance.

No new behavior test was added: this changes only presentation, and a static string/private-view test would not exercise the demonstrated Dynamic Type failure. The existing reply draft restoration/discard contracts remain the meaningful neighboring seams for root integration if needed. No Xcode build, Simulator interaction, browser observation, or network operation was performed by the worker. Four-mode visual acceptance, Keep Draft/interactive dismissal, confirmed-discard persistence, spoken VoiceOver, and current Helium comparison remain pending with root. COMMUNITY-032 remains partial.

## Technical Analysis

- Problem: the system confirmation popover truncates the reconciliation warning at Accessibility Medium in the observed keyboard-up reply composer.
- Solution: use a scrollable native confirmation sheet without changing draft or mutation semantics. Runtime and manual acceptance remain pending.
