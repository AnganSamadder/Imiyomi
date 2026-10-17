# Review subject definitions

This slice starts from wanikani-mobile main `4db1f0f`. The implementation source
is `b4117d4cfc9bdcd8f93b931c6a7983c0e8845a2e`, following `e182777` and `2e987a2`.
It replaces misplaced wanikani-app PR #4. Historical code and screenshots are
reference evidence only; no Android or CI changes were imported. Necessary
requirements, patches and screenshots are preserved offline in the correct
project's ignored ops area. No stale checkout or live wrong-repository PR is
required to continue this slice.

Related review tiles open native vocabulary, kanji, and radical definition pages.
Review-driven pages propagate the absence of Previous/Next controls through
recursive pushes. Back navigation retains the parent review and editors.
The public WaniKani subject pages and
[review buttons guide](https://knowledge.wanikani.com/wanikani/review-buttons/)
provide reference behavior. Native stack navigation is a deliberate adaptation
of the website's separate subject pages.

Per-subject save ownership serializes recursive editors. Saves merge edited
fields with fresh material, normalize baseline and outgoing values consistently,
and keep the visible draft separate from a frozen recovery attempt. Recovery
controls show the exact attempt they will retry. Enrichment canceled by
navigation can be requested again. Related readings remain in accessibility
labels, and recursive subject glyphs use white in dark appearance.

## Verification

- Swift parsing, changed-line SwiftLint across 18 changed Swift files, and diff
  checks passed.
- On the accepted production baseline, the coordinated native run executed
  `staleRecursivePagePreservesNotesSavedByAnotherPage()`. It failed both note
  assertions: the old page replaced fresh meaning and reading notes with its
  older confirmed values. This is current-repository failure-before evidence.
- The combined current-repository candidate through `289bbea` passed 277 focused
  methods with zero failures/skips through the complete safety wrapper in
  `combined-unit03`. That selection includes the editor/concurrency/enrichment,
  fixture-isolation, reading/pitch and relevant subject-browser neighbors.
  The standard full test target has unrelated inherited compilation failures. Validation uses a
  local generated target with the same app/core sources and focused test
  sources; it does not remove or repair unrelated tests.
- Synthetic navigation fixtures inject both study-material and enrichment
  dependencies. UI tests retain the safety wrapper's run ID and reset their
  fixture data explicitly. A passing XCTest result alone does not satisfy the
  runtime safety wrapper.

Focused suites: `ReviewStudyMaterialEditorTests`,
`ReviewStudyMaterialConcurrencyTests`, `SubjectEnrichmentNavigationTests`,
`ReviewDefinitionFixtureIsolationTests`, and the related vocabulary reading
assertion in `SubjectReadingPitchPresentationTests`.

UI suite: `ReviewSubjectNavigationUITests`, through `Scripts/test.sh`, covering
light/dark navigation, saved material readback, Undo, and larger-text recovery.
Automated cases check swipe-back, scroll position, retained drafts and Undo.
Manual navigation and remaining limits are recorded below. No phone installation
or live account writes are part of this slice.

## Runtime findings and follow-up

The opt-in review-navigation fixture now supplies the rich local subject catalog
for detail and related-item reads only. Review queue, material, sync and
linguistic enrichment dependencies retain their isolated implementations.

A real held-save regression reproduced a postflight account-revocation bug:
the next recovery preflight overwrote an exact, unpersisted ambiguous attempt
with a corrupt-ledger state. `subject-postflight-red01` failed both corresponding
assertions before the fix. The fixed candidate preserves that exact uncertainty
while refusing subsequent effects. A ledger invalidated before any call still
fails closed, with no writer or reconciler calls. The focused combined unit run
above passed both cases without weakening construction or account guards.

The updated `9fb1691` UI source reached and passed recursive navigation in both
light and dark appearances during `combined-ui03`. Each case checked related
vocabulary/kanji/radical pages, omitted Previous/Next, saved material after a
fresh editor reopen, swipe-back scroll position, feedback, counts and Undo.
The larger-text recovery case reached the editor and frozen save summary but
failed its accessibility audit with `Text clipped`. That issue is unresolved;
its subsequent retry/draft assertions did not execute. The combined run was stopped later after an unrelated batch journey exceeded
its time allowance; it is not a passing safety-wrapper result.

Manual results and remaining spoken VoiceOver, orientation and tool limits are
recorded below; automated navigation success does not certify those checks.

## Accessibility audit diagnosis

### Identified input clipping and remaining XXXL check

A normal-size run of the same three audit checks identified the actual failing
control: the disabled `subject-detail-synonym-field` `UITextField`, with its
unfinished draft, in a 299.3-by-26-point frame. `subject-audit-normal-size01`
failed that clipping check; Retry and the draft assertions then succeeded.

The locked synonym draft now wraps vertically. Editable input retains its
single-line layout, Return action and Add button. `subject-audit-field-standard01`
passed the complete safety wrapper with all three audit options and the
failure-recording handler unchanged: one case, zero failures/skips and no
runtime warnings. The updated largest-text functional control also passed its
individual case, including Retry, raw draft retention and fresh-page persisted
readback. Its combined run still failed the separate XXXL audit, so it is not a
passing full-wrapper result.

The XXXL audit still reports clipping without associated elements from the Save
Status viewport. Moving to the note/synonym viewport lets the audit complete
without clipping issues; the subsequent Retry lookup is offscreen. That probe
is diagnostic evidence only. No note-editor or summary-row rewrite is justified
by those results. The audit remains enabled, this PR remains draft, and the
Save Status viewport is still under investigation.

A separate controlled run changed the isolated Simulator through XXXL, small,
and XXXL while a save was frozen. It passed the complete wrapper, preserving
its exact payload, Retry, raw note and unfinished synonym through successful
recovery. The previous Simulator preference was restored afterward. Ordinary
Dynamic Type changes did not reproduce the audit's empty Form.

### Earlier evidence

`subject-audit03` at combined source `3f9109f` ran the unchanged three audit
options with a failure-recording handler. Before the audit, unconditional screen,
accessibility hierarchy and state attachments show a populated frozen meaning,
reading and synonym summary with an enabled, visible Retry button. The audit
reported `Text clipped` with no associated element. Its Dynamic Type sweep then
left an empty Form; the subsequent Retry tap could not run. This does not
establish a failed save or lost draft, and no speculative product layout change
was made. The audit remains failing and retained without a waiver.

The screenshot below is the exact pre-audit checkpoint. Native `LabeledContent`
already places each label above its multiline value at accessibility XXXL,
with Retry visible. The summary has no line limit or fixed height. GitHub's
suggestion to replace horizontal rows therefore does not identify the observed
failure. No element was supplied by the audit, and arbitrary long notes remain
untested. The clipping report stays open without a speculative layout patch. A follow-up
manual Accessibility Inspector attempt selected the isolated Simulator app, but
Run Audit did not start through accessibility input. Coordinate input returned
`-10005: noWindowsAvailable`. It supplied no additional audit result or element;
its original audit options were restored.

![Frozen saved change before the audit, dark accessibility XXXL](saved-change-dark-large.png)

Tests-only `caeeafa` and `5efb817` add a separate dark accessibility XXXL control
that retries without invoking the audit. It checks the exact frozen payload,
retained raw note and unfinished synonym, then reads saved material from a fresh
recursive definition page. The fresh editor must contain Chamber and exclude
the unfinished Still Typing synonym. Independent review identified and fixed
that missing absence assertion. The original audit preparation, options,
failure handler, diagnostics and assertions remain intact. At combined source `c5d24bc`, `subject-functional02` passed all three selected
native journeys through the complete `Scripts/test.sh` wrapper: three cases,
zero failures/skips, no runtime warnings. The dark accessibility XXXL control
passed in 195.749 seconds, including exact raw-draft retention and fresh-page
persisted note, reading and synonym readback. Light and dark recursive navigation
also passed. The one control uses the ordinary four-minute maximum; bounded
scrolling checks existence before hittability and stops once visible. This does
not certify the retained failing audit or process-relaunch storage durability.

The preceding control run exceeded its default two-minute allowance while
still making progress and later reported an output-logger failure. Its normal
light/dark cases passed, but that run did not pass the safety wrapper. The fresh
positive run above completed the entire wrapper without that logger failure.

## Manual dark navigation

On combined candidate `c3be20e`, an isolated synthetic review opened Part from
its related kanji tile. The native definition rendered the white glyph shown
below and omitted Previous/Next controls. Native Back restored the expanded
review details, original two-question count and Undo. Undo restored the original
vocabulary meaning prompt with empty input. The automated journeys separately
check edge-swipe return and exact feedback values.

![Review-driven native kanji definition in dark appearance](kanji-dark.png)

Manual note editing worked through accessibility input. Save was visible but
absent from the Computer Use accessibility tree, and coordinate input failed
with `-10005: noWindowsAvailable`. The editor was canceled through its exposed
accessibility action; no manual save or swipe success is claimed.
