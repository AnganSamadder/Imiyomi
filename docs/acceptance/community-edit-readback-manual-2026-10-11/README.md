# Community edit readback: manual entry blocked

Independent manual Computer Use, October 11, 2026, approximately 20:10–20:11 UTC.
Result: Post 1 Edit was not reached. Three scrolling inputs produced no visible
movement. This is an unresolved manual input boundary, not a confirmed app
scrolling defect or a COMMUNITY-017/041 acceptance pass.

## Provenance and safety

- Evidence worktree HEAD at entry: `fd4fc389d61e9914fe96f04312433c03725d92c5`.
- Root reported matching installed debug SHA256
  `91389d57d0006b152be3013ea5f456cafb6d22832dc3e60ba779bb3bc55846d1`.
  This worker did not build, install or independently hash that binary.
- Owned device: `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, reported iPhone 17,
  iOS 26.0.1/23A8464. Read-only device listing mapped it to the booted Simulator
  window named `WaniKani Platform Gate 20260924`, runtime identifier iOS-26-0.
- Existing process PID 89202 and namespace
  `community017-readback-20261011-2005-01` were retained throughout.
- Filtered process inspection confirmed only the expected relevant values:
  `-UITesting`, `-FixtureAccount`, `-FixtureAccountAuthenticated`,
  `-FixtureAccountScenario communityLoaded`, `-FixtureCommunityEditReadback`,
  `-FixtureCommunityEditHoldFirstRequest`; `WANIKANI_UI_TESTING=1`,
  `WANIKANI_NETWORK_DENY_ALL=1`, and the exact run ID above. Raw environment or
  unrelated process arguments were not printed or saved.
- No editor opened, text changed, Save/Retry/Reconcile pressed, process relaunched,
  appearance changed, device reset, service changed or live website action taken.

## Actual manual inputs

All UI actions used CUA against the verified owned Simulator window. Coordinates
below are CUA window coordinates from its 746×1658 screenshot, not device pixels.
The native app AX subtree was unavailable: only Simulator window/menu/toolbar
controls were exposed. No post-control AX identification or VoiceOver result is
claimed.

Initial visible state: Community Topic sheet, `Fixture latest topic 3`, `2 shown
of 23 posts`, topic metadata and `Show Top Replies`. Post 1 showed `fixture-user`,
`2 likes`, `Deterministic fixture post.` and Reply at the bottom. Edit was below
the visible area. The topic-level editing-unavailable explanation is not evidence
that the separately admitted Post 1 editor is unavailable.

| Input | Verified result |
| --- | --- |
| `sim.scroll([363,1150], 'down', 1)` | Fresh AX read unchanged; screenshot retains identical header/metadata/Post 1 position. |
| `sim.drag([375,1400], [375,710])` | Fresh AX read unchanged; no visible upward movement of topic content. |
| Simulator window's exposed `Raise` action, then `sim.drag([360,1000], [360,520])` | Window remains owned target; fresh AX and screenshot still show the same topic position. Edit remains unreachable. |

No further rescue actions or alternate UI-input mechanism were attempted. Root
authorized a read-only screenshot export after these real CUA interactions.

## Original capture and handoff

File: [Post 1 scroll boundary](simulator/COMMUNITY-017__fd4fc389-post1-scroll-boundary__20261011.png).
Original 1206×2622 PNG, sRGB, 764728 bytes; exported using
`simctl io 67109B9F-D2FE-42FD-83E0-92AAE86306DD screenshot` to this owned path.
SHA256: `5dc6c16187b3c29112ddaf9ee0e0185a76b6798633a33ee487e3f284af64e640`.
The capture was read back and visually checked. It records the final viewport,
not the duration or successful delivery of a touch gesture.

UI/Helium/Simulator lease was returned to root at 20:11:52 UTC before report writing.
At release the same PID/namespace remained on Topic 1003 with Post 1 at the bottom;
no pending edit or mutation was initiated by this worker.

## Source fact and remaining gates

A permitted narrow read after lease release found `CommunityTopicDetailView`
uses `AppScreen` (`CommunityHubView.swift:8419`). `AppScreen` contains a normal
vertical `ScrollView` with indicators hidden and bottom padding; its safe-area
overlay explicitly disables hit testing (`SharedApp/AppComponents.swift:55–115`).
The available Post Edit control is a Button with minimum height 44
(`CommunityHubView.swift:9182–9190`). These facts do not establish whether the
failed manual inputs reached the scroll view, nor explain the failure.

Unverified: editor reachability, plain `Readback verified.` input, held Save,
same-namespace relaunch without hold, frozen editor, Reconcile/notAccepted/Retry,
accepted body and receipt in reader, Original/reopen/Cancel, persisted reentry,
four appearance/text modes and spoken VoiceOver. The optional signed-out Helium
reference was not revisited after the entry boundary blocked this run. Existing
root/unit evidence is not substituted for these manual gates. No inventory
verdict, exclusion, canonical status or source file was changed.

Technical Analysis: the viewport did not respond visibly to one wheel input and
two upward drags, preventing this worker from reaching the scoped editor. Cause
remains undetermined between input delivery and app behavior. Evidence preserves
that boundary without claiming a product defect or readback acceptance.
