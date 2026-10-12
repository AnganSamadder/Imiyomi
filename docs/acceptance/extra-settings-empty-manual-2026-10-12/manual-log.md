# Manual action log

These are observed actions, not an automated test or screenshot-only pass. Fresh AX followed each interaction step. When dismissal returned a transient empty tree, an additional settled AX/screenshot preceded the next action. Capture UTC times are exact file times in the manifest; tap and successful-load times were not separately instrumented.

## Entry and disabled controls

1. Observed ordinary Today with 0 lessons, 0 reviews, and no upcoming reviews. Captured 00 at 05:15:47Z.
2. Clicked the Settings tab at fresh Simulator screenshot coordinate 604,1545. Fresh AX showed Settings and `settings-extra-study`.
3. Clicked the actual Extra Study AX button. Fresh settled pixels and AX showed Recent Lessons `0 of 0 items left`, Recent Mistakes `0 mistakes in the last 24 hours`, Burned Items `0 of 0 items left`, and all three disabled. The full read-only note was visible. Captured 01 at 05:16:24Z.
4. Sent actual coordinate clicks to the visible cards, in order: Recent Lessons 350,741; Recent Mistakes 350,908; Burned Items 350,1076. Each returned an unchanged tree. Settled pixels still showed the selector; no question, answer field, keyboard, completion, or subject appeared.
5. Guarded appearance change to Dark. Captured 02 at 05:17:11Z with all cards/note visible.
6. Guarded text change to `accessibility-medium`. Captured top viewport 03 at 05:17:28Z. Recent Lessons and Recent Mistakes were readable; Burned detail/note were below the viewport.
7. Tried one documented wheel at 500,1220 down one page and one native drag 480,1300 to 480,680. Both left pixels and AX unchanged. No product scroll defect is established.
8. Clicked the actual AX note element. The viewport moved, and settled pixels showed the full Burned description/count and note. Captured 04 at 05:18:18Z. Changed to Light and captured retained lower viewport 05 at 05:18:32Z.
9. Clicked disabled Recent Lessons through current AX. This brought all three full cards and full note above the tab overlay, without opening study. Captured Light 06 at 05:18:47Z; changed appearance and captured Dark 07 at 05:19:01Z. This is actual visible AX reach, not ordinary touch scrolling or spoken VoiceOver.

## Confirmation and fixture Continue

10. Clicked native Back. Fresh AX showed Settings. Clicked `external-handoff-appSettings`.
11. Observed popover title `Open Official WaniKani Site?`, exact message `This opens your default browser. Your API token and app session are never shared.`, and `Continue in Browser`. No visible Cancel button; `PopoverDismissRegion` had exposed secondary action `Cancel`.
12. Captured Dark/Accessibility Medium 08 at 05:19:32Z, Light/Accessibility Medium 09 at 05:19:48Z, Light/large 10 at 05:20:02Z, Dark/large 11 at 05:20:17Z. Changes were guarded. Message/action text remained readable.
13. Invoked only the actually exposed dismiss-region `Cancel` secondary action. A settled observation showed Settings, with no browser.
14. Reopened App Settings. After another completed guard/hash check, clicked the actual `Continue in Browser` AX button exactly once. The popover dismissed; settled Settings remained visible, no browser or handoff error appeared. Captured 12 at 05:21:30Z.
15. Reopened App Settings again. Confirmation still appeared. Invoked exposed Cancel, returned to Settings.
16. Changed appearance back to Light, kept large text. Clicked `settings-extra-study` again. The settled selector showed Recent Mistakes `Recent mistake count unavailable until queues refresh` and actual `Refresh Recent Mistakes`, with both other cards still 0/0 disabled and the read-only note retained. Captured 13 at 05:23:16Z. Did not press Refresh or start study.

## Freshness interpretation

The first zero-state original was captured at 05:16:24Z, and the stale-state original at 05:23:16Z, 412 seconds later. Successful queue load preceded the first capture, so at least 412 seconds elapsed between that observed loaded-zero snapshot and captured stale snapshot. The actual repository success timestamp and exact expiry transition were not recorded.

At exact product source, ExtraStudyViewModel line 315 sets the maximum Recent Mistakes freshness to 300 seconds. Lines 1034–1062 derive a deadline and mark refresh required on expiry. ExtraStudyView's warm loaded route does not automatically reload on appearance. The observed interval is consistent with that policy. Cold reconstruction below supplies fresh zeros but does not independently prove the reason for warm expiry. Manual Refresh recovery and immediate fresh warm reentry were not performed. No clocks, stores or source changed.

## Same-namespace reconstruction

17. Guarded PID 55853 and terminated only `com.angansamadder.wanikani` on assigned device. Relaunched exact original args with all three named SIMCTL_CHILD guards and the same namespace. Launch returned PID 61089. Separate completed read-only checks verified new PID arguments, named guards, and unchanged installed debug hash before input.
18. Cold Today showed 0 lessons/0 reviews, no upcoming reviews. Captured 14 at 05:23:50Z.
19. Clicked Settings at fresh 604,1545, then current `settings-extra-study`. Cold Extra showed three zero disabled cards, full note, no saved-session UI, no Refresh button. Captured 15 at 05:25:29Z.
20. Clicked native Back, then actual App Settings AX button. Confirmation still required, captured 16 at 05:26:14Z. Invoked exposed dismiss-region Cancel. Settled Settings retained; captured 17 at 05:26:46Z.
21. Final read-only guard/hash and appearance/text queries confirmed PID 61089, exact namespace/args, Light and large. Released lease at 05:28:45Z. No UI/native action afterward.

No Sign Out action was attempted. No accepted clearing, study answer, completion, resurrection, preference mutation, or live website write occurred.
