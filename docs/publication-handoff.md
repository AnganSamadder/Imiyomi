# Historical publication handoff

This document preserves the earlier handoff for [wanikani-mobile-archive](https://github.com/AnganSamadder/wanikani-mobile-archive). Its PR states, ruleset description, branch locations and operational directions are historical. Current work continues in the new private repository from exact accepted main `6a2e56dcc4c94c00d5f72a30f67c141490bfe8cf`, with selected active branches. Old PRs and all published archival refs stay in the archive. Use [repository-cutover.json](provenance/repository-cutover.json) for repository identity and recorded continuation mappings; do not treat these historical directions as the current work plan.

The final imported source checkpoint is `63aeb0432b56f3cdef9d7bb3591e39c833785724`. Development accepted this boundary and acknowledged the exact prepared iOS worktree, branch, draft PR and ongoing ownership. Later committed evidence and new discoveries are outside this import. No source checkout, index, remote, parked worktree or Simulator was changed by publication.

The repository remains private. Main contains the accepted workflow, token and provenance foundations from PRs [1](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/1), [2](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/2) and [3](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/3). The active ruleset requires PRs, passing `Repository checks` and `Design token checks`, resolved review discussions and linear history. Force pushes and deletion of main are blocked. There are no bypass actors. GitHub approvals are not required because no eligible separate human reviewer was established; independent review is recorded without claiming human approval. Repository settings permit squash merging only.

## Ongoing work

[Native iOS PR 4](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/4) remains draft on `feat/ios-application-checkpoint`. It preserves all 251 selected Swift files and unchanged app identity. Token sync, project generation and iOS packaging CI passed. Required Repository checks fails on inherited whitespace; a separate unchanged authentication safety contract also fails locally. No native build/runtime or fresh manual acceptance is claimed. The cutoff inventory remains 2 verified, 345 partial and 5 missing requirements.

The native development owner must resolve those failures, add relevant native build/test checks to the required rules before promotion, and satisfy the original manual acceptance gates. Use a feature branch from the prepared application draft for post-cutoff work, and open a PR back to that draft when it depends on the unfinished app. Do not merge the parent draft into main while its acceptance is incomplete. Main-directed changes continue through the protected squash workflow.

[Android PR 5](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/5) remains a separate parked draft on `feat/android-shell`. Its source checks pass, but no Gradle build or Android product acceptance was performed. It is a placeholder owned by the repository owner, with no active Android implementation scheduled by this publishing task.

The ignored operational plan is `.local/project-ops/master-plan.md` in the standalone publishing clone. It records scope/requirement IDs, source provenance, UI behavior, architecture/dependencies, branch, owner/reviewer, acceptance criteria, tests/manual evidence, PR status, blockers, merge SHA and next action. Exact machine paths and private evidence references stay in that local plan and the private handoff message.

The prepared worktrees preserve the current app draft without rebasing or resetting active development. Any later source-worktree Git setup change must be coordinated with its owner. The publishing clone's source remote is fetch-only by convention and has a disabled push URL; origin is this private repository.

## Reconciliation

[publication.json](provenance/publication.json) maps accepted scopes to PRs and squash commits, and unfinished scopes to their draft heads. The requirement snapshot preserves PR 4 as the original assembled intake. Each requirement separately links to recorded changes in changes.json, which identify the contributing source commits, specific scope, PR and squash commit. Multiple contributions may support one requirement without changing its canonical verdict. Historical commit records link to related PR scopes by source paths; this relationship does not claim that every old version is the final selected code.

[published-archives.json](provenance/published-archives.json) records the exact 424 filtered refs and nine original historical anchors. The archive covers 2,674 original commits. Filtering changed 2,473 SHAs and left 201 unchanged; exact author/committer metadata, messages, ordered parent relationships and remaining trees were verified. No source signatures existed, and none were manufactured.

All 3,493 files in the selected source tree have a local disposition record. The iOS import selects 299 source files, with two disclosed packaging overlays. Android selects 20, with one dependency-manifest overlay. The token foundation preserves original values/output while fixing its generator checks. Other source material remains archival, or local-only where the parity-evidence directory was quarantined. New branch files are publication documentation, CI, workspace packaging, sync checks, or the empty Resources placeholder. The detailed file/blob/mode comparison stays with the ignored operational records.

No releases, deployments, purchases or ongoing publishing automation were created. This handoff ends the temporary publishing role; ongoing work belongs to development and the repository owner.
