# Confirmed fixture study cache — October 6, 2026

**Partial.** Focused contracts pass for ordinary high-workload confirmed Lesson/Review publication, recovery and routed Review behavior. A new committed-build manual comparison remains required. These results do not promote any complete inventory requirement.

## Scope and written acceptance criteria

Supporting IDs: LESSON-023/025/026, REVIEW-018/020/021/023/025, TODAY-001/003/004/010/012/029, SUBJECT-005/029/034, PROGRESS-005/007/012/013. Layout neighbors: TODAY-009/025/026/027/028 and PROGRESS-018. The preceding [workload manual audit](../workload-persona-manual-2026-10-06/README.md) records the stale Apprentice count, unreadable AXM digits and misleading loaded-category wording; those failures remain historical evidence.

The [transition plan correction](../account-transition-projection-2026-10-06/plan.md#correction--october-6-2026-publish-confirmed-mutation-resources) distinguishes server acceptance, confirmed client resources and full synchronization. No additional Sync action or fabricated sync timestamp is required.

Acceptance criteria:

1. A confirmed Lesson publishes its original assignment/subject identity, stage1 and accepted start timestamp to Progress, catalog and Today. Apprentice240 becomes241; full availability80 becomes79. Repeat confirmation/reconstruction must not duplicate activity or roll back newer state.
2. A confirmed Review finalization publishes the declared stage2→3 resource plus one Review, with assignment/catalog/aggregate agreement and due200→199. Identical replay must not add history or submissions.
3. Lost-response server acceptance alone does not publish a client transition. Confirmed reconciliation may publish once. An injected finalization write failure leaves the accepted journal and original cache intact; retry updates both together.
4. The actual routed Reviews ViewModel must use the same repository composition, not merely an unused helper.
5. Refresh, cache reads and reconstruction do not create events or change full-sync freshness. No official next-review interval is inferred: supplied unknown availability stays nil.
6. A pre-publication namespace with accepted legacy ledgers must not silently receive a pristine cache. Preserve its bytes and fail closed with a visible incompatibility reason; do not import ambiguous server receipts as confirmed client resources.
7. Existing single-radical and long-history diagnostic profiles retain their explicitly separate scope. They are not evidence of ordinary workload coherence.
8. Fixture admission and every root factory remain within the denied-network/isolated dependency boundary.

## Implementation and source boundary

Branch: `fix/fixture-account-review-coherence`. Final tested AppContainer blob: `f4da3d8152711d6511e2f6fc6778a0a029e6b4e0`; project.yml blob: `4fd7e607d344ef6aeec1851ece9aa7f004aaa854`. Both were uncommitted root changes during this focused run, on source checkpoint `8efb9a59`. The following integration commit packages those exact blobs; no test was represented as having run on an earlier committed product.

- Pure checked projection: `c60a4905`, based on worker `dce41806`. Validates assignment/subject identities, stage/resource agreement and exact applied Review receipts; round-trip replay cannot roll back a later state. Owns no authentication, persistence, transport or production dependency.
- Root-only fixture composition passes one isolated projection store to Today, Progress, catalog/search/detail and both Review factories. Ordinary `highWorkload` only; long-history/overflow/mixed-empty, typed scripts, dashboard comparison and explicit single-radical probes retain their separate seeds.
- Confirmed Lesson completion/readback publishes before clearing its recovery envelope. Unconfirmed response-loss receipts do not publish.
- Accepted Review finalization validates the journal and write gate, then serializes projected assignments/history and cleaned Review recovery state in one encoded fixture envelope. This narrows split-resource writes; it is not proof of crash-atomic disk durability or arbitrary concurrent multi-writer transactions.
- Fresh admission precedes valid direct Review submission as well as Lesson completion. Legacy completed/submitted ledgers without a projection cause a visible read failure, not a reset. Existing namespaces and raw ledgers remain preserved.
- Historical workload Review timestamps precede the fixed anchor, avoiding collision with a newly accepted anchor-time Review. Reads preserve the original full-sync date.
- Separate native layout commits: Today wording `aa922838`; adaptive Progress counts `4ce4d1fc`. Compilation below includes them, but appearance and spoken accessibility remain manually unverified here.

The high-workload account is synthetic level1 with320 subjects,80 unstarted lessons and240 started reviews. It is not authenticated mid-level metadata. Active-mid-level canonical identity/projection integration remains outside this repair.

## Website observed through Computer Use

Root reobserved the rendered public Item Spread guide in Helium Incognito at approximately17:30–17:32UTC on October6: <https://knowledge.wanikani.com/widgets/item-spread/>. Navigation used the existing public guide tab; owner Dashboard and subject tabs were left unselected. No live study/account action occurred.

The cyan Knowledge header leads to a white article. The first desktop illustration groups Apprentice, Guru, Master, Enlightened and Burned horizontally, with total counts16/24/14/78/352 and blue radical, pink kanji, purple vocabulary breakdowns. The graph illustration shows eight active stages—ApprenticeI–IV, GuruV/VI, Master and Enlightened—with a Details action at upper right; Burned is omitted. A table illustration uses rows with stage labels, all-subject totals and three type counts. Article text explains compact-row access to type counts when space is insufficient, hover totals and graph Details.

Native adaptation to check manually: vertical stage bars with explicit totals rather than hover; content-sized table columns at default text; labeled stage sections at accessibility sizes. Information and category associations must survive the adaptation. Public illustrations do not prove authenticated live controls, transient states or iPhone website responsiveness. Native screenshot export for this Helium surface was not documented; detailed URL/time/structure observations are preserved rather than an undocumented capture workaround. Earlier official Level Progress/First Lessons observations remain separately recorded in the preceding workload packet. Final native-to-website comparison is pending in the new manual packet.

## Focused automated execution

All runs used device67109B9F-D2FE-42FD-83E0-92AAE86306DD, WaniKani Platform Gate20260924, iPhone17/iOS26.0.1 (23A8464). StrictFixtureAudit configuration; actual fixture root admission; deny-all environment; independent run namespace/result paths; parallel testing disabled. No XCUITest or full suite ran in this slice.

| Run | Result / boundary |
| --- | --- |
| account-publication-red-20261006,17:14:47.380–17:16:06.989UTC |2 executed/2 failed, exit65. Correct stage/start/catalog/Apprentice/activity assertions exposed the static cache. No compiler/infrastructure failure. Raw result retained under `.local/project-ops/`. |
| account-publication-green-20261006,17:24:48.062–17:27:06.686UTC |5 projection-model methods passed, exit0. Root selectors omitted required parentheses and matched nothing; this run earns **no root integration credit**. Superseded implementation also missed native Reviews wiring and other findings. |
| account-publication-integrated-20261006,17:28:37.004–17:29:56.178UTC |13 methods/13 executions passed, exit0:8 root contracts plus5 admission checks. Native Review ViewModel, reconciliation and failed-finalization recovery included. Superseded by the final direct-submission admission repair. |
| account-publication-final-20261006,17:32:21.148–17:33:23.802UTC |21 methods/21 executions passed,0 failed/skipped/expected, exit0.11 root contracts,5 admission checks and5 projection-model checks. Exact summary and discovered test tree preserved below. |

Final evidence: [complete summary](final-summary.json), [complete test tree](final-tests.json). Complete quiet output and both structured outputs were read; local raw log/result bundle retained as `.local/project-ops/account-publication-final-20261006.log` and `.xcresult`. Quiet output contained the result path, test timing and “Testing started,” with no compiler warning/error. Exact selected names are those21 discovered in the preserved tree; no unmatched selector is credited.

Root contracts cover initial/stable workload Progress, long-history preservation, all31 actual fixture factories, confirmed Lesson/Review restoration, Lesson response-loss reconciliation, injected Review finalization failure/retry, routed Reviews ViewModel, direct unconfirmed submission admission, preserved legacy incompatibility and single-radical finalization. Model tests cover identity/resource consistency, exact replay, conflict rejection, seed coverage and Codable/history/freshness. Tests protect demonstrated behavior; no static-label/parser/property suite was added.

## Review, manual gate and remaining limits

Independent review found and root corrected: native Reviews bypassing the shared factory; historical timestamp collision; pristine legacy fallback; single-radical probe admission; and direct submission creating acceptance before cache admission. Observable regression contracts accompany each behavioral boundary. Layout had no static actionable finding; it still requires manual inspection.

New manual acceptance is planned under `docs/acceptance/confirmed-account-projection-manual-2026-10-06/`. It must use an exact committed Debug build/hash, fresh namespace, one Lesson8000 and one Review1000, refresh/relaunch, catalog inspection, Light/Default, Dark/Default, Accessibility Medium, Table→Graph→Table and pre/post Helium comparisons. Preserve the previous12d9 namespace and captures. Local2026 mutation timestamps versus the fixed2025 fixture clock must be disclosed; do not fake a Today activity increment or invent a schedule.

Still unverified: committed-build manual repeat, complete appearance cross-product, spoken VoiceOver, quantitative contrast, broader authentication/account identity, active-mid-level cache transitions, all other profile fault compositions and crash/interleaving durability. Prohibited live mutation remains intentionally not performed. No exclusions or inventory promotions, no main/guardrails changes, no owner-account mutation and nothing pushed.

## Technical Analysis

The observed defect was inconsistent readers after accepted fixture study work. One checked confirmed-resource cache now feeds the relevant readers, while server receipt suppression remains separate. Review recovery data and cache publication share one encoded boundary, and Lesson readback is idempotent. Focused tests establish those declared fixture contracts; only the next committed-build manual/visual audit can establish the sampled product behavior and layout repair.
