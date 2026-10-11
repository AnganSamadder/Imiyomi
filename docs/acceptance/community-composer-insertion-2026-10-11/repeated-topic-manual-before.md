# COMMUNITY-041 repeated-topic baseline — before single presenter

2026-10-11 approximately14:27–14:30 UTC. These are actual Computer Use controls,
not XCUITest. iPhone17/iOS26.0.1 (23A8464), owned Simulator67109, Light/default,
upright portrait. Installed pre-repair product is `2f715f0c`, exact debug SHA256
`57c01b84ce3307827294d4303c982bf7fdd2916fe06f88c281d7b7f9697c3df0` in app container
`827D10C7-21C1-46BD-B528-A38A0BDE63C5`; current repository is later `a332aeff`.
This evidence does not test that new presenter.

Fresh namespace `community041-20261011-repeated-topic-before-01`, guarded PID32876,
arguments `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded`, environment `WANIKANI_UI_TESTING=1`,
`WANIKANI_NETWORK_DENY_ALL=1` and the exact run ID. No real credentials,
production dependencies or live mutation were allowed.

## Fixture preparation

Root read actual `CommunityNavigationStorageOwner` directory/scope hashing and
`CommunityNavigationPersistence` version1 decoder before preparing the data.
Only a new, previously absent fixture navigation file was added with apply_patch;
no existing namespace, draft, transaction or live-account file was modified.
The complete synthetic seed is `fixtures/repeated-topic-before-navigation.json`:
two equal topic1003 frames, first `topReplies`, last `all`.

Exact run digest `640daa3db416d978dc841707f3fac92ac1e1ed3706e9f52a5d7bb15817307408`,
scope `fixture.community041-20261011-repeated-topic-before-01`, scope digest
`dfd29ab47d545c735a046916cbb0b64031efd73ca15cc98173b078dad7596f62`.
Seed location is the owned app data container's `Library/Application Support/
WaniKaniFixtureCommunityNavigation/<run digest>/<scope digest>.json`.
Repository and installed seed SHA256 both initially matched
`527377fc6dab0ef8265373c03444c830b69e788007e31e836901eabb34752e51`.
This is controlled fixture input, not app-observed durable saving proof.

## Actual controls and outcomes

| Screenshot UTC | Navigation / controls | Expected / observed | Screenshot under `simulator/` |
| --- | --- | --- | --- |
| 14:28:12 | Launch → restored last equal topic1003/All; Edit Post1; tap body; cursor after `post.`, type `!`; select `fixture`, Insert, Undo/Redo; native Done | One visible editor opens. Exact `Deterministic [spoiler]fixture[/spoiler] post.!`, original unchanged. No visible duplicate-sheet failure reproduced. No Save. | `COMMUNITY-041-45-repeated-topic-before-tagged-draft.png` |
| 14:28:55 | Cancel → visible last topic; reopen Edit Post1 | One visible editor restores exact tagged draft. No automatic re-presentation after Cancel was observed. | `COMMUNITY-041-46-repeated-topic-before-cancel-reopen-exact.png` |
| 14:29:56 | Attempt header swipe (no observed dismissal; not diagnosed); explicit Cancel → topic; actual Back pops one frame | Expected earlier topic's independent Top Replies projection. **Fixture failure:** “Couldn’t Safely Display Top Replies.” Stored file now has exactly one topic1003 `topReplies` frame; the pop/filter was preserved, but its fixture content could not load. | `COMMUNITY-041-47-repeated-topic-before-pop-top-replies-unavailable.png` |

## Cause and acceptance before fixture change

Source `RootAppRuntime.swift` `FixtureCommunityRepository.fetchTopic(id:filter:)`
only admits Top Replies for paritytopic9001 or the read-only spoiler overlay.
Ordinary writable1003 therefore throws `DiscourseError.invalidResponse` on the
restored first frame. This is a fixture platform gap, not a proven server/native
filter defect or duplicate-sheet failure. Do not mark independent filter content
or the new single presenter verified from this baseline.

Required repair: ordinary `communityLoaded` writable1003 needs a declared local
Top Replies projection preserving its topic identity, full known stream, raw post
and permissions, without new selectors, writes or production transport. Other
unsupported fixture IDs must remain unsupported; spoiler overlay and9001 fixtures
must keep their existing branches. One root repository contract should verify
All→Top→All and zero external/mutation records. Then repeat actual Back→earlier
Top, editor reopen/Cancel and same-namespace relaunch on the committed candidate.
Native verification remains storage-blocked. The focused test can be authored,
but no native failing-before result is claimed: the manual failure47 is the
closest executed check under the test-driven-development applicability gate.

Website comparison remains the dated signed-out Helium public guidance in
`website-observation.md`; it does not expose authenticated repeated-editor state.
Spoken VoiceOver, appearance repetition and successful swipe remain unverified.
No live write, Save, Discard, reset or new push occurred.

## Technical Analysis

Problem: the repeated-frame test reached an unsupported local Top Replies read.

Solution: preserve that failure, keep the source-only ownership ambiguity distinct,
and add the narrowly required fixture projection before native presenter replay.

## Narrow fixture candidate, 2026-10-11 14:39 UTC

Added a local Top Replies projection only for ordinary `communityLoaded` topic
1003 without the spoiler overlay. It retains the All topic metadata, known post
stream, original post/raw body and permissions, but returns only the first post.
This is declared synthetic content, not a claim about live reply ranking.
The existing full read performs the single read preparation. Other IDs, the
spoiler overlay and the paritytopic9001 branches are unchanged.

One focused root-factory contract exercises All → Top → All, preserved metadata,
known stream/raw body/edit permissions, unsupported1004 refusal and empty local
mutation/edit/external-request records. `swiftc -frontend -parse` for the changed
runtime and test files, and `git diff --check`, exited0. **Syntax only:** neither
native typechecking nor this test has run. Disk remained2.7GiB; the earlier native
job consumed its remaining margin, so no speculative retry was started.

The installed binary remains `2f715f0c`. Neither this fixture candidate nor
`a332aeff`'s single Hub presenter is installed or manually accepted. Required next
check: build committed candidate, same preserved namespace → Retry Top Replies
→ editor/Cancel/reopen → reconstruct the repeated frame journey through manual
navigation → Back to earlier filter → relaunch, then appearance/semantic review.
Do not promote COMMUNITY-041 from these source checks.
