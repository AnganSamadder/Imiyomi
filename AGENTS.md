# Imiyomi working agreements

Imiyomi is an unofficial WaniKani client for iPhone. Finish small user journeys and deliver them through reviewable PRs. These rules govern this repository. The latest explicit user instruction governs the current task.

## Scope and authority

- A status check, investigation, or review is read-only unless the user also requests changes. Report findings without starting implementation, resuming another chat, or creating a goal.
- For authorized implementation, finish the requested slice through its permitted verification and PR delivery. Make routine reversible decisions without repeated questions. Ask only for a missing product decision, destructive action, new external authority, or inaccessible resource that actually prevents progress.
- Keep long-running goals in the implementation chat, not the progress-check chat. Honor pauses promptly. Keep temporary priorities, selected model/reasoning, and resource limits in the active execution plan rather than freezing old choices here.
- Protect the owner's live account. Development and QA use synthetic accounts, isolated storage and credentials, and denied external transport. Live lesson/review submissions, synonym edits, account changes, and Community writes require separate explicit authorization.
- Preserve private visibility, PR-only protected main, squash delivery, and disabled GitHub Actions unless the user changes that policy. Report settings drift; do not bypass protections, buy usage, or change billing.

## Start in the right checkout

- Inspect Git status, remotes, branch, worktree ownership, and the applicable instructions before editing. This project has historical source, publishing, integration, and phone-preview checkouts. A directory name or old plan is not proof that it is current.
- Use accepted main as the base for a new scoped delivery branch. Preserve other workers' branches, dirty files, indexes, devices, evidence, and saved user sessions.
- Keep phone-testing snapshots separate from full-product development. Update or install a preview only when requested; record its source and bundle identity. Never present a Simulator build as installed on the phone.
- Use the existing ignored `.local/project-ops/master-plan.md` for the active plan. Follow an existing pointer to its authoritative location rather than creating competing progress histories.

## Feature-closing workflow

1. Define the requested outcome, affected requirements, exclusions, and a short acceptance checklist. For a substantial feature, settle boundaries and dependencies before coding.
2. Check the relevant official WaniKani documentation and rendered website. Compare through Computer Use where observable, using public pages or separately approved synthetic access. Preserve deliberate native adaptations and the user's custom study behavior.
3. Implement one coherent feature or fix, with its loading, empty, error, recovery, and navigation behavior where relevant. Keep unrelated cleanup separate.
4. Run the cheapest meaningful automated checks and manually exercise the changed journey in an isolated Simulator. Compare relevant website/native states. Use hardware for claims that require hardware, such as the silent switch.
5. Review the actual diff once for correctness, acceptance, privacy, and integration risks. Fix confirmed issues and recheck the affected area; defer unrelated suggestions.
6. Publish the bounded PR, verify the permitted merge gates, squash-merge, then update the integration checkout at a clean boundary. Record closure and clean up owned temporary resources.

Finish and publish an in-progress slice before expanding its scope. If one check is blocked, complete the other safe checks and state exactly what remains. Detailed delivery rules and the PR template are in [docs/development-workflow.md](docs/development-workflow.md); read them when planning, committing, publishing, or reporting feature closure.

## Verification that earns its cost

- Add tests for changed decisions, request contracts, durable state, retries, Undo, account isolation, or a reproduced bug. A cheap executable regression should fail for the old behavior and pass for the fix.
- Reuse meaningful tests. Avoid tests that merely repeat labels or private implementation, repeated general audits, and full-suite runs after every edit.
- Start with affected tests and relevant neighbors. Reserve clean builds, broad suites, and sanitizers for integration milestones or changes whose risk warrants them.
- Use one coordinated native build/Simulator lane by default, reusable DerivedData, and exact test selectors. A second lane needs independent ownership and enough capacity. Source research, implementation, and review can continue in parallel.
- A build is not a test pass; zero-start tests are blocked. Repeated identical infrastructure failures call for diagnosis, not another identical run.
- For changed UI, check normal and dark appearances and representative larger text where they affect the change. Verify navigation, input, and recovery, not just screenshots. Report untested accessibility, orientation, reference-access, and hardware cases honestly.
- Report measured performance against a matched baseline. Never convert synthetic CPU results into claimed phone latency gains.

## Architecture and app invariants

- Keep SwiftUI presentation separate from protocol-backed domain/repository behavior. Use the existing state-management style, main-actor UI state, structured concurrency, and Sendable boundaries without unrelated migrations.
- Keep typing and grading responsive. Avoid network access, full-store decoding, or broad persistence writes per keystroke. Profile before optimizing.
- Preserve account identity and cancellation checks across async work. Commit durable answer/Undo state atomically. Preserve uncertain review submissions and reconcile safely rather than blindly reposting or discarding them.
- Treat the custom review-serving policy as a product contract. Before changing scheduling, pair handling, spacing, countdowns, or restoration, inspect its history and focused tests. Distinguish recovered user instructions from inferred intent; existing code is not proof of what the user asked for.
- Prefer public APIs. Explain unsupported website capabilities instead of silently replacing them with a different feature. Keep sensitive logs, tokens, personal screenshots, and raw agent transcripts out of source and PRs. Redact credential-bearing history before displaying or exporting it.
- iOS source is under `apps/ios/WaniKani`, shared logic under `apps/ios/WaniKaniCore`, and tests under `apps/ios/WaniKaniTests`. Read the relevant code and configuration rather than assuming historical root-level paths.
- `apps/ios/project.yml` and generation scripts own Xcode configuration. Use `make -C apps/ios generate` when generation is needed; do not hand-edit generated projects. Read the Makefile and schemes for the current build/test command and destination.

## Parallel work and resource ownership

- Use subagents for useful independent tasks with explicit ownership, allowed files, acceptance, and a return format. Use isolated worktrees for parallel edits; name one integrator for shared files and GitHub writes.
- Use the model and reasoning explicitly selected by the user. Do not silently downgrade workers or assume a fixed concurrency limit. Respect the actual available slots and avoid redundant reviewers or idle workers.
- Do not edit a candidate while another worker builds or tests that candidate. Do not seize another chat's foreground app, Simulator, phone, build, or keep-awake process.
- Clean up only task-owned, inactive temporary worktrees and disposable products after preserving wanted commits/evidence. Keep user previews and parked work intact. Never erase broad directories to make space.
- During an authorized long run with the 20%-remaining guard, check available usage windows before batches and periodically. At 80% used in either reported applicable window, stop dispatching, checkpoint, stop/drain owned work, and pause that implementation goal. Unknown usage is unknown, not permission to claim the guard is enforced.

## Communication

Apply `unslop` to PRs and substantial human-facing prose when available, and self-edit every update. Name the behavior, evidence, limitation, and next action in plain language. Keep public commits and PRs about the product, not agent activity.

Keep routine progress in the working chat and ignored plan. Notify the progress-check chat only as authorized. When asked for progress, compare the previous reported numbers with current numbers, including denominator changes. Separate implementation, manual acceptance, merged delivery, and phone installation; never collapse them into a misleading completion percentage.
