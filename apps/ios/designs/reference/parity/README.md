# Development requirement inventory

[inventory.json](inventory.json) restores the full requirement registry for resumed canonical development. It contains 361 stable IDs: 357 inherited requirements and four new Extra Study discoveries. This reconciliation changes no inherited verdict or subgate value and certifies no requirement on the integrated app.

## Historical results and current evidence

Every inherited row has `recordScope: historical-source-checkpoint`. Its requirements, gaps, exclusions and status values come from original checkpoint `2684c1efda92e970a8506656b9b61a85ad8b64c9`. The historical counts remain 2 verified, 346 partial, 5 blocked-verification and 4 missing. Those two verified rows are historical results, not fresh acceptance of the canonical app.

EXTRA-022 through EXTRA-025 add Kana Chart access, insertion, Backspace and typing hints. Their retained discovery records say missing at the original inspection. The [September 15 kana packet](../../../../../docs/acceptance/extra-study-kana-2026-09-15/README.md) now records native implementation, scoped manual interaction, appearance/text checks and focused tests. It supersedes the absence observation for its product source, not every requirement gate. Exact official Extra Study chart behavior remains inferred, not directly observed. In the nested inventory schema, `website.status: not-observed` applies to that exact behavior; the public-guide observation remains explicit in the limitation. The original `not-run` values retain discovery provenance and must not be presented as the latest interaction results. No exclusion or complete parity is inferred.

[evidence-index.json](evidence-index.json) links 46 IDs to thirteen canonical acceptance packets. Each link names its narrow scope. The packets retain their own source checkpoints, dates, fixture conditions, failures and remaining gaps. Links do not overwrite the inherited status fields. Unlisted IDs have no indexed current packet, not a new missing verdict or an approved exclusion.

When recording new work, add the ID-specific observation and its evidence first. Change a verdict or subgate only through a separate, explicit assessment of the complete requirement and its remaining states. Preserve failed, unstarted and superseded results with their actual source and time. Do not infer a test or implementation date from a publication commit.

## Provenance and sanitation

The exact original inventory is retained locally at `refs/intakes/2684c1ef`, path `apps/ios/designs/reference/parity/inventory.json`. It is 1,006,693 bytes with SHA-256 `84631bc49f3d762e42a014ba77e6e26451511f5a53314d4ab1679d9f76ee6c13`, matching the published provenance snapshot. The original metadata is preserved under `sourceProvenance.originalMetadata`; its old branch and baseline identify the source record, not the resumed development branch.

This working copy is a derivative, not that exact blob. Three `website.limitation` values, TODAY-006, TODAY-032 and PROGRESS-009, omit owner-specific availability or history details. Their observation limits remain explicit. All other inherited row values remain unchanged, apart from the added `recordScope` field. The inventory records these sanitation changes. No inherited ID, row order, verdict, native/website/manual/visual/appearance/accessibility/automated status or exclusion changed.

Every evidence reference in an inherited row is a retained-local historical reference, including references embedded in prose and original test source paths. Resolve it against the recorded original checkpoint and preserved evidence archive. It is not a promise that the path exists in canonical development, nor permission to substitute a newer test or capture. The local archive may be needed for evidence created outside that committed tree. Unavailable artifacts remain unavailable; their historical verdicts are not silently reclassified.

No old screenshots, raw logs, result bundles, account data, process metadata, generated matrices or archive history are imported here. Text checks found no email addresses, credential assignments, credential-bearing URL queries, machine absolute paths or UUID identifiers. Those checks do not certify the omitted historical captures. Review each artifact before any later publication.

The [352-row snapshot](../../../../../docs/provenance/requirements/snapshot.json) and [357-row snapshot](../../../../../docs/provenance/requirements/current-2684c1ef.json) remain unchanged publication records. Their original hashes and claims must not be replaced with this derivative's metadata. The [snapshot checker](../../../../../docs/provenance/requirements/check_snapshot.py) checks its historical publication format, not this working inventory.

## Reporting and future edits

The [Extra Study tab-cover packet](../../../../../docs/acceptance/extra-study-tab-contrast-2026-09-15/README.md) records a keyboard-aware native layout repair. It retains the rejected cover that obscured Submit, the corrected manual interaction, a failed wrong-target automated tap and one passing readiness-check rerun. EXTRA-017 gains scoped End Session interaction and a landscape clipping gap, not dialog acceptance. Separate dark Subject Details title and forced-keyboard accessory gaps remain open.

The [chart-edit save-recovery packet](../../../../../docs/acceptance/extra-study-kana-save-2026-09-15/README.md) adds manual evidence for the one-time persistence failure left open by the first kana packet. Pending-draft relaunch, explicit Retry and fresh chart editing were exercised without new product code. It does not resolve repeated failure, corruption, Extra Study tab bleed or accessibility gates.

Development owns this registry. The preserved original checkout and parked history remain inactive and unchanged. The thirteen linked acceptance packets are canonical evidence; the index pins their Git blobs so later edits cannot silently change the recorded packaging boundary. REVIEW-039 has a scoped current-root manual packet. The later REVIEW-015/027 packet repairs blank completed history, enabled-row contrast and duplicate disclosure, with focused automated and manual appearance/navigation evidence. The PROGRESS-032 packet repairs visible Item List recovery through rotation, retaining baseline failure, failed automation, committed-app interaction and an independent manual repeat. COMMUNITY-006/020/033 have scoped related-topic recovery/dismissal acceptance and focused test coverage. The subsequent COMMUNITY-020/033 packet adds local navigation-save Retry/relaunch acceptance, not a new product implementation or full visual acceptance. The SETTINGS-001/COMMUNITY-033 appearance packet repairs sampled System/Dark startup status readability. The later floating-tab packet repairs Today content bleed with manual recovery, navigation and theme checks; it preserves rejected material behavior and older-iOS/accessibility limits. Whole requirements remain partial; each packet lists its remaining accessibility, functional and comparison gaps.

The existing `apps/ios/Scripts/parity-status.py` can read this nested inventory and report raw field counts without changing verdicts. Those counts mix historical results with new discoveries and must not be presented as current completion. No CURRENT_STATUS dashboard is imported or generated by this reconciliation.

Do not restore or run the old `packages/parity-matrix/scripts/generate.mjs` as an inventory update step. It builds from a hard-coded row set, refreshes selected historical records and overwrites the inventory and mirrors. Appended IDs outside its row set can disappear. The generator and its old mirrors are not canonical dependencies of this registry.

Before accepting a registry edit, check unique IDs, inherited-field changes, nested status values, source/evidence scope, and link targets. New evidence paths use repository-relative paths. An evidence-only change needs those data checks, not a new app build or Simulator run.

## Completion rule

The original completion rule still applies. Verified requires complete website, native, manual Simulator, required appearance, Dynamic Type, accessibility, automated and visual-comparison evidence. Blocked-verification requires complete native implementation and completion of safely obtainable checks, with an exact remaining prohibited or unobservable state. Partial means implementation or safely obtainable verification remains incomplete. Missing means no complete native user-visible implementation exists. Excluded requires explicit user approval and a recorded reason.

Fixture checks do not establish live-account behavior. Screenshots do not establish manual interaction, accessibility-tree inspection does not establish VoiceOver, and a focused pass does not establish full-suite or full-parity acceptance. This reconciliation grants no exclusion, changes no live account and adds no new acceptance claim.
