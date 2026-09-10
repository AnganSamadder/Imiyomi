#!/bin/bash
set -euo pipefail

auth_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
auth_package_path="${auth_repo_root}/apps/ios"
auth_scratch_path="${AUTH_TEST_SCRATCH_PATH:-${auth_package_path}/.build}"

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

# SwiftPM's subprocess sandbox cannot nest here. The outer OS network denial
# remains active when --disable-sandbox avoids that extra sandbox application.
exec /usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' \
  /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL \
  python3 "${auth_repo_root}/scripts/probe-network-denial.py" \
  swift test --disable-sandbox --skip-build --package-path "${auth_package_path}" \
  --scratch-path "${auth_scratch_path}" --jobs 2 --filter 'TokenVerificationTests|SubjectReadTests|SubjectReadTransportTests|OfficialUsageLoaderTests|SubjectSearchRepositoryTests|SummaryReadTests|OfficialReadTests|OfficialReadGuardTests|PersistenceManagerTests|SessionManagerCompositionTests|SyncPersistenceTests|SyncManagerTests|SummaryRepositoryTests|SubjectBrowserRepositoryTests|SubjectRepositoryTests|LessonSessionRepositoryTests|StudyMaterialRepositoryTests|ReviewSubmissionAPITests|ReviewSessionRepositoryTests|ReviewMutationRepositoryTests|ReviewAnswerPersistenceRepositoryTests|ExtraStudyRepositoryTests|NetworkClientTests|WaniKaniAPITests|ReviewHistoryRepositoryTests|NotificationManagerTests'
