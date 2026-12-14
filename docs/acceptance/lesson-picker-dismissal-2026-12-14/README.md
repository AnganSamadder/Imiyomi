# Lesson Picker dismissal

On December 14, 2026, I verified LESSON-002 on an iPhone Air simulator running iOS 27.2. The fixture used synthetic subjects and kept production dependencies and network requests blocked.

## Cancel regression

After scrolling to Advanced Lesson Picker and cancelling, the old app left the subject above the viewport. On the same fixture, the updated app shows Ground at Subject 1/3. Both captures use Dark appearance with Accessibility Medium text.

| Before on `edbaf2f22` | After the change |
| --- | --- |
| ![The notes section stays visible and the lesson header is offscreen](before.png) | ![Ground and Subject 1 of 3 are visible after Cancel](after.png) |

The first frame comes from the failing UI test recording. The second comes from the passing test attachment. The six focus and loading tests passed in both the regular and strict fixture targets. Four UI tests passed, including the default-size mnemonic check. Both focused test runs passed the result-bundle and transport checks.

## Manual check with the first lessons fixture

I opened Lessons from Today, scrolled past the subject and opened Advanced Lesson Picker before each action. I used Dark appearance with Accessibility Medium text. All three actions restored the header without another swipe.

| Cancel | Select Barb alone and start the batch | Select Big alone and start the batch |
| --- | --- | --- |
| ![Cancel keeps Barb at Subject 1 of 5](03-cancel.png) | ![Barb starts a batch at Subject 1 of 1](04-same-batch.png) | ![Big starts a batch at Subject 1 of 1](05-changed-batch.png) |

The [First Lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/) describes Advanced selection and the quiz. It does not specify where a native app should scroll after dismissal. I stopped before the quiz. I did not test a live account, spoken VoiceOver output or physical hardware.
