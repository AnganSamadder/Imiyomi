# Cancel header — current manual Simulator log

Date: 2026-10-11, UTC. Source commit `ca84b71ddd409d976787356a3823e8ad297f5327`
(product fix `78f6b745ba0783d8df41ef7f22ec2d8ab8a85f19`).
Owned iPhone17, iOS26.0.1/23A8464, portrait, Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`. Build and installed Debug dylib both
SHA-256 `2c08677d103a9501342220475b612736c9e84d68dc487e50e1636ee7eb54297a`.
Default means `large`; larger text means `accessibility-medium`.

Every interaction below used Computer Use Simulator accessibility-index actions,
not XCUITest. Native PNG exports followed those interactions. Screenshots alone
are not the interaction evidence. Before each input, appearance change and
termination, a separate completed process check confirmed actual app argv and
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the exact run ID.
No real token, Keychain, production account or production request was used.

Ordinary fixture argv:
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario newUserFirstLessons`.
Namespace `lesson-picker-cancel-manual-20261011-0804-ordinary`; PID73329
then76114 after explicit terminate/relaunch. Both launches use the same namespace
and all three admission guards. No reset, quiz, grade, accepted lesson, study
material edit or external navigation from the native app was performed.

## Setup limits

The initial composite launch with `-UITestingInitialLessons` was intentionally
refused: PID73146 exited with `accountAdmissionUnavailable`. Namespace
`lesson-picker-cancel-manual-20261011-0804` is retained. No input or screen pass
is credited to it. The corrected ordinary launch above passed its admission
check; its actual Today card opened Lessons. After relaunch, the first indexed
Today-card click reported a stale element before input. Rebinding Simulator,
reading a fresh tree and repeating the guarded click succeeded. No coordinate
or alternate input bypass was used.

## State-by-state interaction evidence

Each filename below is in `simulator/`. Time is its native capture mtime converted
from EDT to UTC. Website reference for all rows is [comparison.md](comparison.md):
historical observed official guidance plus a fresh gray-body limitation, not a
current exact-state comparison. Follow-up commit is the packet commit containing
this log; screenshots retain the source/binary above.

