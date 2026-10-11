# COMMUNITY-041 first native candidate — not accepted

Manual Computer Use, 2026-10-11 12:58–13:02 UTC. Source `b34de1ff`, strict fixture
build and installed debug library SHA256
`33746845c94a5926e033f81303460a07389a62a10ed92a13e69bb928bb17dd9c`.
Owned iPhone17 Simulator67109 / iOS26.0.1 /23A8464, portrait, Light/default.
PID1641, argv `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded`; all three deny-all/test/run-ID guards
checked separately before input. Namespace
`community041-20261011-composer-light-default-01`, no reset or spoiler overlay.

The app opened Community. I tapped actual topic1003, then Reply to post1. The
body was empty. Hardware `typeText` of a mixed Unicode sample produced only
`Before. `; Cmd+A/paste did not insert the requested sample. These are input
limitations, not successful Unicode typing. Native AX setValue then selectText
visibly entered/selected `Before 日本語 👩🏽‍💻 answer After`. Screenshot00 at
12:59:51Z shows the middle phrase selected. Insert spoiler rejected it with
cursor/selection guidance (01,13:00:28Z). Do not relabel this as a successful edit.

One real hardware `!` edit after coordinate refocus changed the native value.
Repeating selection and Insert spoiler then produced exact
`Before [spoiler]日本語 👩🏽‍💻 answer[/spoiler] After!`. This supports the
hypothesis that AX setValue had changed UIKit text without publishing the draft;
there is no delegate trace, so the cause is not runtime-proven. The stale-text
guard was not removed. Native refocus retained the inner selection. Showing the
software keyboard through the observed Simulator Keyboard control/shortcut
exposed no keyboard Done button in either pixels or fresh AX (02,13:01:42Z).

One Cmd+Z removed only the tags, preserving Unicode/surrounding text/`!`, but
the keyboard also disappeared (03). This is not accepted focus behavior. No
Reply, Create, Save, Discard or live website write action was activated.
Cancel/reopen/relaunch, remaining editors, redo, IME, locks, four appearances,
orientation and spoken VoiceOver remain unverified for this candidate.

The bounded next candidate separates UIKit body responder intent from the
unassociated SwiftUI FocusState, retaining SwiftUI focus for native title fields,
and adds a native input-accessory Done control. The source explanation is an
inference from the public focus boundary and observed disappearance, not an SDK
trace. It requires fresh compilation and the same manual replay before acceptance.

Screenshot paths are `simulator/COMMUNITY-041-00-*` through `03-*` in this packet.
Official comparison: [public guidance](website-observation.md); authenticated
editor behavior remains unobserved. All screenshots contain synthetic data only.
