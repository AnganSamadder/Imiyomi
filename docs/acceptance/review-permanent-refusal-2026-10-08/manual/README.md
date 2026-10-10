# Review permanent refusal: manual presentation and history sheet

October 8, 2026, 01:45–01:49 UTC. App commit
`004e775b0b256c1be8e86f360f4dd0a73501be9c`. Owned iPhone 17 Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1/build 23A8464,
portrait. Built and installed strict-audit dylibs both have SHA-256
`145f5491e8aff97a0ec3b210a32d18144bfe830f0c61f11ed185d922792fe501`.

These are Computer Use interactions with rendered Simulator controls, not
XCUITest. The five original PNGs are 1206×2622 and were visually inspected by root.
Only synthetic fixture content appears. `REVIEW-029` and `REVIEW-015` remain
partial; the scoped checks below do not advance whole-ID verdicts.

## Admission

Each launch used ordinary authenticated `criticalItems` with
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario
criticalItems`. Before input, actual PID/argv was inspected, then only the three
guards below were verified in a separate completed tool response:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<listed namespace>
```

| PID | Namespace | Appearance/text |
| --- | --- | --- |
| 86078 | review-refusal-manual-light-20261008-0146 | Light/Default |
| 86372 | review-refusal-manual-dark-20261008-0148 | Dark/Default |
| 86704 | review-refusal-manual-axm-20261008-0150 | Dark/Accessibility Medium |

Theme flags were `-darkModeEnabled NO/YES`; text flags were
`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL` or
`UICTContentSizeCategoryAccessibilityM`. Namespace suffixes identify runs, not
exact action times. Only the owned app was terminated between these launches;
storage, namespaces and devices were not cleared.

## State-by-state interaction log

### REVIEW-029 — critical refusal, Light/Default

- PID 86078. Inspect rendered Today with zero lesson/review counts.
- One stale Review index was refused. Refresh the full AX tree, resolve the
  visible Reviews card and click its exposed action.
- Expected: full initial-statistics-only restriction; no retryable queue.
- Observed: Reviews/Session, “Unable to start reviews,” full restriction and
  disabled “Retry unavailable.” AX Help contains the full restriction.
- [Screenshot](simulator/REVIEW-029-critical-refusal-light-default.png), capture
  `2026-10-08T01:46:11Z`. The reason wraps without clipping; control fits above
  the tab bar. Wrap Up is disabled; Last Answers is available.
- Result: scoped presentation passes after the earlier enabled-Retry mismatch.
  The disabled button was not forced or tapped; programmatic eligibility is
  separate [focused test evidence](../executed-green/README.md).
- No keyboard, answer entry, spoken VoiceOver or quantitative contrast check.

### REVIEW-029 — critical refusal, Dark/Default

- Relaunch into fresh guarded namespace as PID 86372. Inspect Dark Today,
  resolve the visible Reviews card from the full AX tree and click it.
- Expected/observed: same complete reason and disabled “Retry unavailable,”
  with matching AX Help and dark surfaces.
- [Screenshot](simulator/REVIEW-029-critical-refusal-dark-default.png), capture
  `2026-10-08T01:47:02Z`. No visible clipping or tab-bar overlap.
- Result: scoped Dark presentation passes. No retry activation, keyboard,
  manual VoiceOver or deep navigation acceptance.

### REVIEW-015 — empty Last Answers, Dark/Default

- Same PID 86372/namespace. Click the visible top-right Last Answers action
  resolved in the fresh Review AX tree.
- Expected: no invented history for the initial-statistics-only account.
- Observed: sheet titled “Last Answers,” with “No attempts yet.” AX exposes
  heading and text plus secondary Cancel; no visible Close button.
- [Screenshot](simulator/REVIEW-015-critical-history-empty-dark-default.png),
  capture `2026-10-08T01:47:20Z`.
- Result: actual manual sheet opening and empty presentation pass. No filled
  history, Light/larger-text sheet, spoken VoiceOver or website comparison.

### REVIEW-015 — dismiss empty history and return, Dark/Default

- Same PID 86372/namespace. Invoke only the heading's exposed secondary Cancel.
- Expected: dismiss sheet and return to the unchanged failed Review state.
- Observed: sheet dismissed. After the transition, refresh the full AX tree;
  complete restriction, disabled Retry/Wrap Up and Last Answers are present.
- [Screenshot](simulator/REVIEW-015-critical-history-dismissed-dark-default.png),
  capture `2026-10-08T01:47:45Z`.
- The trailing toolbar pill appears light gray after dismissal; retain the
  observed highlight without attributing a cause or claiming visual equivalence.
- Result: scoped modal dismissal/return passes. It does not prove general tab,
  back-navigation or relaunch restoration. No storage or account write occurred.

### REVIEW-029 — critical refusal, Dark/Accessibility Medium

- Relaunch fresh guarded namespace as PID 86704. Inspect larger-text Today;
  guidance wraps and Refresh is partly covered, not invoked.
- Click the visible Reviews card through its fresh AX action.
- Expected/observed: larger Session heading, complete multiline restriction,
  disabled “Retry unavailable,” matching full AX Help. All fit above the tab
  bar without visible overlap or truncation.
- [Screenshot](simulator/REVIEW-029-critical-refusal-dark-axm.png), capture
  `2026-10-08T01:48:25Z`.
- Result: scoped larger-text presentation passes. Light larger text, history
  sheet larger text, scrolling, keyboard/focus and spoken VoiceOver remain open.

## Website comparison, limits and follow-up

The [earlier Helium Item Lists recheck](../../fixture-critical-account-coherence-2026-10-07/official-postimplementation-observation.md)
was on source `e9788875`, not this Review repair. No new official website surface
was observed during these five states. This fixture-only permanent refusal has
no live website equivalent: it protects an unsupported study persona and is not
an approved parity exclusion. No final website/critical-list/Room comparison is
claimed. The safe pre/post product comparison is the earlier enabled Retry
versus this disabled control; screenshots remain separate immutable packets.
A [subsequent Last Answers comparison attempt](../official-postimplementation-attempt.md)
reached the public URL in Helium but rendered blank after one reload. It is
blocked comparison evidence, not an observed official empty-state match.

AX clicks and the exposed Cancel action work. Coordinate input has previously
failed `noWindowsAvailable`; it was not repeatedly retried here. Deep routes,
touch targets, scrolling, full navigation restoration, keyboard, supported
landscape and spoken VoiceOver remain unverified. AX Help/disabled-state
observations are not spoken VoiceOver evidence. Loading, offline/429 and
successful mutation-result interactions are not covered by this fixture.

Follow-up source is `004e775b`; unresolved checks stay visible under the same
inventory IDs. No live owner mutation, credential exposure, external transport,
push, erase, uninstall, namespace clearing or unrelated-device action occurred
in this packet. No whole-ID acceptance or exclusion is recorded.

## Technical Analysis

The previously visible permanent-refusal retry is now consistently disabled in
three appearance/text combinations. Manual history opening and dismissal retain
the refusal screen. This closes the bounded load-control presentation defect;
it does not close the complete Review parity requirement.
