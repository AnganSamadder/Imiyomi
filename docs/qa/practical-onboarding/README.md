# Practical onboarding and token entry

Accepted base `8abd250`, app source `85ae889`, November 6, 2026. All native execution uses synthetic accounts, isolated storage and denied external transport. No live credential or phone is involved.

## Behavior

The opening screen offers Connect account and Learn how study works. Connect opens the existing masked token form in one action. The optional guide explains lessons, reviews and returning for due work; member stories sit behind a disclosure. Settings opens the readable guide directly.

The three existing step IDs, version-1 progress, Skip/Back and separate Settings draft remain compatible. Relaunch restores a stable step, not disclosure expansion or exact scroll position. Direct connection records a skipped guide, while final Done records guide completion. Neither outcome means the account is verified.

The form reuses the confirmed official token-management handoff and exposes Cancel while verification is active. Cancellation clears the draft immediately. Native account transitions now wait for an earlier drain to settle before capturing a Review scope. Validation can still overlap obsolete validation, and the existing attempt/revision/cancellation and one-shot commit checks remain in place. Keychain behavior, retry deadlines, consent, study settings and scheduling are unchanged.

## Executed checks

`candidate-08` at `b24b903` passed 36 unit tests and three UI journeys, with no failures or skips. The unit count is 26 XCTest plus 10 Swift Testing methods. `Scripts/test.sh` exited 0 with minima 36/3, result validation, denied-transport checks and runtime-warning rejection intact. Active Cancel took 11.515 seconds, Connect/relaunch/handoff 29.399 seconds, and the Dark Accessibility M guide journey 32.743 seconds.

The selection contains OnboardingFlowViewModelTests, SecureExternalHandoffPolicyTests, all NativeAccountTransitionBoundaryTests, two AuthenticationFixtureRootStateTests for durable guide restoration/corruption, the notification-consent recovery neighbor, and PracticalOnboardingUITests. The Swift Testing method selectors include their parentheses; an earlier run omitted them and ran zero of those five neighbors. Its 26 XCTest passes were not a complete pass.

- `scripts/test-token-verification.sh --filter 'AuthenticationSignInCoordinatorTests|AuthenticationRecoveryStateTests|AuthenticationTransactionBoundaryTests|TokenVerificationTests'`: 44 Swift Testing methods in four suites passed at `acfa832`, with mandatory OS network denial and wrapper exit 0. The final candidate has identical Core production and selected test source. Argument cases are not added to the method count.
- `python3 scripts/test_contract_test_execution.py`: eight tests passed. The wrapper initially rejected the valid “44 tests in 4 suites” summary. The parser now permits an optional positive suite count while retaining completed-case, positive-run, zero-start and skipped-only checks. The original regex failed three assertions in the new tests before the fix. No transport/count guard was removed.
- Added-line SwiftLint/adaptive checks passed. Independent authentication review found the held-drain race; two follow-up reviews consider the production fix addressed. A follow-up test expectation for fresh sign-in after logout was corrected to match the existing result/revision contract.

The opening-Connect regression failed on the old app in 11.807 seconds. The held-drain regression then failed on the old boundary in 0.672 seconds with two argument cases: the cancelled attempt did not commit, but the next valid attempt disappeared. It now requires a replacement scope and exactly one new commit. Queued cancellation and changed-account tests also require zero obsolete commits and successful subsequent recovery.

Earlier candidate runs failed at UI selectors/gestures and an incorrect fresh-login test expectation. A native alert exposes nested Retry buttons with the same identifier; the final UI test targets that action with a scoped first match. Failed runs are not acceptance passes. The UI tests exercise the token-management handoff after Go has dismissed the keyboard and left a masked invalid draft; they do not establish every handoff interaction while the keyboard is visible.

## Manual and reference checks

On the 402-point iPhone 17 Simulator, normal Light and Dark Accessibility M show both opening actions. Learn opens the practical guide, and the stories disclosure opens its actual body. Continue reaches the existing memory and connection steps; final Done opens token entry. A synthetic Go submission completed fixture bootstrap to Today.

| Normal Light | Dark Accessibility M |
| --- | --- |
| ![Two opening actions](welcome-light.png) | ![Opening actions at larger text](welcome-dark-large.png) |

![Optional practical guide and continuation](guide-light.png)

Settings → Data and Account → Onboarding opens readable guide content with no Connect or Skip. Continue to step 2, native Back to Settings and reopening restored step 2. Settings Done then reopening returned to step 1. This guide evidence is artifact `e386c2e`; its guide/model/form source is unchanged in `85ae889`. The final native run exercises the integrated root and its changed transition boundary.

On the final artifact, Dark Accessibility M token entry remained scrollable. Go started a suspended synthetic verification; Cancel cleared the masked draft and restored usable controls without authentication. In Light, an injected offline failure retained the draft. Token-management confirmation Cancel returned to the form; confirmed opening was consumed locally by the fixture, and failed-open Retry/Cancel returned with the masked draft. Retrying verification produced the expected invalid-token error. Cancel cleared it, and a new synthetic Go submission reached Today.

![Masked verification and reachable Cancel at larger text](verifying-dark-large.png)

![Recoverable offline error](offline-light.png)

![Token-management failed-open recovery](handoff-failure-light.png)

These checks do not establish automatic keyboard reopening after active Cancel. The enabled field can be tapped to enter another draft. Token-form handoff while the keyboard remains visible was not accepted as a separate journey. Small-screen and orientation checks were not repeated for S05.

The rendered [first-lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/) was checked for the lessons-to-reviews learning loop. The [official API authentication guidance](https://docs.api.wanikani.com/20170710/#authentication) specifies personal API tokens and HTTPS. The native flow keeps those token instructions and reuses the fixed approved token-management destination. No authenticated website session or browser sign-in was used.

Screenshots contain synthetic state only. Spoken VoiceOver, orientation, physical-device behavior and a broad-suite pass are not claimed. Offline/server/429 retry contracts are covered by the Core tests; manual cases are listed separately below rather than treated as a complete error matrix.
