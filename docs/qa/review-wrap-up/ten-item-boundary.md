# Ten-item Wrap Up boundary

November 10, 2026. This supersedes the started-only activation behavior described in the older wrap-up acceptance notes.

## Behavior

A newly enabled batch contains ten distinct review subjects, including started subjects and the current prompt. If fewer than ten subjects remain, it contains all of them. Meaning and Reading belong to one review. Mistakes and partial answers do not reduce the batch; accepted whole reviews do. The selected set stays fixed until completion or cancellation.

Normal serving admits no new subject when ten unfinished subjects exist. Started work includes partial answers, mistakes, active retries and a pending completed review awaiting acceptance. When all eligible prompts are delayed, serving advances to an eligible retry instead of opening an eleventh subject or falsely completing the session. An accepted review frees capacity.

Saved active batches retain their remaining count and membership on relaunch. A saved count of two or five may therefore be legitimate. Canceling and enabling again creates a new batch from the remaining work. Old sessions already above ten preserve and drain all saved work; no saved answers are discarded to enforce the new admission limit retroactively.

## Verification

Verified on an isolated iPhone 18 Pro Simulator, iOS 27.2, with synthetic repositories and the canonical activeMidLevel account, isolated storage and denied external transport.

- Before the fix, `red-cap-actual` failed activation for one, four and ten started subjects, producing counts two, five and eleven. Four seeded capacity cases each exposed an eleventh unfinished subject.
- `green-final` passed 46 unit methods and three UI methods through the complete test wrapper, exit 0. UI durations were 16.626 seconds for larger-text feedback/Undo, 114.015 seconds for dark half-started ten plus remaining two, and 115.830 seconds for light fresh ten plus remaining two.
- `capacity-final` passed all 21 batch methods, including two additional checks for continued normal progress after acceptance and restored legacy overflow with delayed retries. Total distinct verified unit methods: 48. Production source did not change between these runs.
- Both final wrappers retained count validation, transport inspection and runtime-warning rejection. Canonical Xcode generation was restored after each temporary source-manifest run.

Evidence is retained in the delivery checkout under ignored `.local/wrap-up/`, with the run names above, `.xcresult` bundles and wrapper logs. Production `ReviewSessionViewModel.swift` SHA-256: `716e79f12a0edec3c96ec19795cc75b2a7f9b4558a9b8f83b33da54759532a36`.

The native manifest compiled `ReviewWrapUpBatchTests`, its recovery/migration extensions, `ReviewWrapUpTransitionTests`, `ReviewServingPolicyTests`, `ReviewRemainingQuestionCountTests`, and their existing mock helpers, following `Scripts/test-appearance.sh`. Runs used `Scripts/test.sh`, Python 3.14, reusable DerivedData, and explicit focused minima of 46 unit/3 UI and then 21 unit/0 UI. The broad target was not run.

| Case | Expected result |
| --- | --- |
| Zero, one, four, nine or ten started subjects | Fill to ten; keep every started subject and current draft |
| One, two, nine, ten or eleven subjects remaining | Select min(10, remaining), for one-sided and paired reviews |
| Empty queue | Wrap Up remains off |
| Repeated wrong answers at capacity, four random seeds | Never open an eleventh unfinished subject; delayed retries remain usable across relaunch |
| Paired completion, Undo and final feedback | Count each subject once; preserve feedback and durable boundary |
| Toggle save failure and cancellation | Roll back failed metadata; reactivation starts a new batch |
| Acceptance frees capacity | Normal serving continues through all thirty subjects without exceeding ten unfinished |
| Restored historical overflow with delayed retries | Drain all twelve started subjects and retain mistake counts; leave three untouched |
| Legacy counter-only remainder one or five | Preserve the remainder, queue and random state |
| Uncertain review response | Retain the batch and block a blind second POST |
| Fresh light and half-started dark UI journeys | Finish ten whole subjects, return to Today, preserve and finish the remaining two |
| Larger-text dark wrong feedback and Undo | Activation shows ten, feedback survives, Undo restores the prompt |

## Manual Simulator acceptance

Using the Device panel and its bound driver, answered 部 Meaning correctly, advanced to 屋 with 23 questions left, enabled Wrap Up and inspected the displayed count of ten. The existing half-review was included. Entered an unsubmitted `roof` draft and canceled Wrap Up; the exact subject, question count and draft remained. The synthetic process used explicit fixture arguments, which deny production construction and raw external transport. The driver session was closed afterward.

![Light appearance after a half-review, with ten subjects selected](ten-with-half-review-light.png)

Normal dark appearance and larger-text dark feedback/Undo were exercised by the three UI methods above. No layout change was made.

## Reference and limits

The [official Review buttons guide](https://knowledge.wanikani.com/wanikani/review-buttons/) describes finishing the next ten reviews, a decreasing count and cancellation. Authenticated website review execution was not available. Native queue spacing remains the deliberate custom serving policy in development-workflow.md.

No full-suite, VoiceOver, landscape, hardware or phone-installation claim. Personal screenshot and private session transcripts are excluded.
