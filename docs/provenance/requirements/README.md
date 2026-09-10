# Requirement provenance snapshot

[snapshot.json](snapshot.json) summarizes the development-owned canonical inventory at source commit `63aeb0432b56f3cdef9d7bb3591e39c833785724`. It preserves all 352 requirement IDs, titles, areas, canonical verdicts, and native implementation statuses. It is a publication record, not a second requirements inventory or a generator for the app's canonical files.

The source has 345 partial requirements, 5 missing requirements, and 2 verified requirements. The two verified rows, TODAY-019 and TODAY-020, cover the original current-level category counts and kanji threshold. Their retained August 12 manual evidence does not establish acceptance for the changing dashboard or complete app. The JSON labels those milestones as historical and separates source commit times, manual observation times, and the later evidence-record commit.

Schema version 3 separates the original assembled intake from actual publication contributions. `preservedIntake` retains archive PR 4 and its original head once for recovery and reconciliation. Each requirement's `contributionChangeIds` resolves through [changes.json](../changes.json) to a specific change, its original source commits, publication repository, PR number and recorded squash commit. Several changes or PRs may contribute to one requirement. An empty list means no contribution has been recorded yet. A null squash means no merge commit is recorded; it does not establish current remote PR state. None of these links changes a canonical verdict or claims complete requirement coverage.

Detailed acceptance criteria, row-specific gaps, and evidence remain in `apps/ios/designs/reference/parity/inventory.json` at the recorded source checkpoint. Development owns that canonical inventory. This summary does not promote a requirement when newer code exists but the source verdict has not been reconciled. It also does not infer a feature's implementation or verification date from when a shared test or evidence file first entered Git.

Only the two verified rows carry milestone references here. The omission of dates from other rows means this compact summary does not make a dated milestone claim for them. It does not mean they lack implementation history or test evidence. The accompanying provenance record and retrospective PR descriptions retain the relevant source-to-publication mappings.

## Reproduce the comparison

Export the canonical inventory from the exact source commit in a trusted retained source repository. Keep the export local. Then run:

```sh
python3 docs/provenance/requirements/check_snapshot.py \
  --source-inventory source-inventory.local.json
```

The check verifies the exported file's SHA-256, then compares every ID, title, area, canonical verdict, native status, ordering, and total with the summary. It rejects duplicate IDs and unknown milestone references. It also requires the same source checkpoint in the change ledger, unique change IDs, specific scopes, full original/squash SHAs, assigned repository/PR-number pairs and exact inverse requirement links. Legacy blanket archive PR 4 links and unknown requirement references fail validation. The new repository may independently assign PR 4 to a real contribution. It writes no files. It does not query GitHub, establish merge state, prove that code fully satisfies a requirement or verify that a manual interaction happened.

When a functional PR adds a contribution, record its explicit `pullRequestRepository` and assigned `pullRequest` in `changes.json` and derive the affected `contributionChangeIds` lists in ledger order. Update a merged change's squash SHA in the ledger only; the requirement references remain stable. Preserve the original intake, source hash, requirement projection and historical milestones. Do not add an unassigned future PR as a recorded contribution.

The archived refs and source SHA mappings live in [wanikani-mobile-archive](https://github.com/AnganSamadder/wanikani-mobile-archive). The sanitized archive deliberately omits the canonical parity inventory, so it cannot supply the exact inventory bytes for this check. The original source SHA may differ from a sanitized archive commit. Use the source-to-archive mapping to identify that history, and use the preserved local original for this exact byte comparison when necessary. Do not replace the source SHA with a rewritten archive SHA and imply that the objects are identical.

Repository cutover preserves this source checkpoint. When development supplies the next agreed immutable source checkpoint, review its summary delta in a PR. Preserve the existing requirement IDs and canonical verdicts. Development continues to edit its canonical inventory; publication does not run a competing generator or change live files.

## Evidence handling

This directory contains no raw sessions, local machine paths, screenshots, credentials, or raw test logs. Detailed private references remain in the ignored operational plan. Only sanitized, relevant evidence belongs in published PR descriptions. A matching snapshot check establishes provenance consistency, not product acceptance, app build health, or privacy certification for an archive.
