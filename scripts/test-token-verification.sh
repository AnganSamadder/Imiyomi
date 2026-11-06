#!/bin/bash
set -euo pipefail

auth_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
auth_package_path="${auth_repo_root}/apps/ios"
auth_scratch_path="${AUTH_TEST_SCRATCH_PATH:-${auth_package_path}/.build}"

# No arguments runs the broad production-constructor contract set. Repeat
# --filter REGEX to select focused contracts without changing the safety boundary:
# scripts/test-token-verification.sh --filter 'PendingReviewIntervalPersistenceTests'
auth_filter_args=()
while [[ $# -gt 0 ]]; do
  if [[ "$1" != "--filter" || $# -lt 2 || -z "$2" || "$2" == -* ]]; then
    echo "Usage: $0 [--filter REGEX ...]" >&2
    exit 64
  fi
  auth_filter_args+=(--filter "$2")
  shift 2
done

if [[ ${#auth_filter_args[@]} -eq 0 ]]; then
  # Include secondary suites in the same files (for example,
  # ReviewQueueReadPreservationTests and SubjectCachedReadingContextTests).
  # New Core tests that construct guarded production dependencies belong here.
  auth_default_suites=(
    AuthenticationManagerTests
    AuthenticationRecoveryStateTests
    AuthenticationSignInCoordinatorTests
    AuthenticationTransactionBoundaryTests
    CatalogResponsivenessTests
    CommunityAuthSessionStoreTests
    CommunityRelatedTopicStatusAPIContractTests
    CommunityRelatedTopicViewsAPIContractTests
    CommunitySessionCoordinatorTests
    DashboardLocalActivityRepositoryTests
    DiscourseClientContractTests
    ExtraStudyRepositoryTests
    FixtureCredentialFailureTests
    KeychainWrapperTests
    LessonSessionRepositoryTests
    NetworkClientTests
    NotificationManagerTests
    OfficialReadGuardTests
    OfficialReadTests
    OfficialUsageLoaderTests
    PendingReviewIntervalPersistenceTests
    PersistenceManagerTests
    PreferencesManagerTests
    ProgressCommittedHistoryTests
    ProgressLocalActivityRepositoryTests
    ReviewAnswerPersistenceRepositoryTests
    ReviewDraftResponsivenessTests
    ReviewHistoryRepositoryTests
    ReviewMutationRepositoryTests
    ReviewQueueReadPreservationTests
    ReviewRecoveryPretransportProofTests
    ReviewRecoveryQuarantineContractTests
    ReviewRecoveryQuarantineMockTests
    ReviewRecoveryQuarantinePersistenceTests
    ReviewSessionRepositoryTests
    ReviewSubmissionAPITests
    ReviewWireTimestampTests
    SessionManagerCompositionTests
    StudyMaterialPreflightAccountTests
    StudyMaterialRepositoryTests
    StudyMaterialUpsertAPITests
    SubjectBrowserRepositoryTests
    SubjectCachedReadingContextTests
    SubjectReadTests
    SubjectReadTransportTests
    SubjectRepositoryTests
    SubjectSearchRepositoryTests
    SummaryReadTests
    SummaryRepositoryTests
    SyncManagerTests
    SyncPersistenceTests
    TokenVerificationTests
    UsagePatternRepositoryTests
    WaniKaniAPITests
  )
  auth_default_filter="$(IFS='|'; echo "${auth_default_suites[*]}")"
  auth_filter_args=(--filter "${auth_default_filter}")
fi

if [[ "$(uname -s)" != "Darwin" || ! -x /usr/bin/sandbox-exec ]]; then
  echo "Token transport tests require macOS sandbox-exec; refusing an unsandboxed run." >&2
  exit 1
fi
command -v swift >/dev/null
command -v python3 >/dev/null

# Build under the same application denial used by ordinary tests.
export WANIKANI_NETWORK_DENY_ALL=1
swift build --build-tests --package-path "${auth_package_path}" \
  --scratch-path "${auth_scratch_path}" --jobs 2

auth_output_path="$(mktemp -t wanikani-token-verification)"
trap 'rm -f "${auth_output_path}"' EXIT

# Remove application selectors only after entering the OS network-deny sandbox.
# SwiftPM's nested sandbox is disabled; the enclosing OS denial and its probe
# remain mandatory for both default and focused runs. pipefail retains failures.
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' \
  /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID \
  python3 "${auth_repo_root}/scripts/probe-network-denial.py" \
  swift test --disable-sandbox --skip-build --package-path "${auth_package_path}" \
  --scratch-path "${auth_scratch_path}" --jobs 2 "${auth_filter_args[@]}" \
  2>&1 | tee "${auth_output_path}"

# SwiftPM can return success for an unmatched filter. Require a completed case
# from XCTest or Swift Testing; suite summaries and skipped cases do not count.
python3 - "${auth_output_path}" <<'PY'
from pathlib import Path
import re
import sys

output = Path(sys.argv[1]).read_text()
output = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", output)
xctest_completed = re.search(r"^Test Case .+ passed \(", output, re.MULTILINE)
swift_testing_completed = (
    re.search(r"^[✔✓] Test (?!run with ).+ passed after ", output, re.MULTILINE)
    and re.search(r"^[✔✓] Test run with [1-9][0-9]* tests? passed after ", output, re.MULTILINE)
)
if not (xctest_completed or swift_testing_completed):
    raise SystemExit("No completed contract test cases; refusing a zero-start or skipped-only pass.")
PY
