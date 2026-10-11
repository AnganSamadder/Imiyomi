# Community reply draft — bounded manual acceptance

Scope COMMUNITY-032 only: empty/whitespace validation, multiline draft Cancel/save,
same-namespace relaunch, Keep Draft, confirmed discard and durable cleared draft.
No Reply submission, live forum mutation or whole-ID acceptance is permitted.
Root uses the existing committed strict ca84b71d app; its Community/root sources
are unchanged from protected main2f6b3c7d. The only sibling product delta is the
Lesson picker Cancel callback; current tests/source provenance remain separate.

Acceptance checks were prepared before this run in the specialized Community
worktree's ignored `community-next-20261011.md` and are repeated here for durable
review. Root owns Simulator/Helium, worker owns no UI or expensive job.

1. Fixture communityLoaded → Fixture latest topic3 (1003),post1 → Reply. Empty
   and whitespace/newline-only drafts keep Reply disabled; invalid whitespace
   shows its explanation. Exercise actual keyboard focus, not text-only injection.
2. Replace with `Synthetic draft for local restoration only.\nSecond line.`,
   dismiss keyboard with Done, Cancel composer, reopen post1. Exact multiline
   text/destination persist. Do not tap enabled Reply.
3. Guarded terminate/relaunch same namespace and flags; manually return to same
   topic/post if required. Reopen and verify restored text/destination. Do not
   infer automatic navigation/composer restoration.
4. Discard Draft → Keep Draft retains the composer and text.
5. Discard Draft → confirmed Discard Draft clears and dismisses. Immediate reopen
   and second same-namespace relaunch show empty editor, disabled Reply.

Inspect distinct editor/validation/confirmation states in Light/Default,
Dark/Default, Light/Accessibility Medium and Dark/Accessibility Medium where
reachable. Record any missing combinations, keyboard/scroll/accessibility,
VoiceOver and orientation limitations without filling them with static passes.
Website pre-attempt in read-only incognito Helium at approximately08:23UTC
reached the official Welcome topic URL/title, but body was gray/chrome-only.
Fresh hierarchy/composer comparison is not yet observed; do not enter a live
composer to manufacture its states.

Namespace `community-reply-draft-manual-20261011-0823`, initial PID78187; all
actual argv/three deny-all admission guards checked independently before input.
Owned iPhone17/iOS26.0.1/23A8464 portrait/67109 Simulator. No reset, credentials,
production dependency access, host security change or owner account mutation.

## Technical Analysis

Current bounded results:20 native originals00–19 and exact manual log. Actual
software whitespace validation, native multiline edits, popup-preserve dismissal,
same-namespace topic/draft restoration, confirmed local discard/durable clear,
and exposed secondary Cancel/save/reopen were observed. Empty/populated/dialog
families inspected at all four appearance/text combinations; not every complete
journey repeated in all combinations. No Reply submission or new product code.
Post-walkthrough public Helium topic body rendered and was compared; exact
composer, footer pixels, compact layout, Done/toolbar taps, scroll and spoken
VoiceOver/orientation remain unverified. See [manual-test-log.md](manual-test-log.md)
and [comparison.md](comparison.md). Whole COMMUNITY-032 remains partial.

Problem: native draft support exists, but current interaction/restoration and
appearance evidence remain incomplete. Solution: manually exercise one no-submit
fixture journey with a retained namespace; fix any demonstrated mismatch before
claiming scoped acceptance. No new product source or test result is claimed here.
