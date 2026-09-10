#!/bin/bash
set -euo pipefail
# Main executes this only after acquiring its explicit publisher-owned Simulator lane.
if [[ $# -lt 3 ]]; then
    echo "Usage: $0 DEVICE_UUID COMMAND ARG..." >&2
    exit 2
fi
task_device="$1"
shift
if [[ ! "$task_device" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]]; then
    echo "Pass an explicit publisher-owned device UUID." >&2
    exit 2
fi
task_original_size="$(xcrun simctl ui "$task_device" content_size)"
case "$task_original_size" in
    extra-small|small|medium|large|extra-large|extra-extra-large|extra-extra-extra-large|accessibility-medium|accessibility-large|accessibility-extra-large|accessibility-extra-extra-large|accessibility-extra-extra-extra-large) ;;
    *) echo "Cannot preserve unsupported or unknown original content size." >&2; exit 2 ;;
esac
restore_task_size() {
    xcrun simctl ui "$task_device" content_size "$task_original_size"
}
trap restore_task_size EXIT
xcrun simctl ui "$task_device" content_size accessibility-extra-extra-extra-large
task_active_size="$(xcrun simctl ui "$task_device" content_size)"
if [[ "$task_active_size" != accessibility-extra-extra-extra-large ]]; then
    echo "Maximum system content-size precondition failed." >&2
    exit 1
fi
printf 'Diagnostic device: %s\nInitial system category: %s\n' "$task_device" "$task_active_size"
"$@"
