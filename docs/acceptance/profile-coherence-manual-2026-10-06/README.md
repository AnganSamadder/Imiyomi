# Profile coherence — manual evidence, October 6, 2026

High-workload Today/Reviews retained one accepted item across refresh and relaunch (200 → 199). Default offline startup remained safely read-only. Default failed submission retained an uncertain review and count 12; an explicitly selected **local non-acceptance contract variant** then allowed one retry, count 11, and relaunch without another decrement. These are bounded manual results, not full parity or whole-persona verification.

## Provenance and safety

- Installed product commit: `ac9b7aa80d6ac2fae99638732ed0145ad03e8056`.
- Installed `WaniKani.debug.dylib` SHA256 independently matched supplied build: `979da73060cecb3e0a277f7e1363983e7d9b50cdf10a73ed713cfb15d5c18647`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 (23A8464), portrait. No other device, namespace, retained roof draft, or account was changed.
- Every launch used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario PROFILE -UIPreferredContentSizeCategoryName SIZE`. No single-radical probe or reset selector.
- Before interaction after every launch, `ps` verified actual process arguments and an allowlisted environment: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact `WANIKANI_UI_TEST_RUN_ID`. No full environment was retained.
- Namespaces use `profile-coherence-PROFILE-manual-20261006`. Default size is `UICTContentSizeCategoryL`; AXM is `UICTContentSizeCategoryAccessibilityM`.
- Manual interaction used Computer Use AX controls, typing and keyboard toggling, plus dedicated Simulator taps/swipes. `simctl` installed/launched/captured the app; it did not automate the test interactions. No XCUITest was run by this QA slice.
- No live review/lesson/community/settings mutation, credential entry, owner-page interaction or owner-page screenshot occurred during this slice. All stored screenshots are fixture-only. Public browser observations contained no account fields; existing private tabs were left untouched.

| PID | Profile / selector | Appearance / size | Verified boundary |
| --- | --- | --- | --- |
| 36220 | highWorkload | Light / Default | Fresh account; guards verified before Today |
| 36690 | highWorkload | Light / Default | Relaunch after one acceptance |
| 36857 | offline | Dark / Default | Fresh sync failure and cached read-only view |
| 37896 | submissionFailsOnce | Dark / AXM | Fresh question; initial Today 12 |
| 38437 | submissionFailsOnce | Dark / AXM | Default unknown-state relaunch |
| 38797 | submissionFailsOnce + `-FixtureReviewReconciliationNotAccepted` | Dark / AXM | Same retained namespace; selector changed around 16:33 UTC only after preserving default-unknown evidence |
| 39036 | Same explicit selector | Dark / AXM | Successful-retry relaunch; guards verified again |

The last process remained running on Today 11 when the exclusive lane was released at approximately 16:35 UTC. Next review was 屋 Meaning, 22 questions left, unanswered. Root may subsequently use the device.

## Website observation and comparison

Official URL: <https://knowledge.wanikani.com/widgets/reviews/>. Rendered in Helium Incognito through Computer Use before native testing at approximately 16:24 UTC, again at 16:32 UTC, and finally at approximately 16:34:45 UTC. No authentication prerequisite; public knowledge article. The selected page remained the public guide.

Observed structure: white article with Reviews heading and widget illustration, explanatory paragraph, Priority Reviews heading, customization link, side-by-side illustrated widget/settings panel, then explanatory text. The illustration shows a Reviews total of 15, a flame/Apprentice count of 8, and a Start Reviews button. The settings illustration shows Priority Reviews Hide/Show, five named themes, and Add Widget. These are illustrations, not controls exercised against an account. The article distinguishes total due items from the Apprentice subset.

Sequential comparison against native Today: its Reviews card also counts due **items**, while the active session separately labels remaining **questions**. The twelve-item fixture shows 12 Today versus 24 initial questions; two correct halves for 部 and one confirmed acceptance reduce Today only once. Native uses a tappable summary card and bottom Reviews tab rather than the article's illustrated Start Reviews button. Native Apprentice availability appears in forecast cards, not beside the main Reviews number; the placement difference remains a broader hierarchy/priority audit question, not silently accepted parity. Forecasts preserve future arrivals independently from current due counts.

The guide does not demonstrate live review feedback, uncertain submissions, retry authority, restoration, offline synchronization, or an actual responsive authenticated session. Those website comparisons remain unverified. No live session was started. Durable website export was unavailable through the documented native Computer Use screenshot API; inline screenshots were examined and this URL/time/structure record preserves the observation. No alternate browser capture or private screenshot was attempted.

## Manual state log

All times below are UTC on 2026-10-06. All rows inherit the exact commit/device/guard metadata above and the public-guide comparison limitation. Screenshot paths are relative to this directory. Each row is a bounded state, not an inventory-wide verdict.

| IDs / time / profile | Manual steps and expected result | Observed result / evidence / follow-up |
| --- | --- | --- |
| TODAY-003/004, REVIEW-001/002, AUTH-013; 16:26; highWorkload Light/Default | Launch fresh guarded account; inspect Today and current work. Expect 200 reviews. | Today 200; Reviews action has accessible value “200 available” and start-session hint. [Initial Today](TODAY-003-highWorkload-initial-light-default.png), 16:26:23. Passed count state; the eventual entry used the bottom Reviews tab, not this card, so card-tap behavior is not newly proven. |
| TODAY-007; 16:26; same | Swipe upward from lower Today to forecast. Expect 200 now, separate 40 future arrivals, 240 cumulative. | Readable Next 24 Hours and Next 5 Days; 200 Apprentice available, 40 new/40 Apprentice, 240 total at displayed 12:00 PM. [Forecast](TODAY-007-highWorkload-forecast-light-default.png), 16:26:42. The +1-hour relation comes from the committed fixture contract; screen shows its fixed clock label, not real current time. |
| REVIEW-001/002/023, TODAY-003/007; 16:26–16:27; same | Tap Reviews tab; enter `Fixture 1000`; Submit; Next once; return Today; Refresh. Expect one accepted assignment and next distinct subject. | Radical 1000, 200 questions; correct answer reduced questions to 199; Next showed 1001. Today 199, future40 unchanged, 239 total. AX labels distinguish Radical Meaning, answer field, Submit, Next. Only identities1000/1001 exercised; all200 uniqueness is automated-contract evidence, not manual proof. Numeric radicals are synthetic, not official subject content. |
| REVIEW-020/021/025, TODAY-003; 16:27; same | Terminate/relaunch same namespace; verify guards; inspect Today then tap Reviews. Expect no additional decrement/reseed. | Today199; Reviews1001/199 questions, blank answer. [Relaunch](REVIEW-021-highWorkload-relaunch-199-light-default.png), 16:27:49. Visible count/restoration passed; screenshot alone does not prove transport-level idempotency. |
| AUTH-007/008; 16:28; offline Dark/Default | Fresh launch; expect observable offline boundary. Tap Retry Sync once. | Actual startup was Sync Failed before Today, with connection/retry message, cached option and Sign Out. Retry stayed at same error. [Sync error](AUTH-008-offline-sync-error-dark-default.png), 16:28:27. Parent source inspection confirmed permanent bootstrap offline; planned Review queue retry was unreachable. |
| AUTH-008; 16:29; same | Tap Continue with Cached Data; inspect and swipe through subject list without mutation. | Explicit Read-only offline snapshot, retry action, freshness, level4/18subjects/26assignments, static subject rows. No study tabs or Review entry offered. [Cached view](AUTH-008-offline-cached-readonly-dark-default.png), 16:29:28. Scrolling worked. Offline12→11 is **blocked-verification**: needs an orthogonal recoverable active-account queue-failure fixture, not relaxation of cached authority. |
| REVIEW-001/002, TODAY-003, AUTH-013; 16:29–16:30; submissionFailsOnce Dark/AXM | Fresh launch opens Reviews; tap Today then Reviews tab; enter `part`; show software keyboard with Cmd+K. Expect Today12 and 24 questions. | Counts matched. AX field value `part`; subject 部, Kanji Meaning. Submit remained visible above keyboard. [Keyboard](REVIEW-001-submissionFail-keyboard-dark-axm.png), 16:30:31. Attempted Today card AX click returned stale-element error, recovered using observed Reviews tab; no card-tap credit. |
| REVIEW-022/023, TODAY-003; 16:30–16:31; same | Submit meaning; Next; enter `bu` (UI produced `ブ`); Submit; Next. Expect retained completed answers on failure and no due-count decrement. | Question counts24→23→22; Next produced status-needs-confirmation, disabled Wrap Up, preserved answers/timestamp explanation and Check Status. [Uncertain submission](REVIEW-022-submission-uncertain-dark-axm.png), 16:31:07. Today+Refresh retained12, forecasts15/17/20. No retry was exposed while uncertain. |
| REVIEW-020/021/022, TODAY-003; 16:31–16:32; same default | Reopen Reviews; Check Status once; terminate/relaunch same args/namespace; reverify guards; inspect Reviews and Today. | Status explicitly “The local fixture intentionally leaves the review status unknown.” Pending 部 Reading restored; Today12. [Unknown relaunch](REVIEW-021-submission-unknown-relaunch-dark-axm.png), 16:32:07; [Today12](TODAY-003-submission-pending-relaunch-12-dark-axm.png), 16:32:32. Full warning/Check Status fit AXM. Today Refresh below fold was reached by upward swipe; no truncation observed. Default profile is not automatically recoverable. |
| REVIEW-024; 16:33; explicit non-acceptance variant | Preserve default evidence; relaunch same namespace adding only `-FixtureReviewReconciliationNotAccepted`; verify args/guards; Check Status once. | Retained pending review changed to Review ready to save, confirmed local non-acceptance text and Retry Submission. [Confirmed not accepted](REVIEW-024-explicit-notaccepted-retry-dark-axm.png), 16:33:36. This is changed synthetic status authority, not proof of live reconciliation. |
| REVIEW-023/024/025, TODAY-003/007; 16:33–16:34; same variant | Retry Submission once; Today; Refresh. Expect one acceptance, future groups unchanged. | Next subject 屋 Meaning/22 questions; Today11, Apprentice3; future3/2/3 with cumulative14/16/19. Refresh did not decrement twice. No second answer submitted. |
| REVIEW-020/021/025, TODAY-003; 16:34; same variant | Terminate/relaunch; verify guards; inspect Reviews then Today. | 屋 Meaning/22 questions, no pending-retry UI; Today11. [Retry relaunch](REVIEW-021-explicit-notaccepted-relaunch-11-dark-axm.png), 16:34:42. Passed visible restoration/count boundary; complete duplicate-write proof remains contract-test scope. |

## Appearance, accessibility and remaining gaps

Light/Default high workload, Dark/Default offline, and Dark/Accessibility Medium submission states were inspected as listed. Text wrapped, labels remained readable, keyboard Submit stayed reachable, and large Today could scroll to Refresh. These are representative checks, not a full appearance/state cross-product. Contrast was visually inspected, not measured. Portrait iPhone17 only; other devices/orientations remain unverified.

AX exposed useful count values, field values, error text, retry button labels, and Wrap Up disabled state. No spoken VoiceOver was observed. Prior inspection of Simulator I/O/Features menus in the adjacent manual packet found no usable VoiceOver control; no host accessibility configuration was changed. Reading an AX tree is not a VoiceOver pass.

No broad ID is promoted. TODAY-003/004/007, REVIEW-001/002/020/021/022/023/024/025, AUTH-007/008/013 remain partial at inventory level. Important blocked queue: live mutation-dependent session comparison intentionally not performed; genuinely unknown default submission cannot be retried; offline profile cannot reach authenticated queue recovery; other appearance/device/VoiceOver coverage still missing. No exclusions requested or approved.

Root separately reported highWorkload Lessons repeated-subject and Progress/SRS inconsistencies in installed ac9. This QA did not inspect or repair those surfaces. The bounded Today/Reviews result cannot certify the whole persona. All 200 reviews were not completed.

## Technical Analysis

Only evidence files changed. Product ac9's shared account state visibly removes one due assignment after confirmed acceptance and preserves future forecasts across refresh/relaunch. The two planned failure journeys needed qualification: offline is a permanent authentication failure with safe cached access; a connection-lost submission remains ambiguous until an explicitly selected fixture contract establishes non-acceptance. Neither boundary was bypassed.

Root supplied a successful committed Debug build and reported compatibility verification of eight methods/ten executions. This agent ran no new unit/integration/XCUITest/build jobs; those claims are attributed to root, not counted as manual evidence. Root's separate contracts packet owns exact automated results. This packet was checked by opening all eleven durable fixture PNGs, inspecting their contents, checking file hashes and reviewing the evidence-only Git diff. No product code, shared inventory/index, project or guardrail worktree was edited. No branch reset and nothing pushed.
