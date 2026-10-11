# COMMUNITY-040 bounded native spoiler rendering

## Current bounded evidence — October11 11:28UTC

Native product d7a6cb3a:17 distinct focused methods executed/passed across10+7
runs; complete failed pre-test attempt and exact results retained under automated/.
Manual Computer Use exercised18 captured states/actions, four appearance/text
combinations, two AXM landscapes, nested/details/link/Back/filter/relaunch.
Fresh public Helium76043 actually exercised conceal/reveal before and after;
website-observation.md documents capture omission and exact read-only scope.
See manual-test-log.md and comparison.md for direct actions and adaptations.
Independent artifact-review.md is scoped clear for originals00–17 plus a separate
reload18–20 addendum. Sampled first control/answer contrast19.431637:1 Light and
13.252737:1 Dark at default/AXM; not every-state certification. reload-manual-log.md
records the actual filter/remount revisionA→B path, not retained-instance replacement.
Whole COMMUNITY-040 remains partial: scrolling,
spoken VoiceOver, retained-instance replacement/transient gates are unverified.
Relaunch exposed missing category label, diagnosed separately. No live write or
credential exposure; all existing namespaces/source/history remain preserved.

Older sections below describe their original pre-build/source checkpoints; do
not mistake their then-pending reader observation for the current result above.

## Native source-membership correction

The first root native focused run on `be8129d2` exited65 before tests: the
application's explicit AppFlow source list omitted the new fixture helper.
The complete original log/result bundle remain in the ignored local result
directory. The correction adds that one source to project.yml and regenerates
XcodeGen output; no fixture admission or product behavior changes. Source QA of
the fixture boundary was clear before this compilation attempt. Focused native
execution and manual verification remain pending, not passed by this repair.

## Root integration and fixture gates — October 11, before native build

Root integrated the reviewed source/fix as `5f99c6cb`/`30d63d28` on protected
main `695a92f3`. Existing source dates/history remain preserved in worker commits.
The root-owned opt-in selector is `-FixtureCommunitySpoilerContent static` or
`reload-once`, explicit `-FixtureAccount` and `.communityLoaded` only. Resolve it
before run-ID storage/reset; direct fixture repository construction also rejects
invalid selection. No token, production constructor or transport is added.
Overlay only existing topic1003 with two non-sensitive posts940401/940402; keep
the ten-row feed, old9001 content, all unselected scenarios and old stores intact.
Both top-replies and all-post reads must agree with this overlay. Replacement
revision is process-local and consumed only by targeted all-post reads, never
admission/feed/other-topic reads; same-namespace process relaunch resets that
counter, not the saved account/navigation state.

Focused gates: three selector/scope/replacement contracts; seven spoiler domain
checks plus the existing six meaningful parser neighbors; existing strict root
factory isolation seam. New fixture source has syntax-only checks so far, not a
RED/pass runtime claim. Root owns project whitelist/regeneration and one Xcode
lane; independent fixture-boundary source review is pending.

Manual fresh static namespace `community040-20261011-static-manual-01` (verify
unused before launch), then a distinct reload namespace
`community040-20261011-reload-identity-01`. No reset/reseed flag. Inspect actual
Latest row1003 and fresh spoiler AX selectors. Exercise first/second/outer/nested
Reveal/Hide, inner and neighboring details, hidden native9001 link/Back, top/all
filters, four appearance/text modes, supported orientation and same-namespace
relaunch. Record concealment in pixels/AX and distinguish it from spoken VoiceOver.
Hidden nested controls must not appear before outer reveal. Route/filter/relaunch
does not prove post-ID-only replacement in a retained renderer instance; the UI
has no such control, so that precise gate stays unverified until a genuine seam
exists. Never open invented synthetic topic paths on the live site.

Fresh read-only Helium observation of an actual official spoiler toggle remains
needed; upstream source/Welcome guidance cannot substitute for it. No inventory
verdict or exclusion is promoted by source integration, compilation or fixtures.


Source baseline `e609ecb294c853cce21cf34f074073d8433d3757`. Investigation and acceptance written before implementation. This is concealed/revealed post content, not editor spoiler insertion (COMMUNITY-041) or existing details disclosures (COMMUNITY-035).

