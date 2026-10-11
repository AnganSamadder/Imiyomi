# COMMUNITY-041 final-candidate artifact review

Reviewed 2026-10-11, 14:17 UTC. Candidate: `2f715f0cf9c6a4af242ef147d6b2498f1ec7b8d5`.

## Scope and result

Scoped clear for the visible candidate states; COMMUNITY-041 remains partial. No new product layout defect warrants a speculative source change. One evidence wording clarification remains for capture21, below. This is independent artifact review, not another Simulator run or source review.

Evidence root: `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/community-composer-integrated-20261011/docs/acceptance/community-composer-insertion-2026-10-11`.

I inspected all 24 original PNGs numbered21–44 through `view_image` at original resolution. No resizing, editing or replacement images were used. I read `manual-continuation.md` through row42, the README and `website-observation.md`, including the final-candidate read-only Helium comparison at14:14 UTC. Rows43/44 were supplied by root's contemporaneous interaction report; their durable log was still being appended at review time. Earlier failed artifacts were not re-reviewed or overwritten.

The log ties these captures to iPhone17/iOS26.0.1 (23A8464) and matching installed debug SHA-256 `57c01b84ce3307827294d4303c982bf7fdd2916fe06f88c281d7b7f9697c3df0`. I did not independently run or revalidate that binary or its network guards.

## Pixel and semantic observations

Numbers below map directly to `simulator/COMMUNITY-041-<number>-*.png` in the evidence root.

| Originals | Visible result and evidence boundary |
| --- | --- |
| 21 | New Topic Light/default shows body caret, entered `?`, raw tags and native Done. Title is still `Fixture spoiler topic!`, without the later `T`. The image is an intermediate capture, not the final state of every action in its row. |
| 22 | Dark/default shows title ending `!T`, wrapped first line, second-line `?D`, complete insertion guidance/category/status/Discard. No caret or Done accessory remains. |
| 23–24 | Dark/AXM and Light/AXM preserve their documented raw body changes. Category and Discard are individually visible; status continues below the viewport. This is not proof of a broken scroll view or permanent clipping. The unsuccessful wheel/drag outcome remains recorded. |
| 25–27 | Reply's Unicode, emoji, multiline raw text and nested tags remain visible as expected. Deliberately typed `R` changes the last closing tag to `[/spoilerR]`; this is test input, not an insertion defect. In26, the editor's upper text is outside its internally scrolled viewport and its final line is visible. This does not prove outer-form pointer scrolling. |
| 28–30 | Edit Post keeps the original `Deterministic fixture post.` separate and unchanged while the draft gains the logged letters and nested wrappers. Full guidance and Discard are separately readable in the AXM scrolled views. Header material behind the navigation bar is ordinary offscreen content, not evidence of lost text. |
| 31–32 | Draft ending `post.I` and nested `fixture!AL` wrappers match before/after the logged interruption. Original remains unchanged. These images corroborate the log's restoration result; they do not alone prove process termination or absence of dispatch. |
| 33–34 | Landscape Edit Post begins with formatting below the viewport; subsequent activation reveals the full Insert control, selection guidance and native Done. Raw draft is unchanged. The guidance correctly asks for a cursor or continuous selection after a rejected unreported selection. This is reachability, not successful landscape insertion. |
| 35 | Light/default Reply preserves the visible prior tags, Unicode and newline around the newly typed `i`; the completed Undo result matches the recorded baseline. |
| 36 | Corrupt New Topic shows `Frozen fixture body`, dimmed insertion/Create and the full ledger-corruption warning. The body-refusal claim comes from attempted typing in the manual log, not disabled-looking pixels alone. No all-controls-disabled claim is justified. |
| 37 | Reply corruption alert is legible, contains preservation/reset guidance, and exposes Keep Quarantined separately from destructive Reset Draft Storage. No editor is shown. No reset was claimed or needed. |
| 38 | Corrupt Edit Post retains `Deterministic fixture post.!`, unchanged original, dimmed insertion/Save and full validation warning. This supports the recorded refusal result. |
| 39–40 | Pending New Topic retains `Frozen [spoiler]pending[/spoiler] body` and title across relaunch. Initial selected text does not imply editable text. Post-relaunch warning and Reconcile Result fit; Create/insertion remain unavailable while Cancel becomes available. |
| 41–42 | Pending Edit Post retains the exact visible draft and original across relaunch. Saving-state controls become a reconciliation state with readable warning/action, not an automatic success. No unexpected appended test text is visible. |
| 43–44 | Dark/AXM and Light/AXM after category activation show complete insertion guidance, No category, the full three-line local-draft status and Discard as separate readable elements. Raw body matches24. This resolves footer reachability through the recorded category interaction; it does not retroactively pass wheel/drag scrolling or show the offscreen title. |

New Topic, Reply and Edit Post each have bounded captures across Light/default, Dark/default, Light/AXM and Dark/AXM. The corrupt/pending states are only Light/default. This is not every-state-by-mode certification.

## Claim accuracy and remaining gates

- Clarify row21's screenshot stage: the pixels precede the later Done/title-`T` actions. The global statement that every listed interaction occurred immediately before capture is too broad for this row. Later22 corroborates title-`T` persistence, but21 should not be cited as a post-Done screenshot.
- Append exact43/44 steps/time/source to the durable manual log and update only the specific footer reachability gate. Preserve23/24 as earlier unverified direct-wheel/drag evidence.
- Captures do not establish raw UTF-16 bytes, callback order, request counts, no redispatch or network isolation. Those claims need the focused contracts and recorded guarded interaction evidence. I did not run or newly certify automated tests.
- No software keyboard key rows appear in these final PNGs. Actual Next/Return actions are supported by the manual narrative; keyboard disappearance alone is not focus-loss proof. Visible caret/accessory and subsequent entered text must remain part of that narrative.
- The final website record is a signed-out, read-only Helium observation of public spoiler guidance. It supports raw spoiler semantics and the documented native button adaptation, not authenticated editor parity. Full formatting, Hide Details composition, mobile website interaction and live transient behavior remain incomplete/unobserved.
- Spoken VoiceOver, successful selected-text insertion in landscape, complete advertised orientation contract and nested/repeated-topic ownership remain open. The log correctly retains the upside-down-orientation discrepancy. No direct-pointer scrolling or every-control-family accessibility pass is awarded here.
- No secrets, email addresses, credentials, owner account details or personal content were visible in the 24 native originals. The text is synthetic fixture content. No contrast ratios were measured in this pass; readable pixels are not a WCAG certificate.

## Technical Analysis

Problem: distinguish real lost/clipped content from intermediate captures, nested scrolling and unverified input paths without overstating fixture or website evidence.

Solution: compare every final-candidate original against the exact interaction record and inspect preservation, hierarchy, visible locks and reachability separately. The later category interaction supplies concrete AXM footer evidence; it does not require a guessed layout fix. Remaining gaps stay explicit. No product/shared edits, UI actions, builds, tests, network calls, commits or pushes were performed by this review. Used the code-review skill's evidence and scope discipline.
