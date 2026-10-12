# Rendered website / native Review comparison — partial

Read-only public incognito Helium, October10,2026. No credentials, authenticated
queues or owner-account mutations. Native reference: [manual log](manual-test-log.md),
committed app`3565b7b5` on owned iPhone17/iOS26.0.1, synthetic `rateLimited`.

## Official surfaces actually observed

- ~22:50 UTC, [Rate Limit](https://docs.api.wanikani.com/20170710/#rate-limit):
  rendered Slate layout with sidebar, prose/code columns,60requests/minute,
  HTTP429 and RateLimit-Limit/Remaining/Reset headers. Publisher labels429
  “Forbidden”; this is not evidence forHTTP403 or native wording. This is a
  request contract, not an observed live Review-error page. Fresh page capture
  remained inline Computer Use output: the native app API has no documented
  file-export method. No undocumented screenshot mechanism was used.
- ~22:50 before native audit and23:00 after, [Doing Your First Reviews](https://knowledge.wanikani.com/getting-started/first-reviews/):
  blue Knowledge hero/navigation/search, white long-form guide, dashboard Start
  Reviews illustration. Post-audit rendered illustration shows blue radical
  glyph, Radical Name band, empty Your Response field with arrow, and five
  lower icon controls. Text says use Enter or Submit, clear the queue, then use
  Recent Mistakes/Extra Study for practice without progress effects. No live
  quiz was started. No completion/graded-feedback screen was observed here.

Saved through actual Helium right-click→Save Image As→native Downloads dialog:
[official blank radical illustration](website/REVIEW-026-official-radical-empty.jpg).
Saved UTC23:00; OS offered publisher-standard `.jpg`, which was retained rather
than falsely naming JPEG dataPNG. Copied unchanged into this packet. SHA256
`b76c3a0c5699bf237cb15f71494e0e91b413d008d32d7989e66369556241ee30`.
This is an official embedded publisher illustration, not a fresh full-page or
authenticated website screenshot. Native17 PNGs are current manual evidence.

## Sequential comparison after final implementation

| Requirement / native evidence | Matched semantics / native adaptation | Differences / remaining evidence |
| --- | --- | --- |
| REVIEW-001/002/029, native11/15/16 | Today Reviews count/card opens native question; Retry enters same flow. Native card is count-led rather than publisher cartoon/button. | Different synthetic active account, not official new-user widget. No live availability mutation. |
| REVIEW-004/016/026, native04–10/16 vs saved illustration | Subject, question-kind label, empty answer and explicit submission action retain the quiz hierarchy. Native keyboard remains below usable Submit. | Native pink Kanji Meaning vs illustrated blue Radical Name because subject types differ. No same-subject pixel claim; native remaining count/top controls supplement illustration. |
| REVIEW-026, native05/10 | Actual blank Submit/Return do not grade or advance. Native Return dismisses keyboard; meaningful answer semantics are separately tested, not exercised here. | Website blank-input behavior not observed live. Placeholder contrast open; Review return is not Lesson go. |
| REVIEW-029/030, native00–04/13–16 vs API documentation | HTTP429 fixture recovery uses operational deadline and explicit Retry; queue-only one-shot remains consumed on tab return/relaunch. Error/keyboard inspectedLD/DD/LA/DA. | Official transient UI unobserved; disabled3-second window missed; no live429 induced. Contract plus automated/manual fixtures only. |
| REVIEW-020/021, native14–16 | Same namespace preserves blank current subject/counts and consumed fault. | Guide does not establish interruption/relaunch UX. No pending mutation/graded-answer restoration was exercised. |
| REVIEW-027 | AX labels/hints and large-text field/Submit layout inspected. | Spoken VoiceOver, formal contrast, touch targets and orientation remain unverified. No whole accessibility pass. |

No exclusion, route-wide completion, exact responsive authenticated comparison
or live-verified mutation claim. The scoped queue-recovery journey passes the
recorded obtainable checks; all wider inventory requirements remain partial.
