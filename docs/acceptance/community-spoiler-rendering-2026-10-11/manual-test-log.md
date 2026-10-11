# COMMUNITY-040 manual Simulator log

App commit: `d7a6cb3a0f1273937dcc4e9f4f828a4877dc167b`. Root source integrations
5f99c6cb/30d63d28, fixture be8129d2, explicit app-source registration d7a6cb3a.
Owned device67109B9F-D2FE-42FD-83E0-92AAE86306DD: iPhone17, iOS26.0.1/23A8464.
StrictFixtureAudit built and installed app-code `WaniKani.debug.dylib` SHA256:
`834563c1705ac7cfa3f37978d3b6c1dffc23cd09609ddb4d62e560150e5aa2d4`.
This is the compiled library, not the launch stub. Installed bundle:
`B4E722BA-0F0B-4088-95B2-6168674686FB/WaniKani.app`.

Fresh manual namespace `community040-20261011-static-manual-01`; no prior matching
filename found in owned Simulator data, no reset/reseed. Arguments: UITesting,
FixtureAccount, FixtureAccountAuthenticated, FixtureAccountScenario communityLoaded,
FixtureCommunitySpoilerContent static. Before interaction and reconstruction,
process argv and the three guards were checked: UI_TESTING=1, NETWORK_DENY_ALL=1,
UI_TEST_RUN_ID exact namespace. PIDs48118→51819. No real token, account session or
production runtime launched. Software keyboard remained off; this reader has no
editable field. All mutations below are local view state/navigation, not writes.

Method: actual native Simulator Computer Use taps, native safe-link coordinate
tap, Back tap and toolbar rotation, followed by fresh AX/pixels. simctl configured
appearance/text, installed/launched/reconstructed the guarded app and exported
screenshots only after the manual interactions. These are not XCUITest actions.
Website reference for every row: website-observation.md, official76043 observed
before and again after implementation. All timestamps below are UTC, capture
file timestamps. Screenshot paths are under simulator/ with prefix
`COMMUNITY-040-` and suffix `.png`.

