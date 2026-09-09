#!/bin/bash
set -euo pipefail

credential_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
credential_package_path="${credential_repo_root}/apps/ios"
credential_scratch_path="${CREDENTIAL_TEST_SCRATCH_PATH:-${credential_package_path}/.build}"

if [[ "$(uname -s)" != "Darwin" || ! -x /usr/bin/sandbox-exec ]]; then
  echo "Credential tests require macOS sandbox-exec; refusing an unsandboxed run." >&2
  exit 1
fi
command -v swift >/dev/null
command -v python3 >/dev/null

# Compile guarded production constructors without invoking them during the build.
export WANIKANI_NETWORK_DENY_ALL=1
swift build --build-tests --package-path "${credential_package_path}" \
  --scratch-path "${credential_scratch_path}" --jobs 2

# Remove application selectors only after entering the OS network-deny sandbox.
# SwiftPM's nested sandbox is disabled; the enclosing OS denial remains active.
exec /usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' \
  /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID \
  python3 "${credential_repo_root}/scripts/probe-network-denial.py" \
  swift test --disable-sandbox --skip-build --package-path "${credential_package_path}" \
  --scratch-path "${credential_scratch_path}" --jobs 2 \
  --filter 'AuthenticationManagerTests|KeychainWrapperTests'
