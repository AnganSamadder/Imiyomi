# Actual Subject manual actions, October12 2026

Every computer action used documented CUA APIs. No XCUITest, private UI helper, debugger, or native build/test job ran. Numeric accessibility indices refer to the immediately preceding snapshot; they are not reusable selectors.

## Primary error and actual Retry

1. At 04:36:12UTC, independently inspected PID 44636 argv and the three named guards. Hashed both the retained root artifact and the installed `WaniKani.debug.dylib`; both matched `cf734b283de2f37f162e717f6d38b226ce866ccdf7c11f236909321cb1765b17`. Queried assigned-device appearance `light` and content size `large`. CUA selected WaniKani Platform Gate 20260924, not the owner simulator.
2. Fresh signed-out Helium Room pre-observation showed Level9, previous住民 and next発売, vocabulary identity, primary meaning, and section anchors. No account/audio action. Returned to the Simulator binding and observed ordinary Today with 3 lessons/12 reviews. Original capture00 at 04:37:00UTC.
3. Tapped Settings at fresh coordinates `[604,1545]`. The new accessibility tree exposed `settings-subjects`, index136. Clicked that actual button. Catalog loaded normally with All Subjects, Level1,9 of10 unlocked and Room301. Capture01 at 04:37:32UTC. Clicked current `subject-cell-301`, index104.
4. Room loaded its identity and primary content. The separate card showed `Unable to load adjacent subjects`, `Server error (Status: 503).`, and `subject-detail-adjacent-retry`. No whole-detail error appeared. Meaning Room, accepted alternative Chamber, rejected House, readingへや, mnemonics, note/synonym labels, context/patterns, progression dates and Guru1 were exposed in the tree. No Next/Previous link was present. Capture02 in Light/default at 04:37:55UTC.
5. Before any Retry, changed only the exact assigned device's appearance/text category. Reobserved each state through CUA. Captured Dark/default03 at 04:38:20UTC, Dark/Accessibility Medium04 at 04:38:45UTC, and Light/Accessibility Medium05 at 04:39:08UTC. The same Room/error/Retry family remained visible. No selector or namespace changed.
6. Tapped the visible Retry at fresh coordinates `[176,1148]` in Light/Accessibility Medium. The next accessibility diff removed the adjacent error and Retry and added `Next subject, 台所, Kitchen`, `subject-detail-next`. Pixels showed the recovered link under unchanged Room identity. No other element changed in that immediate diff. Capture06 at 04:39:25UTC. No global retry, note edit, synonym edit, or audio control was used.
7. Reobserved the same recovered state in Dark/Accessibility Medium07 at 04:39:43UTC, Dark/default08 at 04:40:01UTC, and Light/default09 at 04:40:19UTC. Only appearance/text configuration changed. Error was absent in all four recovered modes.

## Navigation, section delivery, and cold launch

8. Tapped recovered Next at fresh coordinates `[546,911]`. The new rendered detail was 台所, Kitchen, Level1, readingだいどころ. Its previous link pointed to Room. Capture10, supporting SUBJECT-031, at 04:40:38UTC. Clicked the actual native Back element, current index95. Room identity and recovered Kitchen Next returned, capture11 at 04:41:04UTC.
9. Sent one wheel input at `[390,1440]`, down one page. Pixels and content did not move; no ordinary scrolling pass follows. Did not repeat wheel or drag rescue. Clicked the current native Context jump, index103. The viewport moved to parts of speech, Room's Japanese/English sentence, selected `〜の部屋`, unchanged combinations, pronunciation button, and Part/Roof composition cards. Capture12 at 04:41:50UTC. Merely viewing these controls does not verify their actions; audio and component links were untouched.
10. Rechecked PID 44636 argv and guards. Clicked current exposed Room identity index97 to bring the top into view. The recovered Kitchen link remained. Before the cold action, the installed hash still matched.
11. At 04:42:23UTC, terminated only the assigned-device `com.angansamadder.wanikani` process and relaunched the same app with identical arguments, script and namespace. Actual new PID 46960 matched argv and all three named guards. The first screenshot showed a loading catalog, so no result or coordinates came from that frame. The next settled screenshot automatically restored Room with recovered Kitchen Next and no503. No post-restart Retry or navigation input was needed. Capture13 at 04:43:15UTC. This establishes this exact route/adjacency restoration, not arbitrary scroll position or another namespace's behavior.
12. Read a full fresh Room tree. It exposed the same primary meaning/reading, note/synonym labels, selected pattern/combination text, and Guru1/date semantics. Clicked current native Back index6. Catalog still showed All Subjects, Level1,9 of10 unlocked, Room and its same first rows. Capture14 at 04:44:04UTC. Clicked current catalog Done index73. Waited for settled Today and verified 3 lessons/12 reviews again, capture15 at 04:44:41UTC. No Refresh or study action ran.

## Final comparison and lease release

13. The fresh public Room post-comparison used the existing Helium incognito tab. Clicked its current next link発売, index34. URL and pixels changed to発売; a full settled tree confirmed heading `Sale`, primary Sale, alternative Selling, Level9 and previous部屋. Clicked that previous link, current index33. URL, rendered identity, and hierarchy returned to Room. No login, note, synonym, audio, lesson/review, account or other write action. See website-comparison.md.
14. At 04:45:29UTC, independently rechecked PID 46960 argv, all named guards and the installed debug hash. Appearance was `light`, text `large`, portrait. App remained Today with 3 lessons/12 reviews and no pending action. Explicitly released the exclusive UI/native manual lease to root. No further UI or native operation followed.

No representative spoken VoiceOver ran. CUA's documented native observations do not return speech, and no permission change or substitute Inspector narration was used. The app's actual accessibility subtree supplied semantic evidence, not a VoiceOver pass.

## Exact cold-launch command

```sh
xcrun simctl terminate 67109B9F-D2FE-42FD-83E0-92AAE86306DD com.angansamadder.wanikani
SIMCTL_CHILD_WANIKANI_UI_TESTING=1 SIMCTL_CHILD_WANIKANI_NETWORK_DENY_ALL=1 SIMCTL_CHILD_WANIKANI_UI_TEST_RUN_ID=subject-adjacent-manual-20261012-01 xcrun simctl launch 67109B9F-D2FE-42FD-83E0-92AAE86306DD com.angansamadder.wanikani -UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -FixtureScriptState read.subjectDetailAdjacent.initial.immediate.fail-once-server-503.noPriorData -AppleLanguages '(en)' -AppleLocale en_US
```

This was not an install, reboot, reset, or store inspection. Each original PNG came from `xcrun simctl io` with the exact assigned UDID after the actual manual action and observed settled state. The manifest records hashes, UTC mtimes, sizes and modes. Script attempt counts and internal model equality are not inferred from captures; root's actual native contract is separate evidence.
