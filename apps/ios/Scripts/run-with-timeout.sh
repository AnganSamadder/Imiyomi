#!/bin/bash
set -uo pipefail

if [[ "$#" -lt 4 ]]; then
  echo "Usage: $0 <timeout-seconds> <output-log> <description> <command> [args...]" >&2
  exit 64
fi

timeout_seconds="$1"
output_log="$2"
description="$3"
shift 3
termination_grace_seconds="${IOS_TEST_TERMINATION_GRACE_SECONDS:-5}"
kill_verification_seconds=5
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
session_supervisor="${scripts_dir}/session_supervisor.py"
artifact_safety_state="${IOS_ARTIFACT_SAFETY_STATE:-}"

if ! [[ "${timeout_seconds}" =~ ^[1-9][0-9]*$ ]]; then
  echo "Timeout must be a positive integer." >&2
  exit 64
fi
if ! [[ "${termination_grace_seconds}" =~ ^[1-9][0-9]*$ ]]; then
  echo "Termination grace period must be a positive integer." >&2
  exit 64
fi

if [[ -n "${artifact_safety_state}" ]]; then
  unset IOS_ARTIFACT_SAFETY_STATE
  exec python3 "${session_supervisor}" \
    --artifact-safety-state "${artifact_safety_state}" \
    "${timeout_seconds}" \
    "${termination_grace_seconds}" \
    "${kill_verification_seconds}" \
    143 \
    "${output_log}" \
    "${description}" \
    "$@"
fi

exec python3 "${session_supervisor}" \
  "${timeout_seconds}" \
  "${termination_grace_seconds}" \
  "${kill_verification_seconds}" \
  143 \
  "${output_log}" \
  "${description}" \
  "$@"
