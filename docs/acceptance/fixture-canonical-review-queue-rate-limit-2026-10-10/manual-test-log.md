# Review queue-start manual log — October10,2026

All entries use owned iPhone17 Simulator67109B9F-D2FE-42FD-83E0-92AAE86306DD,
iOS26.0.1/build23A8464, upright portrait and ordinary synthetic rateLimited
namespace `canonical-review-queue-429-manual-20261010-2016`. Actual app argv and
UI-testing/deny-all/run-ID guards were read in a completed separate tool response
before each input, appearance change, relaunch and owned termination. No live
credentials, owner account, answer or submission. Fixture data/storage preserved.

Official reference for every entry: read-only Helium
https://docs.api.wanikani.com/20170710/#rate-limit at about20:16UTC before repair
and20:26UTC after repair; title reached, settled body blank/browser chrome only.
Rendered comparison is blocked, not passed. Screenshot storage omitted because
the native Computer Use API has no documented durable file-export method here;
URL/title/time and blank-state observation are retained in README.

Before-repair app commit e5303318ae56aa7342f3118c7b3ae178b754c3c8, product3b24,
strict build857; installed hash66ea223a50c6ca8ca66ed748faadb99a9f908ec762ae163a0f9108529e3764b1.
After-repair app commit45e1375f32b736e2eb1053fac5d869f283afb0ce, strict build,
installed/built hash52bf6d8b714b0a3be807017949721409f0554e1030bb3a09cda59bc19635ed40.
Screenshot timestamps below are UTC capture times. Simulator/Xcode-only launch
is not the manual proof; the subsequent Computer Use actions/visible results are.

| IDs/time | Appearance/text | Exact steps and controls | Expected | Observed/result | Screenshot |
| --- | --- | --- | --- | --- | --- |
| AUTH-007/REVIEW-029,20:17:06 | Light/Default | Launch before-repair ordinary profile; dismiss retained Features menu through exposed Cancel; inspect app | Startup permits the canonical queue-fault journey | Sync Failed, wait/retry-shortly rate-limit explanation, Retry Sync and read-only cached choice. No numeric duration shown. Startup blocker found; no Reviews route pass | [00](REVIEW-029-00-startup-rate-limit-light-default.png) |
| AUTH-008/REVIEW-029,20:18:14 | Light/Default | Actual Retry Sync button11 tap; inspect settled screen | Retry reaches usable canonical account | Same Sync Failed. Failed acceptance, reproduced by actual-bootstrap regression; fixed45e. No cached continuation/sign-out | [01](REVIEW-029-01-startup-retry-still-failed-light-default.png) |
| REVIEW-029,20:24:54 | Light/Default | Same namespace after-repair launch59896; inspect initial Reviews route | Bootstrap no longer masks queue-start error; eligible Retry | Unable to start reviews, Rate limit window cleared. Retry now., enabled Retry. Bounded pass; initial disabled three-second window not witnessed | [02](REVIEW-029-02-queue-retry-eligible-light-default.png) |
| REVIEW-030,20:25:03 | Light/Default | Actual Retry button42 tap; inspect response | Ready twelve-item queue/24 questions, no answer yet | 部, Kanji Meaning,24 questions left, blank field, Submit, Last Answers with no-answer help. Retry→ready pass | [03](REVIEW-030-03-after-retry-ready-light-default.png) |
| REVIEW-030,20:25:13 | Light/Default | Actual answer-field46 tap, no typing/submission | Focus/keyboard usable | Visible caret; no software keyboard. Focus observed; keyboard-resizing/IME blocked-verification, not pass | [04](REVIEW-030-04-focused-no-software-keyboard-light-default.png) |
| REVIEW-030,20:25:30 | Dark/Default | Guarded Simulator appearance change; inspect same ready field | Information/actions remain readable and unclipped | Question/count/field/Submit visible, blank answer. Visual fit pass only; no measured contrast/VoiceOver | [05](REVIEW-030-05-ready-dark-default.png) |
| REVIEW-030,20:25:51 | Dark/Accessibility Medium | Guarded terminate59896; same namespace relaunch60305 with larger text; inspect | Same ready session, no rearmed429; text/actions fit | Same 部/24 questions/blank field and visible Submit. Restoration and bounded fit pass | [06](REVIEW-030-06-restored-ready-dark-accessibility-medium.png) |
| REVIEW-030,20:26:03 | Light/Accessibility Medium | Guarded Simulator Light appearance change; inspect | Larger-text labels/actions fit | Same ready information, no clipping on this portrait screen. Bounded fit pass | [07](REVIEW-030-07-ready-light-accessibility-medium.png) |

At20:26UTC, after fresh full AX/screenshot and fresh PID guards, actual visible
Today-tab coordinate150,1550 click returned `Computer Use server error -10005:
noWindowsAvailable`. No navigation success or Today3/12 comparison is claimed.
The provider does not expose individual tab buttons in this AX tree (only Tab
Bar container); no guessed secondary action or repeated input was used. No new
unchanged-state screenshot was added. Guarded owned termination60305 followed;
namespace/session retained. This is a blocked-verification control, not exclusion.

Accessibility observation: Wrap Up carries its ten-review help, Last Answers
has no-answer help, field/Submit/Retry have stable IDs and accessible labels.
Screen family fits Light/Dark and Default/Accessibility Medium after recovery.
Spoken VoiceOver order, target measurement, software-keyboard behavior, cooldown
screen in all appearances and supported orientation contract remain unverified.
The historical Features-menu inspection exposed no VoiceOver command; no new
settings rescue or claimed VoiceOver activation occurred.

Follow-up:45e repairs startup, actual startup GREEN four methods/six executions;
retry/cooldown persistence is also fixture-verified by the injected-clock test.
Obtain working native tab/keyboard interaction and rendered official reference
before claiming whole REVIEW-029/030. Live mutation/rate limiting intentionally
not induced, not live-verified. Full inventory verdicts are unchanged.
