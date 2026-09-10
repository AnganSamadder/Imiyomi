#!/bin/bash
set -euo pipefail

required_variable_names=(
  FILTER_RESULT
  PACKAGES_RESULT
  ANDROID_RESULT
  IOS_RESULT
  IOS_REQUIRED
)
for variable_name in "${required_variable_names[@]}"; do
  if [[ -z "${!variable_name:-}" ]]; then
    echo "Missing CI Gate input: ${variable_name}" >&2
    exit 64
  fi
done

if [[ "${IOS_REQUIRED}" != "true" && "${IOS_REQUIRED}" != "false" ]]; then
  echo "Invalid IOS_REQUIRED input: ${IOS_REQUIRED}" >&2
  exit 64
fi

if [[ "${FILTER_RESULT}" != "success" ]]; then
  echo "Changed-files check did not succeed: ${FILTER_RESULT}" >&2
  exit 1
fi
if [[ "${PACKAGES_RESULT}" != "success" ]]; then
  echo "Package checks did not succeed: ${PACKAGES_RESULT}" >&2
  exit 1
fi
if [[ "${ANDROID_RESULT}" != "success" ]]; then
  echo "Android checks did not succeed: ${ANDROID_RESULT}" >&2
  exit 1
fi
if [[ "${IOS_REQUIRED}" == "true" && "${IOS_RESULT}" != "success" ]]; then
  echo "Required iOS checks did not succeed: ${IOS_RESULT}" >&2
  exit 1
fi
if [[ "${IOS_REQUIRED}" != "true" && "${IOS_RESULT}" != "success" && "${IOS_RESULT}" != "skipped" ]]; then
  echo "Optional iOS checks ended unexpectedly: ${IOS_RESULT}" >&2
  exit 1
fi

echo "All required CI jobs succeeded."
