# Declared no-work new-user account

The ordinary `newUser` fixture now shares one empty account across Today,
Progress, Subjects, Lessons, Reviews and Extra Study. This repairs the preserved
root-reader failure. It does not model the official first registration's initial
25 radicals or establish complete new-user parity.

Product commit `9393e03c6d7671e579cf87f3b4214c634dc4eecc`, branch
`fix/new-user-shared-account-20261007`, base published main `c7149b4f`.
Primary requirements AUTH-012, TODAY-013 and PROGRESS-010 remain partial.
LESSON-024, REVIEW-019, SUBJECT-028 and EXTRA-005 gain only the empty-reader
checks recorded below. No inherited verdict or exclusion changes.

## Technical Analysis

**Problem**: The ordinary no-work new-user selector bypassed shared account
admission. Progress returned a separate empty projection while Today could invent
18-item level targets. Reconstruction therefore lacked a common account and
study calendar.

**Solution**: AppContainer admits a versioned, empty level-one account and fixed
Gregorian UTC study profile before constructor metadata writes. Progress reads
that account without fabricated activity or a full-sync timestamp. Existing
legacy namespaces fail admission without changing their bytes or keys. The
preserved twelve-issue RED and root-reader test remain available.

## Automated and build evidence

The [original RED](../fixture-new-user-account-coherence-2026-10-06/red.md)
is historical execution, not a fresh rerun. The October 7 focused run passed
seven methods across twelve executions with zero failures, skips or expected
failures, from 06:21:11.010 to 06:24:15.025 UTC. It selected
FixtureNewUserAccountCoherenceTests, FixtureStudyProfileAdmissionTests and
FixtureEmptyQueueSeedAdmissionTests in the strict fixture host. Read the
[complete quiet output](green-build-test.log), [summary](green-summary.json)
and [test tree](green-tests.json).

The committed Debug build exited zero. Its [complete quiet output](committed-build.log) was empty.
The installed Debug dylib matched the build's SHA-256
`d1bc9c0c317630b635bcd7301e7fcb6ec584f058ec55cd4838312ffeaf9adc4d`.
No clean full-suite pass is claimed.

The first neighbor selection exited zero but executed only the returning-empty
method, which passed. The other method selectors lacked their Swift Testing
parentheses and matched nothing. Its [output](neighbor-selection-build-test.log),
[summary](neighbor-selection-summary.json) and [tree](neighbor-selection-tests.json)
retain that limitation. A single corrected selection then executed the exact
strict root graph, ordinary active-reader and high-workload Progress methods.
All three passed from 06:45:34.051 to 06:45:50.338 UTC, with zero failures,
skips or expected failures. Its [output](neighbor-selected-build-test.log),
[summary](neighbor-selected-summary.json) and [tree](neighbor-selected-tests.json)
were read completely. These are four distinct neighbor methods, not a full
scenario matrix. Combined with the focused run, eleven distinct methods ran
across sixteen executions.

## Read-only website comparison

W1 is the official [first-lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/).
Helium Computer Use observed its rendered article before implementation around
06:20 UTC and again after manual interaction around 06:42 to 06:45 UTC on October
7. The white article has a cyan guide header, search and an ordered Name,
Examples and Quiz explanation. Its illustration places Today's Lessons and
Reviews side by side, with count badges and Start actions. Advanced sits below
Start Lessons. The instructions identify an initial 25-radical set and describe
Advanced, Select All and Start Lessons. These are read-only guide illustrations,
not a live account queue.

Sequential comparison with captures 01, 02, 14 and 15 confirms the native app
preserves separate Lesson and Review counts and routes to native study screens.
The app uses colored native cards and persistent tabs instead of the illustrated
browser cards. The deliberate empty fixture has zero counts and explanatory
Return to Today actions. Its missing initial 25-radical queue is a fixture scope
limit, not a website match or an approved product exclusion. Real initial
registration, onboarding and its first lessons remain unverified.

