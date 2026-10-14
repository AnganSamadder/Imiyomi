# Related manual test log

This is a partial acceptance record, not a completed parity audit. COMMUNITY-033
and COMMUNITY-044 remain partial. No exclusion or requirement verdict changed.

All five native captures use source `1e82d34ac051dcb19fb7604926ce1eb74e6081d2`,
debug SHA256 `a3bbd13fa51338ff556f0e9ad17ee1eb47fcf552705bdc430bdc8a00d227c5d9`,
the owned iPhone 17 Simulator FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF,
iOS26.0.1 build23A8464, portrait, Light/default text. The ordinary authenticated
synthetic `communityLoaded` account launched as PID72268 in namespace
`community-related-extracted-manual-light-default-20261014-01`. Before input,
root checked the fixture marker, deny-all marker, exact namespace, actual owned
executable path and ordinary fixture arguments, and installed debug hash. No
scripted screen, production credential or live write was used.

Official comparison reference for every entry is the public guest Welcome topic8
in Helium, observed through Computer Use at09:02:30UTC on October14.
The [desktop original](website/COMMUNITY-044-related-helium-desktop-current-01.jpeg)
shows Topic, Replies, Views and Activity columns, category and closed/solved
emphasis. It does not show participant portraits or roles. Earlier responsive
evidence belongs to its original packet. The complete final native comparison
and fresh responsive observation are still pending.

| Inventory/state | UTC capture | Exact manual steps and controls | Expected and observed | Evidence | Result and follow-up |
|---|---|---|---|---|---|
| COMMUNITY-033 parent All | 2026-10-14 09:33:08 | Navigate to Community, tap fixture topic9001. | Open the parent with All posts. Observed title and5 shown of6 posts, with Show Top Replies. | [01](simulator/COMMUNITY-033-parent-all-light-default-01.jpeg) | Bounded navigation/content check passed. Whole requirement remains partial. |
| COMMUNITY-033 parent Top | 2026-10-14 09:33:18 | From parent All, tap Show Top Replies. | Show the server-ranked summary without changing Related data. Observed3 posts, IDs1/5/3 in AX, and explicit Top Replies summary. | [02](simulator/COMMUNITY-033-parent-top-light-default-02.jpeg) | Bounded mode transition passed. Sorting and whole topic behavior are not accepted. |
| COMMUNITY-044 partial Related row | 2026-10-14 09:34:03 | Target the noninteractive Related heading through AX to reveal that section. | Inspect the complete first row. Only heading, first title, SL/+2, Pinned and Closed are visible in the retained viewport. AX separately exposes latest-poster identity, supplied roles/statuses, replies,382Views, category and activity. | [03](simulator/COMMUNITY-044-heading-partial-light-default-03.jpeg) | Partial. Lower metadata is outside the screenshot. Complete row and scrolling remain unverified. |
| COMMUNITY-033 first Related child | 2026-10-14 09:35:53 | Tap the first Related topic9101 through AX. | Open matching child without mutation. Observed1 shown of2 posts, Japanese Language, Pinned/Closed/Solved,382Views and activity. The retained pixels include Back, Topic and Done. | [04](simulator/COMMUNITY-033-related-first-child-light-default-04.jpeg) | Bounded child navigation and summary passed. Back/Done are absent from the CUA AX tree despite visible chrome; spoken VoiceOver is unverified. |
| COMMUNITY-033 parent after Back | 2026-10-14 09:43:02 | Use the visible native Back button by coordinate104,365 after inspecting current pixels. | Return to the parent and retain Top Replies. Observed parent title and Top3 summary. | [05](simulator/COMMUNITY-033-parent-back-top-light-default-05.jpeg) | Bounded Back/mode retention passed. The viewport returned to the top; no same-scroll-offset restoration claim. |

## Input and accessibility limitations

AX target taps reveal controls, but attempted drag/wheel input did not scroll.
A new coordinate-scale drag270,550 to270,300 and hardware Next also left the
viewport unchanged. A right-button AX row click activated the child route instead
of revealing it. These are recorded attempts, not successful scrolling and not
proof of an app defect. Root returned to parent Top/Related and requested human
scroll assistance. Root will not send Simulator input during that handoff.

A separate tool-emitted transition frame lacked navigation chrome. It must not
be attributed to retained screenshot04, which includes the chrome. CUA's omission
of Back/Done from AX is not sufficient to diagnose native VoiceOver semantics.
No spoken VoiceOver pass, touch-scroll pass or complete accessibility acceptance
follows from these observations.

Remaining finite checks are complete first/unknown/overflow/long rows,
expand/collapse, cold relaunch and restoration, Dark/default and Accessibility
Medium presentation, a final read-only Helium comparison, and representative
VoiceOver where safely available. No live mutation is required or permitted for
this Related-read slice. API host and native unit/root results are documented
separately in [native-results.md](native-results.md); none are manual interactions.

## Technical Analysis

- Problem: partial card framing and a transient navigation observation could
  overstate the retained screenshot evidence.
- Solution: record each actual action and retained original separately, correct
  the source chronology, and keep the missing interaction/appearance checks open.
