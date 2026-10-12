# Current Review manual log — bounded partial

Operator: root via Computer Use, not XCUITest. App commit417d0190; strict binary
cd9c51979f81aa5412d219c51941082acee6d929cd36c26df6015ab3ee3503fa matches installed
and built app. iPhone17/iOS26.0.1/23A8464, portrait, owned67109 device. Separate
synthetic rateLimited namespace review-clock-ce1-manual-20261012-0007-01;
PID21557. UI_TESTING1/NETWORK_DENY_ALL1/run-ID independently filtered/verified.
No fixture reset, answers graded, accepted/pending review submissions or live
account actions. System text size initiallylarge (default), thenaccessibility-medium.

Screenshot paths below are relative to this packet. Each PNG was exported with
simctl after actual Computer Use observation/interaction; export is not itself
manual action. App AX subtree remained absent: visible controls were exercised
by coordinates, so no AX/VoiceOver pass follows. Website comparison references
for every entry: comparison.md and retained official illustration/observations
under review-queue-main-integration-2026-10-10. Fresh guide render remains open.

## REVIEW-030 — startup cooldown, Light/Default

October12 00:03 UTC. Launch the new strict namespace with ordinary authenticated
rateLimited flags, then inspect the actual Simulator through Computer Use.
Expected: account startup succeeds and only Review queue fails429 with cooldown.
Observed: Reviews is the initial selected tab; visible Unable to start reviews,
Rate limited. Retry available in1 seconds., disabled-looking Retry in1s.
This was actual rendered observation, not a manually triggered live queue or an
assertion that the early disabled button was tapped. Inline Computer Use capture
retained in the task; no durable export of that one-second frame was obtainable
before expiry. No time extension/re-arm to manufacture it. Singular-copy defect
recorded for a focused correction; no complete rate-limit-state acceptance.

## REVIEW-029 — eligible Retry to blank queue, Light/Default

00:03–00:04 UTC. Tap visible Retry at[377,779],200ms after the real deadline;
inspect screenshot. Expected: blank canonical queue, no grade/submission.
Observed: 部, Kanji Meaning,24questions left, empty meaning prompt, Submit.
Screenshot: simulator/REVIEW-029-00-retry-blank-24-light-default.png.
Result: bounded manual transitionPASS. Account/bootstrap freshness and marker
bytes are native-test facts, not inferred from the image. Touch dimensions and
spoken semantics unverified. Follow-up: current same-namespace relaunch/card return.

## REVIEW-026 — blank Submit, native editing and software Return, Light/Default

00:04–00:05 UTC. Tap Submit[382,1447],200ms; question staysblank/24. Tap editor
[298,716]; caret appears. Open actual Simulator I/O→Toggle Software Keyboard;
observe native keyboard and usable Submit above it. Screenshot:
simulator/REVIEW-026-01-keyboard-light-default.png.
Type unsent sample via Computer Use; it appears without grading. Hardware-input
delivery hides software keyboard. Cmd+A/BackSpace clears the sample; restore
software keyboard through the exposed menu. Tap software Return[620,1481],200ms.
Expected/observed: keyboard dismisses, empty prompt and24questions remain, no
feedback/advance. Screenshot:
simulator/REVIEW-026-02-blank-return-no-advance-light-default.png.
Result: bounded blank/edit/clear/ReturnPASS; meaningful-answer grading excluded
from this particular journey, not from product scope. Blurred tab-icon color
remains beneath the translucent keyboard; no hidden/hittable-tab or full layout
pass is asserted. Reading input, Done accessory and spoken VoiceOver unverified.

## REVIEW-027 — meaning input, Dark/Default

00:05–00:06 UTC. Change only owned Simulator appearance toDark using setup CLI,
then manually refocus answer. Inspect actual keyboard state; one menu toggle
hid it, so use Simulator Cmd+K and verify it is visible. Expected/observed:
larger-priority subject/question unchanged, blank prompt legible, Submit above
keyboard and24questions remain. Screenshot:
simulator/REVIEW-027-03-keyboard-dark-default.png.
Result: bounded visual inspectionPASS, not new pixel/contrast/VoiceOver proof.
No blank Submit/Return tap in this appearance is claimed. Historical accepted
b1 contrast measurements retain their original source/binary identity.

## REVIEW-027 — Dark/Accessibility Medium inspection and blocked tap

00:06–00:08 UTC. Change only owned device content size toaccessibility-medium,
then inspect Computer Use screenshot. Prompt, question label, remaining count
and Submit enlarge without visible clipping; keyboard remains belowSubmit.
Try blank Submit[382,1008],200ms. Actual result: Computer Use server error-10005
noWindowsAvailable, before an updated screen/AX result. No delivered gesture or
app defect established. Screenshot of unchanged inspected state:
simulator/REVIEW-027-04-dark-accessibility-medium-observation.png.
Result: observation only; manual activation blocked-verification. One exposed
I/O menu-focus/normal Escape check returned no updated screenshot; no services,
device reset or alternative input mechanism. Owner foreground/awake assistance
requested. Light/Accessibility Medium, return/relaunch, rotation and VoiceOver
still open; do not substitute this image for those interactions.

## Technical Analysis

Actual coordinate taps and keyboard delivery resumed after the native run and
proved the local eligible Retry and blank-input boundaries. The later provider
error prevents the remaining manual gates; native25PASS cannot replace them.
Preserve this namespace, current device appearance/text size and original failed
attempt. Resume from blank DA input, finish appearances/card return/relaunch and
fresh rendered official comparison before accepting this combined journey.
