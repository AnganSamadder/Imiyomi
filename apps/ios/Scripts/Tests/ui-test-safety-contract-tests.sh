#!/bin/bash
set -euo pipefail

ios_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
auth_view="${ios_directory}/WaniKani/FeaturesApp/Authentication/Views/AuthTokenView.swift"
root_view="${ios_directory}/WaniKani/App/RootView.swift"
root_app_view="${ios_directory}/WaniKani/AppFlow/RootAppView.swift"
container="${ios_directory}/WaniKani/AppFlow/AppContainer.swift"
ui_tests="${ios_directory}/WaniKaniUITests/WaniKaniUITests.swift"
network_policy="${ios_directory}/WaniKaniCore/Networking/NetworkRequestPolicy.swift"
network_client="${ios_directory}/WaniKaniCore/Networking/URLSessionNetworkClient.swift"
network_core="${ios_directory}/WaniKaniCore"
network_tests="${ios_directory}/WaniKaniTests/NetworkingTests/NetworkClientTests.swift"
audio_service="${ios_directory}/WaniKani/FeaturesApp/Reviews/Services/AudioPlaybackService.swift"
audio_tests="${ios_directory}/WaniKaniTests/ViewModelTests/AudioPlaybackServiceTests.swift"
test_script="${ios_directory}/Scripts/test.sh"
launch_tests="${ios_directory}/WaniKaniUITests/WaniKaniUITestsLaunchTests.swift"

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
assert_contains "${auth_view}" 'struct PassThroughAPITokenValidator: APITokenValidating'
assert_contains "${auth_view}" 'init(tokenValidator: APITokenValidating = PassThroughAPITokenValidator())'
if rg -q 'ExistingAPITokenValidator' "${auth_view}"; then
  fail "the production no-op validator must be named explicitly as pass-through behavior"
fi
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
assert_contains "${container}" 'UITestReviewHistoryRepository'
assert_contains "${root_view}" 'usesFixtureProgressRepository'
assert_contains "${root_app_view}" 'initialTab = .settings'
assert_contains "${root_app_view}" 'shouldPrefetchQueues = !isUITesting && !opensProgressFixture'
assert_contains "${network_policy}" 'NetworkPolicyViolationRecorder'
assert_contains "${network_policy}" 'PolicyEnforcedURLLoader'
assert_contains "${network_policy}" 'blocked-external-request'
assert_contains "${test_script}" 'simctl get_app_container'
assert_contains "${test_script}" 'IOS_UI_TEST_RUN_ID'

# Phase 0 covers every Foundation URLSession entry point reachable by the current
# auth/settings/progress UI suite and the current direct AVPlayer media path.
# Phase 1 AppEnvironment generalizes injected audio/image loaders.
raw_loading_files="$({
  rg -l \
    '\.(data|bytes|download|upload)\((for|from):|\.(dataTask|downloadTask|uploadTask|webSocketTask|streamTask)\(' \
    "${network_core}" \
    --glob '*.swift' || true
} | while IFS= read -r file; do
  if [[ "${file}" != "${network_policy}" && "${file}" != "${network_client}" ]]; then
    printf '%s\n' "${file}"
  fi
done)"
[[ -z "${raw_loading_files}" ]] ||
  fail "raw URLSession loading bypasses the policy-enforcing boundary: ${raw_loading_files}"

assert_contains "${network_policy}" 'try requestPolicy.validate(request)'
assert_contains "${network_client}" 'try requestPolicy.validate(request)'
assert_contains "${network_tests}" 'test_policyEnforcedByteLoader_uiTestingEnvironment_rejectsBeforeRawURLSessionLoading'

for raw_client in \
  "${ios_directory}/WaniKaniCore/Networking/Community/DiscourseAPIClient.swift" \
  "${ios_directory}/WaniKaniCore/Managers/StrokeOrderProvider.swift" \
  "${ios_directory}/WaniKaniCore/Managers/PitchAccentProvider.swift"; do
  assert_contains "${raw_client}" 'PolicyEnforcedURLLoader'
done

media_loading_files="$({
  rg -l 'AVPlayerItem\(url:|AVPlayer\(url:|AVQueuePlayer\(url:|AVURLAsset\(url:|AsyncImage\(url:' \
    "${ios_directory}/WaniKani" \
    --glob '*.swift' || true
})"
[[ "${media_loading_files}" == "${audio_service}" ]] ||
  fail "app-layer media loading bypasses AudioPlaybackService: ${media_loading_files}"
assert_contains "${audio_service}" 'try requestPolicy.validate(URLRequest(url: url))'
assert_contains "${audio_service}" 'playerFactory(url)'
assert_contains "${audio_tests}" 'test_play_whenUITestPolicyRejects_recordsMarkerWithoutConstructingPlayer'
assert_contains "${audio_tests}" 'test_play_whenPolicyAllows_constructsAndStartsPlayer'

echo "UI-test safety contract tests passed."
