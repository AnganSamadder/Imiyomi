# Session boundary extraction review

No actionable defect found in the five-file extraction. This is a source-scoped
review against accepted base `f31eaf93` and original repair `0de96b95`, not fresh
compilation, runtime acceptance or server authorization. Only this note was
written; source, project configuration and older proposals were left unchanged.

## Exact extraction

All five current files match their complete Git blobs at `0de96b95`. Paths below
are relative to `apps/ios`.

| File | Git blob |
| --- | --- |
| `WaniKani/FeaturesApp/Community/ViewModels/CommunitySessionViewModel.swift` | `18c6fc8d201e7025c5118c5f547571a45682ec68` |
| `WaniKani/FeaturesApp/Community/Views/CommunitySessionView.swift` | `2b120d2179f0e35fd3e8b4000a25656b5eef7ece` |
| `WaniKaniTests/ViewModelTests/CommunitySessionBoundaryAvailabilityTests.swift` | `5aa5758ec6ef5bb2a9f815c86b6df5521d6f15f0` |
| `WaniKaniTests/ViewModelTests/CommunitySessionViewModelTests.swift` | `c43c8cdc1306c13719a1cb7abd207b73d2a68ddd` |
| `WaniKaniTests/ViewModelTests/AppContainerTests.swift` | `4d81eac1546c373ddb93ea76107e50b3b283957e` |

## Standards and requested behavior

- `CommunitySessionViewModel.swift:87–109` defaults the boundary to unavailable
  and treats a nonblank credential as `credentialStored`, not verified authority.
  The separate verified authorization coordinator is unchanged.
- At lines 118–170, default preparation returns no authorization or revocation
  intent. Explicit fixture review restores the prior state on cancellation;
  repeated preparation cannot overwrite that snapshot. Load, invalidation and
  clear retire it, so a late cancellation cannot resurrect stale state.
- At lines 154–156 and 197–231, active operations and a retained failed-clear
  operation block review preparation. Existing asynchronous ownership checks,
  retry operation identity and local-clear behavior remain intact.
- `CommunitySessionView.swift:35–59` invokes review callbacks only after the VM
  returns a fixture intent. Its default setup/revocation messaging describes
  unavailable functionality; line 113 explicitly distinguishes stored presence
  from authorization. Local sign-out remains separate from server revocation.
- The VM and view add no store, transport, browser or authorization-session
  construction. Tests inject synthetic recorders or existing held stores. No
  production credential or network resource is exercised by these new tests.

The new two-method suite tests default-policy refusal, prior-state restoration,
snapshot retirement and failed-cleanup blocking through public VM methods and
recorded operations. Existing held-load/held-clear, exact-operation and private
credential assertions remain. Replacing `authorized` with `credentialStored`
and restoring an initial `idle` state instead of inventing `signedOut` implements
the contract; it does not weaken those assertions. A test named “production”
uses the default policy with a synthetic store, not an actual production store.

## Integration and evidence limits

The root-owned fixture factory in `AppFlow/AppContainer.swift:3026` still uses
the initializer default. Before unchanged fixture/root assertions can be
accepted, root must apply the original explicit `boundaryAvailability:
.fixtureReviewOnly` injection with the existing synthetic recorder. The
production factory at line 1440 must retain default `.unavailable`. Project
registration/generation and fresh compilation/root checks also remain pending;
these are held integration steps, not defects in the authorized five-file scope.

I read the complete original RED/GREEN logs from
`0de96b95:docs/acceptance/community-session-truthful-2026-10-12/`: RED ran two
methods and failed five assertions; GREEN passed two methods in 0.003 seconds.
Both recorded OS network denial `errno=1`. Those historical host VM receipts
are not a current publish-tree RED, native/root pass or UI acceptance. The
GREEN tests retain and extend the baseline-compatible RED cases; they are not
byte-identical RED/GREEN test sources. The extraction proposal correctly holds
the old host script, whose source closure references poll files absent here.

No jobs, GUI, network or store queries were run for this review. Fresh guarded
synthetic UI/VoiceOver checks, current compilation and root isolation remain
unverified. Live authorization, callback/key-scope setup and server revocation
remain incomplete. This review grants no full Community or participant parity
credit. COMMUNITY-056/057/058 remain parked.

## Technical Analysis

- Problem: the accepted base lacks the truthful session interface required by
  unchanged Related/root assertions; credential presence previously implied
  authority and review cancellation could erase prior state.
- Solution: the exact existing repair supplies truthful presence and guarded
  local review state without live authority. Keep fixture opt-in and fresh
  integration verification root-owned before accepting the prerequisite.
