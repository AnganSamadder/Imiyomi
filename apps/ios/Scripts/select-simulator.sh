#!/bin/bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! simulator_json="$(xcrun simctl list devices available -j)"; then
  echo "Unable to list simulators." >&2
  exit 1
fi

printf '%s\n' "${simulator_json}" | python3 "${scripts_dir}/select-simulator.py"
