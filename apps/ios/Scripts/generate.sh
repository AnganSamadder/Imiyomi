#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROOT_DIR="$(cd "${IOS_DIR}/../.." && pwd)"

echo "Regenerating Xcode projects and SwiftGen artifacts..."

# Local iOS project used by the build and test scripts.
xcodegen generate --spec "${IOS_DIR}/project.yml" --project "${IOS_DIR}"

# The root project uses paths relative to the repository root.
xcodegen generate --spec "${ROOT_DIR}/project-root.yml" --project "${ROOT_DIR}"
python3 "${SCRIPT_DIR}/check-bundle-versions.py"

swiftgen config run --config "${IOS_DIR}/swiftgen.yml"
echo "Done."
