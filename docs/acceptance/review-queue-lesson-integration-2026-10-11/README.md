# Review queue recovery with the accepted Lesson slice

Base protected main `3c9548fda4d4f6d97a1a56150313e344c40d904a`, normal squash
PR147. Candidate `4cf1acd4ae529224d0adf4aad629f2c2304ddc33`, branch
`publish/review-queue-lesson-integrated-20261011`.
Accepted sibling commits63793551/be5e0f7c/89c56466/f3bf9177/ca5bea81/4cf1acd4
preserve original dates and historical evidence. AppContainer and project changes
are additive to Lesson main; Ground and placeholder candidates are not included.
Previous16/26 and five keyboard/neighbor executions remain historical. This
new combined candidate needs its own focused and manual gate.

## Written acceptance before current manual execution

IDs REVIEW-001/002/020/021/026/029/030, neighboring AUTH-007/008 and Lesson
keyboard/allowance/isolation. Whole inventory requirements remain partial.

1. New ordinary `rateLimited` fixture reaches Today3 Lessons/12 Reviews without
   a startup fault. Actual Today Reviews card opens queue-only429, not startup.
2. Capture disabled three-second Retry if safely obtainable; otherwise retain
   missed-window limitation. Do not lengthen the interval or reset the namespace.
   Explicit Retry after deadline loads a blank subject with24 questions.
3. Blank Submit/Return must not grade or advance. Keyboard/field/Submit fit in
   Light/Dark at Default and Accessibility Medium. Placeholder contrast remains
   a separate unverified fix; do not claim it accepted through this PR.
4. Same-namespace interruption/relaunch and actual Today-card reentry preserve
   blank subject/24 remaining, Today3/12, level4 and consumed one-shot429.
5. Revisit rendered official First Reviews guide and API Rate Limit in incognito
   Helium read-only after manual interaction. The guide/contract do not prove a
   live transient error, graded response or owner-account review mutation.

Root owns one Xcode/Simulator/Helium lane and checks actual PID/argv and three
fixture/deny-all/run-ID guards before inputs. Preserve all old namespaces. Use
correct `StrictFixtureAudit-iphonesimulator/WaniKani.app`, verify installed dylib
hash, and never substitute preserved Debug output. No production auth, token,
Keychain, request or live mutation is needed. All fixture changes stay local.

Current focused integration run passed19 methods/29 executions: existing
16/26 Review/root/admission/seed/allowance/critical/activity/auth neighbors plus
the three Romaji width/edit/submission regressions (duplicates selected once).
Zero failures/skips; exit0. The complete quiet output and exported summary/test
tree are `focused01.log`, `focused01-summary.json`, and `focused01-tests.json`.
Run2026-10-11 07:40:51.517–07:43:57.362UTC on the owned iPhone17/iOS26.0.1.
Two redundant `#require` warnings remain; no compile failure. This is unit/
integration evidence, not manual Simulator or website proof. No clean full-suite
or new XCUITest is claimed.

Current [manual log](manual-test-log.md) records nine native captures from the
committed strict build: actual Retry, blank Submit/Return, keyboard LD/DD/LA/DA,
and same-namespace restoration without another429. [Comparison](comparison.md)
separates current gray Helium captures from historical rendered reference.
Today-card navigation remains provider-blocked; no full acceptance or whole-ID
promotion. The written Today-first expectation above was not observed: existing
rateLimited startup policy deliberately selects Reviews. It was not changed or
silently treated as a Today pass. Initial disabled cooldown, fresh website pixels,
contrast/VoiceOver/orientation and wider Review states remain unverified.

## Technical Analysis

- Problem: accepted sibling Review recovery lacked validation on the Lesson
  slice now merged to main.
- Solution: integrate its queue-only clock/one-shot admission changes additively,
  then test and manually inspect the actual combined candidate before delivery.
