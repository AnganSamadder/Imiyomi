# Combined Review / Lesson manual audit — partial

October11,2026 07:47–07:50UTC. App commit `3fe35d61`; product candidate
`4cf1acd4ae529224d0adf4aad629f2c2304ddc33`. Strict committed incremental build
exit0, complete quiet log empty (`committed-build.log`). Built/installed dylib
SHA256 `e106912db05b4ed003d960d0250385790de7ddabba8e8fb097c2fa625c2d1e7e`.
Owned iPhone17/iOS26.0.1/23A8464, portrait, Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`.

Synthetic ordinary `rateLimited`, new namespace
`review-queue-lesson-manual-20261011-0750`. Actual argv:
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario rateLimited`.
PID64114 then64665 after SAME-namespace interruption/relaunch. Separate completed
PID/argv and UI-testing=1/deny-all=1/exact-run-ID checks preceded every input,
appearance change and termination. Correct StrictFixtureAudit product installed;
older namespaces/stores preserved. No answer entered/graded, live account or
Keychain access, external write or private capture.

Computer Use supplied manual interactions; no XCUITest credit. simctl only
installed/launched, changed owned appearance/text size and exported screenshots
after interactions. Default=`large`, larger=`accessibility-medium`.
LD/DD/LA/DA = Light/Dark at Default/Accessibility Medium. Times are UTC capture
mtimes; filenames relative to `simulator/`. Every row uses
[website comparison](comparison.md), with current rendered visual gate blocked.

| UTC/mode | IDs | Controls / steps | Expected → observed / result | Screenshot |
| --- | --- | --- | --- | --- |
| 07:47:39 LD | REVIEW-030, AUTH-007/008 | Guarded launch; Computer Use inspection | Loaded root, fault belongs to Reviews → expired429 guidance/Retry, not startup-sync failure. Scoped pass; disabled3seconds missed. Today-first plan expectation not met: existing startup policy routes rateLimited to Reviews. | `REVIEW-030-00-expired-refusal-light-default.png` |
| 07:48:09 LD | REVIEW-001/002/029/030 | Indexed Retry | Load blank queue → 部 Kanji Meaning,24 questions, blank field. Scoped pass. | `REVIEW-029-01-retry-blank-24-light-default.png` |
| 07:48:16 LD | REVIEW-026 | Indexed blank Submit | No grade/advance → blank部/24 retained. Scoped pass. | `REVIEW-026-02-blank-submit-no-advance-light-default.png` |
| 07:48:28 LD | REVIEW-026/027 | Indexed answer-field tap | Focus/software keys/Submit reachable → visible above keyboard. Scoped layout/focus pass, placeholder contrast open. | `REVIEW-026-03-keyboard-light-default.png` |
| 07:48:40 DD | REVIEW-026/027 | Owned appearance dark | Field/Submit/keys fit → fit; settled exported PNG contains Submit label. Scoped layout pass. | `REVIEW-026-04-keyboard-dark-default.png` |
| 07:48:53 DA | REVIEW-026/027 | Owned text size Accessibility Medium | Count/field/Submit fit → visible above keyboard. Scoped layout pass. | `REVIEW-026-05-keyboard-dark-accessibility-medium.png` |
| 07:49:06 LA | REVIEW-026/027 | Owned appearance light | Larger-text controls fit → visible; settled exported PNG required for label. Scoped layout pass. | `REVIEW-026-06-keyboard-light-accessibility-medium.png` |
| 07:49:28 LA | REVIEW-026 | Fresh AX; actual software Return | No grade/advance → keyboard dismissed, blank部/24 retained. Scoped pass. Earlier stale-index click refused before input; fresh ID50 succeeded. | `REVIEW-026-07-blank-return-no-advance-light-accessibility-medium.png` |
| 07:49:47 LD | REVIEW-020/021/030 | Restore default; guarded terminate64114, relaunch SAME namespace/argv; verify64665; inspect through Computer Use | Retain blank question/consumed fault → 部/24, focused keyboard, no second429. Scoped pass. | `REVIEW-021-08-relaunch-blank-24-light-default.png` |

## Unfinished checks

- Today/Progress and actual Today Reviews-card reentry: tabs visible, AX only
  exposes their container. One fresh coordinate click failed `Computer Use
  server error -10005: noWindowsAvailable`, matching Ground's provider limit.
  No tab-navigation credit. RootAppStartupPolicy explicitly chooses Reviews
  for rateLimited; not evidence of account contamination. Current Today3/12
  and level4 remain manually unverified despite historical/automated evidence.
- Disabled3-second Retry and refusal DD/LA/DA: initial interval elapsed; no
  rearm/reset/extension. Historical four-mode refusal evidence stays historical.
- Fresh official visual comparison: Helium reached Review/API URLs/titles,
  but screenshots stayed gray. Content status is separate in comparison.md.
- Placeholder contrast fix is separate. Formal contrast/touch measurement,
  spoken VoiceOver and orientation unverified. AX exposes subject/kind/count,
  field/Submit/Retry/top-control hints; this is not spoken semantics proof.
- Loading, other failures, actual answers/submission/completion outside this
  bounded journey. Live mutation intentionally not performed, not live-verified.

Result: partial; no whole-ID promotion/exclusion. Current queue, blank-input,
four-mode keyboard and restoration checks pass only within the recorded scope.
Follow-up commit pending. No security/accessibility settings were changed.
