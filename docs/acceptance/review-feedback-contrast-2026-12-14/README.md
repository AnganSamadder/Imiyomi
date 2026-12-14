# Reading feedback contrast

**BETA-CONTRAST · 14 December 2026.** The vocabulary tint still identifies the subject. Play pronunciation audio, the inline Kana Chart and Details now use the system foreground.

| Appearance | Audio | Details | Inline Kana Chart |
| --- | ---: | ---: | ---: |
| [Original dark](reading-dark-before.png) | 3.00:1 | 3.38:1 | Unmeasured |
| [Dark](reading-dark.png) | 15.10:1 | 17.02:1 | 15.10:1 |
| [Light](reading-light.png) | 14.01:1 | 18.82:1 | 14.01:1 |
| [Dark, Accessibility Medium](reading-larger.png) | 15.10:1 | 17.02:1 | 15.10:1 |

The ratios compare solid foreground and background pixels in the original sRGB Simulator captures. Measurements used the same label regions for both standard dark frames. The table uses separate prompt captures for Kana Chart, which gives way to pronunciation after grading. Counts, response text, Undo and the submission action kept their original layout. Pronunciation wraps to two lines at the larger size.

## Reproduction

Use the synthetic vocabulary review in `ReadingSubmissionUITests`. Run the three selectors below using one iPhone Simulator, the Hermetic plan and denied network transport. Check the reading prompt with the keyboard visible, grade the answer, then use Undo. Each case performed a native contrast audit on both screens without excluding elements.

- `test_lightKeyboardReturnFinalizesReadingAndUndo`
- `test_darkStandardTextKeyboardReturnFinalizesReadingAndUndo`
- `test_darkLargeTextSubmitFinalizesReadingAndUndo`

The original capture used `edbaf2f22`. The changed UI and tests used `317295ee6` with the independent profile decoder change at `f3bc7390b` in the same unsigned test build. All three cases passed. No real account was connected.

## Interaction checks

On the dedicated iPhone Simulator, I opened Reviews from Today, answered the meaning of the synthetic 本 item, chose Next and typed `hon`. Kana Chart opened and closed with the partial reading `ほn` intact. Submit finalized the answer as `ほん` and showed Correct. The audio label and Details were clearly readable. Opening Details showed the reading and pronunciation sections. Collapsing it and choosing Undo returned focus to the empty reading field. I did not tap Send to WaniKani or play the recording.

The light and dark `test_relatedDefinitions_swipeBackPreservesReviewAndUndo` cases also passed, as did `test_reviewDetailsUseOneHeadingPerFamily_inLightAndDarkLargerText`. The three reading and three Details tests ran with no skips, runtime warnings or new transport violation markers. These checks cover the selected Simulator layouts. VoiceOver, physical audio and the signed TestFlight update still need device acceptance.
