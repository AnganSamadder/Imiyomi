# Development and PR delivery

Read this when decomposing work, committing, publishing, or reporting closure. The repository root [AGENTS.md](../AGENTS.md) defines account safety and execution boundaries.

## Plan one observable outcome

Choose the smallest useful feature or fix with a clear acceptance checklist. Separate independent user requests into separate PRs, including multiple fixes reported in one screenshot. Keep the regression test with the behavior it protects.

Size by reviewability and dependency, not elapsed development time or a target PR count. A title needing several unrelated outcomes usually needs a split. Avoid both broad subsystem dumps and wrapper-only PRs that deliver no understandable behavior.

Record architectural choices only when they change a boundary, persisted data, API contract, recovery behavior, or the user's visible workflow. Do not require a design essay for a color or copy fix.

## Commits tell the development story

- Use Conventional Commit subjects naming the outcome, such as `fix(reviews): reject meaning-changing typo matches` or `feat(reviews): edit personal synonyms in details`.
- Make commits atomic and dependency-ordered. Keep necessary implementation, tests, and configuration together. Separate unrelated formatting and refactoring.
- Inspect the working tree and index, stage exact paths or hunks, check the staged diff, and preserve unrelated changes.
- Use the owner's existing configured Git identity and authenticated GitHub account. Do not add agent attribution or generated-by boilerplate unless a higher-priority rule requires it. Do not change global Git configuration.
- Preserve authentic historical author dates, parents, and attribution when retaining existing commits. For reconstructed work, use truthful new commit/PR dates and describe provenance separately. Never fabricate the dates of development, review, or merging.
- Main receives one clear squash commit per PR. The PR and its retained branch/commit references explain the finer sequence. Do not rewrite merged history or force-push shared branches without specific authorization.

## Branch, publish, merge

The owner has authorized ordinary scoped feature/fix PR delivery for ongoing app development. That standing authority does not turn a progress check or diagnosis into an implementation request.

1. Inspect current origin/main and worktree ownership. Use a scoped `feat/`, `fix/`, or `docs/` branch from the accepted base. Preserve the independent phone preview.
2. Implement and verify the slice. For dependent branches, state the dependency and merge order explicitly; avoid an unnecessarily deep stack.
3. Push only the intended branch. Open a descriptive PR to main and attach it to the working Codex chat. Draft means unfinished; use it honestly.
4. Check the actual changed files, mergeability, required reviews/conversations, and repository protection. GitHub's mergeability status is not a test result.
5. With Actions disabled, document local verification. Do not enable Actions, weaken protection, bypass checks with admin privileges, or treat missing checks as passed. A genuine merge blocker needs a precise report.
6. Squash-merge under the owner's authenticated account when the slice meets its acceptance and allowed gates. Verify the merged PR and actual main SHA.
7. Refresh integration at a clean boundary, record the PR/squash SHA, and remove only clean task-owned temporary worktrees whose wanted work is preserved. Do not delete another worker's resources.

Delivery must not become a second feature-development program. Reuse valid evidence tied to the actual candidate. Restacks require checking the changed dependencies and integration risk, not repeating every unrelated UI matrix. A documentation-only change needs link/content/diff checks, not an app rebuild.

For focused `apps/ios/Scripts/test.sh -only-testing:…` runs, set both
`IOS_FOCUSED_MINIMUM_UNIT_TESTS` and `IOS_FOCUSED_MINIMUM_UI_TESTS` to the expected
minimum executed counts for `WaniKaniTests` and `WaniKaniUITests`. Both values must
contain only decimal digits, with at least one positive; use zero for an excluded
target. For example, a single unit test uses
`IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0`.
With both variables unset, the wrapper still requires 205 unit tests and 4 UI tests.
Skipped tests do not count. Focused minima retain result-bundle validation,
test-failure propagation, transport checks, and runtime-warning rejection; an
XCTest success alone does not establish a wrapper pass.

## PR template

Use only sections relevant to the change. Give enough detail to review it without reading private chat history.

