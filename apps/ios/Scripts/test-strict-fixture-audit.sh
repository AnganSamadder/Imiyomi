#!/bin/bash
set -euo pipefail

scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ios_directory="$(cd "${scripts_directory}/.." && pwd)"

if [[ -n "${IOS_DESTINATION:-}" ]]; then
  destination="${IOS_DESTINATION}"
elif [[ -n "${IOS_SIMULATOR_UDID:-}" ]]; then
  destination="platform=iOS Simulator,id=${IOS_SIMULATOR_UDID}"
else
  cd "${ios_directory}"
  destination="$(./Scripts/select-simulator.sh)"
fi

derived_data_path="${IOS_STRICT_FIXTURE_DERIVED_DATA_PATH:-${ios_directory}/build/StrictFixtureDerivedData}"
result_bundle="${IOS_STRICT_FIXTURE_RESULT_BUNDLE:-${ios_directory}/build/StrictFixtureAudit.xcresult}"
strict_fixture_run_id="${IOS_STRICT_FIXTURE_RUN_ID:-strict-fixture-audit-$(uuidgen)}"
negative_result_bundle="${IOS_STRICT_FIXTURE_NEGATIVE_RESULT_BUNDLE:-${result_bundle%.xcresult}-negative.xcresult}"
negative_run_id="${strict_fixture_run_id}-negative"

if [[ "${result_bundle}" != *.xcresult || "${negative_result_bundle}" != *.xcresult ]]; then
  echo "Strict fixture result paths must end in .xcresult." >&2
  exit 64
fi

if [[ ! "${strict_fixture_run_id}" =~ ^[A-Za-z0-9._-]{1,119}$ \
  || ! "${negative_run_id}" =~ ^[A-Za-z0-9._-]{1,128}$ ]]; then
  echo "Strict fixture run ID contains unsupported characters: ${strict_fixture_run_id}" >&2
  exit 64
fi

if [[ "${result_bundle}" == "${negative_result_bundle}" ]]; then
  echo "Positive and negative strict fixture result paths must be distinct." >&2
  exit 64
fi

mkdir -p \
  "$(dirname "${derived_data_path}")" \
  "$(dirname "${result_bundle}")" \
  "$(dirname "${negative_result_bundle}")"
for existing_result in "${result_bundle}" "${negative_result_bundle}"; do
  if [[ -e "${existing_result}" ]]; then
    echo "Refusing to overwrite an existing strict fixture result: ${existing_result}" >&2
    exit 73
  fi
done

cd "${ios_directory}"
xcodebuild test -quiet \
  -project WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit \
  -destination "${destination}" \
  -derivedDataPath "${derived_data_path}" \
  -parallel-testing-enabled NO \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/everyScenarioConstructsHermeticRootFactories(scenario:)' \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' \
  '-only-testing:WaniKaniIntegrationTests/AuthenticationFixtureRootStateTests/explicitSelectorBuildsExpectedFixtureRuntime(state:)' \
  '-only-testing:WaniKaniIntegrationTests/AuthenticationFixtureRootStateTests/fixtureEnvironmentNeverBuildsProductionRuntime()' \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/test_fixtureOnlySelectors_areRecognizedByRootFixtureDetector()' \
  '-only-testing:WaniKaniIntegrationTests/HermeticFixtureRootAdmissionTests/strictHostIsFixtureBeforeExplicitRuntimeConstruction()' \
  '-only-testing:WaniKaniIntegrationTests/HermeticFixtureRootAdmissionTests/allCasesWithoutBehaviorOrCredentialCannotSelfCertify()' \
  '-only-testing:WaniKaniIntegrationTests/HermeticFixtureRootAdmissionTests/completeIDsWithoutCredentialCannotSelfCertify()' \
  '-only-testing:WaniKaniIntegrationTests/HermeticFixtureRootAdmissionTests/newSurfaceCoverageAndCatalogDriftFailClosed()' \
  '-only-testing:WaniKaniIntegrationTests/HermeticFixtureRootAdmissionTests/prohibitedEvidenceFailsBeforeCoverage()' \
  -only-testing:WaniKaniIntegrationTests/HermeticFixturePlatformTests/test_strictFixtureAuditProcess_activatesOneWayConstructionBoundary \
  -resultBundlePath "${result_bundle}" \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) STRICT_FIXTURE_AUDIT' \
  "WANIKANI_UI_TEST_RUN_ID=${strict_fixture_run_id}" \
  CODE_SIGNING_ALLOWED=NO "$@"

IOS_EXPECTED_UNIT_TEST_BUNDLE=WaniKaniIntegrationTests \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=11 IOS_FOCUSED_MINIMUM_UI_TESTS=0 \
  ./Scripts/check-xcresult-runtime-warnings.sh "${result_bundle}"
xcrun xcresulttool get test-results summary --path "${result_bundle}"

xcodebuild test-without-building -quiet \
  -project WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit \
  -destination "${destination}" \
  -derivedDataPath "${derived_data_path}" \
  -parallel-testing-enabled NO \
  '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictDenyAllTransportFailsAndRecordsWithoutPositiveAdmission()' \
  -only-testing:WaniKaniIntegrationTests/HermeticFixturePlatformTests/test_fixtureBoundaryPredicate_coversEveryRegisteredProductionDependencyKind \
  -resultBundlePath "${negative_result_bundle}" \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) STRICT_FIXTURE_AUDIT' \
  "WANIKANI_UI_TEST_RUN_ID=${negative_run_id}" \
  CODE_SIGNING_ALLOWED=NO "$@"

IOS_EXPECTED_UNIT_TEST_BUNDLE=WaniKaniIntegrationTests \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=2 IOS_FOCUSED_MINIMUM_UI_TESTS=0 \
  ./Scripts/check-xcresult-runtime-warnings.sh "${negative_result_bundle}"
xcrun xcresulttool get test-results summary --path "${negative_result_bundle}"
