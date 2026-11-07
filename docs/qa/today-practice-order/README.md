# Today practice order and forecast controls

App candidate `d681582`, accepted base `c930159`, November 6, 2026. All native checks use synthetic accounts, isolated storage and denied external transport on owned Simulators. No live account or phone is involved.

## Behavior and compatibility

Fresh and explicitly reset layouts show Session Summary, Upcoming, Recent Mistakes and Extra Study before Review Forecast. Progress, Item Lists and Community follow. Learning tools remain outside configurable groups.

Saved layouts are retained, including old defaults, missing legacy fields, partial order, custom columns, blank groups and hidden widgets. The legacy enum/default order, decoder and omitted-family append order remain fixed. There is no migration, default-looking-layout detection or load-time rewrite. Intentional forecast edits still use the existing save path; they preserve layout semantics rather than arbitrary JSON formatting.

The forecast section uses a compact title and labeled native menu. Both periods can be hidden and independently restored. Each priority overlay keeps its own choice. The command stays available when both periods are off. Chart content, selected-day details, configuration rollback and exact retry behavior are unchanged.

## Executed checks

`candidate-03` at `d681582` passed all 24 XCTest unit tests and two UI tests, with no failures or skips. `Scripts/test.sh` exited 0 with focused minima 24 unit/2 UI, result validation, denied-transport checks and runtime-warning rejection intact. The menu journey took 77.504 seconds and the existing tools/draft journey took 100.871 seconds. This is focused coverage, not a broad-suite pass.

The unit selection contains all nine DashboardForecastConfigurationTests, 14 DashboardHomeViewModelTests for period/priority/theme independence, movement, saved-layout compatibility, reset and save recovery, and the AppContainer custom-layout seeding test. The UI selection is `TodayLearningToolsUITests/testForecastControlsRetainIndependentChoicesAndCustomLayoutAcrossRelaunch` and `testTodayToolsPreserveStudyDraft_light`.

The new raw version-1 tests check exact stored Data after load, refresh, unchanged edits and view-model reconstruction. Fresh/reset expectations use a literal sequence. Reset checks retain both periods/overlays/themes, the available-now Priority setting and Recent Mistakes style. Failure tests check rollback, repeated exact retry, Dismiss and eventual recovery. The AppContainer neighbor checks that the custom fixture only seeds a missing configuration and preserves saved bytes.

The new menu journey hides both periods, changes both overlays while hidden, restores periods independently, relaunches without Reset, and checks all four values plus forecasts-first/hidden-Extra-Study customization. The existing S02 journey checks Search/results/definition return, Subjects, local Extra Study and an unfinished review draft. These checks do not establish whole-envelope byte identity for live UI navigation; exact-byte evidence is from isolated real-store unit tests.

`order-before-02` at `e87cea2`, model source `c930159`, executed one failing test with three order assertions in 2.482 seconds. The first menu run at `7a5839a` failed only at final dismissal of a popup-covered Today heading, after the toggle/relaunch checks. The test now taps its observed position outside the popup and still checks dismissal. That failed run is not a UI pass.

Changed-line SwiftLint/adaptive checks passed for all six changed Swift files. Independent compatibility and full integration reviews found no actionable source defect. Their findings are source evidence, not test results.

## Manual and reference checks

At 402 points and default Light text, the same forecasts-first fixture shows a shorter header and more chart content. The command's observed accessibility frame is 208.7 by 44 points and tapping its native child opens the menu. The screenshots use identical layout and forecast preferences. The before artifact is `2e0a52e`; its Dashboard and AppContainer source is identical to accepted base `c930159`. The after artifact is `d681582`.

| Before | After |
| --- | --- |
| ![Original forecast header](header-before-light.png) | ![Compact forecast header](header-after-light.png) |

Manual reset checks began with forecasts first, Extra Study hidden, the 24-hour period off and both priority overlays on. Dismissing the confirmation popover without confirming retained that layout. Confirming restored the new order and visibility. After a cold relaunch without the reset flag, practice still preceded forecasts and the period and priority choices remained intact. The original custom-layout fixture flag was retained, checking that it does not reseed an existing configuration. On this Simulator the system renders cancellation as outside-popover dismissal rather than a visible Cancel button.

![Reset layout puts Extra Study before forecasts](reset-practice-before-forecast-light.png)

![Forecast choices retained after reset and relaunch](reset-preferences-after-relaunch.png)

A separate fresh namespace showed Session Summary first at 402-point Dark Accessibility M. Custom layouts showed the complete header/menu at 402 points and 375 points, including Dark Accessibility M. Both periods could be hidden and the command remained available; the five-day period was restored on the small screen. The five-day Today row opened hourly details with New/Priority/Total values and returned through Done.

![Compact header at 375 points and larger Dark text](header-small-dark-large.png)

The startup loading state and settled zero-queue state were inspected. Zero queues show 0 lessons/0 reviews, while this fixture still has future forecasts and retained mistakes. An initial offline failure showed Retry, which restored counts to 3 lessons/12 reviews. These failure hooks use the existing denied-transport legacy fixture, not canonical account admission. Refresh-failure gestures did not establish a failure/retry journey in this manual run; no pass is claimed for it. No fixture-admission guard was changed.

The rendered [official dashboard customization guide](https://knowledge.wanikani.com/widgets/how-to-customize-dashboard/) was checked for group layout, ordering and explicit restore-to-default behavior. This is a native default-order/presentation choice, not an authenticated website-parity claim.

Screenshots use fixture dates/counts. Spoken VoiceOver, orientation, hardware and a broad-suite pass are not claimed. Save-failure recovery is verified through the injected failing store; no manual disk-failure UI state was exercised.