W2 is the official [Level Progress guide](https://knowledge.wanikani.com/widgets/level-progress/).
Its available accessibility text describes radical, kanji and vocabulary totals,
Guru credit, category drill-down and previous levels. The October 7 post-check
selected only this public tab. It rendered blank, stayed blank on a screenshot
repeat, and a read-only reload did not recover it. After reload, its article also
disappeared from the accessibility tree. There is no fresh rendered W2 comparison
credit. The current root repair correctly avoids fabricating catalog totals in
an empty account, but this packet does not prove W2 visual parity.

Website images were inspected inline through Computer Use. The native Helium
interface exposes screenshot bytes but no documented durable file export.
Written URL, date, structure and limitations substitute for stored website PNGs.
No authenticated account tab was selected, captured or mutated. No mobile website
viewport, transient website state or live new-user account was exercised.

## Manual Simulator conditions

October 7, 2026, iPhone 17, iOS 26.0.1 build 23A8464, portrait,
WaniKaniReviewCountQA20261006. All captures use the committed product above.
The synthetic fixture is `newUser`, authenticated locally, with fixed account
time January 15, 2025 at 16:00 UTC and an empty catalog, assignments and activity.
Its storage namespace is `new-user-shared-manual-20261007`.

Before input, actual process arguments and only the three allowlisted environment
values were checked. Arguments included `-UITesting -FixtureAccount
-FixtureAccountAuthenticated -FixtureAccountScenario newUser`.
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1` and the declared
`WANIKANI_UI_TEST_RUN_ID` were present. Process 89230 used Default text, process
93032 used `UICTContentSizeCategoryAccessibilityM`, and process 94309 reconstructed
Default text in the same namespace. No storage reset occurred. The first run was
Light; changing Simulator appearance made the same 89230 process Dark.

Manual means direct taps, swipes and navigation, first through native Computer
Use and then through the dedicated Simulator interaction tools on this exact
device. These were not XCUITests. `simctl` only installed, launched, changed
appearance or captured the screen after interaction. Native Computer Use
coordinate scrolling reported `noWindowsAvailable`; those attempts receive no
interaction credit. Fresh accessibility targets and the dedicated device controls
provided the successful interactions below. Stale-index and misplaced taps that
left the screen unchanged likewise receive no credit.

## Manual state log

Times below are UTC screenshot times on October 7. Every expected empty-reader
result is zero work without invented subjects, activity or synchronization dates.
W1 and W2 refer to the comparison records above. Screenshot links map to stable
inventory IDs. Follow-up source for the repaired boundary is `9393e03c`.

| ID / time / appearance | Navigation and controls exercised | Expected and observed result | Screenshot / reference |
|---|---|---|---|
| AUTH-012, TODAY-013 / 06:28:24 / Light Default | Fresh guarded launch; inspect Today. | Lessons 0, Reviews 0, no upcoming reviews. Pass for declared no-work startup only. | [01](simulator/TODAY-013-01-empty-light-default.png), W1 |
| LESSON-024 / 06:28:41 / Light Default | Tap Today's Lessons card; inspect empty Lessons; tap Return to Today using a fresh accessibility target. | Native empty screen, 0 lessons and questions, Return works. Pass. | [02](simulator/LESSON-024-02-empty-light-default.png), W1 |
| REVIEW-019 / 06:29:57 / Light Default | Tap Today Reviews card; inspect empty Reviews; Return to Today. | No reviews ready; no question started. Return works. Pass. | [03](simulator/REVIEW-019-03-empty-light-default.png), W1 |
| PROGRESS-010 / 06:32:31 / Light Default | Refresh Today, then tap View level details. | Native Level 1 empty history, streak 0, best 0, offerings 2. No fabricated sync date. Pass. | [04](simulator/PROGRESS-010-04-empty-light-default.png), W2 blocked |
| TODAY-013 / 06:33:08 / Light Default | Refresh Progress; tap Today tab; inspect retained scroll position. | Radicals, kanji and vocabulary each 0 of 0; catalog synchronization guidance. Pass. | [05](simulator/TODAY-013-05-zero-targets-light-default.png), W2 blocked |
| TODAY-013 / 06:33:19 / Light Default | Swipe Today upward to SRS and activity. | All five SRS counts 0, Today and Yesterday activity 0. Pass for counts. | [06](simulator/TODAY-013-06-empty-srs-activity-light-default.png), W2 blocked |
| SUBJECT-028 / 06:34:25 / Light Default | Settings; swipe to Study and Content; tap Subjects; tap Reload; dismiss with Done. | Native empty catalog remains empty after Reload; Done returns to Settings. Pass. | [07](simulator/SUBJECT-028-07-empty-reload-light-default.png), no exact website state |
| EXTRA-005 / 06:34:38 / Light Default | Settings; tap Extra Study. | Recent Lessons, Recent Mistakes and Burned counts 0; unavailable actions; read-only explanation. Pass. | [08](simulator/EXTRA-005-08-empty-light-default.png), no exact website state |
| EXTRA-005 / 06:34:57 / Dark Default | Change Simulator appearance without relaunch; inspect same Extra Study screen. | Same zero availability in Dark. Pass for sampled rendering only. | [09](simulator/EXTRA-005-09-empty-dark-default.png), no exact website state |
| TODAY-013 / 06:38:50 / Dark Default | Tap Today; swipe down, then slightly up to expose full level card. | All category targets remain 0 of 0; View level details visible. Pass. | [10](simulator/TODAY-013-10-zero-targets-dark-default.png), W2 blocked |
| LESSON-024 / 06:39:00 / Dark Default | Tap Lessons tab. | Native no-lessons screen, 0 lessons and questions. Pass. | [11](simulator/LESSON-024-11-empty-dark-default.png), W1 |
| REVIEW-019 / 06:39:01 / Dark Default | Tap Reviews tab. | Native no-reviews screen. Pass. | [12](simulator/REVIEW-019-12-empty-dark-default.png), W1 |
| PROGRESS-010 / 06:39:12 / Dark Default | Tap Progress; tap Refresh. | Empty Level 1 history remains, streak 0 and offerings 2. Pass. | [13](simulator/PROGRESS-010-13-empty-dark-default.png), W2 blocked |
| AUTH-012, TODAY-013 / 06:39:31 / Dark Accessibility Medium | Terminate owned app; guarded relaunch in same namespace; verify actual text argument and environment before input. | Large wrapping text, Lessons and Reviews 0, no upcoming work. Pass for reconstruction. | [14](simulator/TODAY-013-14-relaunch-dark-accessibility-medium.png), W1 |
| LESSON-024 / 06:39:33 / Dark Accessibility Medium | Tap Today's Lessons card. | Empty card and Return action fit without clipping; no queue invented. Pass. | [15](simulator/LESSON-024-15-empty-dark-accessibility-medium.png), W1 |
| REVIEW-019 / 06:39:42 / Dark Accessibility Medium | Tap Reviews tab. | Empty explanatory card and Return action fit. Pass. A later tap below Return missed and has no Return-navigation credit. | [16](simulator/REVIEW-019-16-empty-dark-accessibility-medium.png), W1 |
| PROGRESS-010 / 06:39:55 / Dark Accessibility Medium | Tap Progress tab. | Ready to begin wraps inside its card; no history invented. Pass. | [17](simulator/PROGRESS-010-17-empty-dark-accessibility-medium.png), W2 blocked |
| PROGRESS-010 / 06:40:04 / Dark Accessibility Medium | Swipe upward to lower streak content. | Streak 0, best 0, offerings 2 and coverage explanation readable above tabs. Pass for scroll access. | [18](simulator/PROGRESS-010-18-scrolled-dark-accessibility-medium.png), W2 blocked |
| TODAY-013 / 06:40:28 / Dark Accessibility Medium | Tap Today; three observed upward swipes through forecasts and Extra Study to level card; tap View level details; Refresh Progress; return with Today tab. | Forecasts have no work; level targets 0 of 0; action opens Progress and return retains Today position. Pass. | [19](simulator/TODAY-013-19-zero-targets-dark-accessibility-medium.png), W2 blocked |
| TODAY-013 / 06:41:48 / Dark Accessibility Medium | Swipe upward to activity, then down slightly to expose complete Item Spread. | All SRS counts 0. Apprentice and Enlightened hyphenate across lines. Counts readable; this is not full typography acceptance. | [20](simulator/TODAY-013-20-zero-srs-dark-accessibility-medium.png), W2 blocked |
| AUTH-012, TODAY-013 / 06:42:35 / Dark Default | Terminate owned app; guarded same-namespace Default relaunch; verify process and environment. | Today returns to top with unchanged zero queues and no upcoming work. Account restoration passes; scroll restoration across relaunch is not claimed. | [21](simulator/TODAY-013-21-reconstructed-dark-default.png), W1 |

## Accessibility and remaining gaps

Accessibility-tree inspection found count values and navigation hints on Today
Lesson and Review buttons, named Progress Refresh, and disabled Extra Study
controls with unavailable hints. This is not spoken VoiceOver validation.
No VoiceOver interaction, measured contrast audit, complete touch-target audit,
landscape, older supported device or mobile website responsive comparison ran.
Keyboard checks do not apply to these empty screens. Loading, failure/retry,
sign-out and other account states are outside this packet.

Long pages initially place some lower content behind the floating tabs. Manual
swipes exposed the sampled Progress explanation and Today level/SRS cards.
The hyphenated large-text SRS labels remain a visual limitation. Subjects and
Extra Study did not receive the complete larger-text appearance matrix here.
Their Light empty-reader checks do not certify their entire requirements.

No Lesson or Review submission occurred. No owner token, Keychain, live settings,
account data or Community content was read or mutated. The root tests verify
fixture records and unexpected external requests remain empty. This packet has
no live-verified mutation behavior and approves no exclusion. Full parity and
all whole requirement verdicts remain open.

Independent review read the complete report and result outputs and inspected
all 21 PNGs. It found no correction or visible sensitive content. That review
does not add new runtime, website, spoken-accessibility or whole-item acceptance.
