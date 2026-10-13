# Focused copy-policy native test receipt

Source: parent ba3aba58 plus the four-file bounded policy/View/test-registration
delta. The pipeline exited 0; six methods / eleven parameter-expanded executions
passed, none failed, skipped or expected-failed. Read the exact summary and tree
alongside the original log. This is not manual or final full-suite verification.

Command (run from apps/ios, with pipefail and tee to the retained log):

```sh
WANIKANI_UI_TEST_RUN_ID=progress-critical-empty-native-20261013-01 xcodebuild -quiet test \
  -project WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit \
  -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF' \
  -derivedDataPath ../../.local/derived-data/integrated-recovery-98886478-20261012-01 \
  -resultBundlePath ../../.local/results/progress-critical-empty-native-20261013-01.xcresult \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -only-testing:WaniKaniIntegrationTests/ProgressCriticalItemsEmptyMessagePolicyTests \
  -only-testing:WaniKaniIntegrationTests/ProgressRetainedActivityPresentationTests \
  '-only-testing:WaniKaniIntegrationTests/SubjectAdjacentHeldRootTests/test_adjacentScript_activeAccount_coheresPartReadersAndHeldRecovery()' \
  WANIKANI_UI_TEST_RUN_ID=progress-critical-empty-native-20261013-01 \
  CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES
```

The exact invocation used absolute canonical paths for DerivedData/result/log.
The relative paths above identify the same locations. Test scheme reset is scoped
to this fresh test namespace. The prior manually retained account namespace was
not reset. Existing FirstLessons warnings remain visible in the log.
