#!/bin/bash
set -euo pipefail

ios_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
auth_view="${ios_directory}/Imiyomi/FeaturesApp/Authentication/Views/AuthTokenView.swift"
root_app_view="${ios_directory}/Imiyomi/AppFlow/RootAppView.swift"
root_runtime="${ios_directory}/Imiyomi/AppFlow/RootAppRuntime.swift"
fixture_auth_tests="${ios_directory}/ImiyomiTests/FixtureIsolation/AuthenticationFixtureRootStateTests.swift"
ui_tests="${ios_directory}/ImiyomiUITests/ImiyomiUITests.swift"
network_policy="${ios_directory}/ImiyomiCore/Networking/NetworkRequestPolicy.swift"
network_client="${ios_directory}/ImiyomiCore/Networking/URLSessionNetworkClient.swift"
network_loader="${ios_directory}/ImiyomiCore/Networking/PolicyEnforcedURLLoader.swift"
network_core="${ios_directory}/ImiyomiCore"
network_tests="${ios_directory}/ImiyomiTests/NetworkingTests/NetworkClientTests.swift"
loader_tests="${ios_directory}/ImiyomiTests/NetworkingTests/OfficialUsageLoaderTests.swift"
audio_service="${ios_directory}/Imiyomi/FeaturesApp/Reviews/Services/AudioPlaybackService.swift"
audio_tests="${ios_directory}/ImiyomiTests/ViewModelTests/AudioPlaybackServiceTests.swift"
test_script="${ios_directory}/Scripts/test.sh"
launch_tests="${ios_directory}/ImiyomiUITests/ImiyomiUITestsLaunchTests.swift"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local file="$1"
  local text="$2"
  rg -Fq "${text}" "${file}" || fail "${file} does not contain ${text}"
}

assert_contains "${auth_view}" '.accessibilityLabel("WaniKani API token")'
assert_contains "${auth_view}" '.accessibilityIdentifier("wanikani-api-token-field")'
assert_contains "${auth_view}" 'init(authSession: AppAuthenticationSession, tokenValidator: any APITokenValidating,'
assert_contains "${auth_view}" 'coordinator: authentication.signInCoordinator(validator: validator)'
assert_contains "${root_runtime}" 'tokenValidator: WaniKaniAPITokenValidator()'
assert_contains "${root_runtime}" 'UITestAPITokenValidator('
assert_contains "${fixture_auth_tests}" 'fixtureEnvironmentNeverBuildsProductionRuntime'
assert_contains "${ui_tests}" 'app.keyboards.buttons["Go"]'
assert_contains "${ui_tests}" 'app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"]'
assert_contains "${ui_tests}" 'enum UITestApplicationFactory'
assert_contains "${launch_tests}" 'UITestApplicationFactory.make(appearance: appearance)'
assert_contains "${launch_tests}" 'runsForEachTargetApplicationUIConfiguration: Bool { false }'
assert_contains "${launch_tests}" 'Portrait Light Launch'
assert_contains "${launch_tests}" 'Portrait Dark Launch'
assert_contains "${launch_tests}" 'XCTAssertEqual(XCUIDevice.shared.orientation, .portrait)'
assert_contains "${launch_tests}" 'XCTAssertEqual(XCUIDevice.shared.appearance, appearance.deviceAppearance)'
assert_contains "${launch_tests}" 'app.staticTexts["Imiyomi"]'
assert_contains "${launch_tests}" 'app.staticTexts["Connect your WaniKani account"]'
assert_contains "${launch_tests}" 'waitForRenderedSemanticHeader(of: app)'
assert_contains "${launch_tests}" 'maximumAttempts: Int = 3'
assert_contains "${launch_tests}" 'for _ in 0..<maximumAttempts'
assert_contains "${launch_tests}" 'import Vision'
assert_contains "${launch_tests}" 'VNRecognizeTextRequest'
assert_contains "${launch_tests}" '"Imiyomi", "Connect your WaniKani account"'
assert_contains "${launch_tests}" 'try app.performAccessibilityAudit()'
assert_contains "${launch_tests}" 'light.averageLuminance, dark.averageLuminance'
assert_contains "${ui_tests}" 'appearance: UITestAppearance = .light'
assert_contains "${ui_tests}" 'XCUIDevice.shared.appearance = appearance.deviceAppearance'
assert_contains "${ui_tests}" '"-darkModeEnabled", appearance.darkModePreferenceArgument'
assert_contains "${ui_tests}" 'app.launchEnvironment["WANIKANI_UI_TESTING"] = "1"'
assert_contains "${root_app_view}" 'usesFixtureProgressRepository = opensProgressFixture'
assert_contains "${root_app_view}" 'initialTab = .settings'
assert_contains "${root_app_view}" 'shouldPrefetchQueues = !isUITesting && !isFixtureAccount && !opensProgressFixture && scenario == nil'
assert_contains "${root_app_view}" 'guard shouldPrefetchQueues else { return }'
assert_contains "${network_policy}" 'NetworkPolicyViolationRecorder'
assert_contains "${network_policy}" 'blocked-external-request'
assert_contains "${test_script}" 'simctl get_app_container'
assert_contains "${test_script}" 'IOS_UI_TEST_RUN_ID'

