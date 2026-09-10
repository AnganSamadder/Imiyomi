# Contributing

Create a branch from `main` for a completed feature or coherent foundation change. Use `feat/short-description`, `fix/short-description`, or `chore/short-description`. Keep related tests with their implementation and use Conventional Commit messages.

Open a pull request that explains the behavior, dependencies, design decisions, source commits, and validation. Keep unfinished work in draft. A retrospective PR must distinguish original implementation, integration, and verification dates from the date the PR was created.

For the September 10 retrospective catch-up, the owner explicitly accepted incomplete or nonbuilding intermediate source packages. Preserve original source, tests, failure evidence and accepted account/security guards. Use coherent source-area PRs, independent diff review, cheap source/diff/privacy checks and one final checkpoint reconciliation. Do not add per-PR builds, tests, Simulator gates, new tests, refactors or expanding member audits solely to publish unchanged source. This temporary policy does not certify product acceptance or change requirement verdicts.

New implementation work should explain its before/after behavior and use validation appropriate to the actual change. Reuse earlier evidence only when its source, dependencies and scope match. Distinguish inherited failures, integration limitations and new regressions. Never describe failed or unstarted checks as passes, remove tests to manufacture success, or weaken account isolation for publication.

Independent automated review is useful quality control; it is not approval from another human GitHub account. Preserve relevant findings and resolve review discussions before merging.

Squash-merge only after applicable publication checks pass and review discussions are resolved. Use a Conventional Commit PR title for the squash commit. Do not use an administrative bypass. Keep `main` linear, and do not force-push or delete it.

## Temporary local validation

Since September 10, 2026, the owner has authorized local validation while hosted GitHub Actions is unavailable. Both workflows are disabled in GitHub, and their required-status-check rule is temporarily removed. Their committed definitions remain available. PR-only squash merging, resolved review conversations, linear history, and protection against force pushes and deletion of main remain enforced, with no bypass actors.

Before merging a retrospective source package, record the final PR head, integration base, source provenance, diff review and secret/privacy scan. Hosted workflows are disabled, not passing; do not create substitute success statuses. The source catch-up policy above supersedes the earlier buildable-intermediate gate. A final build result may be reused or obtained once if feasible, but unchanged source packaging does not justify repeated recovery attempts.

Implementation remains paused by the owner at handoff. Do not wake its workers or touch its Simulator sessions. Future expensive validation must be coordinated with the implementation owner, using synthetic fixtures, isolated storage and default-deny networking. After a squash merge, transplant only a successor's own changes onto accepted main and inspect its resulting diff.

The publisher packages existing source with its genuine dependencies and owns publication branches, fixed committed intake boundaries, mappings and merges. Prefer coherent feature or fix PRs; explain a larger dependency foundation when needed instead of inventing replacement runtime architecture to meet a size target. Implementation owns product development, comprehensive acceptance and its checkout. Neither role rewrites the other's working tree. The ignored plan at `.local/project-ops/master-plan.md` records the current ownership and queue.

Original rules and workflow states are saved locally in `.local/project-ops/local-validation-2026-09-10.json`. This mode is temporary. Agree the restoration boundary and usable runner capacity with the owner before reenabling hosted CI or restoring required hosted checks. Do not change billing or incur new charges without authorization.

## Development evidence

Use synthetic accounts, isolated storage, and default-deny networking for validation. Do not mutate a live account. Screenshots alone do not establish manual interaction. Record the source SHA, device/runtime, fixture setup, checks performed, exact outcomes, and remaining gaps. Coordinate shared Xcode and Simulator work before running it.

Keep the operational PR plan in `.local/project-ops/master-plan.md`, which is ignored. Each entry records scope and requirement IDs, source checkpoint and provenance, UI behavior, architecture and dependencies, branch, owner and reviewer, acceptance criteria, tests/manual evidence, PR URL, status, blockers, merge SHA, and next action. Use these states: planned, design/architecture ready, implementing, review, validation, ready to merge, merged. Describe retrospective planning honestly.

Only sanitized evidence belongs on GitHub. Keep raw sessions, account data, credentials, unreviewed screenshots, temporary result bundles, and machine-specific files local. Scan all history reachable from an archive branch before pushing it.

## Working from the original development checkout

The original checkout has a different history from the publication branches. Do not reset or rebase it onto `main`. Keep parked branches and uncommitted work with their owner. Import a recorded committed checkpoint into a separate publishing worktree, reconcile its source mapping, and then continue new work through PRs after an agreed cutover.
