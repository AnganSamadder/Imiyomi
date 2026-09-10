# Development history

This publication records committed work through `63aeb0432b56f3cdef9d7bb3591e39c833785724`, the September 9, 2026 cutoff accepted by development. Its metadata records 2,674 original commits from 447 captured refs. Those published archive objects and refs live in [wanikani-mobile-archive](https://github.com/AnganSamadder/wanikani-mobile-archive). The new repository copies exact accepted main ancestry through `6a2e56dcc4c94c00d5f72a30f67c141490bfe8cf` and selected active branches; it does not duplicate the archival branch collection. The publishing clone has independent Git storage; uncommitted and later development stays with its owner.

The existing [wanikani-app repository](https://github.com/AnganSamadder/wanikani-app) remains unchanged. It already contained merged [PR 1](https://github.com/AnganSamadder/wanikani-app/pull/1), [PR 2](https://github.com/AnganSamadder/wanikani-app/pull/2), and [PR 3](https://github.com/AnganSamadder/wanikani-app/pull/3). The first publication repository started a separate squash-merge history for accepted work. This repository continues that exact accepted ancestry; its new PR numbers are independent of the archive's numbers.

## Implementation and verification

Dates below retain the original Git timezone, America/New_York. A source commit proves that code existed. It does not prove a test or manual check passed. Retained validation is described only at its recorded scope.

| Work | Original development and integration | Verification limits |
| --- | --- | --- |
| Native foundation | January 25 to 28, 2026. `fd43de7a` starts the graph; networking `a5a5cad7`, Keychain `c88f4262`, SwiftData `5bece3f5`, offline sync `37b61dd0`, native reviews `fedaec92`, lessons `c30fafbc`, dashboard `8952c442`. | Test source exists, but no corresponding January execution record was recovered. No current acceptance is inferred. |
| Monorepo and shared tokens | February 26. Bun/Turbo `72f428d7`, iOS relocation `6df42c38`, Android shell `5bc82b9b`, tokens `a8145dbe`. | Shared tokens were independently checked again for publication. Android remains a placeholder shell. |
| Review engine and persistence | February 26 to March 3. Study materials `1a5ddaf2`, normalization `0a1fc9b6`, queue recovery `641447ae`, undo `31d08909`, schema compatibility `9512b456`, streaming sync `e1a6f5f5`. | Committed tests establish test implementation dates. Their presence alone is not a recovered run result. |
| Recovery and CI | Parked August 4 recovery `8a00d7c` branches from `545e65df`. CI originals end at `daed7658`; the existing GitHub integration ends August 11 at `e41e35ac`. | Retained August 11 evidence reports 61 supervisor contracts and the clean-clone aggregate gate passing. These are historical CI results. |
| Today and Progress | Forecast `18940736` originated August 11. Progress `d0bf07d1` was authored August 12 at 05:33 and integrated at 13:46. Later destinations, periods, heat maps and widgets continue through September 3. | TODAY-019 and TODAY-020 have August 12 manual passes. Those narrow historical passes do not certify the changing dashboard or app. |
| Lessons | August 11 to September 9 adds persistence, full batches, picker ordering, kana input, retry and restoration. Key commits include `922e9925`, `c71d4007`, `fb6d4a49`, `10535a5d`, `39e021b8`, and `0322a3c7`. | Retained August 21 evidence reports 54 LessonSessionViewModel tests and two regressions passing. Later keyboard and navigation work still has manual/accessibility gaps. |
| Reviews and shared learning lifecycle | January to March logic is extended August 11 through September 9 with retries, feedback, completion and crash recovery. `daa91b09` originated September 3 and was copied as `cf344533` on September 8. | The September 3 implementation explicitly had blocked XCTest. Later bounded manual recovery checks do not backdate completion or clear every Review requirement. |
| Subjects, Extra Study and account settings | August and September work adds search/detail navigation, study-material journals, Extra Study restoration, audio, preferences and account transitions. Examples include `1ee7cdbe`, `accf50de`, `948f24a7`, `434960c0`, and `3d316336`. | September 9 Extra Study progress evidence is bounded to the tested flow. The later shared-input record retains an initial-reading autofocus failure. Account cleanup and accessibility still need their full gates. |
| Native Community | Original native read work `f1857a4f` on August 20 was copied into integration as `1d4e1ee0`. Search, writes, rich content and durable cooldowns follow through September 3. | Early passing request tests did not establish production composition. Fixture behavior and native production parity remain distinct. |
| Hermetic validation | Fixture and account isolation evolve August 4 through September 9. Strict evidence at `0eced0b1` records 44 positive runs across 11 cases and two negative checks. | This supports those isolation cases, not full product acceptance or all catalog cases. |
| Final keyboard/chart checkpoint | September 9 chart controls `6c1bbef8` become `cf9d71ab`; shared pending-n `b67e40fa`, contrast `d20b5b91`, Backspace `f47a628c`, and test helper `7f9683f3` reach cutoff `63aeb043`. | All 33 focused checks passed. The UI test failed before reaching the accessibility audit; the corrected helper has no later result inside this cutoff. |

## Source mappings

[commits.json](provenance/commits.json) records every original SHA, parents, original author/committer timestamps, subject, integration ancestry, and corresponding archive SHA. [branches.json](provenance/branches.json) preserves every captured branch alias. [copied-commits.json](provenance/copied-commits.json) identifies 878 exact stable-patch matches and seven adjusted pairs. Similar titles alone were not treated as proof of equivalent code.

The [requirement snapshot](provenance/requirements/README.md) preserves all 352 source IDs and verdicts: 2 verified, 345 partial, 5 missing. It summarizes the development-owned inventory and does not replace it. The source-to-publication mapping records where code is admitted or remains draft.

The original recovery snapshot, pre-split history, guardrails work and prototypes are preserved even where they are not ancestors of the selected integration. Patch-equivalent originals remain part of the authentic graph. An unmatched original is not automatically a missing feature; some commits group changes differently.

## Archive handling

Original pre-parity history retains its original SHA where safe. Later archive branches remove `apps/ios/designs/reference/parity/` from every historical tree. That directory contains unreviewed screenshots, copied reference pages and operational evidence. The complete local originals remain access-controlled. No raw sessions are uploaded.

The filtered archive preserves author/committer metadata, messages, ordered parent relationships and empty commits. Its SHA mapping makes the removal explicit. Original SHAs and sanitized archive SHAs are not interchangeable. Historical machine files remain only in archival history; publication branches omit them.

Historical verification summaries were cross-checked against Git and retained session/evidence records. Those private records remain in the ignored operational plan. The new PRs and publication commits use their actual September 9 creation dates. No human review, test result, historical date or signature is manufactured.