# Scan the Core transport boundary. The lesson-session store's data(for:) reads
# local records, so exclude that receiver without exempting its source file.
raw_loading_matches="$(
  rg -l -P \
    '(?<!\blessonSessionDataStore)\.data\(\s*(for|from):|\.(bytes|download|upload)\(\s*(for|from):|\.(dataTask|downloadTask|uploadTask|webSocketTask|streamTask)\(' \
    "${network_core}" \
    --glob '*.swift' || [[ "$?" == 1 ]]
)"
raw_loading_files="$(while IFS= read -r file; do
  if [[ "${file}" != "${network_loader}" && "${file}" != "${network_client}" ]]; then
    printf '%s\n' "${file}"
  fi
done <<< "${raw_loading_matches}")"
[[ -z "${raw_loading_files}" ]] ||
  fail "raw URLSession loading bypasses the policy-enforcing boundary: ${raw_loading_files}"

assert_contains "${network_loader}" 'try requestPolicy.validate(request)'
assert_contains "${network_client}" 'try requestPolicy.validate(request)'
assert_contains "${network_tests}" 'test_request_denyAllPolicy_rejectsBeforeURLLoading'
assert_contains "${loader_tests}" 'test_policyEnforcedLoader_denyAllPolicy_rejectsBeforeRawURLSessionLoading'
assert_contains "${loader_tests}" 'test_policyEnforcedByteLoader_denyAllPolicy_rejectsBeforeRawURLSessionLoading'

for raw_client in \
  "${ios_directory}/ImiyomiCore/Networking/Community/DiscourseAPIClient.swift" \
  "${ios_directory}/ImiyomiCore/Managers/StrokeOrderProvider.swift" \
  "${ios_directory}/ImiyomiCore/Managers/PitchAccentProvider.swift"; do
  assert_contains "${raw_client}" 'PolicyEnforcedURLLoader'
done

media_loading_files="$({
  rg -l 'AVPlayerItem\(url:|AVPlayer\(url:|AVQueuePlayer\(url:|AVURLAsset\(url:|AsyncImage\(url:' \
    "${ios_directory}/Imiyomi" \
    --glob '*.swift' || true
})"
[[ "${media_loading_files}" == "${audio_service}" ]] ||
  fail "app-layer media loading bypasses AudioPlaybackService: ${media_loading_files}"
assert_contains "${audio_service}" 'try requestPolicy.validate(URLRequest(url: url))'
assert_contains "${audio_service}" 'playerFactory(url, owner)'
assert_contains "${audio_tests}" 'test_play_whenDenyAllPolicyRejects_neverConstructsPlayer'
assert_contains "${audio_tests}" 'test_play_whenPolicyAllows_constructsAndStartsPlayer'

echo "UI-test safety contract tests passed."
