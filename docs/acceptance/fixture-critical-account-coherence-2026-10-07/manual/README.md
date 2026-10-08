# Critical account: reachable manual refusal checks

October 8, 2026, 01:22–01:27 UTC. Committed app source
`e9788875b110915352b652c9489d55e693e50b70`; evidence HEAD `5fb6c81e` did not change
the app. Owned iPhone 17 Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`,
iOS 26.0.1/build 23A8464, portrait. Built and installed strict-audit dylibs both
have SHA-256 `a9973c9f72b32eae5674309864241bdb21de3a7d14fa5a200f86488701be1da5`.

These checks support `TODAY-011`, `PROGRESS-006`, `SUBJECT-037` and `REVIEW-029`; they do not
exercise the actual critical list or Room Detail. No whole-ID verdict advances.

## Admission and input limits

Ordinary authenticated `criticalItems` fixture, not production. Every launch used
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario
criticalItems`, with appearance/text overrides below. Before every input, root
read actual PID/argv, then only these three environment guards in a separate,
completed tool response:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<listed namespace>
```

| PID | Namespace | Appearance/text |
| --- | --- | --- |
| 79567 | critical-manual-light-20261008-0122 | Light/Default |
| 79876 | critical-manual-light-20261008-0122 | Light/Default, same-namespace relaunch |
| 80153 | critical-manual-dark-20261008-0127 | Dark/Default |
| 80273 | critical-manual-axm-20261008-0129 | Dark/Accessibility Medium |

Theme overrides were `-darkModeEnabled NO/YES`; text overrides were
`UICTContentSizeCategoryL` and `UICTContentSizeCategoryAccessibilityM`.
Namespace timestamps are identifiers, not exact action times.

CUA rendered the owned Simulator window and AX tree. A coordinate click on the
visible Lessons tab failed `noWindowsAvailable`; one fresh app binding and the
exposed window Raise action followed by the same click failed identically.
The visible Today Lessons card's **AX click worked**, establishing a safe input
alternative. After relaunch, one diff-tree Review index was stale and refused;
a full-tree refresh resolved the visible card and its click worked. No offscreen
element was invoked. Coordinate taps, tab/back navigation and scrolling are not
verified by these successful AX card actions.

## State-by-state interaction log

### TODAY-011 — critical Lesson refusal, Light/Default

- PID 79567. Inspect Today: both visible queue counts are zero.
- Click the visible Today’s Lessons card using its freshly resolved AX action.
- Expected: explain the initial-statistics-only restriction; no retryable queue.
- Observed: Lessons/0⁄0 header, Lesson Queue, “Lessons unavailable,” complete
  restriction text and disabled “Retry unavailable.” AX hint matches the reason.
- [Original screenshot](simulator/TODAY-011-critical-lesson-refusal-light-default.png),
  capture `2026-10-08T01:24:33Z`, 1206×2622, root visually inspected.
- Text wraps without visible clipping. Disabled control not activated. No keyboard
  or spoken VoiceOver traversal; quantitative contrast remains unverified.
- Result: this reachable presentation matched the fixture acceptance criterion.
  It is not website parity or general Lessons acceptance.

### REVIEW-029 — critical Review refusal/retry, Light/Default

- Terminate only the owned app; relaunch same namespace as PID 79876 and verify
  admission. Relaunch returns to Today, not the previous Lessons tab.
- Resolve the visible Reviews card with a full AX tree after one stale-index
  refusal, then click it. Click its visible enabled Retry through AX.
- Expected: preserve the reason and make a known permanent refusal non-retryable.
- Observed: “Unable to start reviews,” complete restriction text, **enabled Retry**.
  Retry returns to the same refusal. This is a meaningful presentation/action gap.
- [Original screenshot](simulator/REVIEW-029-critical-review-refusal-light-default.png),
  capture `2026-10-08T01:25:25Z`, 1206×2622, root visually inspected after Retry.
- Wrap Up is disabled; AX exposes Last Answers, reason and Retry. No answer
  submission, local accepted mutation, live network or owner account was used.
- Result: partial/known mismatch. Independent source review confirmed the typed
  classification is lost; a separate Reviews worker owns the bounded repair.

### TODAY-011 — critical Lesson refusal, Dark/Default

- PID 80153, fresh isolated namespace. Inspect Dark Today and click its visible
  Today’s Lessons card through the freshly resolved AX action.
- Expected/observed: same full reason and disabled Retry; dark surfaces render.
- [Original screenshot](simulator/TODAY-011-critical-lesson-refusal-dark-default.png),
  capture `2026-10-08T01:26:05Z`, 1206×2622, root visually inspected.
- No visible clipping. Reason and disabled hint agree in AX; spoken VoiceOver and
  quantitative contrast remain unverified. No Dark Review exercise in this packet.
- Result: scoped Lesson presentation matched, not full appearance acceptance.

### TODAY-011 — critical Lesson refusal, Dark/Accessibility Medium

- PID 80273, fresh isolated namespace. Inspect larger Today: guidance wraps;
  Refresh is partly below the visible bottom and was not invoked.
- Click the visible Today’s Lessons card through its fresh AX action.
- Expected/observed: larger header, section label and complete multiline reason;
  disabled Retry fits above the tab bar with no visible truncation or overlap.
- [Original screenshot](simulator/TODAY-011-critical-lesson-refusal-dark-axm.png),
  capture `2026-10-08T01:26:39Z`, 1206×2622, root visually inspected.
- AX still exposes the heading, full reason, disabled status and matching hint.
  No scrolling or spoken VoiceOver traversal; no Light larger-text check.
- Result: scoped larger-text presentation matched; full Dynamic Type remains open.

## Website comparison and remaining acceptance

[Helium Item Lists observation](../official-observation.md) is public/read-only,
pre-implementation and limited to the rendered intro plus article AX content.
These fixture-specific safety refusals have no equivalent live website state.
They are deliberate test-platform limitations, **not exclusions**. No final
critical-list/Room side-by-side comparison occurred because those native routes
were not reached. No new official website surface was observed during these
manual steps. A [subsequent Helium recheck](../official-postimplementation-observation.md)
records the post-implementation rendered scope without claiming a comparison.

Actual critical list ordering/accuracy, Room statistics, deep navigation, scroll,
tab restoration, manual VoiceOver, error/loading/offline and supported landscape
checks remain open. Historical route verdicts are not current acceptance. The
initial-statistics-only persona still lacks supported Lesson/Review result
publication; the separate study-capable fixture contract remains incomplete.

No live account mutation, credential exposure, push, erase, uninstall, namespace
clearing or unrelated Simulator action occurred in this packet. The four PNGs
contain only synthetic app content. Accessibility-tree observations are not
spoken VoiceOver proof; CLI launch and screenshots are not manual interactions.

## Technical Analysis

Lesson's explicit unavailability contract survives actual rendered navigation
and three appearance/text combinations. Manual Review interaction uncovered a
redundant retry that the earlier message-only assertion did not cover. Repairing
that load-only classification must leave accepted-submission recovery intact.