| State / time | Exact action and expected behavior | Observed result / screenshot basename |
| --- | --- | --- |
| First reveal, 11:18:29 | Open Latest topic1003; tap post940401 spoiler2. Only its answer should appear. | Hide/Revealed + answerA appeared; other controls concealed. `00-first-revealed-light-default`. Scoped pass. |
| Reconceal, 11:18:46 | Tap same Hide control; hidden text must leave pixels/AX. | AnswerA child removed, Reveal/Concealed. `01-first-reconcealed-light-default`. Scoped pass. |
| Independent spoiler, 11:18:57 | Tap spoiler6 while spoiler2 stays hidden. | Only answerB revealed. `02-independent-second-light-default`. Scoped pass. |
| Outer/details, 11:19:38 | Tap spoiler8, then inner-resources disclosure. Nested spoiler10 should remain hidden. | Outer answer/link/media appeared; inner details expanded, nested answer absent. `03-outer-revealed-details-open-light-default`. Scoped pass. |
| Nested reveal, 11:20:11 | Tap spoiler10, independent of open inner details. | Nested answer appeared, inner details stayed expanded. `04-nested-revealed-light-default`. Scoped pass. |
| Outer conceal, 11:20:51 | Tap spoiler8 Hide; every nested answer/control/link/media must disappear. | AX removed all eight descendants; neighboring details stayed collapsed. `05-outer-reconcealed-light-default`. Scoped pass. |
| Native link, 11:21:41 | Reveal outer again; inner/nested should reset collapsed; expand inner, tap visible safe9001 destination. | Native topic9001 opened, 5/6 posts; no browser. `06-hidden-link-native-destination-light-default`. Scoped pass. |
| Dark/default, 11:22:38 | Back to1003 (all hidden), set Dark/default, tap spoiler2. | AnswerA and Hide fit; text legible in inspected pixels. `07-first-revealed-dark-default`. Scoped pass; measured contrast pending QA. |
| Dark/AXM conceal, 11:22:55 | Set Accessibility Medium, tap same Hide. | Answer removed, larger Reveal label fits. `08-first-concealed-dark-accessibility-medium`. Scoped pass. |
| Dark/AXM reveal, 11:23:09 | Tap Reveal. | Answer wraps without clipping; Hide reachable. `09-first-revealed-dark-accessibility-medium`. Scoped pass. |
| Light/AXM conceal, 11:23:40 | Set Light, tap Hide. | Answer removed; larger Reveal fits. `10-first-concealed-light-accessibility-medium`. Scoped pass. |
| Light/AXM reveal, 11:23:56 | Tap Reveal. | Answer/Hide fit and wrap. `11-first-revealed-light-accessibility-medium`. Scoped pass. |
| Rotation, 11:24:34 | Actual Simulator Rotate while revealed, to landscape. | State retained, content/control within safe area. `12-revealed-light-accessibility-medium-landscape`. Scoped pass. |
| Landscape conceal, 11:24:51 | Tap Hide in landscape. | Answer removed, surrounding text retained. `13-concealed-light-accessibility-medium-landscape`. Scoped pass. |
| Dark landscape, 11:25:08 | Set Dark, tap Reveal. | Answer/control fit and state changed. `14-revealed-dark-accessibility-medium-landscape`. Scoped pass. |
| Opposite landscape, 11:25:36 | Continue native toolbar rotation through upside-down device position to opposite landscape. | Opposite landscape fits, reveal retained. Intermediate upside-down device held sideways app layout, not an upside-down app pass. `15-revealed-dark-accessibility-medium-opposite-landscape`. |
| Top Replies, 11:26:20 | Restore normal portrait; tap Show Top Replies then second-post spoiler1. | Only940402 shown; its own answer revealed. `16-top-replies-second-post-dark-accessibility-medium`. Scoped pass. |
| Reconstruction, 11:27:40 | Show All Posts: both posts/all spoilers hidden. Restore Light/default; reveal spoiler2, guarded terminate/relaunch same namespace. | Topic1003/two posts/revisionA restored; AX all spoilers hidden. Category label missing. `17-relaunch-restored-topic-light-default`. Spoiler reset pass; metadata gap retained. |

Additional actual observations without a separate duplicate capture:

- Initial topic AX contained four concealed controls and no answerA/B/outer/
  nested answer, hidden destination, diagram or inner-resources control. Neighbor
  disclosure collapsed. After outer re-reveal, nested spoiler and inner details
  reset concealed/collapsed. Native Back from9001 reset all reveal state.
- Initial pointer scroll and three pointer swipes produced no offset. Indexed
  native taps brought the target into view and executed it; this is not a pass
  for direct touch scrolling. Two stale AX-ID attempts failed; fresh observed
  controls succeeded. These provider failures remain explicit.
- Link container was exposed as Post links without its child action in this
  CUA tree. Actual visible coordinate tap navigated correctly; this is not proof
  of spoken link discoverability. Header Back/Done also lacked individual AX
  entries in this provider output; actual Back coordinate worked.
- Features/I/O Simulator menus were inspected for VoiceOver controls; none was
  exposed. No host VoiceOver setting changed and no audible speech observed.
  Escape during menu inspection also dismissed the Community sheet to Today;
  this is local modal dismissal, not a sign-out or account mutation.
- New observation: Japanese Language category was visible before reconstruction
  but absent after it. A separate source diagnosis is pending; no broad topic
  restoration parity pass is claimed.

Unverified: direct touch scrolling, spoken VoiceOver, same retained-view post-ID
or HTML-only replacement, reload-once UI scenario, transient content preparation,
all orientation/text-mode combinations, exact mobile website appearance, full
screen/control families. No approval/exclusion is inferred. Keyboard/answer/
submission journeys belong to their own IDs. COMMUNITY-040 verdict remains
partial, not verified. Independent artifact/contrast QA pending at this record.
