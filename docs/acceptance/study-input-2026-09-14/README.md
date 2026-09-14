# Study input and navigation contrast — September 14, 2026

Scoped acceptance of Lesson keyboard/layout repairs and the shared editor's Review neighbor. This is not full Lesson, Review, Extra Study, or accessibility parity. No whole requirement is promoted to verified here.

Base: `28d05e7359cbade5e8ce57170fbb29495ee559e3`. Branch: `fix/ios-lesson-input-rotation`. Final source: `c88e6834`. All observations below use synthetic data. No live lesson or review was opened or submitted.

## Technical Analysis

Manual rotation reproduced a Lesson field crossing the keyboard's Done accessory. A temporary, fixture-only native-frame trace found landscape UITextField height 74pt versus intrinsic height 45pt. Lesson now preserves intrinsic vertical size. The diagnostic was removed; it is not shipped.

A long reading draft then exposed horizontal expansion: a 455.33pt card at x−26.67 in a 402pt viewport. The shared native editor now yields horizontal compression so text scrolls inside the field. A real hosted-editor regression reproduced the overflow before the fix. No answer normalization, submission, persistence, focus ownership, authentication, or networking behavior changed.

An in-place increase to Accessibility Medium left Submit overlapping the accessory by about 1.67pt. Lesson now requests its existing input/feedback scroll target when Dynamic Type changes. Final manual checks show Submit above the accessory without a rescue tap or scroll.

Explicit navigation appearance fixes black status glyphs on dark Lesson and Review backgrounds, including the shared Kana Chart. Review's Wrap Up icon applies the semantic foreground to its label so both inactive clock and active count remain readable on the toolbar capsule.

## Official website through Computer Use

