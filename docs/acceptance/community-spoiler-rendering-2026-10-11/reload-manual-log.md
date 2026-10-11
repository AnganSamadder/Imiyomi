# COMMUNITY-040 — manual replacement reload

2026-10-11, 11:40–11:41 UTC. Same committed app source d7a6cb3a and
installed compiled library834563c1705ac7cfa3f37978d3b6c1dffc23cd09609ddb4d62e560150e5aa2d4.
Owned iPhone17/iOS26.0.1/23A8464, device67109B9F-D2FE-42FD-83E0-92AAE86306DD.
Light/default text, normal portrait, software keyboard off.

Guarded static process51819 was terminated without resetting its namespace.
New namespace `community040-20261011-reload-manual-01`, process55744, explicit
UITesting/FixtureAccount/FixtureAccountAuthenticated/communityLoaded/
FixtureCommunitySpoilerContent reload-once. Process argv and all three environment
guards were verified before manual input. No reset/reseed, live authentication,
production dependency or external request. Namespace nonexistence was not checked
before launch; fresh startup showed the ordinary Community hub, not a restored topic.

Actual Computer Use steps: open Latest topic1003, inspect revisionA/two posts/
Japanese Language/four concealed controls, tap first Reveal. Then tap Show Top
Replies (one second post, concealed), Show All Posts (two posts, revisionB, all
concealed), first Reveal, then Hide. Fresh AX/pixels followed each action.

| Capture UTC / path under simulator | Expected / observed |
| --- | --- |
| 11:40:37 / COMMUNITY-040-18-reload-revision-a-revealed-light-default.png | Initial first answerA revealed; other spoilers remained concealed. Pass within boundary. |
| 11:41:07 / COMMUNITY-040-19-reload-revision-b-revealed-light-default.png | Reloaded same post940401 had revisionB and started concealed. Deliberate Reveal showed Synthetic replacement answer, not answerA. Pass. |
| 11:41:24 / COMMUNITY-040-20-reload-revision-b-concealed-light-default.png | Hide removed replacement answer from pixels/AX; surrounding text and revisionB remained. Pass. |

The filter transition removes/remounts the first post. This does **not** prove
HTML-only replacement in a retained renderer instance or replacement with a
different post ID. Those checks remain unverified, as do transient preparation,
direct touch scrolling and spoken VoiceOver. No keyboard or submission action
was needed. All write controls stayed disabled and were not activated.
Website comparison remains the before/after read-only Helium reader record in
website-observation.md; no official post was edited to manufacture replacement.
Independent review of these three new images is separate from the original18.
Whole COMMUNITY-040 remains partial; no exclusion approved.

## Spoken VoiceOver availability check — approximately11:44 UTC

Guard55744 rechecked. Opened owned Simulator Settings app, then manually tapped
Accessibility through Computer Use. Its full visible Vision section and AX expose
Hover Text, Display & Text Size, Motion and Spoken Content, but no VoiceOver entry.
Original `simulator/COMMUNITY-040-21-simulator-vision-settings-no-voiceover.png`
records that local system surface, not an app parity pass. No Settings control was
changed, no sign-in/permission prompt accepted and no host accessibility setting
altered. Spoken Content is not treated as VoiceOver. Current tooling does not expose
an audible VoiceOver test on this device: blocked-verification, not an exclusion.
Relaunch command resumed existing guarded55744; fresh native AX showed topic1003,
revisionB, all concealed controls and category intact. No reconstruction/reset.
