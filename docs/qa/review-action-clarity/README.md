# Review action clarity

Verified November 6, 2026, against base `f9757a2` and app candidate `2e0a52e`. Native execution uses synthetic accounts, isolated storage and denied external transport on owned iOS 26.0.1 Simulators. No live account or physical phone was used.

Normal text sizes show Wrap Up and History, with the active subject count beside Wrap Up. Accessibility sizes keep compact controls with the existing full names, values and hints. A collapsed How Wrap Up works section explains started subjects plus the current subject, or up to ten whole subjects when none are started. Paired answers and retries can add questions. Saving, return to Today and direct cancellation retain their existing behavior. No preference, queue, RNG, mutation or account contract changes.

The rendered [public Review buttons guide](https://knowledge.wanikani.com/wanikani/review-buttons/) was checked for countdown, cancellation and Last Answers. The app preserves its deliberate custom serving policy and whole-subject selection.

## Executed verification

`s04-actions-final-10.xcresult` at `2e0a52e`: 14 Swift Testing tests and 3 UI tests passed, no failures/skips. `Scripts/test.sh` exited 0 with exact focused minima 14/3 and all result, transport and runtime-warning guards enabled. Parameterized cases are not added again to this 17-test total.

The new UI journeys check the prompt, typed draft and batch through help expansion/collapse, History and cold relaunch; cancellation; and Dark Accessibility Medium wrong feedback with Undo to the same prompt and the existing empty answer field. The normal-size test checks extra button width for the count with a bounded layout wait. It does not prove glyph visibility, which requires the manual capture below. Existing decision tests cover paired sides, retries, RNG/recovery, started batches over ten and uncertain submission recovery.

Changed-line SwiftLint and adaptive-foreground checks pass for both changed Swift files. Independent review of the final two-file diff found no actionable standards, specification, privacy or integration defect. Its runtime gaps were checked separately below.

Earlier failed runs are not acceptance. Native toolbar buttons did not expose the child StaticText elements assumed by the first test; Undo intentionally clears the field; and expanded DisclosureGroup exposed a body/container before its short header. Those test assumptions were corrected against source and the observed hierarchy. A manually observed count-edge clipping issue led to one intrinsically sized Text with horizontal padding. Initial geometry checks also demanded an incorrect 14-point increase; measured native frames grew by 12.33 points. The final check permits that growth and retains the manual glyph check. Intermediate sizing attempts and failed bundles stay in the local execution ledger, with no claim that the final geometry assertion was executed red against the old app.

## Manual acceptance

Final `2e0a52e` manual checks confirmed normal Light toolbar labels on the 402-point iPhone 17, then the full active count and adjacent History on the 375-point iPhone SE. Dark XXXL, the largest regular size, retained both labels, the full count, History open/Done and wrong-answer Details/Meaning expansion. The unchanged definition and replay renderers retain their separate [History replay acceptance](../history-lesson-replay/README.md); this canonical Details fixture was not a related-card tap test.

The earlier 375-point Dark Accessibility XXXL manual run at app source `713d22c` verified keyboard/Submit clearance, scrolling through all help paragraphs, collapse via its native header, History return, cancellation and the retained draft/count. Those accessibility-size and help paths are unchanged in the final app; final Accessibility Medium UI execution rechecks them on `2e0a52e`. The keyboard image below comes from that earlier manual run. No five-point return-position, spoken VoiceOver or complete largest-text layout claim follows from these manual checks.

| Before, `f9757a2` | After, `2e0a52e` |
| --- | --- |
| ![Icon-only controls](toolbar-before-light.png) | ![Labeled Review actions](toolbar-after-light.png) |

Both show the canonical Part Meaning prompt, 24 questions left and normal Light text on the same iPhone 17 Simulator. The baseline is an authentic nine-second recording frame, 942 × 2048 pixels; the final screenshot is 402 × 874 points.

![Active count on the 375-point Simulator](toolbar-small-active.png)

![Submit above the keyboard at Accessibility XXXL](keyboard-small-dark-largest.png)

An inherited question-count header badge clips at 375-point Accessibility XXXL. Its shared renderer is unchanged in that candidate. The [question-count follow-up](../review-question-count/README.md) fixes Review presentation locally at accessibility sizes. This PR accepts the changed actions and help, not the entire largest-text study layout. Spoken VoiceOver, orientation, physical audio and phone performance were not tested. [Known broad-suite failures](../test-foundation/known-broad-failures.md) remain separate from these focused results.
