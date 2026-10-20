# Review subject definitions

Related review tiles open the native vocabulary, kanji and radical definition
pages. Recursive pages omit Previous/Next. Back and edge-swipe return to the
same review, retaining its prompt, answer, feedback, counts, Undo, scroll
position and note/synonym drafts. Subject glyphs remain white in dark appearance.

This delivery starts from wanikani-mobile main `4db1f0f` and replaces the
misplaced wanikani-app PR #4. Historical source supplied requirements and
reference evidence; no Android or CI changes were imported. Retained references
are offline in the correct project's ignored ops area.

Per-subject save ownership serializes recursive editors and merges only edited
fields with fresh material. Visible drafts stay separate from the exact frozen
attempt shown by recovery controls. Retry captures that displayed attempt;
account revocation still blocks further effects. Canceled enrichment can retry
after navigation. Related vocabulary readings remain in accessibility labels.

## Focused verification

- The accepted baseline failed both note assertions in
  `staleRecursivePagePreservesNotesSavedByAnotherPage()`: an older page replaced
  newly saved meaning and reading notes.
- A held-save baseline also reproduced a revoked-account postflight regression:
  recovery preflight replaced an exact unpersisted ambiguous attempt with a
  corrupt-ledger state. The fix retains that exact uncertainty and blocks
  further effects. A ledger invalidated before any call still makes no writer
  or reconciler call.
- `combined-unit03`, through material/state candidate `289bbea`, passed 277
  focused methods with zero failures/skips through the complete runtime safety
  wrapper. This covers editor/concurrency/enrichment, fixture isolation, reading
  and subject-browser neighbors. Later changes are presentation and UI tests;
  the exercised material/persistence behavior is unchanged.
- `subject-final-ui02` on integration candidate `96628b3` (definition source
  `2349dd7`, final production layout `f76c078`) passed all five selected UI cases
  in 499.046 seconds, zero failures/skips, through the complete `Scripts/test.sh`
  wrapper with no runtime warnings. The run includes normal-light and dark
  accessibility XXXL unfiltered audits, offline Retry with exact drafts and
  fresh-page persisted readback, and light/dark recursive navigation with
  edge-swipe, scroll, feedback, counts and Undo. This combines the current
  Review 10 and header/refresh candidates; later documentation does not change
  the tested app or test code.
- Canonical `make -C apps/ios generate`, Swift parsing, changed-line SwiftLint
  across 19 changed Swift files and full-base diff checks pass.
- Independent reviews covered correctness, shared save ownership and recovery,
  test quality, native Form rows, pinned recovery actions and locked drafts.
  Confirmed findings were fixed and rechecked. Final review of rendered payload
  targeting found a missing check after the last allowed drag; the eight-drag
  limit and failure are retained with that check corrected.

Focused suites include `ReviewStudyMaterialEditorTests`,
`ReviewStudyMaterialConcurrencyTests`, `SubjectEnrichmentNavigationTests`,
`ReviewDefinitionFixtureIsolationTests` and relevant subject-browser/reading
neighbors. UI cases run through `Scripts/test.sh`, using isolated synthetic
storage, matching fixture run IDs, local study-material/enrichment providers,
and denied external transport. XCTest success alone is insufficient.

The standard full target has inherited compilation failures in unrelated
historical account tests. Bounded validation uses a local generated target with
the same app/core sources and selected tests. Focused execution depends on
wrapper prerequisite [PR #194](https://github.com/AnganSamadder/wanikani-mobile/pull/194).
An unchanged static safety test still has a stale validator-name assertion;
the complete runtime safety wrapper passes for the cited accepted runs.
Actions remain disabled. No hosted-check or phone-installation claim is made.

## Clipping regression and recovery layout

The retained audit checks sufficient descriptions, clipped text and traits; its
handler returns false so issues fail the test. Public issue exports initially
supplied no element or associated NSError. The old pre-audit screenshot showed
already-adaptive saved-payload rows, so replacing horizontal summaries alone
would not explain those failures.

A normal-size reproduction identified a concrete disabled synonym UITextField
with its unfinished input in a 299.3-by-26-point frame. Locked input now displays
as a wrapping read-only row. Locked notes likewise use wrapping text rather
than a disabled fixed-height editor; their raw strings remain in the parent
editor's draft. Retry restores the original editable fields and handlers.

The saved status is split into native Form rows, while recovery actions stay
visible in a bottom inset. Meaning Note's native section-header omission probe
reduced two nil-element clipping reports to one. Retaining that heading as a
wrapping body row preserved the improvement. Applying the same body-row layout
to the remaining headings/instruction removed the last report. All visible text
and heading traits remain. The ordinary detail card keeps its grouped layout;
rate-limited recovery actions retain their periodic deadline updates.

Screenshot review also caught a test issue: XCTest reported a payload row as
hittable while it was covered by the pinned actions. The audit preparation now
uses real scrolling and frame checks to put the complete saved meaning payload
between the navigation bar and recovery controls. No issue is filtered, and no
loading, retry, draft or navigation assertion was removed.

These are the final run's actual pre-audit captures. At normal size the meaning
and reading rows are visible; at accessibility XXXL the complete meaning note
wraps above the pinned controls. Further rows remain reachable by scrolling.

![Saved payload and recovery controls, normal light](recovery-payload-light.png)

![Complete saved meaning payload and recovery controls, dark accessibility XXXL](recovery-payload-dark-large.png)

## Manual/reference checks and limits

The public WaniKani subject pages and
[review buttons guide](https://knowledge.wanikani.com/wanikani/review-buttons/)
provide reference behavior. Native stack navigation is a deliberate adaptation
of separate website subject pages.

On combined candidate `c3be20e`, manual synthetic tile→kanji→Back→Undo restored
the two-question review and original empty-input prompt. The white dark-mode
glyph was visually checked. Those navigation/glyph paths are unchanged by the
later editor layout work; current automated cases recheck native edge-swipe,
feedback, counts and Undo.

![Review-driven native kanji definition in dark appearance](kanji-dark.png)

Earlier manual text editing worked through accessibility input, but Save was
absent from that tool's accessibility tree and coordinate input returned
`-10005: noWindowsAvailable`. A final attempt on the current app opened the owned
Simulator explicitly; Computer Use app selection failed with
`-10005: cgWindowNotFound` using both its display name and bundle ID, before any
UI interaction. The isolated app was terminated and its matching transport
violation marker was absent. Automated native tests cover Save/Retry and swipe;
no manual save/swipe pass is claimed. Spoken VoiceOver, orientation, arbitrary
long-token notes and phone hardware remain unverified. The native recovery
readback checks a fresh page/repository read, not process-relaunch durability of
an unsaved editor draft. No owner's live account was used.
