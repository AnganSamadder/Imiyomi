# Lesson completion header restoration

Status: source implementation only; build and manual verification unexecuted. No acceptance ID is promoted.

## Technical Analysis

Problem: root reported a clipped Lessons header after ordinary five-subject completion on `c82da4a8`, Dark/Accessibility Medium. The completion card and Return action remained visible and worked. Root retained `docs/acceptance/lesson-normal-completion-return-2026-10-08/simulator/LESSON-023-complete-return-dark-axm-header-clipped.png` at 04:14:02 UTC; this worker did not inspect or recapture the original.

Source hypothesis: the quiz state hides the header and scrolls to input/actions. Completion reveals the header without requesting its anchor. The existing state observer matches root `c82da4a8`; actual scroll/layout timing is not established by this source comparison.

Solution: in the existing state-change observer, issue a fresh `AppScreenScrollRequest` for the existing header anchor only when the new state is `.complete`. No new observer, task, delay, focus write, or scroll infrastructure is added. This is a separate commit after the picker-start repair `a97b98e7`.

Safety facts: other destination states issue no new request from this branch. Existing focus policy, picker intent/generation clearing, replay-position callback, completion Return callback/identifiers/hints, and root navigation are unchanged. No queue, account, persistence, ViewModel, or AppScreen changes.

## Root-owned verification

- Integrate and compile after the current normal-completion Return evidence boundary, using root's sole build/UI lane and isolated ordinary fixture.
- Repeat ordinary five-subject completion at Dark/Accessibility Medium with the prior quiz input/action scroll position. After completion settles without a rescue scroll, verify the full Lessons header, completion card, and reachable Return action; retain a new original alongside the failed baseline.
- Tap Return to Today and verify the existing action still works without starting another lesson. Check Light/default completion as a nearby layout case and replay completion when available, preserving its exact Return identifier/hint and progress behavior.
- Keep picker same-subject success/cancellation observations and keyboard claims separate. Compare official behavior where observable.

Worker checks: source/staged diff review and whitespace checks only. No tests, build, install, Simulator, Helium, network, or push. Header-anchor availability during the state/layout update, animation settling, VoiceOver behavior, and rendered completion layout remain unverified. A failed manual reproduction requires another diagnosis, not a speculative fixed delay.
