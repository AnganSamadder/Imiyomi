# Ground display manual audit

October11,2026, EDT/UTC-04. Root manually used Computer Use, not XCUITest.
Current app commit `b3eaf739eaff0247b85060fa361bc2d08781bb4b`, branch
`feat/fixture-first-lessons-ground-integration-20261010`.
Committed incremental strict build exited0; [quiet log](committed-build.log)
is empty. Current installed `WaniKani.debug.dylib` SHA256
`f6bc88bac25312c89fbc63c26530803f4671c00f791783810c878b80a9c7e649`
matches the StrictFixtureAudit build product. Device67109B9F-D2FE-42FD-83E0-92AAE86306DD,
iPhone17/iOS26.0.1/23A8464,portrait. Fixture `newUserFirstLessons`, retained
namespace `ground-display-manual-20261011-0732`. Default text=`large`;
larger text=`accessibility-medium`. PID/argv plus all three fixture/deny-all/run-ID
environment guards were checked in a separate completed call before each input,
appearance change or termination. No quiz answer, completion, note edit or live
account action occurred.

## Installation error retained, not current acceptance

03:28–03:29: Root mistakenly installed the preserved Debug product rather than
the new StrictFixtureAudit product. PID55559, dylibSHA256
`f8fbad68c37f75d7fe42324399e3e1135d793ad2fc46d2d32ae051ecdb9b3c0f`.
Today→Lessons→Advanced Lesson Picker→Ground→Batch, Please showed fallback
`ground`, no Examples/no notice. Captures
[00](simulator/LESSON-004-00-today-light-default.png),
[01](simulator/LESSON-004-01-ground-fallback-light-default.png) document this
installation error, not a runtime regression in b3eaf739. Root guarded-terminated
55559, installed the strict product, compared its installed hash, and relaunched
the SAME namespace as55993. No store reset. That restores the picked local session.

## State-by-state interaction log

All website comparisons refer to [comparison.md](comparison.md). Exact screenshot
capture times below are EDT. A named screenshot means original simctl capture
after manual interaction; it is not an automated UI test.

| Inventory IDs / state | Time | Manual controls and expected behavior | Observed result / original screenshot |
| --- | --- | --- | --- |
| LESSON-004/007, restored Ground header, Light/Default | 03:30:33 | On strict app Today15/25/0, tap Today’s Lessons. Expect selected Ground Study1/1, 一 and Name/Examples navigation. | Pass scoped display: 一/Ground/Radical/Level1, Study1/1, Name and Examples buttons. [02](simulator/LESSON-004-02-ground-header-light-default.png). One stale AX-ID error was resolved by a fresh tree before retry. |
| LESSON-035, Examples and fixture notice, Light/Default | 03:30:51 | Tap Examples. Expect ordered 一/One, 三/Three, 上/Above and explicit synthetic notice. | Pass scoped display: section jumps into view, two-column grid preserves order, all labels and complete notice visible. [03](simulator/LESSON-035-03-examples-light-default.png). |
| LESSON-035, Examples and notice, Dark/Default | 03:31:07 | Change owned device to Dark; inspect same state. | Pass scoped display: all three cards and complete notice readable. [04](simulator/LESSON-035-04-examples-dark-default.png), explicitly viewed from saved PNG. Immediate CUA image sometimes missed glyphs; settled PNG contains them. |
| LESSON-035, Examples, Dark/Accessibility Medium | 03:31:43 | Set larger text, tap Examples. Expect scalable ordered cards. Attempt scroll then drag toward notice. | Cards pass: one-column One/Three/Above, no truncation in [05](simulator/LESSON-035-05-examples-dark-axm.png). Notice below viewport remains unverified. Scroll/drag returned `Computer Use server error -10005: noWindowsAvailable`, including one bundle-ID rebinding check. Not an observed app-scroll failure. |
| LESSON-035, Examples, Light/Accessibility Medium | 03:32:30 | Switch Light, inspect same larger-text Examples state. | Cards pass in [06](simulator/LESSON-035-06-examples-light-axm.png); notice below viewport unverified. |
| LESSON-007, Name, Light/Accessibility Medium | 03:32:44 | Tap Name. Expect named meaning section reachable without clipping. | Pass scoped display: Ground/Primary Meaning and study-material prompt visible, [07](simulator/LESSON-004-07-name-light-axm.png). No note edit. |
| LESSON-004/035, switch to Barb, Light/Accessibility Medium | 03:33:18 | Advanced Lesson Picker→Barb→Batch, Please. Expect no Ground-only Examples or notice. | Pass: Barb Study1/1; fresh complete AX tree contains neither Examples nor fixture notice, [08](simulator/LESSON-035-08-barb-notice-cleared-light-axm.png). Capture shows header, not proof of unseen lower-page content by itself. |
| LESSON-025/026, interruption/relaunch, Light/Default | 03:34:06 | Picker→Ground→Batch, Please. Restore Default text; guard then terminate55993 and launch same strict app/namespace as57219. | Today remains15 recommended/25 available/0 reviews, [09](simulator/LESSON-026-09-relaunch-today-light-default.png). No lesson was accepted. |
| LESSON-026, selected Ground restoration | 03:34:35 | Tap Today’s Lessons after fresh AX refresh. Expect Ground Study1/1 restored. | Pass, [10](simulator/LESSON-026-10-ground-restored-light-default.png): 一/Ground/Name/Examples restored. No seed/store reset. |
| LESSON-026/035, restored relationships | 03:34:44 | Tap Examples again. Expect reconstructed ordered examples and notice. | Pass scoped display, fresh AX names all three identities; [11](simulator/LESSON-026-11-examples-restored-light-default.png). |

## Accessibility and remaining gates

AX inspection: subject identity combines glyph/type/name; Name/Examples have jump
hints; related cards combine glyph/Kanji/name; fixture notice combines title and
complete explanation; unavailable Previous Subject is disabled. This is not
spoken VoiceOver traversal or a numeric contrast/touch-target audit.
Default notice wrapping passes both appearances. Large-text notice visibility,
manual gesture scrolling and spoken VoiceOver remain blocked-verification with
the exact UI-control limitation above; orientation remains unverified. No new
loading/error/retry/quiz/completion acceptance is inferred from this display slice.
LESSON-009 mnemonic remains unprovided in this fixture; live lesson actions are
intentionally not performed. All whole inventory IDs remain partial.

## Technical Analysis

- Problem: the admitted new-user account has intentionally minimal content;
  actual Lesson study lacked the observed Ground glyph/examples.
- Solution: resolve a transient display-only supplement with explicit synthetic
  metadata, while preserving account bytes, counts and assignment-only restoration.
