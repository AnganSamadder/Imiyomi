# Normal Lesson completion return

Unexecuted candidate prepared from isolated `146a62a74dad53ff5912de845cb2906da2cceaf9`. The completion region was compared with root's `5ed7d9b9` and is text-identical before this change. Earlier trace source and evidence commits are preserved, not part of this completion diff.

Root reported completing exactly one synthetic Barb lesson on `5ed7d9b9`, reaching normal completion with no Return to Today action. Root retained `docs/acceptance/first-lessons-initial-behavior-2026-10-08/simulator/LESSON-023-one-local-completion-light-default.png` in its critical tree. This worker did not execute that journey or inspect/copy the capture. The current CUA Tab Bar activation limitation is a separate finding.

## Change and safety

Only the Lesson `.complete` region changes. When the existing callback is supplied, normal completion now exposes the native `AppPrimaryButton` titled Return to Today with ID `lesson-complete-return-to-today` and hint `Returns to Today without starting another lesson.` Replay keeps the exact existing ID `lesson-replay-return-to-today` and hint `Returns to Today without changing WaniKani progress.` A nil callback still produces no action.

Two safety facts need confirmation: activation invokes only the supplied navigation callback, without loading/starting another queue or changing account progress; replay behavior and its accessibility contract remain intact. Root's ordinary callback on `5ed7d9b9` calls `navigate(to: .dashboard)`, which selects the primary tab and clears subject navigation. No root callback, factory, shared button, ViewModel, persistence or account code changes here.

## Root acceptance plan

Root owns integration, build, Simulator and Helium. Record the integrated committed product/hash and actual guarded synthetic fixture process in a new isolated namespace. Keep all earlier failed namespaces and captures.

1. Reach ordinary study/quiz through native controls and complete the intended local synthetic lesson. Capture normal completion before another action. Confirm the completion title/body and full enabled Return to Today control are visible and distinct.
2. Activate `lesson-complete-return-to-today` through its native control, without using the Tab Bar. Confirm Today is selected and no new lesson begins. Verify the one accepted lesson remains one through the root's existing account projections; returning must not accept or restart another lesson.
3. Check the replay-completion neighbor separately. Confirm its old identifier/hint and return behavior remain unchanged, with no progress mutation. Sample Light/Dark and larger text for the completion action as root's lease allows. Spoken VoiceOver remains its own verification requirement.
4. Compare an official completion/return interaction only where safely observable. Do not use an owner's live quiz or claim a website match from unavailable content.

Worker verification is source/callback comparison and `git diff --check` only. No static-label test, compiler, build, automated test, Simulator, browser, network, project change or push ran. The action's compiled/rendered behavior, actual navigation, account preservation, appearance/accessibility and official comparison remain unverified. No inventory verdict is promoted.

## Technical Analysis

Problem: normal completion excluded the already-supplied Return to Today callback because the button was gated on content replay.

Solution prepared: allow both completion modes to expose that existing native action while retaining replay's exact accessibility contract. Root must integrate and execute the planned return before this slice can be accepted.
