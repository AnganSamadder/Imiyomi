# COMMUNITY-032 contrast follow-up — manual evidence

October11 UTC, app commit `3732f2ec3d3417ba621679c6b44ca6d118731bde`
(worker04688cb8 integrated after failure packetfedfb034). Strict build exit0,
[complete quiet output](committed-build.log) empty. Built/installed Debug dylib
SHA-256 both `dc7b77a0b0041d8ab6bfe4f5e72bb1c8408346e2d6a807a3b38d03b69e6b65e4`.
No new automated test run: rendered presentation-only fix, unchanged contracts.
One independent source/spec review confirmed roles/actions/guards unchanged and
intended palette calculations; those calculations are not screenshot acceptance.

Owned iPhone17, iOS26.0.1/23A8464, Simulator67109B9F-D2FE-42FD-83E0-92AAE86306DD.
Same namespace `community-reply-draft-manual-20261011-0823`, ordinary guarded argv
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario communityLoaded`.
PIDs2847→5321→5834. Actual argv and UI_TESTING=1, NETWORK_DENY_ALL=1, exact run-ID
checked in a separate completed call before every input/appearance/termination.
No fixture reset/production credentials/dependency or owner write. Only synthetic
local draft operations; no Reply submit/Like/Bookmark/Edit/account action.

After install, retained topic3 restored. Actual post1 Reply reopened empty body.
Actual editor click + native typeText recreated exactly:

```text
Synthetic draft for local restoration only.
Second line.
```

Software keys were absent; typeText is not claimed as software-key typing/Done.
Actual Discard opened revised confirmation, clearing editor focus/Done.

| ID / UTC | Navigation/controls | Expected / observed | Original screenshot | Result |
| --- | --- | --- | --- | --- |
| COMMUNITY-032 /09:39:49 | Topic3→post1 Reply→synthetic typing→Discard; Light/default | Full warnings, full-width named Keep and deep-red Discard labels | simulator/COMMUNITY-032-00-confirmation-light-default.png | Layout observed; rendered contrast passes below |
| COMMUNITY-032 /09:40:03 | Guarded Dark appearance | Full warnings/actions and adaptive palette | simulator/COMMUNITY-032-01-confirmation-dark-default.png | Layout observed; rendered contrast passes below |
| COMMUNITY-032 /09:40:14 | Guarded Accessibility Medium | Complete Dark larger warnings/labels, no truncation | simulator/COMMUNITY-032-02-confirmation-dark-axm.png | Portrait layout observed |
| COMMUNITY-032 /09:40:28 | Guarded Light appearance | Complete Light larger warnings/labels | simulator/COMMUNITY-032-03-confirmation-light-axm.png | Portrait layout observed |
| COMMUNITY-032 /09:40:54 | Actual Simulator Rotate toolbar; larger text | Landscape full warnings and Keep visible; Discard below viewport | simulator/COMMUNITY-032-04-confirmation-landscape-axm-before-scroll.png | Reachability unverified/failed attempts below; not orientation pass |
| COMMUNITY-032 /09:42:43 | Complete rotation cycle back to portrait; direct Keep touch(374,995), CUA screenshot coordinates | Exact body/destination retained | simulator/COMMUNITY-032-05-keep-touch-preserves-draft.png | Direct-touch Keep passes |
| COMMUNITY-032 /09:43:33 | Actual Discard; downward grabber drag no effect; exposed Sheet Grabber secondary Cancel | Accessibility dismissal preserves exact body/destination | simulator/COMMUNITY-032-06-cancel-preserves-draft.png | Accessibility dismissal passes; gesture does not |
| COMMUNITY-032 /09:44:02 | Guarded terminate/relaunch same namespace, PID5321→actual post1 Reply | Exact body/destination restore | simulator/COMMUNITY-032-07-relaunch-kept-draft.png | Restoration passes |
| COMMUNITY-032 /09:44:40 | Actual Discard→direct red action touch(372,1136)→settled topic→actual post1 Reply | Body empty, destination topic3/post1, Reply disabled | simulator/COMMUNITY-032-08-discard-touch-empty-reopen.png | Direct-touch synthetic local discard passes |
| COMMUNITY-032 /09:45:07 | Guarded terminate/relaunch same namespace, PID5834→actual post1 Reply | Empty/disabled stays cleared | simulator/COMMUNITY-032-09-relaunch-cleared-draft.png | Deletion persistence passes |

Times are native original-file mtimes converted explicitly to UTC. Four layout
observations are not four complete journeys. No answer/post submission occurred.
Only recreated synthetic local draft was discarded, recoverable by retyping above.

Scroll/gesture detail: portrait AX-target down-scroll on warning29/61 had no visible
offset with all content already fitting. In landscape, warning-target down-scroll,
coordinate down-scroll(745,547), and content upward drag(1208,638→1208,348) returned
without error but did not move content or reveal Discard. This is a failed
reachability verification, not proof the ScrollView works or a proven code cause.
Full Rotate cycle returned portrait without changing draft. Portrait grabber drag
(374,331→374,1062) also had no visible effect; exposed accessibility Cancel did work.
Coordinate touches on both buttons did work in portrait. Pressed outline was not
held/captured. Exact target-edge measurements and spoken VoiceOver remain pending.

Fresh official public Helium comparison after this fix: [comparison.md](comparison.md).
Exact official authenticated composer unavailable; no live mutation manufactured.
Whole COMMUNITY-032 partial, no exclusion/promotion. Wider topic/composer/keyboard
contrast and route states are not covered by these two confirmation styles.

## Independent native pixel measurement

Original00/01 are1206×2622, explicit sRGB. Uniform3×3 glyph interiors and solid
control fills exclude antialias edges. Linearized sRGB luminance ratios:

| Control | Light foreground/background / ratio | Dark foreground/background / ratio |
| --- | --- | --- |
| Keep Draft | (25,25,31)/white:17.4975:1 | (240,240,247)/(38,38,46):13.2314:1 |
| Discard Draft | white/(179,25,20):6.8496:1 | white/(163,25,31):7.7315:1 |

Centers: Keep foreground(704,999), background(201,976); Discard foreground(487,1215),
background(201,1186). Default visible surfaces approximately x72–1134 and y944–1089 /
1160–1306, about354×48 points at3×. This is visible size, not exact AX hit-boundary
proof. Both rendered default text pairs pass4.5:1; larger text has observed full
labels, not independently sampled ratios. Pressed outline and VoiceOver not passed.

## Technical Analysis

Explicit opaque colors replace failing system tints. Current portrait warnings and
actions fit all four modes; touch/retention/deletion controls work. Independent
default pixel ratios pass4.5:1. Landscape scrolling plus actual
gesture/VoiceOver remain open. No full-feature acceptance from the successful build.
