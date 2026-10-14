# Related API extraction host inputs

Prepared only, October 14, 2026. No compiler, test, denial probe, GUI, Simulator
or network job was run during scaffold preparation. Root owns execution after
review. Production and test source remain at extraction commit
`63e1162f11caf2ae864585bc15f66a1b3a28713e` on base `01941ee3`.

## Exact source closure

The harness compiles these eight actual files from this worktree into
`WaniKaniCore`, without copied protocols or models:

- `Networking/Community/DiscourseAPIClient.swift`
- `Networking/Community/DiscourseContracts.swift`
- `Networking/Community/DiscourseError.swift`
- `Networking/Community/CommunityAuthStores.swift`
- `Networking/PolicyEnforcedURLLoader.swift`
- `Networking/NetworkRequestPolicy.swift`
- `Networking/NetworkError.swift`
- `Security/KeychainWrapper.swift`

Paths above are relative to `apps/ios/WaniKaniCore/`. Contracts supply the existing
topic/participant models and API/auth protocols; AuthStores supplies the injected
in-memory recorder. Loader, policy and error types support the real API clients.
KeychainWrapper satisfies the compiled default auth-store type, but neither test
suite constructs that store or a KeychainWrapper. Foundation and Security are
the Core SDK dependencies. The runner additionally imports Testing and Darwin.
No app, presentation, poll, root factory or session ViewModel source is compiled.
Closure compatibility remains unverified until the fresh compilation runs.

The test executable contains exactly the two unchanged owned suites and the small
runner. It discovers six existing methods, not six fixture cases:

| Suite | Existing method |
| --- | --- |
| CommunityRelatedTopicViewsAPIContractTests | test_fetchTopic_relatedViews_preservesOptionalRawCountsAndOrder |
| CommunityRelatedTopicViewsAPIContractTests | test_fetchTopic_wrongTypeRelatedViews_rejectsWholePayload |
| CommunityRelatedTopicStatusAPIContractTests | test_fetchTopic_realRelatedAndLegacyCollections_preservesSelectionStatusAndOrder |
| CommunityRelatedTopicStatusAPIContractTests | test_fetchTopic_malformedFooterCollectionsOrStatuses_rejectsWholePayload |
| CommunityRelatedTopicStatusAPIContractTests | test_fetchTopic_nestedFooterPosters_preservesSourceIdentityAndLatestTokens |
| CommunityRelatedTopicStatusAPIContractTests | test_fetchTopic_malformedFooterPosters_rejectsWholePayload |

The status methods exercise both real fetch clients and multiple payloads inside
each method. The Views methods exercise the GET-only client. Both suites inject
ephemeral URLSession instances with their own URLProtocol interceptors, disable
cookie/credential/cache stores and reject unexpected URLs, methods, bodies and
credential headers. The legacy client receives a nil-token in-memory recorder.
No real auth store, owner credential or Keychain resource is accessed. These are
actual API contract checks outside app fixture composition, not root-isolation
tests. No new tests, weakened assertions or artificial RED stage are introduced.

## Execution boundary

`host-checks.sh` requires the exact physical worktree cwd and refuses any presence
of `WANIKANI_UI_TESTING`, `WANIKANI_UI_TEST_RUN_ID` or
`WANIKANI_NETWORK_DENY_ALL`, including empty values. It never clears those markers.
One lowercase alphanumeric/hyphen stage name selects fresh result and scratch
paths; existing files, directories or symlinks at either path cause refusal.
Shell noclobber protects the individual output files.

The reviewed canonical `scripts/probe-network-denial.py` runs under this packet's
`(deny network*)` sandbox before the test executable. It requires EPERM/EACCES
from its sole local `127.0.0.1:9` socket probe, then execs the tests in the same
sandbox. Unexpected successful connection or a different error prevents tests.
The probe remains at its canonical path and is hashed with the run inputs.

The script records fourteen SHA-256 input hashes, source commit and status,
two complete compiler logs, the complete probe/test log and a phase/exit receipt.
It uses the existing Xcode toolchain, MacOSX26.0 SDK, Swift 5 DEBUG configuration,
Testing framework/plugin and a fresh per-stage module cache. It does not use
STRICT_FIXTURE_AUDIT, which intentionally excludes these API suites.

Proposed command, for root to run from
`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-community-related-api-20261014`:

```sh
sh docs/acceptance/community-related-api-extraction-2026-10-14/host-checks.sh extracted-01
```

Results will be saved under
`docs/acceptance/community-related-api-extraction-2026-10-14/results-extracted-01/`;
compiled artifacts and cache under
`.local/community-related-api-extraction-20261014-extracted-01/`. Neither exists
as evidence of execution merely because this scaffold is committed. Root must
check disk capacity and review the full outputs before claiming a result.

A successful run would establish only these six contracts on the extracted API
source. It would not establish native compilation, fixture-root isolation,
Simulator interaction, website comparison, accessibility or Community parity.

## Technical Analysis

- Problem: the canonical host harness includes unrelated poll and presentation
  source, while this delivery contains only the Related API extraction.
- Solution: prepare the actual eight-file Core closure with the two unchanged
  suites, six methods, fresh logs and the existing OS network-denial probe.
