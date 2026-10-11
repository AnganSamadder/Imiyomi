# Lesson picker successful-start header restoration

Status: source implementation only; not built, installed, or manually verified. No acceptance ID is promoted.

## Technical Analysis

Problem: root reported a settled cropped study hero after selecting the same first subject and pressing “Batch, Please” on `c82da4a8` (Light/Barb and Dark/Big). Earlier evidence is `docs/acceptance/first-lessons-initial-behavior-2026-10-08/simulator/LESSON-002-selected-batch-light-default.png`. This worker did not inspect or recapture those images.

Source hypothesis: the existing study scroll reset observes subject-ID changes. A successful picker batch retaining the first subject does not trigger that observer. The picker success/dismissal callbacks and focus-intent guards match root `c82da4a8`.

Solution: request the existing header anchor after `resolvePickerDismissal` accepts the successful picker intent, before the unchanged accessibility-focus call. This uses a fresh existing scroll command even when the subject ID is unchanged; it adds no task, delay, focus write, or layout infrastructure.

Safety facts: picker cancellation records no successful intent and cannot issue this new request. Existing presentation-generation, studying-state, and current-subject guards remain unchanged, including their clearing behavior. No queue-start, ViewModel, persistence, account, callback, AppScreen, or root-navigation code changes.

## Root-owned verification

- Compile/integrate only after the current normal-completion Return evidence checkpoint, using root's sole build/UI lane and isolated ordinary fixture.
- Deliberately scroll study content, open the picker, choose a batch starting with that same subject, and press “Batch, Please.” After dismissal settles without a rescue scroll, verify the full hero at the top: Light/Barb and Dark/Big.
- From deliberately scrolled study content, open then cancel the picker; verify the previous position remains. Repeat cancel/open/start to check that an earlier presentation cannot supply a stale successful intent.
- Check a different-first-subject successful batch and accessibility focus after dismissal. Preserve the existing focus target; record actual observations, not source inference.
- Compare official behavior where observable. Keep broader Lesson and keyboard acceptance claims separate.

Separate, unimplemented boundary: root reported normal completion inheriting quiz scroll offset on `c82da4a8` in Dark/Accessibility Medium, with the completion card and Return button still visible. The state-change observer currently issues no header-scroll request on `.complete`, while that state reveals the header. Proposed separate repair: request the existing header anchor on entry to `.complete` in that observer, then independently verify completion layout and Return behavior. This picker patch does not address or prove that repair.

Worker checks: source diff review and `git diff --check` only. No tests, build, Simulator, UI, network, or push performed. Runtime scroll timing, settled layout, cancellation position, and VoiceOver behavior remain unverified.
