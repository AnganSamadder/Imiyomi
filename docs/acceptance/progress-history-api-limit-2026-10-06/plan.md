# Progress activity source limitation and bounded repair plan

Status: source-proven defect; implementation and manual verification not started.

Recorded: 2026-10-06, 15:45 EDT. Inspected source: `3dcd8ca6994c31179479bd509021450da52c16c3`. This document does not change inventory verdicts or certify parity. It covers the production repository, not the independent hermetic activity fixtures.

## Finding

`ProgressRepository.fetchProgress(now:)` requests `getReviews()`, requests review statistics, saves the returned reviews, then passes only `reviews.map(\.data)` into `ProgressSnapshot`. It does not read locally journaled accepted reviews. The official Reviews collection now returns an empty array, so a successful production fetch supplies no review activity even when the local journal contains accepted reviews.

`saveReviews([])` does **not** delete existing history: its upsert loop is empty. The defect is omission from the Progress projection, not demonstrated data loss. Today reads the existing local daily counts instead. Consequently, Today can show accepted reviews while its “View review activity” destination shows zero completed reviews. This is a source-derived consequence, not a newly executed production or Simulator result. The recent route-entry refresh change exposes the same repository behavior more often; it did not originate this defect.

## Official contract and evidence boundary

The public [Get All Reviews contract](https://docs.api.wanikani.com/20170710/#get-all-reviews), rechecked through the web documentation tool on October 6, says the endpoint is deprecated and returns an empty collection. [Get a Specific Review](https://docs.api.wanikani.com/20170710/#get-a-specific-review) returns 404. [Create a Review](https://docs.api.wanikani.com/20170710/#create-a-review) returns an unpersisted review with ID `0`, alongside updated assignment and review-statistic resources.

This is official documentation evidence, **not fresh Computer Use evidence**. Existing rendered-site observations must remain separately attributed. No token, credential, authenticated API request, owner-account mutation, Xcode job, or Simulator action was used for this investigation.

Aggregate [review statistics](https://docs.api.wanikani.com/20170710/#review-statistics) retain per-subject totals, not dated individual review events. They cannot reconstruct review dates, historical heat-map days, or arbitrary period comparisons. Assignment `startedAt` values contribute lesson dates but do not restore missing review events. Neither source establishes complete website activity history.

## Confirmed source seams

All paths below are relative to the repository root at the inspected commit.

| Source | Confirmed behavior |
| --- | --- |
| `apps/ios/WaniKaniCore/Repositories/Implementations/ProgressRepository.swift:21` | Uses the remote Reviews result directly; also fetches supported review statistics. |
| `apps/ios/WaniKaniCore/Networking/WaniKaniAPI.swift:231` | Implements paginated `GET /reviews`; successful empty data produces an empty array. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:595` | `saveReviews` upserts without clearing other rows. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:604` | `saveSubmittedReview` allocates negative local IDs because all current POST responses use ID `0`. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:615` | Accepted finalization deduplicates by assignment, completion time, and error counts before inserting local history. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:936` | Accepted mutation finalization saves activity and assignment, and removes the pending mutation in a local transaction. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:643` | Daily-count projection reads stored reviews; it currently converts fetch failure to an empty array. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:662` | Checked Recent Mistakes projection reads stored reviews and preserves read failures. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceManager.swift:262` | Account clearing deletes stored review history. Local availability does not survive every account lifecycle. |
| `apps/ios/WaniKaniCore/Persistence/PersistenceModels.swift:265` | Stored reviews retain date, assignment/subject IDs, SRS stages, and incorrect-answer counts; they do not preserve the complete remote Review envelope or spaced-repetition-system ID. |
| `apps/ios/WaniKaniCore/Repositories/Implementations/V2RepositoryImplementations.swift:57` | Existing `ReviewHistoryRepository` exposes daily counts and SRS counts, not the dated/error-count projection needed for all Progress periods. |
| `apps/ios/WaniKaniCore/Repositories/Implementations/DashboardRepository.swift:25` | Today computes its Today/Yesterday activity from locally stored daily review counts. |
| `apps/ios/WaniKaniCore/Persistence/ProgressSnapshot.swift:317` | Review events feed daily activity, days studied, completed-review totals, and period correctness; lesson dates are separately derived from assignments. |
| `apps/ios/WaniKani/FeaturesApp/Statistics/Views/ProgressOverviewView.swift:349` | Freshness copy currently claims review history refreshes from the official API; this is misleading under the current contract. |
| `apps/ios/WaniKani/FeaturesApp/Statistics/ViewModels/ProgressOverviewViewModel.swift:904` | Study Streak already has a distinct production-unavailable coverage state. Preserve it; local events do not justify complete coverage. |

## Requirement impact

These are component-level classifications, not promotions or replacements of the existing granular rows.

| Inventory IDs | Effect and honest status |
| --- | --- |
| `PROGRESS-007`, `PROGRESS-014`, `PROGRESS-015`, `PROGRESS-016`, `PROGRESS-017` | Recent activity, heat map, correctness, days studied, and completed reviews omit locally accepted reviews. **Partial**: repairable local-data projection; full website history unavailable through this API. |
| `PROGRESS-009`, `PROGRESS-010`, `PROGRESS-012`, `PROGRESS-013` | Empty/new-user interpretation, freshness, and refresh must distinguish unavailable history from true zero and local coverage from complete synchronization. **Partial**. |
| `PROGRESS-022`, `PROGRESS-023`, `PROGRESS-024`, `PROGRESS-028`, `PROGRESS-029`, `PROGRESS-030`, `PROGRESS-035` | Period comparisons, heat-map day/period totals, and configured activity instances consume incomplete activity. **Partial**; controls or deterministic fixture calculations do not prove complete production data. |
| `PROGRESS-031`, `PROGRESS-034`, `PROGRESS-036` | Guidance/themes/account-origin presentation may exist independently, but displayed correctness or days-studied totals inherit the coverage limitation. **Partial** for the affected data presentation; no new finding about the visual controls. |
| `PROGRESS-037` | Complete Study Streak/offerings parity remains **blocked-verification** for unavailable official history/offerings. Existing unavailable state must remain honest. |
| `TODAY-012`, `TODAY-029` | Today uses local accepted-review counts, not the deprecated result. **Partial**: current local activity can be shown, but complete account history and website-equivalent period semantics are not established. |
| `TODAY-030`, `TODAY-031` | Period/configured-instance parity cannot be certified from the current Today/Yesterday local card or an empty Progress destination. **Partial**; this investigation does not audit their other implementation gaps. |
| `TODAY-017` | The activity card reaches Progress, but the destination can contradict its local count. **Partial** for this action’s data continuity. |
| `TODAY-032`, `TODAY-033`, `TODAY-039`, `TODAY-040` | Recent Mistakes uses a separate stored-history seam; no direct deprecated-GET wipe was found. Complete cross-device/website recent-mistake coverage still cannot be inferred from local submissions. Existing partial verdicts remain. |

Full website historical activity recovery is **blocked-verification** wherever required above: the supported Reviews reads do not supply those events. This is not a user-approved exclusion. Current-level, SRS, unlocked/burned lists, and critical-item statistics have separate assignment/statistic sources; do not declare those broken merely because the activity source is incomplete.

## Minimal proposed repair — not implemented

1. Stop using the deprecated Reviews request as Progress's activity authority. Keep the supported review-statistics read for critical-item data. Do not replace one empty endpoint with another guessed history endpoint.
2. Add a checked, immutable local activity projection containing only persisted facts needed by Progress: completion date, subject identity, and incorrect-answer counts. Reuse the existing account-owned store. Do not fabricate missing Review metadata just to construct `ReviewData`, silently swallow store failures, or read production persistence from fixtures.
3. Feed that projection into the activity calculations while explicitly carrying **local/partial coverage**. Preserve older cached events if present, but do not describe their presence as proof of full synchronization. Unknown response-loss submissions must not become accepted activity.
4. Correct Progress freshness/empty text and label local activity consistently on Today and Progress. “All Time” and “Since account creation” must not imply complete account history when only device-retained events are available. Keep unavailable website history distinct from an empty local journal.

This requires integrator approval for shared persistence/model/interface changes and coordinated UI ownership. It is a bounded local-history correction, not full historical parity or an account-sync rewrite.

## Acceptance checks for that future slice

- With an in-memory account store containing a known accepted ID-0 review, Progress retains that event through refresh/reconstruction, agrees with Today for the shared day, and does not request the deprecated Reviews collection.
- A pending or response-loss/unknown review is not counted as accepted; repeated accepted finalization does not double count.
- A genuinely empty local journal is labeled local/limited, while a store-read failure remains an error rather than a fabricated zero. Account clearing cannot leak the prior account's activity.
- Existing period/correctness calculations receive real retained inputs without inventing dates; correctness coverage remains limited to those inputs. Supported statistics still provide critical items independently.
- Manually exercise Today → Progress, refresh, relaunch, empty, and error states in hermetic fixtures. Check Light/Default, Dark/Default, Accessibility Medium, and representative VoiceOver. Compare labels/semantics against read-only official website observations. Fixture success must not be reported as full-history API verification.

No tests were added or run for this documentation-only investigation. Existing `ReviewMutationRepositoryTests/acceptedSubmissionFinalizesWithoutLeavingRetryableWork` protects accepted local journaling, but does not cover the missing Progress consumption seam. Current API read tests establish mocked transport behavior, not that deprecated historical data exists.

## Technical Analysis

- **Problem:** Progress selects the deprecated remote collection instead of available local accepted-review records and presents that result as refreshed official history.
- **Solution proposed:** A checked local activity projection with explicit incomplete coverage and honest presentation. Complete website history remains blocked by the official API; no code change or parity completion is claimed here.
