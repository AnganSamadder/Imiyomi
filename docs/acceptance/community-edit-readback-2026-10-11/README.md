# COMMUNITY-017 — fixture-only plain post readback

Written before implementation on 2026-10-11. Base `8f02309db0ea1d97667aa84c80d6d69a3062711e`, branch `feat/community-edit-readback-20261011`.

## Evidence and scope

The [existing Helium record](../community-composer-insertion-2026-10-11/website-observation.md) observes signed-out public topic76043, post hierarchy and composition guidance, not an authenticated editor or accepted edit. No live edit will be performed. [Manual83–84](../community-composer-insertion-2026-10-11/manual-color-correction.md) records a synthetic accepted receipt followed by the original reader body. This slice repairs the local read projection only; root must wire its admitted fixture factory and owner-safe accepted refresh, build, manually exercise and compare again.

Primary ID COMMUNITY-017 remains partial. Topic metadata edits, production editing, server Markdown cooking, formatted readback under COMMUNITY-041, search/feed projections and all manual/visual gates are outside this source slice. Escaped plain-text rendering is an explicit local fixture contract, not a Discourse cooking implementation.

## Five acceptance checks

1. The explicitly scoped Topic1003/Post1 retains its existing seed `Deterministic fixture post.`. A validated accepted plain-body edit changes both reader cooked text and raw Original used by the next edit. Other post metadata stays unchanged.
2. Pending, rejected and response-lost-not-accepted records do not change the body. Reconciliation and exact-identity retry can produce one accepted value; repeated receipt lookup does not dispatch another edit.
3. Only the explicitly supplied topic/post allocation projects accepted values. Root must admit writes exclusively for Topic1003/Post1 and refuse other post/topic editors while the opt-in is active: post-only recorder records and equal raw strings cannot establish topic provenance. Accepted edits must form an exact original-body chain from the unchanged seed. Out-of-scope records, corrupt/mismatched accepted records and seed drift throw rather than silently projecting or resetting evidence. Other topics/posts remain unchanged. This root-directed refinement supersedes the initial unique-seed idea before implementation or test execution.
4. Reconstructing the recorder from the same isolated storage restores accepted values and the next edit's original. No schema/key/outcome/guard change, global defaults, production client, session, token, transport or singleton is introduced.
5. The read decorator retains baseline read/filter/pagination behavior, never adds write capability and does not fabricate absent posts or topic metadata. Root owns live leaf refresh, stale-read supersession, snapshot integration and native error presentation. Cheap domain results do not establish those gates.

## Verification status

`domain-red.log`: the initial one-method test executed against an explicit no-op projection and the unchanged real recorder. It failed on exactly the two expected stale-body assertions (raw and cooked). This is a contract-level reproduction of the missing projection, not a rerun of the native bug. Initial test compilation required adding the actual Topic initializer's `postsCount`; that setup error is not counted as RED.

`domain-green.log`: seven focused Swift Testing methods passed after implementation: accepted raw/cooked/re-edit content, unaccepted ambiguity/reconciliation/retry, held pending write, compound read scope/accepted chain, same-storage restoration/literal escaping/idempotent receipt, corrupt/mismatched ledger and filtered/paged read delegation. No tests were added for static labels or private fields. Syntax parsing of the three source/test files and `git diff --check` passed.

Harness: Apple Swift/Swift Testing1085 on host arm64e macOS. Exact `DiscourseContracts.swift`, `DiscourseError.swift` and `CommunityRepositoryProtocol.swift` compiled into a tiny WaniKaniCore module; exact editing contracts and new readback file compiled into WaniKani. The new test file was linked with Swift Testing and a small runner. No extracted source/stubs replace the recorder or projection. Test-only read source supplies deterministic metadata; UUID-scoped synthetic UserDefaults suites exercise real recorder persistence without accessing the owner account. Unique scratch/results path: `.local/edit-readback-checks`. No SwiftPM/Xcode/Simulator job ran. A preliminary attempt referenced the optional advanced-search protocol declared in the implementation module; that unnecessary conformance was removed to preserve the admitted base fixture's actual protocol set, not imported through production implementation.

Executed test commands after module compilation:

```sh
.local/edit-readback-checks/readback-tests
swiftc -frontend -parse apps/ios/WaniKani/FeaturesApp/Community/Support/CommunityEditingContracts.swift apps/ios/WaniKani/FeaturesApp/Community/Support/CommunityEditingFixtureReadback.swift apps/ios/WaniKaniTests/RepositoryTests/CommunityEditingReadbackTests.swift
git diff --check
```

These results establish the scoped domain contract only. No existing broad app suite or native test ran. Root still owns every Simulator/Helium/Xcode action, shared factory/Hub/project/index edit and final comparison.

## Root integration handoff — mandatory safety prerequisites