```markdown
## What changed

Describe the user-visible outcome and the prior problem.

## Approach and scope

Explain consequential decisions, dependencies, and what this PR leaves unchanged.

## Verification

- Command or manual scenario, candidate source, and observed result.
- Relevant before/after screenshots for UI changes, with synthetic data.
- Unrun or blocked checks and their exact reason.

## Risks and follow-up

Name migration, account, recovery, accessibility, reference, or hardware limits
that matter. Omit this section if none remain.
```

Use normal technical prose. Avoid vague titles such as "updates", inflated claims such as "production perfect", agent identities, private session exports, and long pasted build logs. A test added to source is not proof it ran.

## Progress without bookkeeping taking over

Keep one gitignored operational plan at `.local/project-ops/master-plan.md`, or follow the existing pointer to its authoritative file. If the path is not ignored in the current checkout, add a local Git exclusion before creating private notes. Do not copy the full plan into every worktree.

For each active slice, keep a compact row or section with:

- Requirement ID and observable acceptance.
- Owner, branch, dependencies, and planned PR boundary.
- Implementation state and remaining behavior.
- Focused test result and exact source/result location.
- Manual/reference/hardware acceptance and remaining gaps.
- PR URL, squash SHA, blocker, and next action.

Update it at meaningful boundaries, not after every command. Preserve useful existing evidence; consolidate repetitive entries. Public product documentation belongs in Git when useful to maintainers. Private orchestration notes, raw sessions, personal account data, and transient checkpoints do not.

Track separate facts: implemented, focused checks passed, manually accepted, published/merged, and installed. A merged PR can still have an explicitly recorded hardware limitation. Call a feature closed only when its agreed acceptance is met and delivery is merged. Do not equate a narrow feature's closure with complete website parity.

For requested progress reports, show previous → current → delta for the relevant counters. State the inventory version and explain added/removed requirements. Separate the review prototype from whole-app scope. When the old snapshot is missing, say so rather than inventing a baseline.

## Review-serving contract

The owner approved this scheduling policy on October 16, 2026:

- Shuffle new prompts within the selected review-priority groups.
- When eligible new prompts and retries both exist, choose their pools with equal probability, then select a retry randomly.
- After a mistake, wait for five fully intervening other questions when enough work exists. Preserve paired-side retry handling and let short queues finish without artificial filler.
- Prefer a different subject from the previous prompt whenever an eligible alternative exists.
- Persist random-generator state with the queue. Relaunch and Undo must preserve the future sequence, grading, and the ten-review Wrap Up boundary.

This is a deliberate custom study policy, not a claim of exact website scheduling parity. Keep focused tests for spacing, selection, restoration, and short-queue completion when changing it.

The March 1, 2026 source commit `a4d109d66b2405b98074b2916be6f82598a7cf5d` records paired wrong-answer retries, TTL 5, deduplication, and random unseen/ready selection. March 2 commit `4bc535d21da9aa52a6afaadd3b3cea4b65d4db29` adds unfinished half-reviews to fast-forward mode.

August 22 source commit `0aca4504b0411ae27119780eda2b66ead9f24618` changes selection to step-based unseen/ready mixing and FIFO retry selection while adding crash-safe restoration. This is a recorded behavior change, not proof that the user approved changing the scheduling distribution.

Those source hashes may live in retained provenance/history rather than the current main ancestry. Consult `docs/provenance/` and the preserved source repository when needed. The exact earlier user message was not recovered; the October 16 approval establishes the current contract. Keep recovery safety while testing scheduling behavior rather than changing product semantics to simplify deterministic tests.

## Instruction maintenance

Keep durable agreements here and in AGENTS.md. Keep changing priorities and status in the ignored plan. Add nested instructions only for genuinely different directory rules. Use conditional pointers rather than making every task read every document. Remove obsolete commands and contradictory policy when the owner changes the workflow.

Sources for this structure:

- [OpenAI: project instructions and precedence](https://learn.chatgpt.com/docs/agent-configuration/agents-md).
- [OpenAI: concise instructions and conditional references](https://developers.openai.com/blog/rethinking-skills-and-prompts-for-gpt-6-astra).
- [OpenAI: scoped repository review rules](https://developers.openai.com/blog/custom-code-review-rules-for-codex).
