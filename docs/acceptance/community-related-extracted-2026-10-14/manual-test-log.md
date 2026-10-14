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

## Resumed manual sequence — October14, 18:04–18:59UTC

The human-authorized resumption released the earlier handoff. The paragraphs
above describe the initial01–05 checkpoint, not the current handoff state.
One new bounded drag580,1280→580,550 was inert; no further drag troubleshooting
or successful touch-scroll claim follows. Ordinary AX controls and Simulator
rotation supplied the interaction evidence below.

Captures06–28 use source checkpoint `2d3ab632ecb012c015f388d170dcc5dac0b7fae2` with unchanged
app/test source from `1e82d34ac051dcb19fb7604926ce1eb74e6081d2`, debug hash `a3bbd13fa51338ff556f0e9ad17ee1eb47fcf552705bdc430bdc8a00d227c5d9`,
the same owned iPhone17/iOS26.0.1 device, and the ordinary synthetic
`communityLoaded` root. [Resume metadata](simulator/resume-capture-metadata.json)
records each actual PID, namespace, appearance, text size, orientation, timestamp,
image size/hash and admission guard. All five guards passed before input.
These are Computer Use interactions, not automated test screenshots.

For expansion/collapse, expected behavior was five/seven Related cards and the
opposite disclosure label without leaving parent Top3. For child/Back, expected
behavior was child9101 with supplied metadata, then parent9001 retaining Top3.
For cold relaunch, expected behavior was the actual persisted parent/mode,
without reset or scripted-screen seeding. Actual observations are separate below.