| ID / UTC | Exact navigation and controls | Expected / observed result | Capture | Result and accessibility limits |
| --- | --- | --- | --- | --- |
| LESSON-002 / 08:03:36 | Ordinary launch → Today | 15 recommended,25 Advanced,0 Reviews; no accepted lesson | LESSON-002-00-today-light-default.png | Counts observed; full Today layout not audited |
| LESSON-014 / 08:04:31 | Today Lessons card → Barb1/5 → Next | Big2/5; Previous and Next available | LESSON-014-01-later-big-no-picker-light-default.png | Navigation pass; Advanced absent, later Cancel unverified |
| LESSON-002 / 08:04:50 | Previous → Barb1/5 → Name | Section jump hides hero, reproducing the precondition | LESSON-002-02-name-jump-header-hidden-light-default.png | Actual section action, not a successful drag/scroll |
| LESSON-002 / 08:05:11 | Advanced → Cancel → settled frame | Full Barb hero and Study1/5 restored, queue unchanged | LESSON-002-03-cancel-settled-light-default.png | Scoped Light/Default pass; immediate dismissal animation is not final evidence |
| LESSON-002 / 08:05:56 | Owned appearance Dark; Name | Header hidden before repeated dismissal | LESSON-002-04-name-jump-header-hidden-dark-default.png | Dark/Default precondition |
| LESSON-002 / 08:06:30 | Advanced → select Big → Interleave On→Off | Draft Big selected1/25 without Batch | LESSON-002-05-draft-big-interleave-off-dark-default.png | Fixture-local preference only; not a live account edit |
| LESSON-002 / 08:06:39 | Cancel → settled frame | BarbStudy1/5 full header; draft Big does not start | LESSON-002-06-cancel-edited-retains-barb-dark-default.png | Scoped Dark/Default pass; no assertion that Cancel reverts Interleave |
| LESSON-002 / 08:07:05 | Owned text accessibility-medium; Name | Header hidden in Dark larger text | LESSON-002-07-name-jump-header-hidden-dark-axm.png | Larger-text precondition |
| LESSON-002 / 08:07:39 | Advanced → inspect reset0/25,InterleaveOff → Cancel | BarbStudy1/5 full header again | LESSON-002-08-cancel-settled-dark-axm.png | Scoped Dark/Accessibility Medium pass; selection reset and preference retention distinguished |
| LESSON-002 / 08:08:22 | Owned appearance Light; Name | Header hidden before larger-text cancellation | LESSON-002-09-name-jump-header-hidden-light-axm.png | Light larger-text precondition |
| LESSON-002 / 08:08:42 | Advanced → Cancel → settled frame | Full Barb hero,Study1/5 | LESSON-002-10-cancel-settled-light-axm.png | Scoped Light/Accessibility Medium pass |
| LESSON-002 / 08:12:41 | Advanced → Barb → Batch, Please | Current subject starts explicit selected queue,Study1/1; full header | LESSON-002-11-same-barb-batch-light-axm.png | Same-subject regression pass; no quiz start |
| LESSON-002 / 08:13:18 | Advanced → Ground → Batch, Please | Ground一,Study1/1; full header | LESSON-002-12-ground-batch-light-axm.png | Different-subject regression pass; no grading |
| LESSON-035 / 08:13:29 | Ground → Examples | Ordered 一One,三Three,上Above retained | LESSON-035-13-ground-examples-light-axm.png | Scoped cards pass; synthetic notice exists in AX but below visible viewport, no notice-visibility pass |
| LESSON-002 / 08:13:45 | Advanced from Examples → Cancel | Full Ground hero,Study1/1 retained | LESSON-002-14-ground-cancel-header-light-axm.png | Repeated cancellation across different content pass |
| LESSON-026 / 08:14:06 | Guarded terminate73329 → same-namespace relaunch76114 | Today still15/25/0 and level1; no counter reset or accepted lesson | LESSON-026-15-relaunch-today-light-axm.png | Scoped reconstruction pass, not empty-queue evidence |
| LESSON-026 / 08:14:35 | Fresh Simulator binding → actual Today Lessons card | Restored Ground一Study1/1,not a fresh Barb batch | LESSON-026-16-relaunch-ground-header-light-axm.png | Scoped session restoration pass; startup remains Today |
| LESSON-035 / 08:14:43 | Restored Ground → Examples | Same three display-only cards; notice text still AX-described | LESSON-035-17-relaunch-ground-examples-light-axm.png | Cards restoration pass; visible large-text notice still unverified |

## Remaining gates and exact scope

Cancel and the Batch regressions preserve their AX identity, progress, Name and
Examples labels and explicit action help. Ground notice has combined AX text;
this does not prove spoken VoiceOver or successful focus transfer. No manual
VoiceOver, landscape/device-contract, interactive sheet dismissal or lower-content
gesture pass is credited. Coordinate interaction currently fails
`noWindowsAvailable` on this host; indexed controls remain usable.

Advanced was not exposed on Big2/5, so the intended later-subject Cancel gate is
unverified, not silently replaced by a first-subject pass. Batch regression and
Ground cards were checked in Light/Accessibility Medium only on this new build;
their earlier four-mode evidence remains historical. The large-text notice stays
below the captured viewport. The unchanged footnote's presence in AX is not a
visual notice pass. No production account counts, exact authenticated picker,
production focus or live lesson behavior is claimed.

Inventory IDs002/014/026/030/034/035 are supporting scoped links only. No whole-ID
verdict promotion, exclusion or complete-parity assertion. In particular013 is
pronunciation audio and024 is empty queue: uncommitted draft filenames were
corrected to035/026 before this packet, without rewriting older evidence.

## Automated evidence — separate from manual

Focused01 selected zero tests despite shell exit0: unknown, not passed. Single
registration repair and focused02 ran6 existing methods/6 executions with0
failures/skips. Complete logs, summaries and test trees are beside this log.
Those checks protect picker readiness and Batch focus policy; they do not
replace the manual header observations. Committed quiet build exit0 output is
complete and empty in `committed-build.log`. No fresh full-suite result is claimed.
