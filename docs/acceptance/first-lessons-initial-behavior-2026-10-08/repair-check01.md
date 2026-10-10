# First repair check: allowance passes, read-only envelope still fails

Source `e3849dfb`, root execution 55165, exit 65. October 8, 2026,
start 03:30:21.490 UTC, finish 03:31:09.237 UTC; observer 30.741 seconds.
Eleven methods / sixteen executions: ten methods / fifteen executions passed,
one method / one execution failed; zero skips or expected failures.
Root read the full [log](repair-check01/allowance-green01.log),
[summary](repair-check01/summary.json) and [tree](repair-check01/tests.json).
The result path contains `green01`, but the result is **failed**, not GREEN.

The original one-completion allowance contract now passes `15 → 14 → 14` with
preserved receipts/projection and no duplicate acceptance. Initial reader agreement
still reports the same five opaque-envelope failures, 12036 to 12137 bytes after
empty Reviews loading. Pure seed, admission, no-work newUser and actual strict root
checks remain passing. Three Review load-refusal methods/four executions also pass.

The nil-session clear guard was insufficient: Review loading first calls
`pruneActiveQueue`, whose fixture implementation unconditionally saves even when
the active queue is empty and no row is removed. This independent no-op writer
must also preserve the existing envelope. The original byte contract stays intact.

The command also requested two `HermeticFixtureScriptRootAdoptionTests` selectors
under WaniKaniIntegrationTests. That source is not registered in this target;
neither method appears in the result tree, so neither ran or passed. They require
normal source/scheme registration before a focused real-session recovery check.

Same owned device, strict configuration, compatible DerivedData, serial/jobs 2
and deny-all guards as the [prior RED](allowance-red.md). Run ID
`first-lessons-allowance-green-20261008-0331`; local result
`.local/project-ops/first-lessons-initial-20261008/allowance-green01.xcresult`.
No manual new-persona launch, live website action, owner mutation, whole-ID
acceptance or publishing occurred. Official guide/Level 1 rechecks in Helium
03:29–03:30 show their titles/URLs but blank body/no HTML AX; not a rendered
content comparison. Earlier rendered roster observations remain separate.

## Technical Analysis

The allowance repair addresses the executed reconstruction failure. The remaining
failure is an unnecessary empty-queue prune write before the now-idempotent clear.
Only a prune that removes rows should save; existing recorder semantics remain.
Saved-session recovery neighbors must execute before accepting that change.
