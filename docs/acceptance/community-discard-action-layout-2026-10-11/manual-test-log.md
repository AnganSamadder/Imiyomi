# COMMUNITY-032 adaptive confirmation manual log

Date: October 11, 2026, 10:11–10:24 UTC. Product commit `eab70628c614372e1ba16510ffdf1db30207f888`; subsequent inventory/index-only HEAD `2a4dea0d76e93820da9dc344c403d8222bed200e` did not change app source. StrictFixtureAudit build exited 0 at approximately 10:11 UTC. Its complete quiet output was empty, not an automated test result. Built and installed app-code library `WaniKani.debug.dylib` SHA-256 both `f0b7245a001d4a7229d00431afb13311c2ec1d27eb4643cd68385e959c9acdab`. The fingerprint names the compiled app library, not the small launch-stub executable; installed library identity was rechecked before switching slices.

Device: owned Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iPhone 17, iOS 26.0.1/23A8464. Hermetic `communityLoaded` authenticated synthetic persona; preserved namespace `community-reply-draft-manual-20261011-0823`. Before every input, appearance/text-size change and termination, process argv and all three independent guards were read: UITesting, the exact run namespace, and NETWORK_DENY_ALL=1. Initial PID 23969, first relaunch 24804, second relaunch 26978. No reset, reseeding, production authentication, or Reply submission occurred.

Manual interaction used Computer Use on Simulator. Screenshots used simctl only after those interactions; screenshots are not the interaction proof. Expected: complete warnings and reachable actions in every checked layout; Keep/Cancel preserve exact text and post; Discard clears only the local synthetic draft and stays cleared after relaunch.

Synthetic text entered through the editor:

```text
Synthetic draft for local restoration only.
Second line.
```

All filenames below are in `simulator/` and begin `COMMUNITY-032-`. Timestamps are original capture mtimes, not the 10:23 UTC durable-copy time.

| State / capture UTC | Exact manual steps and observed result | Screenshot suffix |
| --- | --- | --- |
| Portrait Light/AXM 10:12:35 | Restored topic 3 → post 1 Reply → click editor → enter exact multiline text → Discard Draft. Both complete warnings and stacked actions visible. | `00-portrait-light-axm.png` |
| Landscape Light/AXM 10:12:47 | Rotate while confirmation is open. Both complete warnings and side-by-side actions visible without warning scrolling. | `01-landscape-light-axm.png` |
| Landscape Dark/AXM 10:13:00 | Change fixture Simulator appearance; no dismissal. Full warnings and both actions retained. | `02-landscape-dark-axm.png` |
| Landscape Dark/Default 10:13:12 | Set default text size. Full warnings and both actions retained. | `03-landscape-dark-default.png` |
| Landscape Light/Default 10:13:25 | Set Light appearance. Full warnings and both actions retained. | `04-landscape-light-default.png` |
| Keep 10:13:48 | Direct center tap at [455,736] on Keep Draft. Composer returns with exact text and post 1/topic 3 destination. | `05-landscape-keep-preserves.png` |
| Kept draft relaunch 10:14:53 | Observed Device → Orientation → Portrait; guarded terminate/relaunch same namespace; post 1 Reply. Exact text and destination retained. | `06-relaunch-kept-draft.png` |
| Portrait Light/Default 10:15:05 | Discard Draft reopens confirmation. Full warnings and stacked actions. | `07-portrait-light-default.png` |
| Portrait Dark/Default 10:15:18 | Change appearance with sheet open. Full warnings and actions. | `08-portrait-dark-default.png` |
| Portrait Dark/AXM 10:15:39 | Increase text to Accessibility Medium. Full warnings and actions. | `09-portrait-dark-axm.png` |
| Open-sheet landscape 10:16:04 | Observed Device → Orientation → Landscape Right. Full warning clauses and compact action layout remain. | `10-open-sheet-rotate-landscape.png` |
| Open-sheet portrait 10:20:16 | Fresh observed Orientation → Portrait. Both warning clauses and vertically arranged buttons remain. | `11-open-sheet-return-portrait-dark-axm.png` |
| Dismiss without discard 10:20:40 | Drag grabber [374,330]→[374,1062]: no offset or dismissal, NOT a swipe pass. Then invoke the exposed Sheet Grabber secondary Cancel. Composer returns with exact multiline text and destination. | `12-accessibility-cancel-keeps-draft.png` |
| Discard and reopen 10:21:33 | Reopen confirmation → observed Orientation → Landscape Right → direct Discard center tap [1038,721]. Wait for settled topic; post 1 Reply. Editor is empty, destination is post 1/topic 3, Reply visibly disabled. A brief dismissing-sheet transition showed destination unavailable; this was not the settled result. | `13-discard-reopen-empty.png` |
| Discarded draft relaunch 10:22:06 | Guarded terminate/relaunch same namespace, post 1 Reply. Empty editor and disabled Reply retained; discarded text not resurrected. | `14-relaunch-discarded-draft-empty.png` |

## Accessibility and remaining limits

Confirmation AX exposes heading, both full warnings, Keep Draft and Discard Draft in that order with the existing IDs and Cancel secondary action. The direct landscape center taps worked. Full warning text fits the checked AXM viewport in both orientations, so these observations do not prove overflowing warning scrolling or larger accessibility sizes. The grabber drag had no effect; swipe dismissal stays unverified. Simulator Features menu was inspected at approximately 10:23 UTC and exposes appearance/text/contrast controls but no VoiceOver control. No spoken VoiceOver/audio traversal or pressed-state feedback was verified; AX presence must not be labelled a VoiceOver pass.

The reopened landscape AXM composer shows a bottom Done accessory near the viewport edge. Its keyboard/focus reachability is outside this confirmation-layout result and remains an open composer check. Type entry did not prove software-keyboard dismissal. No pending-submission, reconciliation, failure or auth journey was re-certified here.

Website reference: [comparison.md](comparison.md), fresh read-only Helium 10:22–10:23 UTC. Result: bounded layout and local restoration checks pass; COMMUNITY-032 remains partial. No automated tests were run for this layout-only revision; prior parse and source review are distinct evidence.

## Technical Analysis

- Problem: the old confirmation placed Discard after the warning inside scrolling content, leaving it below the landscape AXM fold.
- Solution: keep both unchanged actions in an adaptive bottom safe-area area outside the warning ScrollView. This manual replay proves their visibility and direct interaction in the checked layouts, not the cause of unsuccessful prior scrolling.
