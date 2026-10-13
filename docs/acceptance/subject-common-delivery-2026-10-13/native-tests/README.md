# Fresh extracted-branch focused execution

Source `b8e839e2a0952713a6daa0e2e97ed0b2565235cf`; XcodeGen succeeded after
seven scoped registrations. Native job37487 ended exit0. Build/test interval
2026-10-13T16:49:31.315Z–17:14:03.023Z, owned FF33/iPhone17/iOS26.0.1/23A8464.
Unique DerivedData subject-common-delivery-20261013-01; unique result
subject-common-delivery-focused-20261013-01.xcresult. No parallel native jobs or
GUI input occurred while this run was active.

The complete61-line build-and-test.log, summary.json and test tree tests.json
were read after termination. Actual13methods/21expanded passed; zero failed,
skipped or expected failures. This is not a full suite or final clean-build gate.

| Suite/method selection | Methods | Expanded |
| --- | ---: | ---: |
| SubjectAdjacentLoadingTests | 3 | 3 |
| SubjectAdjacentHeldRootTests | 4 | 4 |
| CommonNamedAccountReaderContractTests | 2 | 6 |
| ProgressCriticalItemsEmptyMessagePolicyTests | 1 | 5 |
| Strict actual-root factory graph | 1 | 1 |
| High-workload Lesson queue/restoration | 1 | 1 |
| Frozen mixed Review shared-account/restoration | 1 | 1 |
| Total | 13 | 21 |

The complete build-summary.json reports succeeded,0errors,2warnings,0analyzer
warnings. Both warnings are existing redundant#require at
FixtureFirstLessonsAccountCoherenceTests154/155, repeated in the raw log.
Repeated lines do not add distinct compiler issues. No warnings were hidden or
repaired in this slice.

The exact StrictFixtureAudit app was retained, installed on owned FF33 and
direct-launched for the separate manual walkthrough without XCTest injection.
Its debug SHA256 is
`ae80656f044476021bce4db6cc02ea229d4bd693fe8bfa1a01992a052d1842f8`.
All eight actual initial/cold admission receipts are in ../simulator/. No real
token, production auth/persistence/client or external transport was required.
The focused root graph tests exercise the typed boundaries; this does not prove
every arbitrary socket implementation or every production scenario.

## Exact command

```sh
set -o pipefail
WANIKANI_UI_TEST_RUN_ID=subject-common-delivery-native-20261013-01 xcodebuild test \
  -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF' \
  -derivedDataPath .local/derived-data/subject-common-delivery-20261013-01 \
  -resultBundlePath .local/results/subject-common-delivery-focused-20261013-01.xcresult \
  -parallel-testing-enabled NO -disableAutomaticPackageResolution -skipPackageUpdates \
  -quiet CODE_SIGNING_ALLOWED=NO \
  -only-testing:WaniKaniIntegrationTests/SubjectAdjacentLoadingTests \
  -only-testing:WaniKaniIntegrationTests/SubjectAdjacentHeldRootTests \
  -only-testing:WaniKaniIntegrationTests/CommonNamedAccountReaderContractTests \
  -only-testing:WaniKaniIntegrationTests/ProgressCriticalItemsEmptyMessagePolicyTests \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/highWorkloadLessonsPreserveDistinctQueueAndRestoration()' \
  '-only-testing:WaniKaniIntegrationTests/CanonicalActiveAccountAdmissionTests/reviewPreviewMixedCompletesSharedAccountAndRestoresWithoutProduction()' \
  2>&1 | tee docs/acceptance/subject-common-delivery-2026-10-13/native-tests/build-and-test.log
```

The executed tee destination was the absolute path in this same delivery packet.
The scheme supplies its fixture/deny-all/test-only selector configuration. This
test namespace is not one of the four manual namespaces. No owner store/device,
shared cleanup, sleep change, production mutation or full-parity claim occurred.