Root integration acceptance, recorded before wiring: only the opted-in local
communityLoaded factory may decorate reads. Non-fixture, duplicate and conflicting
selectors must fail before production construction. The hub must deny metadata
and non1003/1 post editors before presentation, including caller-supplied stale
posts. On actual sheet dismissal after success, refresh only the exact captured
navigation path's still-visible leaf, cancel/supersede older reads, and preserve
the receipt if loading fails. No refresh on Cancel/pending/ambiguous or on a
different path. The ordinary factory and production editing stay unchanged.

- Register the two new Swift files (support/test) in root's project workflow. Root chooses a fresh namespace; do not reuse/reset old fixture stores or alter their keys.
- Opt-in flag `-FixtureCommunityEditReadback` remains **proposed, not currently admitted**. Root must reject non-fixture/non-communityLoaded and conflicting read-script/spoiler selections. Construct `CommunityEditingFixtureReadback(topicID: 1003, postID: 1, originalBody: "Deterministic fixture post.", recorder: communityEditingRecorder)` and wrap only the local base with `CommunityEditingFixtureReadbackRepository(base: base, readback: readback)`.
- **Before wiring readback, root must restrict both post and topic edit admission in this opt-in to Topic1003/Post1.** No other topic/post metadata editor may submit. Post-only ledger entries do not carry topic provenance, so equal raw strings or the read-side scope cannot substitute for this admission boundary. The new API intentionally does not change that persisted schema. Ordinary fixtures and production remain unchanged.
- On accepted editor dismissal, root's single presenter should request a visible-leaf/source-safe read and supersede any pre-acceptance in-flight read instead of joining it. Do not reuse the pre-success cleanup hook or just overlay a transient result in the view. Preserve the accepted receipt if the read fails; do not automatically resubmit. Root tests the wrong-leaf/stale-read race using existing loader generations.
- Projection expects the underlying declared seed's raw body on every scoped base read. Any base seed drift, broken accepted-original chain, foreign accepted record or corrupt ledger throws. A filtered page omitting the allocated post stays omitted; projection never inserts it. The real root decoder/UI must present these failures honestly.
- The new file copies all current CommunityPost fields while changing raw/cooked body only. If root integrates Poll metadata later, preserve that added optional field in this copy as part of the integration review. No revision/date or server acceptance metadata is fabricated.
- Plain-text escaping deliberately leaves Markdown/spoiler syntax literal. Use `Readback verified.` in this journey. Do not certify COMMUNITY-041 formatted readback or call this a server cooker; those require a separate authoritative cooked-response contract.

Manual gate: fresh guarded namespace → Topic1003 → Post1 Edit → change body → uncertain submission → Reconcile → Retry → Done → exact new reader body → reopen Edit and verify new Original → Cancel → same-namespace relaunch/reentry → retained new body. Check four appearance/text modes, readable failure/receipt, keyboard and VoiceOver; compare read-only official structure again. All of this remains unperformed by this worker. Production editing remains disabled and no live mutation is permitted.

## Technical Analysis

Problem: the accepted fixture ledger and reader seed are disconnected; receipts do not imply content readback. The proposed solution reads a validated accepted-only snapshot into one explicitly allocated plain-text fixture post, preserving compound identity and the real-account mutation boundary.

## Root continuation — 20:12 UTC

The earlier handoff describes prerequisites, not the current wiring status. Root
committed the admitted factory, compound editor/receipt scope, and actual
sheet-dismissal refresh at `fd4fc389`. The focused strict app build exited0 and
was installed; debug binary SHA256
`91389d57d0006b152be3013ea5f456cafb6d22832dc3e60ba779bb3bc55846d1`.
The complete quiet build log is empty, as expected for this successful invocation;
it is retained as `native-app01-complete.log`.

Manual fixture launch used iPhone17/iOS26.0.1 (23A8464), portrait, Light/default
text, namespace `community017-readback-20261011-2005-01`. Actual argv admitted
UITesting/FixtureAccount/authenticated/communityLoaded/readback/hold-first-request;
the three process guards were checked (`WANIKANI_UI_TESTING=1`,
`WANIKANI_NETWORK_DENY_ALL=1`, matching run namespace). Today → Community →
Topic1003 reached the native reader and showed topic-metadata editing unavailable.
No Edit/Save/Reconcile/Retry was performed in this root attempt. Wheel and upward
drag inputs did not visibly expose the post Edit control; app AX subtree was
unavailable after the preceding XCUITest. Input-bridge versus app-scroll cause is
unknown. Screens `simulator/COMMUNITY-017-00-local-readback-hub.png` and
`simulator/COMMUNITY-017-01-topic-scroll-boundary.png` preserve this boundary.
Independent manual QA now owns the same guarded process/device; no reset,
uninstall, production dependency, account write or accepted readback is claimed.

Signed-out official topic76043 was rendered through Helium at20:02 UTC, recorded
in `website-observation.md`. Final native comparison remains pending. Three
actual-VM lifecycle tests were integrated at `01515548` and registered; they have
not yet executed. Root-factory tests likewise remain unexecuted. Whole
COMMUNITY-017 and COMMUNITY-041 stay partial.
