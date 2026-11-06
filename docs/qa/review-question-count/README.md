# Review question count at accessibility sizes

Verified November 6, 2026, against base `6e2db2a` and app candidate `1567c24`. At accessibility Dynamic Type sizes, the existing remaining-question count now flows below the subject header as plain wrapping text. Normal sizes retain the existing header badge. Shared AppScreen users and all study, Undo, draft, persistence and account logic are unchanged.

## Executed verification

- `s04-count-before-01.xcresult`, test source `b06d6b0`, app source `6e2db2a`: one UI executed and failed at the count-below-subject placement assertion, 12.492 seconds.
- `s04-count-after-02.xcresult` at `1567c24`: two UI passed, no failures/skips; `Scripts/test.sh` exited 0 with focused minima 0 unit/2 UI and result, denied-transport and runtime-warning guards intact. The new 375-point Dark Accessibility XXXL journey checks count placement/width, draft retention through History, incorrect feedback and Undo. The normal Light neighbor checks draft, Wrap Up, help, History and cold restoration.
- Independent actual-diff review found no actionable defect. Added-line SwiftLint, adaptive-foreground audit, Markdown links and diff checks passed.

All execution used synthetic accounts and isolated storage with external transport denied. No live account or phone was used.

## Manual comparison

On the owned 375-point iPhone SE Simulator, Dark Accessibility XXXL shows all of “24 questions left” across two lines. Natural scrolling reaches the input, Submit stays above the keyboard, and History returns with the unsubmitted draft intact. Normal Light retains the single-line header badge.

| Before | After |
| --- | --- |
| ![Count clipped inside the capsule](before-dark-largest.png) | ![Count wraps below the header](after-dark-largest.png) |

The before capture is app source `713d22c`, retained from the prior action-clarity work. Its accessibility header is unchanged in accepted base `6e2db2a`, where the new baseline test reproduced the placement defect. The after capture is `1567c24`. Both use the same Simulator, appearance, Accessibility XXXL setting, Part Meaning prompt and 24-question count. These images do not establish pixel-position restoration.

![Normal Light badge retained](normal-light.png)

![Input and Submit at Accessibility XXXL](keyboard-dark-largest.png)

No font cap or scale reduction was introduced. Other accessibility sizes were not manually repeated; this check covers the largest category and the normal branch. Spoken VoiceOver, orientation, hardware and complete large-text layout acceptance remain untested. This is focused acceptance, not a broad-suite pass.
