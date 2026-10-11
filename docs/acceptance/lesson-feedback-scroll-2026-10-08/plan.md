# Lesson feedback scroll diagnosis and proposal

Status: diagnosis/proposal only. No source change, build, or manual candidate run; no acceptance ID is promoted. Root owns any optional-anchor change to shared scrolling.

## Technical Analysis

Problem: root reproduced heading clipping after keyboard submission on integrated `d6b384ef571a00e95f5c82610e3dea3e9f3d7640`, Dark/Accessibility Medium. This worker inspected these retained originals in root's `lesson-keyboard-diagnosis-2026-10-08/simulator` evidence directory:

- `LESSON-016-focused-no-software-keys-dark-axm.png`: full two-line quiz/progress heading, subject identity, input, and Submit are visible; caret/accessories appear without a software key grid.
- `LESSON-016-software-gun-unsubmitted-dark-axm.png`: software keys, draft, caret, Done accessory, and Submit are visible; the heading is already offscreen while the keyboard occupies the lower viewport. Root reports enabling software keys through Simulator I/O and entering the draft through visible keys.
- `LESSON-016-done-submitted-feedback-clipped-dark-axm.png`: no software key grid; only a punctuation fragment of the heading remains above the full identity/answer/Correct/reference/Continue card. There is blank space between the card and Tab Bar. This is the renamed feedback original, not audio `LESSON-013` evidence.

Confirmed source mechanism: the integrated Lesson feedback target/reveal/focus region matches this isolated source. `revealQuizFeedback` requests `lesson-quiz-actions`; that ID belongs to the feedback/reference/primary-action stack. `AppScreen` aligns every scroll request with `.top`, and its scroll content includes bottom padding. Feedback focus runs through the existing yielded task and guards. This establishes a forced alignment request, not the runtime order of keyboard dismissal, scroll clamping, layout, or accessibility scrolling.

Source hypothesis: forced top alignment and an inherited keyboard/input offset can leave the heading outside the viewport even when the settled screen has room for more context. Blanket heading scrolling is unsafe for longer feedback or smaller viewports because it could hide actions.

Proposed shared seam for root review: add an optional `UnitPoint?` anchor to `AppScreenScrollRequest`, defaulting to the existing `.top`; consume it in the existing proxy call. Keep the same feedback actions target, animation, one-way request identity, and accessibility focus. No shared or Lesson source was edited here. Existing callers must retain `.top` behavior.

Nil-anchor candidate: root's official-API review confirms it moves the minimum needed to wholly show the target. If feedback/actions are already visible, it can preserve the inherited offset and leave the heading clipped. It is not a heading-restoration guarantee; root must reject unchanged clipping rather than infer a pass.

Separate explicit-bottom candidate, manually unverified: root is considering `.bottom` for feedback actions, aligning the action block's bottom with the viewport bottom. The observed spare lower space suggests this could shift the content down and recover heading context while retaining Continue visibility. Default `.top` would stay unchanged for other callers. Long feedback may not fit with the heading, or even fit wholly itself, so this candidate cannot guarantee all content is simultaneously visible. Root owns seam/caller review and implementation. Do not add a speculative delay, text-size cutoff, duplicate heading, or second scroll controller.

## Root-owned acceptance

- Build/integrate only if root adopts the shared seam; use root's sole build/UI lane and isolated ordinary fixture. Preserve the failed originals above.
- Repeat the software-keyboard draft → keyboard Done submission at Dark/Accessibility Medium and default text size. After dismissal settles without rescue scrolling, verify full feedback, reference action where present, and Continue/Retry are visible and usable. When heading plus actions fit, require the full heading rather than a punctuation fragment and no unnecessary forced-top movement.
- Exercise long incorrect/retry and submission-retry feedback, plus compact landscape if available. Keep the full action region visible when it fits; otherwise verify its start and actions remain reachable by normal scrolling, with no clipped controls or false claim of simultaneous visibility.
- Check the existing feedback accessibility-focus target and reference-sheet return. Advancing must restore the existing editable-answer behavior, without duplicate submission or queue/account changes.
- Check ordinary input/recovery, picker success/cancel, and completion header scrolling retain their existing `.top` request behavior. Compare official feedback behavior where observable; do not infer a keyboard, audio, or whole-ID pass.

Worker verification: screenshot inspection, integrated-source comparison, source review, and `git diff --check` only. No tests for labels, build, Simulator control, Helium, jobs, network, or push. Candidate compilation, nil/bottom-anchor behavior, keyboard/layout timing, VoiceOver behavior, and all acceptance interactions remain unexecuted/unverified.

## Root candidate, still unverified

Root adopts nonoptional `UnitPoint` with default `.top`, not the proposed optional
seam: only an explicit `.bottom` candidate is needed. Three Lesson feedback paths
(reveal, rotation, text-size change) opt in; input/recovery, picker, completion,
Progress, Extra Study and the older binding path retain top alignment. UUID
identity, animation, focus, callbacks and timing are unchanged. Independent actual
diff review is CLEAR as an action-visibility candidate, not a heading repair.

[Apple's scrollTo documentation](https://developer.apple.com/documentation/swiftui/scrollviewproxy/scrollto(_:anchor:))
was read through its official Markdown endpoint. Nil requests minimum visibility
and may preserve inherited offset; bottom aligns the target's bottom with the
viewport. Neither API semantics nor source review proves actual keyboard/layout
timing or heading visibility. Manual results must retain failure if clipping
persists. No candidate build, automated run or manual pass exists yet.
