# Admitted empty-account envelope loss

October 6, 2026. One source-only contract on the preserved isolated
`test/empty-queue-seed-admission` branch after `3b3e2571`. Root owns shared
admission/store implementation, project registration and execution scheduling.

`FixtureEmptyQueueEnvelopeLossTests`
`.test_snapshot_admittedEmptyAccountLosesEnvelope_refusesWithoutReseeding` constructs
an actual ordinary empty root with a production-construction trap and deny-all
environment flags. It first requires the real account store and reads its snapshot.
Current legacy empty composition has nil projection, so the initial requirement
is the expected baseline stop. Fault injection and later assertions remain
unreached until shared admission exists.

After admission, the test captures the complete account persistent domain and
removes only `FixtureAccount.confirmedProjection.v1` in its own UUID namespace.
It verifies the injected loss left every other value unchanged. Calling `snapshot`
on that same admitted store must throw, leave the projection key absent, and
preserve the remaining domain's keys and values through `NSDictionary.isEqual`.
The thrown reason is recorded in eventual test output without referencing a
future error enum. Lesson/Review mutation and outbound recorders must remain empty.
Cleanup uses existing root disposal after checks, scoped to the test namespace.

This tests lazy reseeding after admitted state disappears. It does not repeat
initial corrupt-envelope refusal, revision parsing, fresh-reader agreement or
the complete root isolation audit. It does not decode a private envelope or add
a production storage hook. Root must ensure the admitted store cannot treat later
envelope loss as permission to recreate its initial seed.

No test, build, Simulator, browser, network or owner account action ran. The method
is uncompiled and unexecuted. Only source editing, static diff review and local
Git commit are performed here. The earlier admission failures reported by root
are not execution evidence for this new contract. Root must register this file in
the explicit integration target and strict selected suite before its scheduled
focused run. No parity verdict changes or push.

## Technical Analysis

Problem: a lazy store can confuse lost admitted state with a fresh namespace and
replenish initial account data. Solution in this slice: one actual-store fault
contract requires refusal without reseeding or collateral persistent writes.
