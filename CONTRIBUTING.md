# Contributing

Create a branch from `main` for a completed feature or coherent foundation change. Use `feat/short-description`, `fix/short-description`, or `chore/short-description`. Keep related tests with their implementation and use Conventional Commit messages.

Open a pull request that explains the behavior, dependencies, design decisions, source commits, and validation. Keep unfinished work in draft. A retrospective PR must distinguish original implementation, integration, and verification dates from the date the PR was created.

For retrospective publication, acceptance means faithful, buildable packaging without newly introduced defects. Preserve the original product requirement verdicts; publication does not certify full product parity. Obtain an independent code review before merging. Preserve the review findings in the PR. Independent automated review does not count as approval from a separate human account. GitHub approvals are not required when no eligible separate reviewer is available.

The `Repository checks` job checks excluded artifacts and scans reachable history for secrets. It does not build the app or establish product acceptance. Reuse implementation evidence when the source, dependencies and context match. Build the packaged target at meaningful integration boundaries and after composition or dependency changes. Run fresh targeted tests or manual checks for changed packaging behavior, uncovered integration risks or concrete regressions, rather than repeating complete product acceptance for unchanged source.

Classify failed checks as inherited product behavior, publication-introduced behavior or unresolved. Document inherited nonsecurity limitations and leave their product verdicts unchanged. Do not describe failed or unstarted tests as passes, remove tests for a green result, or publish known security, account-isolation or newly introduced regressions. Resolve uncovered integration risks before merging.

Squash-merge only after applicable publication checks pass and review discussions are resolved. Use a Conventional Commit PR title for the squash commit. Do not use an administrative bypass. Keep `main` linear, and do not force-push or delete it.

## Temporary local validation

Since September 10, 2026, the owner has authorized local validation while hosted GitHub Actions is unavailable. Both workflows are disabled in GitHub, and their required-status-check rule is temporarily removed. Their committed definitions remain available. PR-only squash merging, resolved review conversations, linear history, and protection against force pushes and deletion of main remain enforced, with no bypass actors.

Before merging, record the exact final PR head and integration base, commands, results, and independent review in the PR. Run relevant repository content and provenance checks, design-token generation checks and tests, and secret scans locally. Apply the source-fidelity, build and targeted validation rules above to native changes. Record inherited failures separately from publication regressions and unresolved integration risks; disclosure does not turn a failed test into a pass. A disabled or unstarted hosted job is not a pass; do not create substitute success statuses.

Coordinate every expensive build, test run and Simulator session with the implementation owner. Use synthetic fixtures, isolated storage and default-deny networking. Reuse earlier evidence only after confirming that the affected source, dependencies and validation scope still match. After a squash merge, transplant only the successor's own changes onto accepted main and verify its diff and applicable checks again.

The publisher packages existing source with its genuine dependencies and owns publication branches, fixed committed intake boundaries, mappings and merges. Prefer coherent feature or fix PRs; explain a larger dependency foundation when needed instead of inventing replacement runtime architecture to meet a size target. Implementation owns product development, comprehensive acceptance and its checkout. Neither role rewrites the other's working tree. The ignored plan at `.local/project-ops/master-plan.md` records the current ownership and queue.

Original rules and workflow states are saved locally in `.local/project-ops/local-validation-2026-09-10.json`. This mode is temporary. Agree the restoration boundary and usable runner capacity with the owner before reenabling hosted CI or restoring required hosted checks. Do not change billing or incur new charges without authorization.

## Development evidence

Use synthetic accounts, isolated storage, and default-deny networking for validation. Do not mutate a live account. Screenshots alone do not establish manual interaction. Record the source SHA, device/runtime, fixture setup, checks performed, exact outcomes, and remaining gaps. Coordinate shared Xcode and Simulator work before running it.

Keep the operational PR plan in `.local/project-ops/master-plan.md`, which is ignored. Each entry records scope and requirement IDs, source checkpoint and provenance, UI behavior, architecture and dependencies, branch, owner and reviewer, acceptance criteria, tests/manual evidence, PR URL, status, blockers, merge SHA, and next action. Use these states: planned, design/architecture ready, implementing, review, validation, ready to merge, merged. Describe retrospective planning honestly.

Only sanitized evidence belongs on GitHub. Keep raw sessions, account data, credentials, unreviewed screenshots, temporary result bundles, and machine-specific files local. Scan all history reachable from an archive branch before pushing it.

## Working from the original development checkout

The original checkout has a different history from the publication branches. Do not reset or rebase it onto `main`. Keep parked branches and uncommitted work with their owner. Import a recorded committed checkpoint into a separate publishing worktree, reconcile its source mapping, and then continue new work through PRs after an agreed cutover.
