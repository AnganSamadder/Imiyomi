# COMMUNITY-032 manual reply-draft log

2026-10-11 UTC; current app source `ca84b71ddd409d976787356a3823e8ad297f5327`.
Strict committed installed Debug dylib SHA-256
`2c08677d103a9501342220475b612736c9e84d68dc487e50e1636ee7eb54297a`.
Owned iPhone17/iOS26.0.1/23A8464 portrait,
Simulator67109B9F-D2FE-42FD-83E0-92AAE86306DD.
Default text is large; larger text is accessibility-medium.

Ordinary fixture `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded`, namespace
`community-reply-draft-manual-20261011-0823`.
Actual PIDs78187→81275→81757; every input, appearance change and termination
followed a separate completed check of actual argv and the three guards:
UI_TESTING=1, NETWORK_DENY_ALL=1, exact run ID. No token, production dependency,
credential/private capture, account write or external native handoff. All older
namespaces remain intact. No Reply submission, Like, Bookmark or edit action.

Git product diff between this built source and protected main2f6b3c7d lists only
LessonSessionView.swift and project.yml. Community, root runtime/container and
core source blobs are unchanged. The existing committed build is reused, not
rebuilt or relabeled as a new main build. Main-based evidence tree holds only
this packet. No new automated run or whole-ID acceptance.

## Controls and input provenance

Initial Community list → actual Fixture latest topic3 (1003,not closed) → post1
Reply (`community-post-reply-1`). This is not topic9001 with reply disabled.
Empty Reply is visibly disabled. Actual software keyboard Space and Return
entered whitespace/newline; error text appeared in AX and Reply stayed disabled.
It was outside the captured visible scroll viewport; no error-visibility pass.

For the first valid draft, Computer Use setValue replaced editor text, but the
error/disabled appearance remained. Actual software Space then Delete produced
the expected enabled Reply, removed error, and exact multiline value:

```text
Synthetic draft for local restoration only.
Second line.
```

This distinction is retained rather than treating text injection alone as
keyboard/binding proof. Later Computer Use typeText supplied the same text through
the native input path; software keys disappeared afterward. That is a keys-absent
observation, not a successful Done tap or software-keyboard typing claim.

Visible toolbar Cancel/Reply and keyboard Done were absent from this provider's
AX tree. One observed-coordinate Done click failed before input with
`noWindowsAvailable`. One outer-margin drag outside the editor also failed before
input. No repeated bypass or host/device security change. Source assessment found
the validation/guidance retained in an outer ScrollView, so unavailable scrolling
is a reachability limitation, not evidence of an unrecoverable layout defect.

The native editor's actually exposed secondary action `Cancel` successfully
closed the composer. This supports an accessible cancellation path, not direct
toolbar tapping or proof of its exact callback identity. With a populated draft,
Cancel returned to topic3; post1 Reply reopened exact text and destination.

## State-by-state evidence

All files in `simulator/`; capture mtime converted EDT→UTC. Website reference for
each state: [comparison.md](comparison.md). No current official composer state
was manufactured. Accessibility observations are AX semantics only, not spoken
VoiceOver. Follow-up is this packet's evidence commit; no product fix was needed.

