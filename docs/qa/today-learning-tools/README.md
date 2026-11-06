# Today learning tools

Search, Subjects and Extra Study open from labeled buttons above Today’s configurable widget groups. The existing five tabs, Settings shortcuts and Extra Study widget remain available. The commands use the retained screen owners and existing navigation coordinator; hiding the Extra Study widget does not hide its separate command.

At ordinary text sizes, the tools fit in one row in the initial iPhone 17 viewport. Accessibility text stacks the controls and keeps them scrollable without capping the font. Synthetic captures: [light](light.png), [dark](dark.png), [Accessibility XXXL](larger-text.png).

## Verification

The tested source is `7e1af3d1314eb2744d56f4232deedbd3a52b7444`, based on accepted main `aeb3b5dcda0e843044968eea8ab895f750f5f649`. Subsequent documentation does not change the tested app or tests. All native work used the task’s isolated iPhone 17 Simulator on iOS 26, synthetic accounts and denied external transport.

- Before implementation, the focused journey failed at the missing Search command. The custom-layout fixture test passed on that before candidate.
- The final combined wrapper passed one unit test and four UI tests with no failures or skips: `AppContainerTests/test_todayToolsCustomLayout_seedsOnlyMissingConfigurationAndPreservesSavedBytes` and all four methods in `TodayLearningToolsUITests`.
- Three UI journeys cover light, dark and Accessibility XXXL. Each opens Search, searches for Room, opens the definition and uses native Back, closes/reopens Search with query and result intact, opens/dismisses Subjects, and opens/closes/reopens local Extra Study. The unfinished review’s answer, prompt and remaining count stay unchanged. Forecasts remain first, the Extra Study widget stays hidden, and the five tabs remain present.
- The fourth UI test verifies that the app fixture namespace matches the expanded test-plan namespace. QA exposed an old helper mismatch: the app used `local-PID` while marker inspection used the configured run ID. The regression failed before the helper fix. The shared wrapper now forwards its validated ID to Xcode and rejects conflicting caller settings. All 14 real-wrapper shell contract scenarios pass, including conflicting-ID rejection.
- The final wrapper passed executed-count, denied-transport-marker and runtime-warning validation. The app’s expected fixture-defaults file was independently observed under the same final run ID. Earlier functional passes preceded this namespace correction and are not used as final guard evidence.
- Three neighboring navigation dismissal/suspension tests passed separately. These are focused results, not a broad-suite pass. Inherited broader failures remain listed in [test-foundation notes](../test-foundation/known-broad-failures.md).

Final result bundle: `apps/ios/build/s02-tools-final.xcresult` in the implementation checkout. The invocation uses `Scripts/test.sh`, explicit owned Simulator destination, reusable DerivedData, focused minima unit `1` / UI `4`, and the two selectors above. The three journeys have a bounded 180-second case allowance below the wrapper’s 240-second maximum.

## Manual acceptance

T3 Device-panel and pinned CLI checks used a separate synthetic namespace:

- A customized forecasts-first layout with Extra Study hidden was captured before navigation. Its serialized configuration stayed exactly 974 bytes with SHA256 `b93ea70b2b267065deb2909e7a92861adbf2e77e1ae502ce6943904212fb9da9` after all three tools and after cold relaunch without fixture reset. The unit regression also checks that an existing saved configuration is not overwritten when the fixture root is reconstructed.
- Regular lessons moved to School (`校`), subject 2 of 3. After using Search, Subjects and Extra Study, returning to Lessons preserved School at subject 2 of 3 with Previous/Next available.
- Search returned one Room result; its definition opened and native Back retained the query/result. Subjects opened the existing catalog and dismissed normally.
- Extra Study showed Burned Items disabled at `0 of 0 items left`, with its stage-9 eligibility description visible. Recent Lessons remained available.
- One synthetic, ungraded local-practice meaning answer was completed. Closing/reopening the tool and cold relaunch both preserved `Questions: 1 of 14 complete` and the same Part (`部`) Reading prompt. No live review/lesson submission was performed.
- Final light, dark and larger-text screenshots were visually inspected. Tools were readable and reachable; the configured widget order was retained. Both final automated and manual run markers were absent.

The [official Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was inspected in the browser. The native tools reuse the existing optional-practice modes and recovery rather than introducing another study engine.

## Limits

Portrait iPhone 17 coverage does not establish spoken VoiceOver, landscape, iPad, small-screen, physical notification/audio, or phone performance acceptance. This slice does not add offline practice, change grading or review serving, or install a phone build. Initial manual evidence capture failed during disk exhaustion; the byte comparison and cold recovery above were completed in a fresh explicit namespace afterward.
