# COMMUNITY-041 — local spoiler insertion

Base `d7a6cb3a0f1273937dcc4e9f4f828a4877dc167b`. Acceptance written before implementation on 2026-10-11. Root approved this spoiler-only native adaptation; full COMMUNITY-041 remains partial because authenticated editor observation, other formatting and details insertion are not covered.

## Source and website contract

Root's read-only Helium Conan Week 1 topic [76043](https://community.wanikani.com/t/76043) observation at approximately 11:09–11:12 UTC showed Instructions, nested Example details, and actual reader spoiler reveal/reconceal. It did not show the authenticated editor gear or its selection behavior. Worker performed no browser actions.

Previously inspected official Discourse [cooker](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/assets/javascripts/lib/discourse-markdown/spoiler-alert.js#L2-L17) and [cooked fixtures](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/spec/pretty_text_spec.rb#L6-L17), pinned to `9794002b7fe95cfd9d8793e25bec62b095b236dc`, establish `[spoiler]…[/spoiler]` as source markup. WaniKani's deployed version is unknown. This slice does not claim the website's exact insertion placeholder or selection policy and does not run an HTML preview cooker.

The app supports iOS 17. Installed SwiftUI public interface makes `TextEditor(text:selection:)` available from iOS 18 only. A narrow UIKit raw-body adapter is approved for supported-version selection access. Read local Apple SDK public headers: `UITextInput.h:118–151` (replace, selection, marked text, positions), `UITextView.h:32–58,217–240` (delegates, text, selection, editability), `UIResponder.h:137` (undo manager), `NSUndoManager.h:32–42` (grouping). UIKit's Swift overlay exposes iOS 26 `selectedRanges`; discontiguous selection must not be silently expanded into one union. No undocumented runtime behavior is claimed from declarations alone.

## Safety facts / scope

1. Existing draft bindings/setters remain authoritative. Rejected changes must not linger in the UIKit editor. No ViewModel, persistence schema, authentication, fixture, root factory or submission changes.
2. An insertion uses a current, single, character-boundary selection only; marked composition, stale text or discontiguous selections cannot be transformed speculatively. No production network dependency is introduced.

Three body fields only: reply (`community-reply-editor`), new topic (`community-topic-body`), edit post (`community-edit-post-body`). Topic title/category remain unchanged. Keep existing keyboard Done, Cancel, draft recovery, discard, request freezing and submission behavior. This is a local editing command, not a posting action.

## Native adaptation

Explicit “Insert spoiler” button and short guidance beside the body. Wrap selected text without altering whitespace; keep the original content selected inside tags. At a caret insert an empty tag pair and put the caret between it. No placeholder is saved. Without a valid current selection, focus the editor and ask for a cursor position instead of appending. No toggle/unwrapping semantics. Insertion is unavailable for locked drafts and active marked-text composition. Plain text remains visible while composing; content is only concealed when rendered as a post.

## Five acceptance checks

1. **Selection/raw preservation:** in reply/new-topic/post-edit manually select a middle range of `Before 日本語 👩🏽‍💻 answer After`, insert spoiler, verify exact surrounding/selected content and retained selection. Repeat with multiline whitespace. Invalid/stale selection cannot corrupt text.
2. **Caret/IME/undo/focus:** empty and middle caret, typing between tags, Japanese marked composition, one-step undo and redo, continued typing, keyboard Done and focus restoration. These are manual UIKit gates; a pure transform test cannot prove them.
3. **Draft ownership/restoration:** Cancel/reopen each editor, then relaunch the same fresh fixture namespace; exact tags and destination survive without altering original post/title/category. Do not promise selection restoration across relaunch. Preserve old namespaces.
4. **Locks/no dispatch:** frozen/quarantined/corrupt-ledger draft cannot be modified by formatting. Existing setters remain authoritative even if state changes during an action. Fixture recorder counts remain zero through insertion/cancel/relaunch. No Reply/Create/Save activation in this slice.
5. **Appearance/accessibility/comparison:** Light/Default, Dark/Default, Light/Accessibility Medium, Dark/Accessibility Medium; supported orientation, keyboard reachability, targets, contrast and representative VoiceOver. Compare native guidance with official public guidance; authenticated editor interaction stays explicitly unverified. Reader behavior is COMMUNITY-040 evidence, not editor proof.

## Manual allocation and gates

Root alone owns native compilation, Simulator, Helium and shared integration. Use fresh namespace `community041-20261011-composer-light-default-01` (and distinct appearance variants), `-FixtureAccount -FixtureAccountScenario communityLoaded`, without the read-only COMMUNITY-040 spoiler overlay. Existing ordinary `community-topic-1003` provides post 1: `community-post-reply-1` or `community-post-edit-1`; new-topic entry is `community-new-topic`. No reset flag. Root must confirm current selectors before interaction. Exact manual locked-state admission is not established here; do not invent a launch flag.

Proposed insertion selectors: `community-reply-insert-spoiler`, `community-topic-insert-spoiler`, `community-edit-insert-spoiler`. No native build, Simulator interaction or website editor comparison has run for this implementation. Every manual check above remains unverified.

## Implementation / focused execution

The pure `CommunitySpoilerInsertion` command retains an exact raw-text snapshot and UTF-16 selection. It rejects stale/canonically equivalent-but-different text, invalid ranges and partial grapheme boundaries. Successful edits preserve surrounding raw text and return the inner selection. The shared `CommunityRawBodyEditor` uses UIKit for iOS 17-compatible selection, blocks marked composition and multiple iOS 26 ranges, and calls the existing draft binding before applying a native insertion. Native `insertText` is grouped through the text view's undo manager; actual undo/redo behavior remains a manual gate. Rejected typing/undo is synchronized back to binding authority. Document changes invalidate selection and undo ownership. No persistence or submission capability was added to the adapter.

The three body-only view hunks pass their existing setters and focus state; topic/post editors additionally expose the existing corrupt-ledger setter refusal through disabled formatting. Existing Done toolbar declarations remain untouched. Whether those SwiftUI keyboard toolbars appear correctly with the UIKit bridge, focus restoration after title/body transitions, IME behavior and nested scrolling are explicit native verification risks, not source-inspection passes.

Actual worker execution:

- **RED:** at local `2026-10-11 07:23:28` (America/New_York), the initial two domain tests ran against the explicit no-edit implementation. Both failed at `XCTUnwrap` with `expected non-nil value of type "Edit"`: selected Unicode phrase and empty/middle caret. Exit 1. Ignored complete transcript `.local/community041-red.log`.
- **GREEN:** at local `2026-10-11 07:24:13`, six XCTest methods executed and passed, zero failures, exit 0: selected Unicode; empty/middle caret; multiline whitespace/existing markup; stale/canonically equivalent text; invalid/partial-character ranges; repeated insertion without guessed toggle semantics. Ignored complete transcript `.local/community041-green.log`.
- Command for both runs: `swift test --package-path .local/community041-harness --scratch-path .local/community041-harness-build --jobs 1`. The tiny local macOS SwiftPM harness symlinks the exact production transform and dedicated XCTest source, with no app factories or production dependencies. This proves only the pure command, not UIKit behavior. The trailing Swift Testing runner reports zero tests because this suite uses XCTest; the six XCTest methods above are the executed tests.
- Both complete outputs were read. Linker warnings referenced missing debug ModuleCache paths; the XCTest executable still ran. No toolchain/CI hardening was attempted.
- `swiftc -frontend -parse` on the transform, adapter, three modified views and dedicated tests passed (exit 0); `git diff --check` passed. Parsing is not iOS compilation or typechecking.
- No Xcode, Simulator, UI, shared project registration, network research, live mutations or push. Existing neighboring VM/persistence/request tests were identified in the prep note but not run in this pure-domain harness; root owns their proportionate native integration run.

Native status is **implemented but unverified for this bounded sub-slice**, pending root compilation and all five manual gates. Full COMMUNITY-041 is **partial**, not verified. No exclusion was approved. Root must register new source/test files where required by the generated-project source lists, without treating that as feature evidence.

## Root continuation checkpoint — 2026-10-11

The earlier implementation/execution sections are historical, not current native
status. Root integrated source through committed `2f715f0c`; the initial keyboard,
Next and editor-presentation failures remain preserved. Native focused05 actually
passed 14 tests; focused06 was a successful build only. Focused07 was interrupted
for storage margin and has no credited result; see `native-focus07-interruption.md`.

`manual-continuation.md` records actual controls and 41 continuation captures04–44,
including four appearance/text combinations, draft restoration, marked Kana,
Undo/Redo and local corrupt/pending mutation boundaries. Local Create/Save was
used only in isolated recorder scenarios to obtain those states, superseding
acceptance check4's earlier proposed no-activation procedure. No live write or
production dependency was permitted. `website-observation.md` records fresh
read-only Helium comparisons; `final-artifact-review.md` reviews24 current-candidate
originals. `repeated-topic-editor-ownership.md` records a reachable ownership risk
that is not yet repaired or manually reproduced. Full COMMUNITY-041 stays partial:
details/full formatting, authenticated/mobile editor comparison, spoken VoiceOver
and complete orientation remain open. No user-approved exclusion exists.

## Current bounded acceptance — 2026-10-11

Product `5d1fca06e4993e943e9507fce6b898cdefafca21` fixes the observed editor
presentation, title-to-body focus, equal-topic presenter ownership, opaque footer
and action contrast defects. [Manual73–87](manual-color-correction.md) records
actual controls, guarded same-namespace relaunch, local frozen/reconcile/retry
completion and Settings departure/reentry. [Manual48–58](manual-single-presenter-continuation.md)
and [59–72](manual-footer-continuation.md) preserve earlier outcomes, including
the failures corrected afterward. These are manual Computer Use interactions,
not XCUITest. Screenshots use synthetic data, owned iPhone17/iOS26.0.1, default
or Accessibility Medium text. Build10 exited0 with matching installed app-code
hash; the complete quiet log is empty, not itself proof of process success.

[Independent final pixel review](color-correction-runtime-review.md) measures
Discard5.249:1 Light/6.607:1 Dark and default recovery7.244:1. Full guidance and
footer separation pass both AXM appearances. Recovery Retry remains below the
AXM viewport; wheel/drag did not visibly move it, so touch reachability and that
label's contrast are **unverified**, not passed or excluded. System confirmation
contrast, spoken VoiceOver and the final full orientation contract remain open.
The local successful edit receipt does not update the reader's original body:
edited-content readback remains **partial**.

[Final official comparison](website-observation.md) re-observed rendered Helium
Incognito public topic76043 at approximately18:50UTC after correction. Explicit
selection wrapping is a documented native adaptation to website spoiler markup
guidance, not a match for the unobserved authenticated/mobile editor. No live
lesson/review/account/community mutation or credential exposure occurred. Website
capture omission has the recorded technical/privacy limitation, not an invented
stored screenshot.

The initial strict native18 batch at5d1 executed15pass/3traps/0skips, exit65;
[complete failure](automated/native-strict-registration18-failed-complete.log),
[summary](automated/native-strict-registration18-failed-summary.json) and
[test names](automated/native-strict-registration18-failed-tests.json) remain.
[Diagnosis](automated/native-strict-registration18-failure-diagnosis.md) recovered
reply/editing duplicate-ledger crash frames; the identical topic path is an
inference, not a recovered third stack. Commit27dd3644 adds only the existing
process-relaunch hook before three explicit second constructions. All scenarios,
assertions, stored data and production/network guards remain unchanged; the
[scoped review](automated/native-strict-registration18-relaunch-review.md) is clear.
The corrected same18 run at27dd3644 exited0: **18 distinct methods/executions
passed, zero failures/skips/expected failures**, 19:02:28.931–19:03:48.612UTC.
Read complete [output](automated/native-strict-registration18-corrected-complete.log),
[summary](automated/native-strict-registration18-corrected-summary.json) and
[all test names](automated/native-strict-registration18-corrected-tests.json).
Six insertion, seven category and five root methods actually executed. Fresh
namespace `community041-strict-corrected-20261011`, owned67109 device, committed
StrictFixtureAudit scheme, single job/no parallel testing, existing compatible
DerivedData, and explicit run-ID build setting plus UI_TESTING/NETWORK_DENY_ALL
environment guards. No source/scenario/selector/assertion changed between the
failed run and this correction except the three test relaunch calls. Results
preserve no-redispatch/receipt and quarantine restoration intent; they emulate
process-local reconstruction, not literal OS relaunch. No full-suite/XCUITest
or additional manual result is implied. Storage stayed above the owned-job
1.5GiB stop threshold; no cleanup, fixture reset or production access.

This accepts only directly evidenced local spoiler insertion/keyboard/draft/
presenter/footer/color boundaries. Full COMMUNITY-041 remains **partial**:
Hide Details/full formatting, authenticated/mobile comparison, accessibility,
large-text recovery, orientation and readback are not completed. No user-approved
exclusion or whole inventory verdict change.

## Technical Analysis

- **Problem:** the three native body editors expose raw text without a selection-preserving spoiler insertion command; SwiftUI selection support starts after the app's minimum iOS version.
- **Solution:** bounded pure transformation and narrow shared UIKit editor, integrated only through existing body bindings. Six domain checks pass; native keyboard/selection/appearance/persistence comparison remains unverified.