Helium rendered the public [Typing in Japanese guide](https://knowledge.wanikani.com/getting-started/japanese/wanikani/typing-in-japanese/) at 09:02 UTC before implementation, 09:24 during comparison, and 10:14 after the final source fix. No account prerequisite. The final rendered animation showed a purple vocabulary subject header, black Vocabulary Reading strip, answer bar, kana-group tabs, tiles with kana above romaji, and Backspace at the right. Supporting prose explains automatic conversion, click insertion, and spelling hints.

Sequential comparison with the native captures below confirms the reading identity, kana insertion, spelling hints, editable draft and Backspace. Native adaptation: a modal Kana Chart with grouped scrolling sections and fixed Backspace replaces the website's tabbed dropdown. Large text changes the native grid from four columns to two and wraps the current answer; Done returns to the same ungraded question. Native subject colors retain category semantics. These comparisons do not establish live-session behavior, responsive website behavior at every width, or every question state.

Website captures were displayed inline through native Computer Use. Its documented screenshot interface provided no file-save operation; this timestamped rendered observation is the durable reference. No private browser data or account screen is included.

At 17:35–17:37 UTC, Helium reloaded the discarded public guide tab and rendered the illustration again after the scroll-request candidate was implemented. The animation showed the purple 守る subject above a separate Vocabulary Reading strip, an answer bar containing まもる, the Kana Chart control, kana-group tabs, kana tiles with romaji hints beneath, and Backspace at the right. This is a rendered official guide animation, not an interactive live review. The native post-fix comparison remains pending until the new build is manually exercised.

## Manual conditions and acceptance criteria

Device: isolated iPhone 17 Simulator, iOS 26.0.1 (23A8464). Default text is `large`; larger text is `accessibility-medium`. Each manual app process was checked for explicit fixture selection, UI-testing mode, deny-all networking and its isolated run namespace before interaction. Lesson uses active-mid-level School reading; Review uses the vocabulary Room fixture; Extra Study uses active-mid-level Recent Mistakes. Separate namespaces preserve their drafts without sharing real credentials or account storage.

Criteria: keep subject, question, full field and Submit distinct and reachable above visible software keys/accessory; retain the ungraded draft across chart dismissal, rotation and relaunch; support insertion and Backspace; keep Light, Dark and larger-text controls readable. Input in these differential checks used actual visible software keys, not text injection that hides the keyboard. Raw landscape captures retain the device's physical pixel orientation. Named rotation and the visible Simulator chassis established orientation; inconsistent rotated keyboard AX coordinates were not used as clearance proof.

## Manual interaction log

All times are UTC on September 14. Links are unedited, synthetic Simulator screenshots, reviewed for private data. Source means the committed implementation matching the installed binary; later source changes reuse earlier checks only where compatible.

| Inventory IDs | Time / source | Navigation and controls exercised | Observed result and evidence |
| --- | --- | --- | --- |
| LESSON-017, LESSON-029 | 09:04–09:14 / base | Today → Lessons → Next Subject twice → Start Lesson Quiz. Show software keyboard. Type ground, Submit, Continue; type school, Submit, Continue. Type kou. Open chart → Done; reopen, scroll eleven times to Small → Done; reopen, insert っ → Done. Rotate Left, then inverse Right. | Meaning answers accepted locally; reading remained ungraded as コウっ. Chart returns restored keys without rescue. Rotation reproduced field/accessory overlap. |
| LESSON-029, LESSON-043, LESSON-044, LESSON-045 | 09:30–09:37 / `85bccebb` | Relaunch same Lesson partition, resume School reading. Rotate both ways and return portrait. In Dark/Accessibility Medium, chart → Backspace → scroll to Small → insert っ → Done. Change to Default; open chart, switch Dark→Light; insert あ then Backspace. | Intrinsic-height repair clears the field from Done. Draft and keys return automatically after dismissal settles. Hints, Backspace and Done readable. Twenty additional ka pairs expose [horizontal overflow](LESSON-029-15-long-answer-width-failure.png), so this checkpoint did not pass long-draft acceptance. |
| LESSON-029 | 09:44–09:46 / `270ed5f3` | Relaunch same long draft, type another kana; increase text size while keyboard stays open. | Horizontal containment and local text scrolling fixed. Dynamic Type transition still placed Submit partly under the accessory; followed by the next repair. |
| LESSON-017, LESSON-029 | 09:47–09:50 / `45a9b0c6` | Resume saved long draft in Dark/Default; increase to Accessibility Medium without dismissing keys. Return to Default, repeat larger text. Rotate Left, inverse Right, opposite Right, restore portrait. | Full controls remain distinct and clear, same draft and keys, no rescue. [Live type increase](LESSON-029-19-final-live-type-increase.png), [landscape left](LESSON-029-20-final-long-draft-landscape-left.png), [landscape right](LESSON-029-21-final-long-draft-landscape-right.png). Settled Submit bottom 463.33pt versus accessory top 508pt in portrait. |
| LESSON-043, LESSON-044, LESSON-045 | 09:50–09:52 / `45a9b0c6` | Open chart with long draft; change Dark→Light at Accessibility Medium; Backspace once → Done. | Current answer wraps, no horizontal clipping; hints and fixed controls readable. Done restores same reading and automatic keys. [Light/larger-text chart](LESSON-045-22-final-light-axm-long-answer-chart.png). |
| REVIEW-026, REVIEW-035 | 09:53–09:56 / `45a9b0c6` | Separate vocabulary fixture → type room → Submit → Next → Reading. Type heya plus twenty ka pairs. Open Kana Chart in Light/Default, switch Dark. | Long reading stays bounded and caret visible. Chart wraps the answer. Found [black status glyphs on dark background](REVIEW-035-26-chart-dark-status-failure.png). |
| REVIEW-026, REVIEW-035, REVIEW-044, REVIEW-045 | 09:58–10:00 / `5c7b09f3` | Relaunch Review, restore ungraded draft. Open chart and switch Light→Dark; increase to Accessibility Medium. Insert あ, Backspace, Done. | [Status contrast corrected](REVIEW-035-27-chart-dark-status-fixed.png); draft and keys return, full field and Submit clear. After dismissal, the Wrap Up clock remained white on its pale capsule, prompting the next repair. |
| REVIEW-017, REVIEW-026 | 10:02–10:04 / `c88e6834` | Relaunch saved Review in Dark/Accessibility Medium. Tap Wrap Up → inspect one remaining → tap Cancel Wrap Up. Switch to Light. | [Inactive clock readable](REVIEW-017-29-wrap-up-dark-contrast-fixed.png); active count and cancellation readable in both appearances. Reading draft and keyboard persist; final reading not submitted. This is not Wrap Up completion verification. |
| EXTRA-007, EXTRA-008, EXTRA-011 | 10:05–10:08 / `c88e6834` | Separate Extra Study fixture → Recent Mistakes. Type thirty w keys; delete all, type room → Submit → Correct → Continue. Type heya plus twenty ka pairs in Reading. | Meaning and reading drafts stay horizontally bounded; empty meaning disables Submit. Reading transition leaves [Submit underneath Done/keyboard](EXTRA-008-33-reading-submit-overlap.png), persisting after further typing. Neighbor acceptance fails; isolated diagnostic follow-up remains open. |

The final installed Review/Extra Study binary SHA-256 was `7997a8f59d1a6f197fe06bf13d173ed8882faebc7f197a809929e99e33fb5896`. Lesson final layout source `45a9b0c6` used `b7a43c5961eb27480be03670d17b98910724dc5e54948b20eccff8102bb0a4e2`; subsequent changes are Review navigation styling only. Relaunch checks establish synthetic study-draft restoration, not real-token persistence. Lesson's unexpected-network marker was absent at 09:50. Review/Extra Study process admission was checked; an end-of-run marker check is not claimed here.

## Focused automated evidence

Incremental StrictFixtureAudit app/integration builds passed for each committed source repair. These were not clean/full-suite runs. Result bundles and full machine-specific logs remain local, outside publication.

| Check / local result basename | Actual outcome |
| --- | --- |
| `long-draft-red` | One setup failure: detached host did not materialize UITextField. Not a behavioral red. |
| `long-draft-red-mounted` | One expected behavioral failure: field minX −14.6667 was below the required 32pt inset. |
| `long-draft-green` | Three composition/editor tests passed after compression-priority fix. |
| `long-draft-final` | Same three unique tests passed after strengthening host-width/nonzero-size prerequisites. Not six unique tests. |
| `keyboard-regression-c88e6834` | Exit 65 before tests started. Broad WaniKaniTests compilation has missing account transition/community types, duplicate AuthenticationRecoveryViewModelTests, and missing ReviewsViewModel. Selected Lesson keyboard XCUITest did not execute. |
| `keyboard-isolated-4a0068df` | A local-only generated scheme selected the unchanged UI test without the broad unit target. One test executed and failed, zero passed/skipped. At 10:26:56 UTC, after School reading was accepted and Continue advanced to Vocabulary, portrait Submit bottom 555pt crossed Done top 511.33pt. This is a new failing transition, not the old rotated-coordinate limitation. PR107 remains draft pending manual reproduction/repair. |
| `keyboard-request-identity` | The repeated-request candidate compiled, but no test case was observed. The Xcode process stalled in its build/test wait and then cancellation cleanup. Scoped termination ended the owned process with exit 143. This is not a passing test or a product assertion failure. |
| `keyboard-request-reuse` | One test-without-building retry using the same products reported no available device matching the owned Simulator destination. No test case executed. The visible Simulator window does not establish toolchain availability. No device reset or shared-service restart was performed. |

Manual follow-up at 10:29–10:33 used a fresh isolated partition and visible software Return for ground, school and kou. Continue to Vocabulary initially showed the header and overlap, but it automatically scrolled clear before the [durable capture](LESSON-029-35-vocabulary-transition-settled-clear.png), without any intervening tap. That shorter sequence does not reproduce the test's sustained five-second failure. A transient screenshot is not labeled a settled manual failure.

At 10:35–10:42, a second fresh partition repeated the full preceding sequence on unchanged product source: Default-size ground/Return → Continue → school/Return → Continue; relaunch Default Reading; type kou; relaunch Accessibility Medium; Done → refocus; explicit Landscape Left → Landscape Right → Portrait; Home → tap WaniKani to reactivate; software Backspace → u → Return; Correct → Continue. The same reading and visible keyboard survived each restoration/rotation. Vocabulary's header and Submit then remained beneath Done at 10:41:48 and again after 10:42 without further input. [Full-sequence manual failure](LESSON-029-38-full-sequence-vocabulary.png). This confirms the automated failure needs a product diagnosis; PR107 remains draft. The installed binary from the isolated test build was `ad3d42248d2d3854a2b0df40a3224c04a366a1ee14d5fa933a016c51c086efaf`, with unchanged committed product source. Actual process fixture flags and all three isolation environment fields were checked on each relaunch. The manual app accessibility tree was unavailable after this UI-test run; visible native Simulator controls and screenshots were used, not an accessibility pass.

The three focused tests cover real native-editor containment, pending-n/Unicode caret edits, and unchanged keyboard Return submission boundaries. The first UI-test attempt did not execute; the isolated follow-up did execute and failed. Its actual portrait overlap now blocks acceptance of the expanded Lesson transition. Earlier manual School/chart states remain valid within their recorded scope. Next condition: reproduce the Vocabulary transition manually, fix the demonstrated cause, then repeat focused and manual checks without weakening assertions. No unrelated broad test repair is included in this slice.

## Requirement-level verdicts

### Repeated-scroll diagnosis, 17:26 UTC

The full sequence above reproduced the sustained overlap again in Light/Accessibility Medium, using the same product source plus temporary, fixture-only geometry recording. [Buffered full-sequence failure](LESSON-029-41-buffered-full-transition-overlap.png). The native card stayed at y207.67pt while the viewport shrank from 675pt to 392pt; no tap or scroll rescued it before capture. A separate earlier traced run cleared, so instrumentation alone was not treated as a fix.

The buffered trace identifies a lost repeated command. `AppScreen` consumes the string input target and clears its binding. In the same update, Lesson's readiness observer restores that identical string. The target then remains nonnil. After the keyboard appears, Lesson accepts the keyboard event but writes the same value, so `AppScreen.onChange` does not run again. Focus and input readiness are both true; the failure is not a rejected focus guard.

| Trace event (seconds within 17:26 UTC) | Observed result |
| --- | --- |
| 07.333 | Input scroll consumed; readiness observer immediately issues the same target. |
| 07.424 | Answer focus becomes true; target still set. |
| 07.530–07.560 | Viewport shrinks to 392pt and keyboard inset reaches 366pt; offset remains −116pt. |
| 07.958 | Keyboard handler accepts but produces no subsequent scroll request or geometry movement. |

Candidate commit `c8e02410122ad2042c7b63d077d95ddad21c823c` gives each Lesson scroll command a unique immutable identity and passes it one-way to `AppScreen`. Repeated destinations are observable without a consumer clearing caller state. Existing string-binding callers remain unchanged. All temporary diagnostics were removed before the post-fix test build. Independent review found no removed focus, submission, persistence or isolation guards. The compiled debug dylib has SHA-256 `7f577f3462507f84136443b1af6f82404a5d802250619e3ee20a12c86b034fe5`; successful installation of that candidate has not yet been established. Post-fix test and committed-source manual acceptance are still pending at this checkpoint; no requirement verdict is promoted.

Raw fixture-only trace: local result `geometry-resume-axm-3.log`, final 80-line dump. Diagnostic installed code was fingerprinted by `WaniKani.debug.dylib` SHA-256 `89e0f0f25aa7b63e288922b2e81970f72a2466360e32ed5a2edf9c89825fab3f`. Earlier hashes labeled “binary” identify the executable launcher only and are not, by themselves, complete code fingerprints in Xcode's debug-dylib configuration. Source/build/install provenance is separate from those hashes.

No whole-requirement verdict changes in this repair. The retained snapshot marks REVIEW-035, REVIEW-044 and REVIEW-045 **blocked-verification**, and the other listed IDs **partial**. The fixed substates above have direct manual evidence; broader requirements retain their untested states. The historical snapshot is not rewritten to imply current full acceptance. No exclusions or full-parity claim.

| IDs | Light / Dark / Dynamic Type evidence | Accessibility and remaining gaps |
| --- | --- | --- |
| LESSON-017, LESSON-029 | Scoped passes: portrait School input, chart return; both landscapes in Dark/Accessibility Medium; live text-size change. | AX/control geometry inspected, not VoiceOver. Isolated XCUITest now exposes Vocabulary-transition Submit overlap; manual reproduction/repair pending. |
| LESSON-043, LESSON-044, LESSON-045 | Scoped passes: insertion, Backspace, spelling hints in Light/Dark, Default/larger text. | Not every kana tile or assistive interaction exercised. |
| REVIEW-026, REVIEW-035, REVIEW-044, REVIEW-045 | Scoped passes: long reading, chart return, hints and controls; Light/Default and Dark/larger text. | Review rotation and all error/recovery states not exercised in this slice. |
| REVIEW-017 | Scoped pass: inactive/active/cancel icon contrast in Light/Dark at larger text. | No completion or live session verified. |
| EXTRA-007, EXTRA-008, EXTRA-011 | Light/Default horizontal-input neighbor only; Reading Submit overlap fails. | Fix and complete manual comparison pending; no appearance/VoiceOver pass. |

VoiceOver is blocked-verification for these screen families: the owned Simulator's Features menu and iOS Settings → Accessibility were inspected during root acceptance and exposed no VoiceOver control. A supported VoiceOver-capable device/control path is needed. Named controls, roles and readable large text do not substitute for spoken traversal.

Live mutation-dependent behavior was intentionally not performed. Local fixture meanings and Wrap Up toggles are fixture-verified only. Loading, offline, server errors, all completion states and full visual/semantic coverage are outside this bounded repair and remain in the parity program.

Independent source and evidence review initially inspected the six-file implementation delta and the first nine published screenshots. It found no new blocker in those scoped repairs. The later executed UI test and full-sequence manual reproduction exposed the additional Lesson transition failure documented above. That finding supersedes any broader acceptance inference from the earlier review. Extra Study and VoiceOver gaps remain open.