## Concrete seam at the baseline

The repository's bounded HTML tree retains tag names and attributes, including classes. `CommunityRichContent.swift` has a typed disclosure block for `<details>`, with scoped body blocks and link actions. It has no spoiler block or spoiler recognition. `processFlow` and `rawInlineText` flatten nested inline spans; `rawInlineText` also registers links into the current scope. `CommunityPostRichContentView.swift` renders text and disclosures but has no concealed spoiler state.

Consequently, adding only a visual reveal button after parsing would not safely conceal content: spoiler text could already be in visible paragraphs, links, accessibility labels, or malformed-content fallback. A reliable extension must identify the exact cooked segment before flattening, preserve neighboring content, and keep all concealed descendants/link actions scoped. Existing details semantics must not change.

## Pinned reference and remaining approval gate

On 2026-10-11, root granted this worker a limited read-only research lease. The [official Discourse plugin page](https://www.discourse.org/plugins/spoiler) links [discourse/discourse-spoiler-alert](https://github.com/discourse/discourse-spoiler-alert); that archived repository states the plugin moved into Discourse core. Research pinned core commit `9794002b7fe95cfd9d8793e25bec62b095b236dc` (commit timestamp `2026-10-06T15:21:55Z`). This upstream version is **not** established as WaniKani's deployed version.

- [Markdown cooker, lines 2–17](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/assets/javascripts/lib/discourse-markdown/spoiler-alert.js#L2-L17): allowlists `span.spoiler` and `div.spoiler`; inline `[spoiler]` emits a span and block `[spoiler]` emits a div. Recognition should use exact whitespace-separated `spoiler` class tokens on those two tags, not speculative names or runtime decoration.
- [Cooked fixtures, lines 6–17](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/spec/pretty_text_spec.rb#L6-L17): demonstrates `<div class="spoiler"><p>…</p></div>` and a `<span class="spoiler">…</span>` inside a visible paragraph. Email substitution is a separate contract, not the native post-display target.
- [Runtime conceal/reveal, lines 46–105](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/assets/javascripts/lib/apply-spoiler.js#L46-L105): begins concealed, assigns button semantics and `aria-expanded=false`, and hides descendants from accessibility. Click/Enter reveal; a later noninteractive click can conceal again. The CSS/data attributes used here are runtime decorations rather than the cooker's source contract.
- [Runtime interaction tests, lines 15–115](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/plugins/spoiler-alert/test/javascripts/unit/lib/apply-spoiler-test.js#L15-L115): repeated reveal/conceal, coexistence with details, and revealed links remaining interactive. A native explicit Reveal/Hide button is a proposed adaptation, not website behavior observed by this worker.

The worker read the pinned source through unauthenticated GitHub endpoints and made one unauthenticated public request to `https://community.wanikani.com/t/8.json`, with `curl -q` and no cookie/auth/token arguments. Only post number and spoiler-node counts were printed: post 1 contained zero cooked `span.spoiler`/`div.spoiler` nodes. No post bodies or user/account details were retained. This is not evidence that WaniKani lacks spoilers, nor a deployed-version or live-toggle verification. No upstream repository instructions/code were executed.

The markup prerequisite is satisfied for this bounded upstream-grounded implementation. Root approved the parser, renderer, focused synthetic test, and this note before product edits. Any missing live WaniKani instance remains a separate website verification gate.

Root's read-only Helium Welcome observations approximately 09:32–09:33 and 10:22–10:23 UTC documented spoiler-tag guidance and details. Actual official concealed → revealed behavior was not observed. Website state remains unverified/blocked-verification; instructions describing a feature are not its interaction evidence.

## Approved owned files

- `CommunityRichContent.swift`: narrow typed transform at the node boundary, preserving bounded parsing and link scope; no broad regex rewrite.
- `CommunityPostRichContentView.swift`: native reveal/reconceal control whose collapsed view does not instantiate concealed body/links for rendering or accessibility.
- Dedicated focused rendering/parser-state regression using synthetic markup grounded in the pinned reference; root owns scheme registration/build integration if needed.
- This acceptance note. Any root fixture adoption stays with root; no shared account model changes.

## Five acceptance checks

1. Recognized cooked spoiler markup begins concealed; surrounding visible text keeps source order and no spoiler body, image description, or concealed link label leaks into rendered/accessibility content. Unknown markup is not silently assigned speculative spoiler semantics.
2. Actual manual Reveal shows the correct body and its scoped safe links; Hide conceals it again. Multiple/nested spoilers have independent identity and native accessible action names/states. Details disclosures remain unchanged.
3. Document/post replacement and route return do not carry a revealed state to a different payload or post. No production reads/writes or outbound image loads are introduced.
4. Focused domain checks cover the demonstrated recognized-markup transformation, neighboring inline content, link isolation, malformed/truncated safe fallback, and existing details neighbor behavior. No static-label/property or broad random suite. Run a meaningful failing-before check where a cheap harness exists; do not call parse-only output a runtime pass.
5. Root manually exercises concealed/revealed/reconcealed states in Light/Dark Default and Accessibility Medium, supported orientation, and spoken VoiceOver; preserves native screenshots and a fresh read-only Helium comparison or an exact blocked official-state reason.

## Implemented behavior and native adaptations

The parser now retains `CommunityPostSpoiler` blocks and spoiler-local links. Recognition is the exact case-sensitive whitespace class token `spoiler` on `span` or `div`. Summaries/search and malformed fallback never traverse spoiler bodies. Inline wrapper segmentation retains surrounding source order; anchors follow concealed text into its own link scope. Hidden media alternatives and link labels stay in that scope. The existing non-network media policy is unchanged. A details title containing a spoiler uses only its visible text as the title; its spoiler control appears first in the expanded details body.

The native view uses a full-width, minimum-44-point Reveal/Hide button instead of web blur and text-area clicks. Hidden body/link views are conditionally absent, not blurred or opacity-hidden. Nested controls have separate local state. Post ID, source HTML, and fixture-media capability jointly own parsed-content identity; stale parsed content is not rendered for a replacement identity, and descendant reveal state resets. This behavior still needs actual Simulator interaction; code structure alone is not accessibility or restoration proof.

Inline spoilers become separate native blocks between their before/after text instead of inline blurred runs. The paragraph's order is preserved, but line wrapping and spacing deliberately differ. Native styles follow existing text/quote/list rendering; this slice does not add rich inline typography. Global post search excludes concealed text even after a view-local reveal, avoiding cross-surface disclosure without shared reveal ownership. Details disclosures remain a separate control and content model.

No shared fixture, account/root factory, project, index, navigation registry, token, production client, or transport was edited. All test markup is synthetic.

## Executed checks (not manual Simulator evidence)

The local ignored SwiftPM harness symlinks the real parser and test files. It mechanically extracts the unchanged `CommunityLinkDestination`, `CommunityLinkPolicy`, `CommunityPostLink`, `CommunityPostLinkExtractor`, and `CommunityPostTextParser` declarations from this checkout to avoid compiling or constructing app infrastructure. No mock network client or production dependency is instantiated. This is a macOS domain harness, not an iOS app build or UIKit/SwiftUI runtime test.

- Swift compiler: Apple Swift `6.2 (swiftlang-6.2.0.19.9 clang-1700.3.19.1)`; target `arm64-apple-macosx26.0`.
- Before the source change, the two initial tests ran at local `2026-10-11 06:37:30` and failed with **7 expected assertions**: concealed text leaked into public summaries/search, a concealed link appeared globally, and malformed/budget-limited fallback exposed concealed content. Exit 1 was test failure, not setup failure.
- Expanded focused tests caught a revealed-media omission introduced in the first patch. That omission was corrected; the assertion was retained.
- Six new tests cover concealment, malformed/limited fallback, inline order and scoped links/media, nested spoilers/details/list contexts, exact marker recognition, anchor-wrapped media, and title/summary label safety.
- Six existing neighbors cover collapsed/open details, details link scope, nested summary fallback scope, semantic source order, media classification, and malformed fallback.
- Focused command: `swift test --package-path .local/spoiler-harness --scratch-path .local/spoiler-harness-build --jobs 1 --filter 'CommunitySpoilerContentTests|CommunityRichContentTests.test_document_(discourseDetails|collapsedDisclosureLink|nestedDisclosureSummaryFallbacks|supportedBlocks|media_|malformedFragment)'`.
- Runtime result at local `2026-10-11 06:42:55`: **12 tests in 2 suites passed**, exit 0. Full output was read; ignored local transcript: `.local/spoiler-domain-neighbors.log`. SwiftPM emitted missing debug-module-cache path warnings during linking; the test executable nevertheless ran. One earlier SwiftPM invocation exited 139 after only `Building for debugging...`; a serial retry completed and executed the tests. No Xcode or Simulator was used to investigate the tool failure.
- `swiftc -frontend -parse` on the native renderer passed. This is syntax checking only, not type checking against the iOS SDK.
- `git diff --check` passed.
- After the final scope-preservation/test-guard edits, the same focused command ran at local `2026-10-11 06:44:44`: **12 tests in 2 suites passed**, exit 0. Transcript: `.local/spoiler-domain-handoff.log`.

### Independent review follow-up

The sole independent source reviewer found that a plain `div` wrapper inside a spoiler took the string-flattening path, removing a nested closed details control and publishing its body on spoiler reveal. Added `test_document_spoilerBlockWrapper_preservesNestedDetailsBoundary` before fixing source. At local `2026-10-11 06:52:08`, it failed with three intended assertions: before/after paragraphs were flattened together, an unsupported fallback replaced the trailing paragraph, and the expected disclosure was absent. Transcript: `.local/spoiler-wrapper-before.log`.

The fix adds structural recursion for `p`/`div` wrappers only while transforming a spoiler body. It preserves the existing details control, surrounding order, and details-local links. The previous commit remains intact. The same focused filter now runs **13 tests in 2 suites**, all passed at local `2026-10-11 06:52:33`, exit 0. Transcript: `.local/spoiler-wrapper-after.log`. This is still domain evidence only; the nested closed-details reveal must also be manually exercised in Simulator.

## Remaining manual gates / Technical Analysis

Status: **implemented-unverified**, pending root integration/build and manual validation. No whole-COMMUNITY-040, website interaction, appearance, accessibility, or parity verdict is promoted. The upstream version remains distinct from WaniKani's unknown deployed version. No approved exclusion exists.

Root must register/build the new test file and install the committed app with an admitted synthetic fixture. Exercise the five acceptance checks above in Light/Default, Dark/Default, Light/Accessibility Medium, and Dark/Accessibility Medium; check supported orientation, actual VoiceOver, selection and link reachability, independent nested reveal, route return, and replacement of both post ID and HTML. A read-only rendered Helium spoiler interaction or exact unobservable-state reason is still required. No controls have been tapped by this worker.

Admitted native selector format: `community-post-{postID}-spoiler-{blockID}-toggle`; revealed link group: `community-post-links-{postID}-spoiler-{blockID}`. Block IDs are deterministic within each parsed document, not cross-payload identifiers. Synthetic source examples are in `CommunitySpoilerContentTests.swift`; root owns exposing them through account fixtures.

- **Problem:** inline flattening lost spoiler boundaries before rendering and published concealed links and text into summaries/fallback.
- **Solution:** exact cooked-marker recognition, typed concealed blocks, scoped links/media, non-traversing summaries, and explicitly conditional native Reveal/Hide content with post/payload-owned identity.
- **Risk:** parser segmentation and nested-container rendering need independent review and native interaction. Existing details neighbors pass in the domain harness; this does not certify visual or accessibility preservation.
- **Change-safety facts:** concealed descendants cannot cross a document-summary/link-scope boundary; a replacement post/payload cannot inherit another payload's reveal state. The first has focused executable domain evidence. The second has source-level identity/cancellation guards only and remains a manual blocker. Repository searches found the enum's exhaustive production switches in the two owned files; no persisted or wire representation changes.

No live account mutation or credential access occurred. No push, Xcode build, Simulator session, Computer Use, or further website request occurred during implementation. Skills used: source-first-library-research, using-git-worktrees, test-driven-development, swift-testing-pro, swiftui-expert-skill, change-safety, code-review, and commit-work.