| Inventory/state | UTC capture | Exact navigation and controls | Observed behavior | Original | Result |
|---|---|---|---|---|---|
| COMMUNITY-044 / 6 | 2026-10-14T18:04:30.990Z | From retained parent Top3, tap Show2More. | Expand5to7; complete overflow4/long5/row6 | [06](simulator/COMMUNITY-044-expanded-overflow-long-light-default-06.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 7 | 2026-10-14T18:05:22.007Z | Tap ShowFewer after06. | Collapse7to5; complete overflow4/long5/disclosure | [07](simulator/COMMUNITY-044-collapsed-long-light-default-07.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 8 | 2026-10-14T18:08:39.242Z | Terminate only the owned app; relaunch the same namespace without reset. Check admission before reading restored route. | Same-namespace cold launch restores actual parent9001/Top3; viewport top; disclosure collapsed | [08](simulator/COMMUNITY-033-cold-parent-top-light-default-08.jpeg) | Parent route/mode restoration observed; not scroll-offset restoration. |
| COMMUNITY-044 / 9 | 2026-10-14T18:11:23.857Z | Fresh ordinary Dark/default launch; Community→topic9001→ShowTopReplies→Show2More. | All5/6→Top3→expanded7; complete overflow4/long5/row6 | [09](simulator/COMMUNITY-044-expanded-overflow-long-dark-default-09.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 10 | 2026-10-14T18:12:38.920Z | Tap ShowFewer after09. | Collapse7to5; complete overflow4/long5/disclosure | [10](simulator/COMMUNITY-044-collapsed-long-dark-default-10.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 11 | 2026-10-14T18:12:47.948Z | Tap first Related topic9101. | Intentional firstchild9101, complete1/2 summary/statuses/382Views/category/activity | [11](simulator/COMMUNITY-033-first-child-dark-default-11.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 12 | 2026-10-14T18:13:14.321Z | Inspect current pixels; tap visible Back at104,365. | Visible Back104,365 returns9001Top3; viewport top | [12](simulator/COMMUNITY-033-parent-back-top-dark-default-12.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 13 | 2026-10-14T18:14:42.401Z | Fresh ordinary Light/AX Medium launch; Community→9001→ShowTopReplies→Show2More. | All→Top→expanded7; complete long5, surrounding rows partial | [13](simulator/COMMUNITY-044-expanded-long-light-axmedium-13.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 14 | 2026-10-14T18:15:15.194Z | Tap ShowFewer after13. | Collapse7to5; complete long5/disclosure; overflow4 title above viewport | [14](simulator/COMMUNITY-044-collapsed-long-light-axmedium-14.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 15 | 2026-10-14T18:15:47.693Z | Tap first Related topic9101. | Intentional firstchild9101; upper summary; activity cut at bottom | [15](simulator/COMMUNITY-033-first-child-light-axmedium-15.jpeg) | Partial viewport; no complete-card pass. |
| COMMUNITY-033 / 16 | 2026-10-14T18:16:07.075Z | Tap noninteractive child Activity text through its fresh AX element to reveal lower metadata. | AX noninteractive activity text reveals complete child metadata; permission text below viewport | [16](simulator/COMMUNITY-033-first-child-metadata-light-axmedium-16.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 17 | 2026-10-14T18:16:32.575Z | Inspect current pixels; tap visible Back at104,365. | Intentional child Back104,365 restores parent9001Top3; viewport top | [17](simulator/COMMUNITY-033-parent-back-top-light-axmedium-17.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 18 | 2026-10-14T18:17:55.889Z | Fresh ordinary Dark/AX Medium launch; Community→9001→ShowTopReplies→Show2More. | All→Top→expanded7; complete long5, surrounding rows partial | [18](simulator/COMMUNITY-044-expanded-long-dark-axmedium-18.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 19 | 2026-10-14T18:18:57.983Z | Tap ShowFewer after18. | Collapse7to5; complete long5/disclosure; overflow4 title above viewport | [19](simulator/COMMUNITY-044-collapsed-long-dark-axmedium-19.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 20 | 2026-10-14T18:19:07.125Z | Tap first Related topic9101. | Intentional firstchild9101; upper summary; activity cut at bottom | [20](simulator/COMMUNITY-033-first-child-dark-axmedium-20.jpeg) | Partial viewport; no complete-card pass. |
| COMMUNITY-033 / 21 | 2026-10-14T18:19:24.519Z | Tap noninteractive child Activity text through its fresh AX element to reveal lower metadata. | AX activity text reveals complete child metadata; permissions partial below viewport | [21](simulator/COMMUNITY-033-first-child-metadata-dark-axmedium-21.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-033 / 22 | 2026-10-14T18:19:39.479Z | Inspect current pixels; tap visible Back at104,365. | Intentional child Back104,365 restores parent9001Top3; viewport top | [22](simulator/COMMUNITY-033-parent-back-top-dark-axmedium-22.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 23 | 2026-10-14T18:34:41.000Z | Relaunch retained Dark/default partition, then Simulator Rotate Left; tap Show2More. | RotateLeft retains parent9001Top3; expand7; complete row6 horizontal metadata, partial5/7 | [23](simulator/COMMUNITY-044-expanded-landscape-dark-default-23.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 24 | 2026-10-14T18:34:59.699Z | Tap ShowFewer in landscape. | Landscape collapse7to5; partial long5 lower metadata plus complete disclosure/end | [24](simulator/COMMUNITY-044-collapsed-landscape-dark-default-24.jpeg) | Partial viewport; no complete-card pass. |
| COMMUNITY-044 / 25 | 2026-10-14T18:38:09.825Z | Simulator Rotate Right returns to portrait; inspect actual first-card framing. | Inverse RotateRight reveals complete first card SL/+2/all statuses/1reply/382Views/category/activity; second partial | [25](simulator/COMMUNITY-044-inverse-portrait-dark-default-25.jpeg) | Bounded visible/control result observed; full requirement remains partial. |
| COMMUNITY-044 / 26 | 2026-10-14T18:43:06.688Z | Relaunch retained Light/default partition; tap Show2More then ShowFewer; RotateLeft→RotateRight. | Expand/collapse/RotateLeft/RotateRight shows first card through category; activity below viewport | [26](simulator/COMMUNITY-044-inverse-portrait-light-default-26.jpeg) | Partial viewport; no complete-card pass. |
| COMMUNITY-044 / 27 | 2026-10-14T18:47:29.063Z | Relaunch retained Light/AX Medium partition; tap Show2More then ShowFewer; RotateLeft→RotateRight. | Expand/collapse/rotation cycle shows first card through category; activity below viewport | [27](simulator/COMMUNITY-044-inverse-portrait-light-axmedium-27.jpeg) | Partial viewport; no complete-card pass. |
| COMMUNITY-044 / 28 | 2026-10-14T18:59:46.740Z | Relaunch retained Dark/AX Medium partition; tap Show2More then ShowFewer; RotateLeft→RotateRight. | Expand/collapse/rotation cycle shows first card through category; activity below viewport | [28](simulator/COMMUNITY-044-inverse-portrait-dark-axmedium-28.jpeg) | Partial viewport; no complete-card pass. |

No keyboard was required by this read-only slice. Long identity wrapping and
larger text are visible in13/14/18/19; surrounding partial rows are not accepted.
First-card activity remains below the viewport in26–28. CUA exposes participant
identity/role and disclosure labels/hints, but still omits visible Back/Done.
This is AX inspection, not spoken VoiceOver or a full accessibility pass.

After the native work, Helium public guest topic8 was observed again:
[desktop02](website/COMMUNITY-044-related-helium-desktop-postmanual-02.jpeg)
and [settled responsive400×800 footer04](website/COMMUNITY-044-related-helium-responsive400-settled-postmanual-04.jpeg).
Mobile04 has five compact rows, one portrait per row, reply counts3/164/22/6/23
and activity dates; Views are not rendered there. Latest-poster role came from
the separate official AX observation, not pixels. An AX heading click
unexpectedly opened public topic20198; [03](website/COMMUNITY-044-related-helium-responsive400-postmanual-03.jpeg)
is its loading state, not a Welcome reference. Browser Back and CmdDown restored
the settled Welcome footer. No live write or authenticated account activity.

Independent review found default disclosure contrast below4.5:1 in07/10 and a
near/below3:1 Light/AX Medium sample in14. This is an observed defect, not accepted
paint. Root's next repair changes only the disclosure foreground; fresh repaired
pixels must be recorded separately. The complete/partial viewport distinctions,
contrast measurements and limits are in [resumed visual review](resumed-visual-review.md).
No requirement verdict or exclusion changed.

## Committed disclosure repair — October14, 19:39–19:46UTC

Source `092be2d56d0181521cf1c511841dd628bfb78ed9` changes only the disclosure
foreground. Incremental app build03 passed, exit0; complete three-line output and
actual result summary were read. Installed debug hash is
`9d7333eb3f88b19182729564a34a13690a50960175cfb0d404aaa46a50f5a503`.
No new automated test execution was claimed for this paint-only change.

Capture29 retains a launch mistake: PID5849 omitted `-FixtureAccount activeMidLevel`.
The fixture and deny-all markers passed, but this was the baseline account, not
the synthetic participant profile. Its disclosure actions are valid baseline
observations only. Root strengthened the ordinary-argument admission guard to
require the named account, then used fresh partitions for30–33. No screenshot was
discarded or relabeled as a different fixture. The ordinary fixture remained
hermetic; no production credential or outbound effect occurred.

All following entries use the same owned device/OS, portrait, authenticated
synthetic activeMidLevel/communityLoaded root. Five strengthened guards passed
before input. Expected: All5/6→Top3→Related7→Related5, retaining parent/mode;
the complete collapsed label must fit and contrast with its background.
The [repair metadata](simulator/repair-capture-metadata.json) pins exact contexts.

| ID/state | UTC actions and capture | Actual controls and observed result | Original | Accessibility and comparison |
|---|---|---|---|---|
| COMMUNITY-044 baseline disclosure29 | 19:38:54–19:39:35; capture19:39:40.157 | Settings→Community→9001→Top→Show2More→ShowFewer. Actual5→7→5; baseline lacks synthetic participants. | [29](simulator/COMMUNITY-044-disclosure-repaired-light-default-29.jpeg) | Not synthetic acceptance; preserved setup error. |
| COMMUNITY-033/044 Light/default30 | 19:40:53.906 /19:41:04.226 /19:41:13.493 /19:41:27.525; capture19:41:32.187 | Community9001→ShowTopReplies→Show2More→ShowFewer. Actual All5/6,Top3,expanded7,collapsed5; complete overflow4/long5 and label visible. PID6354, light-default03. | [30](simulator/COMMUNITY-044-disclosure-repaired-synthetic-light-default-30.jpeg) | AX label changes; no spoken pass. Contrast15.9672:1 sampled; compared with official05. |
| COMMUNITY-033/044 Dark/default31 | 19:42:14.058 /19:42:24.591 /19:42:33.887 /19:42:48.236; capture19:42:52.521 | Same actual sequence; parentTop3 retained, complete overflow4/long5 and label. PID6868, dark-default03. | [31](simulator/COMMUNITY-044-disclosure-repaired-synthetic-dark-default-31.jpeg) | Contrast12.2369:1 sampled; label not clipped. Official05 supports semantics, not website dark theme. |
| COMMUNITY-033/044 Light/Accessibility Medium32 | 19:43:25.018 /19:43:35.481 /19:43:44.948 /19:44:05.321; capture19:44:10.353 | Same sequence; complete long5 and label, preceding4 partial. PID7291, light-axmedium03. | [32](simulator/COMMUNITY-044-disclosure-repaired-synthetic-light-axmedium-32.jpeg) | Contrast15.9812:1 sampled; no truncation. Not a complete first-card/whole-screen pass. |
| COMMUNITY-033/044 Dark/Accessibility Medium33 | 19:44:42.524 /19:44:58.285 /19:45:12.135 /19:45:29.624; capture19:45:34.392 | Same sequence; complete long5 and label, preceding4 partial. PID7766, dark-axmedium03. | [33](simulator/COMMUNITY-044-disclosure-repaired-synthetic-dark-axmedium-33.jpeg) | Contrast12.3115:1 sampled; no truncation. No spoken VoiceOver pass. |

The website was observed again read-only after the repair at19:46UTC.
[Official05](website/COMMUNITY-044-related-helium-responsive400-postrepair-05.jpeg)
is the settled Helium Incognito public Welcome8 footer, Responsive400×800.
It confirms compact hierarchy, five latest-poster portraits (roles separately
in AX), replies/category/activity, and absence of mobile Related Views.
Native cards/initials and extra supplied Views remain deliberate adaptations;
distinct destinations, sorting and count-color semantics remain open.
Independent [repaired-pixel review](resumed-visual-review.md) closes only the
disclosure-contrast defect. No live mutation, owner device use or full parity claim.

## Expanded label and live adaptation — same PID7766, 19:51–19:53UTC

The same admitted namespace dark-axmedium03 remained in use; its name is a storage
key, not proof of the current appearance/text size. CLI changed only the owned
device appearance/text configuration; manual UI actions and originals used CUA.
Admission was rechecked after every setting change. Expected: preserve parentTop3
and expanded7; fit the full ShowFewer label. No touch-scroll pass is inferred.

| ID/state | UTC capture | Actual action and observed result | Original/result |
|---|---|---|---|
| COMMUNITY-044 expanded Dark/AX Medium34 |19:51:23.675|At19:51:09.606 tap Show2More, then fresh exposed noninteractive End of discussion AX text. Complete7 and ShowFewer footer visible; preceding6 partial.|[34](simulator/COMMUNITY-044-disclosure-expanded-repaired-dark-axmedium-34.jpeg), bounded framing pass.|
| COMMUNITY-044 live Light/AX Medium35 |19:52:04.492|Switch owned appearance Light, preserve same parent/expanded7; complete7 and full label.|[35](simulator/COMMUNITY-044-disclosure-expanded-repaired-light-axmedium-35.jpeg), bounded adaptation/framing pass.|
| COMMUNITY-033/044 live Default transition36 |19:52:23.877|Reduce owned text to Default. Viewport returns to parentTop3; expanded label remains in AX but is outside pixels.|[36](simulator/COMMUNITY-044-disclosure-expanded-repaired-light-default-36.jpeg), not footer evidence despite filename. No offset-restoration pass.|
| COMMUNITY-044 expanded Light/default37 |19:52:56.354|At19:52:51.891 tap actual noninteractive End of discussion text; complete6/7 and ShowFewer footer revealed.|[37](simulator/COMMUNITY-044-disclosure-expanded-repaired-light-default-37.jpeg), bounded framing pass.|
| COMMUNITY-044 live Dark/default38 |19:53:18.337|Switch owned appearance Dark; preserve expanded7/footer, complete6/7 and full label.|[38](simulator/COMMUNITY-044-disclosure-expanded-repaired-dark-default-38.jpeg), bounded adaptation/framing pass.|

The disclosure button remains a native Button with its label/hint/identifier.
These inputs reveal the footer without invoking any owner write or destination.
They do not close first/unknown-card appearance gaps or spoken VoiceOver.

## Technical Analysis

- Problem: partial card framing and a transient navigation observation could
  overstate the retained screenshot evidence.
- Solution: record each actual action and retained original separately, correct
  the source chronology, and keep the missing interaction/appearance checks open.
