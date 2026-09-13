# Current requirement snapshot

[current-2684c1ef.json](current-2684c1ef.json) preserves the 357 canonical requirement rows at source commit `2684c1efda92e970a8506656b9b61a85ad8b64c9`. It records 346 partial, 5 blocked-verification, 4 missing and 2 verified requirements. The earlier [352-row snapshot](snapshot.json) remains historical, including its contribution mappings and original Today milestones. This current snapshot does not assign new publication PRs or change the development inventory.

Five rows were added after `63aeb0432b56f3cdef9d7bb3591e39c833785724`: REVIEW-046 for incremental n-family input, REVIEW-047 for missing middle-n guidance, and LESSON-043 through LESSON-045 for chart insertion, Backspace and typing hints. REVIEW-047 is missing; the other additions are partial. LESSON-024, REVIEW-035, REVIEW-044, REVIEW-045 and SETTINGS-022 now carry blocked-verification verdicts. TODAY-019 and TODAY-020 remain the only verified rows, with the historical limits already recorded in the earlier snapshot.

## Recorded progress and remaining work

The JSON preserves each row's native, website, manual, visual, appearance, Dynamic Type, accessibility and automated status separately. These are recorded subgates, not completion percentages or a new verification run.

| Scope | Committed evidence boundary |
| --- | --- |
| REVIEW-026 and LESSON-017/029 | Manual portrait input and appearance checks pass. Final visual comparison and accessibility remain unverified. LESSON-029 retains its automated failure and partial native status. |
| PROGRESS-013/032 | Scoped manual recovery, refresh and appearance checks pass. PROGRESS-032 retains automated failure. Visual comparison and accessibility remain unverified. |
| REVIEW-039 | Manual recovery, visual and recorded automated checks pass. Accessibility remains unverified and the final verdict remains partial. |
| COMMUNITY-033 | Native implementation and recorded automation pass their scopes. Manual acceptance and accessibility retain failures. The row remains partial. |
| COMMUNITY-034 | Native implementation and recorded automation pass their scopes. Manual acceptance remains unverified; Dark mode and visual comparison retain failures. The row remains partial. |

The committed continuation record also retains the Lesson rotation/input failure, final rendered-reference limitations, unavailable spoken VoiceOver checks, and a failed Progress accessibility snapshot. Bounded native checks do not resolve those gaps. Exact live state checks remain limited by the prohibition on owner-account mutations. Publication has not rerun or reclassified any of this evidence.

## Uncommitted pause record

A separate, read-only snapshot contains nine files from four authorized paths. Its hash and stat inventories matched before and after copying. The modified status records an explicit user pause after the frozen commit. Two Community frames observe a child navigation save warning; Copy, Share and Retry had not been exercised afterward. One Community search image and three audio/settings website images are also retained locally. This snapshot supplies no new requirement verdict, fresh comparison credit or completed interaction claim.

The committed inventory remains the authority for the 357 rows. The uncommitted pause record is separate from its earlier active-state narrative and does not authorize resuming implementation.

## Provenance and privacy

The ignored local archive retains 1,674 changed parity paths, 3,516 commit/path version records and 1,808 unique original Git blobs from the source interval, including prior and frozen versions. Its index preserves full source SHAs, original paths, file modes, blob IDs, SHA-256 hashes, sizes and original commit dates. Raw account/reference captures, test logs and session metadata remain local. Metadata includes device identifiers, process details and fixture partitions; those fields have been omitted here. The raw archive has not received a comprehensive image privacy review and is not a public-upload package.

The snapshot includes the exact committed inventory's SHA-256 and a narrow projection of requirement names and statuses. It omits detailed evidence paths, runtime state and account content. Original timestamps describe source records or observations; the later snapshot time describes preservation only. No builds, tests or device interactions were performed for this publication intake. The retained parity scripts were not executed.

The imported `apps/ios/Scripts/parity-status.py` and its existing regression test are unchanged source from `5dfd58ca396df04e37a686c18fe900f5980595bd`. The script derives counts from a supplied canonical inventory and replaces only the marked totals block. Its default private inventory and dashboard are intentionally absent from the public repository. It is retained for source provenance and use with separately supplied local paths; it does not generate this publication summary or change canonical verdicts.