| ID / UTC | Manual steps and controls | Expected / observed | Screenshot | Result / remaining limit |
| --- | --- | --- | --- | --- |
| COMMUNITY-032 / 08:25:23 | Community list→topic3→post1 Reply | Empty editor, destination, disabled Reply, actual software keys | COMMUNITY-032-00-empty-keyboard-light-default.png | Scoped empty/focus pass |
| COMMUNITY-032 / 08:26:15 | Actual software Space→Return | Whitespace invalid; Reply disabled; explanation in AX | COMMUNITY-032-01-whitespace-keyboard-light-default.png | Semantic validation pass; visible message/scroll unverified |
| COMMUNITY-032 / 08:27:40 | setValue exact multiline→software Space→Delete | Error clears; Reply enables; exact multiline text | COMMUNITY-032-02-valid-keyboard-light-default.png | Scoped editing pass; Reply untouched |
| COMMUNITY-032 / 08:28:10 | Owned Dark appearance | Same populated editor and enabled Reply | COMMUNITY-032-03-valid-keyboard-dark-default.png | Editor/control visual observation; guidance partly outside viewport |
| COMMUNITY-032 / 08:28:36 | Owned text accessibility-medium | Same draft wraps legibly in dark editor | COMMUNITY-032-04-valid-keyboard-dark-axm.png | Text inspected; destination first line/guidance viewport limit |
| COMMUNITY-032 / 08:28:56 | Owned Light appearance | Same draft and Discard reachable | COMMUNITY-032-05-valid-keyboard-light-axm.png | Text inspected; no complete scrolling pass |
| COMMUNITY-032 / 08:29:31 | Actual Discard Draft button | Native confirmation; no deletion yet; warning omits its final “and must be reconciled” clause | COMMUNITY-032-06-discard-confirm-light-axm.png | Scoped presentation pass; incomplete larger-text warning is a visual gap |
| COMMUNITY-032 / 08:30:04 | Owned Dark appearance | Destructive action readable; warning omits its final “and must be reconciled” clause | COMMUNITY-032-07-discard-confirm-dark-axm.png | Incomplete larger-text warning is a visual gap |
| COMMUNITY-032 / 08:30:14 | Owned default text | Warning/action remain readable | COMMUNITY-032-08-discard-confirm-dark-default.png | Dialog visual observation |
| COMMUNITY-032 / 08:30:35 | Owned Light appearance | Warning/action readable at default | COMMUNITY-032-09-discard-confirm-light-default.png | Dialog visual observation |
| COMMUNITY-032 / 08:30:49 | Click exposed PopoverDismissRegion | Popup closes, exact draft retained | COMMUNITY-032-10-popup-dismiss-keeps-draft-light-default.png | Preserve-draft dismissal pass; no visible Keep Draft button |
| COMMUNITY-032 / 08:31:24 | Guarded terminate78187→sameNS relaunch81275→restored topic3→post1 Reply | Topic restored automatically; composer requires explicit Reply; exact draft returns | COMMUNITY-032-11-relaunch-restored-keyboard-light-default.png | Scoped interruption/restoration pass |
| COMMUNITY-032 / 08:32:08 | Discard Draft→actual confirmed Discard Draft→topic3→Reply | Composer closes; reopen empty, Reply disabled | COMMUNITY-032-12-discard-reopened-empty-light-default.png | Only synthetic local draft removed; no post submission |
| COMMUNITY-032 / 08:32:51 | Guarded terminate81275→sameNS relaunch81757→restored topic3→Reply | Still empty with disabled Reply | COMMUNITY-032-13-relaunch-empty-keyboard-light-default.png | Durable clear pass; no account/session reset |
| COMMUNITY-032 / 08:33:05 | Owned Dark appearance | Empty editor and disabled Reply remain | COMMUNITY-032-14-relaunch-empty-keyboard-dark-default.png | Scoped empty visual observation |
| COMMUNITY-032 / 08:33:17 | Owned accessibility-medium | Destination/editor/disabled Reply readable | COMMUNITY-032-15-relaunch-empty-keyboard-dark-axm.png | Guidance partly beyond viewport; scrolling unverified |
| COMMUNITY-032 / 08:33:27 | Owned Light appearance | Same empty larger-text state | COMMUNITY-032-16-relaunch-empty-keyboard-light-axm.png | Scoped empty visual observation |
| COMMUNITY-032 / 08:34:22 | Editor exposed secondary Cancel | Empty composer closes to same topic3 | COMMUNITY-032-17-secondary-cancel-empty-returns-topic-light-axm.png | Accessible cancellation pass; not toolbar tap |
| COMMUNITY-032 / 08:34:52 | Reply→native typeText exact multiline | Populated editor, enabled Reply; keys absent; full guidance visible | COMMUNITY-032-18-typed-valid-keys-absent-light-axm.png | Native input pass; not Done or software typing pass |
| COMMUNITY-032 / 08:35:56 | Editor secondary Cancel→topic3→post1 Reply | Exact text/destination restored | COMMUNITY-032-19-secondary-cancel-reopened-valid-light-axm.png | Scoped Cancel/save/reopen pass; final synthetic draft retained |

## Scope verdict and blocked queue

Whole COMMUNITY-032 remains partial. Empty/populated/confirmation families have
four appearance/text-size observations, not four complete journey executions.
Whitespace validation, popup dismissal, interruption and confirmed deletion were
actually exercised at Light/Default; secondary Cancel/save at Light/Accessibility
Medium. Unseen combinations are not promoted. The final saved draft is retained
after its explicit re-creation; earlier durable-clear evidence remains timestamped.

Still unverified: actual Done and toolbar Cancel taps, dedicated Keep Draft label
in this OS presentation, outer scroll/reachability while keyboard is up, spoken
VoiceOver, orientation/device contract, all composer error/mutation-result states,
topic/edit composers and authenticated official composer comparison. The native
confirmation warning also loses its final clause in both larger-text captures;
default-size captures retain it. This is an observed visual gap, not a pass.
The native popover's exposed dismissal preserves draft; it is not mislabeled a Keep Draft
button. No official forum composer, setting or owner state was touched.

## Technical Analysis

Problem: source support did not establish current draft validation, cancellation,
interruption or discard behavior. Solution: manually exercised those safely
reachable boundaries, retained actual input/appearance details and kept provider/
official-state limits separate. No product change, new test or parity promotion.
