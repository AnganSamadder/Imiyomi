# Usable Reviews preview acceptance

This is a bounded owner-preview milestone, not full parity completion. The 375-item inventory retains its source-dated verdicts. Current base: protected `ce1c4a33`; recovery/copy/contrast evidence ends at `5a2ffced`, indexed by `d7363839`. Production checked assignment reads enter at `e8325a3b` (original worker `56141010`).

## Required observable journey

| Existing IDs | Check before handoff |
| --- | --- |
| REVIEW-001–007, REVIEW-016 | Ordinary Today navigation reaches a declared three-item mixed queue: radical Meaning, kanji Meaning/Reading, vocabulary Meaning/Reading. Counts reflect unanswered sides, not screenshot count. |
| REVIEW-008–012, REVIEW-025, REVIEW-032, REVIEW-037–038 | Correct answer, real incorrect/requeue, accepted meaning/reading alternative and wrong-kind non-grading correction. At most one synthetic accepted mutation per completed assignment. |
| REVIEW-013–015, REVIEW-026–027, REVIEW-035, REVIEW-046 | Last Answers/details, software keyboard, kana conversion, Submit and Return, sheet dismissal and draft retention. Sample changed screen families in Light/Default, Dark/Default and Accessibility Medium; retain exact accessibility limits. |
| REVIEW-017–023, REVIEW-042 | Finish a whole small session; correct summary and Today counts. Leave and cold-relaunch unfinished state without resetting its namespace. Exercise Wrap Up enable/cancel/completion in a separate fresh case. |
| REVIEW-024, REVIEW-028–031, REVIEW-039–041 | Meaningful loading/empty/read-failure/retry/cooldown and failed/ambiguous submission preserve work. Reuse valid source-pinned recovery evidence; do not repeat blank-input probes for coverage. |
| AUTH-007–011 | Fixture admission happens before production construction. Explicit selectors, isolated store, deny-all transport, no real token or live account writes. |

The source-pinned M1 journey and 21 original captures are recorded in `manual-test-log.md` and `screenshot-manifest-m1.json`: mixed grading, requeue, keyboard, details, unfinished/completed cold restoration and shared-account completion were manually exercised. Separate Wrap Up/fault checks, final changed-family comparison and owner handoff remain pending. These bounded results do not promote whole inventory IDs.

## Official read-only observation before implementation

October 12, 2026, approximately 00:53–00:55 UTC: actual incognito Helium Computer Use selected the existing public First Reviews tab and scrolled one page. URL: https://knowledge.wanikani.com/getting-started/first-reviews/ . No authenticated page or live Review was opened.

The rendered guide shows the dashboard Start Reviews action, a large blue radical glyph, gray Radical Name band, central Your Response field with a right-arrow submission affordance, and a lower row of clock/check/eye/kana/audio controls. After the actual scroll, the publisher's filled `drop` illustration and prose are visible. The guide says Enter or Submit reports right/wrong, continuing clears Reviews, and Recent Mistakes practice does not affect overall progress. The illustration is historical publisher material, not an observed live graded state. The prose does not prove native Return behavior, queue ordering, completion summary or transient errors.

Native type-colored prompt cards, full-width Submit, top history/wrap-up actions and iOS keyboard are deliberate adaptations. Subject information, answer kind, action priority and recovery must remain available. Compare again after the actual mixed journey. A durable browser export is omitted because the documented native browser API exposes capture bytes but no filesystem-save operation; detailed URL/date/visible structure is retained. No owner identity appears in the observation.

Recorded at 01:04:06 UTC after the interactions: actual read-only incognito Helium opened https://knowledge.wanikani.com/wanikani/review-buttons/#last-answers . The first scroll reached the Item Info section, not Wrap Up; its rendered correct vocabulary-answer illustration has a purple subject panel, green response bar and lower eye/Item Info control. The guide makes details available only after correct or incorrect grading and initially expands the answered half; another section can be opened explicitly. Root then clicked the exposed Wrap Up anchor (`#wrap-up`): rendered prose and publisher illustration show the clock action, next-ten whole Review limit, countdown and click-again cancellation. Clicking the exposed Last Answers anchor restored its rendered illustration: type-colored subject cards show entered meanings/readings, correctness marks and SRS outcomes beneath the answer bar; clicking a history item opens its subject page. This is fresh rendered guide evidence, not activation of any live Review control. The same article's AX describes click-to-insert Kana Chart and vocabulary audio after correct Reading; their artwork was not reached in this observation and gets no visual credit. No authenticated page, owner data, mutation or durable browser export.

## Rendered reference recheck after M1

October 12, approximately 01:52–01:55 UTC, actual read-only Helium Computer Use revisited the article above. Last Answers visibly shows horizontal, type-colored subject cards with meaning/reading attempts, correctness marks and SRS outcomes; native M1 capture15 instead uses a vertically ordered attempt list. Information is retained, but grouping/layout differ. Root clicked the actual Kana Chart anchor: the rendered illustration shows an ungraded vocabulary Reading, lower kana action, syllable-family tabs, individual kana/romaji tiles and Backspace. This matches the native insert/backspace behavior manually exercised in M1; native presentation uses an iOS sheet with Done rather than an inline panel. Clicking Play Audio rendered the correct vocabulary Reading and enabled speaker beside the lower controls; the guide explicitly restricts audio to that state. M1 exposes its native audio action in that state but does not prove pronunciation playback: fixture audio is silent. Clicking Wrap Up rendered its enabled numbered clock, next-ten explanation and click-again cancellation. These are public publisher examples, not live quiz states. No website write, authenticated page or account data was accessed. Browser filesystem export remains unavailable through the documented native capture API; detailed visible observations are retained instead. The two later native presentation fixes still require rebuilt-product manual comparison.

## Production-use boundary

The synthetic app must not be presented as live submission proof. Production queue reads use cached assignments; checked read failure now propagates rather than inventing an empty queue. The intended production VM journals a frozen payload before POST and prevents uncertain work from reposting. Current production read-only reconciliation always returns unknown: an ambiguous response can leave a session locked. Do not loosen that safety boundary or infer rejection from assignment state. The agent will not use owner credentials, submit live Reviews, or pressure-test live rate limits.

## Delivery contract

After actual end-to-end checks and one independent integrated review, retain a pinned installable `.app` outside disposable caches. Use a separately reserved owner-preview Simulator/namespace. Community work must use the development device and must not relaunch, reset, replace or consume the owner's preview.

## Technical Analysis

The missing proof is a complete mixed-subject journey, not another compilation or blank-input check. The explicit preview persona must preserve shared account identity/counts and restoration while remaining entirely separate from production dependencies and existing ordinary fixtures.
