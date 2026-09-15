# Extra Study chart-edit save recovery

The existing app preserved a failed chart edit through process interruption, blocked grading until Retry Save, and accepted fresh chart edits after recovery. This manual packet closes the specific chart-edit save-failure walkthrough left open in the [kana assistance packet](../extra-study-kana-2026-09-15/README.md). It supports EXTRA-022, EXTRA-023 and EXTRA-024 without claiming whole-feature parity.

## Source and safe setup

Accepted base `20d1d4ad7cb38e2adc80c711b399f32dbcd0ee51`; unchanged product `9dc0bca2103be0f0190326349e0e1cb13c6913e1`. Installed debug dylib SHA-256 `d93631d3a90e3858b420a94896e5eda411a366ccec61e0bee28d44ad3bfa3aa7`. No new app code, fixture implementation, build or automated run was needed.

The owned iPhone 17 Simulator ran iOS 26.0.1, build 23A8464. All actions used the synthetic active-mid-level account and fresh namespace `canonical-extra-kana-save-20260915`. Before interaction, each actual process argument list and these allowlisted environment fields were checked:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-kana-save-20260915
```

Every launch explicitly included `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -UITestingInitialSettings`. PID81973 prepared a Reading snapshot at Default text. PID82831 relaunched the same namespace with `-FixtureExtraStudySessionWriteFailsOnce`, still at Default. PID83804 omitted that flag and used `UICTContentSizeCategoryAccessibilityM` to inspect the unresolved pending save after relaunch. PID84822 again omitted the flag and returned to `UICTContentSizeCategoryL`. No namespace was reset. The freshly resolved namespace violation marker was absent at 14:31 UTC; that is a limited check, not exhaustive network proof. No live account, credential, private endpoint, real lesson/review submission or host setting was used.

## Official comparison

The read-only rendered [Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) and [Typing in Japanese guide](https://knowledge.wanikani.com/getting-started/japanese/wanikani/typing-in-japanese/) were already observed through Helium at 14:01 to 14:02 UTC on September 15, 2026, before this walkthrough. Their unchanged shared-interface, kana-selection and retained-progress observations are reused from the preceding packet. A final Helium comparison at 14:31 UTC inspected the rendered paragraph explaining unfinished-session retention and queue rollover.

The local recovery UI adds an explicit save warning and Retry Save while preserving the user's draft and progress. This is a deliberate native persistence safeguard. The public guide supports resumable practice, but does not expose this local storage error. No exact live save-failure state or current live Extra Study chart was observed. Those remain limitations, not approved exclusions. No live practice was opened. The guide's upper-right region was partly covered by Helium's Restore pages popover and was not credited. The native-app capture API provides inline browser images without a file-save API; this dated URL/structure record replaces a website PNG.

## Manual interaction log

Times are September 15, 2026, UTC. All rows use the source/device/fixture above. Four images are unmodified Simulator captures, not automated-test screenshots.

| IDs / time / state | Manual steps and expected result | Observed behavior |
| --- | --- | --- |
| EXTRA-022/023 / 14:18 to 14:21 / Light, Default | Settings > Extra Study > Recent Mistakes. Type `room` with software keys; Submit, Continue. Type `he`, yielding `へ`. Do not submit Reading. | Correct Meaning advanced to an ungraded Reading draft. This preparation used no failure flag. |
| EXTRA-022/023 / 14:22 to 14:25 / Light, Default | Relaunch same partition with the one-time save-failure flag; reenter Extra Study. Open chart, swipe the grid, tap visible や at device344,449. | Restoration retained `へ` without consuming the failure. Appending や triggered the first failed save, closed the chart, retained `へや`, removed chart access and exposed Retry Save. Progress stayed 1 of 2. A tap on disabled Submit at host194,671 did not grade or advance. [09](EXTRA-023-09-chart-save-failure-light-default.png), captured14:25:12. The warning headline is above the current viewport, but recovery text and Retry are visible. |
| EXTRA-022/023 / 14:25 to 14:27 / Dark, Accessibility Medium | Without retrying, relaunch the same partition at larger text without the fault flag. Reenter Extra Study. Inspect the warning, then swipe device200,745 to200,320 to inspect the draft. | The pending failure survived interruption. The full warning and Retry Save remain readable in [10](EXTRA-023-10-pending-save-relaunch-dark-axm.png). Draft `へや`, Reading, progress1/2 and disabled Submit remain in [11](EXTRA-023-11-pending-draft-dark-axm.png). No stale chart or implicit grading. |
| EXTRA-022/023/024 / 14:28 to 14:29 / Dark, Accessibility Medium | Reverse swipe to warning. Tap Retry Save at host115,634. Open the newly available chart. Tap Backspace at device200,800; Done at353,99. | Retry clears the warning without grading or reviving the old sheet. The newly opened chart shows `へや`; Backspace changes it to `へ` without another failure. Done restores the field and software keyboard, with Submit visible. [12](EXTRA-024-12-retry-fresh-owner-dark-axm.png), captured14:29:09. |
| EXTRA-023/024 / 14:29 to 14:30 / Dark, Default | Relaunch same namespace again without fault flag, return to Extra Study. Enter `ya` with software keys and explicitly Submit. | The saved post-retry draft restores as `へ`, with no warning or stale sheet. Typing yields `へや`; explicit Submit produces Correct and Finish. No automatic advancement or live submission occurred. This final ordinary feedback matches the preceding packet and was not recaptured. |

The checks used Computer Use taps and direct Simulator touch swipes with fresh visual confirmation. No screen capture is presented as a substitute for these steps. The final app was left at Correct/Finish in PID84822, preserving the synthetic session.

## Focused checks and remaining limits

The unchanged product's three `ExtraStudyKanaChartTests` passed earlier on September 15. In particular, `persistenceFailureDoesNotReviveOwner` protects the failed-edit/pending-draft/retry ownership contract. The corrected end-to-end UI journey also passed. Exact results and retained failures are in the preceding packet. Those runs support this manual check; they are not new runs or automated coverage of this precise multi-relaunch failure sequence.

Source inspection confirmed that restoration suppresses draft saves for the newly prepared snapshot, and the existing one-time failure stores pending bytes before returning failure. Manual interaction then demonstrated that behavior. No additional test was added merely to duplicate the unchanged, already-passing contract. No clean build, full suite, accessibility audit or spoken VoiceOver pass is claimed.

Independent review inspected this packet, the existing persistence implementation and all four images. The images match the raw captures and contain no visible private data. The reviewer found no blocking issue and requested the corrected capture intervals above. Full EXTRA-022 through EXTRA-024 acceptance still requires the exact safe official chart reference and remaining accessibility gates. Numeric contrast, disabled-control contrast, spoken VoiceOver, persistent/repeated failure, corruption and other devices/OS versions remain unverified. Existing content bleed beneath Extra Study's floating tabs remains visible in captures10/11 and is not accepted by this packet. This packet closes only the one-time chart-edit failure, pending-draft relaunch, explicit retry and fresh-owner editing subgate.

## Technical Analysis

The existing store writes pending snapshot bytes before the fixture simulates a failed committed save. Loading those bytes returns a write-failed state, preserving the latest draft rather than reverting to the older committed answer. Retry saves that pending state. Chart ownership was revoked at the original failure, so recovery does not resurrect the old sheet or its callbacks. A fresh chart owner can edit through the normal persistence path. No schema, transport, shared navigation or account dependency changed.
