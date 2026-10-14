#!/bin/sh
set -euC
if [ "${WANIKANI_UI_TESTING+x}" = x ] || [ "${WANIKANI_UI_TEST_RUN_ID+x}" = x ] \
  || [ "${WANIKANI_NETWORK_DENY_ALL+x}" = x ]; then
  echo "Refusing any application fixture environment marker." >&2
  exit 64
fi
case "${1:-}" in ""|*[!a-z0-9-]*) exit 64 ;; esac
[ "$#" = 1 ] || exit 64
stage="$1"
worktree_root=/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-community-session-boundary-20261013
[ "$(pwd -P)" = "$worktree_root" ] || exit 64
packet=docs/acceptance/community-session-boundary-prerequisite-2026-10-13
results="$packet/results-$stage"
scratch=".local/community-session-boundary-prerequisite-20261013-$stage"
if [ -e "$results" ] || [ -L "$results" ] || [ -e "$scratch" ] || [ -L "$scratch" ]; then
  echo "Refusing existing result or scratch path." >&2
  exit 64
fi
canonical=/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/full-product-development-20261012
probe="$canonical/scripts/probe-network-denial.py"
swiftc=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
sdk=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX26.0.sdk
frameworks=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/Library/Frameworks
mkdir -p "$scratch" "$results"
phase=source-hashes
trap 'exit_status=$?; printf "phase=%s\nexit_code=%s\n" "$phase" "$exit_status" > "$results/exit-status.txt"; printf "results=%s\nscratch=%s\nexit_code=%s\n" "$results" "$scratch" "$exit_status"' 0
set -- \
  apps/ios/WaniKaniCore/Networking/Community/DiscourseAPIClient.swift \
  apps/ios/WaniKaniCore/Networking/Community/DiscourseContracts.swift \
  apps/ios/WaniKaniCore/Networking/Community/DiscourseError.swift \
  apps/ios/WaniKaniCore/Networking/Community/CommunityAuthStores.swift \
  apps/ios/WaniKaniCore/Networking/PolicyEnforcedURLLoader.swift \
  apps/ios/WaniKaniCore/Networking/NetworkRequestPolicy.swift \
  apps/ios/WaniKaniCore/Networking/NetworkError.swift \
  apps/ios/WaniKaniCore/Security/KeychainWrapper.swift
vm=apps/ios/WaniKani/FeaturesApp/Community/ViewModels/CommunitySessionViewModel.swift
tests=apps/ios/WaniKaniTests/ViewModelTests/CommunitySessionBoundaryAvailabilityTests.swift
shasum -a 256 "$@" "$vm" "$tests" "$packet/Runner.swift" "$packet/deny-network.sb" \
  "$packet/host-checks.sh" "$probe" > "$results/source-hashes.log"
phase=core-build
"$swiftc" -sdk "$sdk" -swift-version 5 -D DEBUG -enable-testing \
  -module-cache-path "$scratch/module-cache" -module-name WaniKaniCore \
  -emit-module -emit-library -emit-module-path "$scratch/WaniKaniCore.swiftmodule" \
  "$@" -o "$scratch/libWaniKaniCore.dylib" > "$results/core-build.log" 2>&1
phase=vm-build
"$swiftc" -sdk "$sdk" -swift-version 5 -D DEBUG -enable-testing \
  -module-cache-path "$scratch/module-cache" -module-name WaniKani \
  -emit-module -emit-library -emit-module-path "$scratch/WaniKani.swiftmodule" \
  -I "$scratch" -L "$scratch" -lWaniKaniCore \
  -Xlinker -rpath -Xlinker "$worktree_root/$scratch" \
  "$vm" -o "$scratch/libWaniKani.dylib" > "$results/vm-build.log" 2>&1
phase=tests-build
"$swiftc" -sdk "$sdk" -swift-version 5 -D DEBUG -parse-as-library \
  -module-cache-path "$scratch/module-cache" -I "$scratch" -L "$scratch" \
  -lWaniKani -lWaniKaniCore -F "$frameworks" \
  -plugin-path /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing \
  -Xlinker -rpath -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$worktree_root/$scratch" \
  "$tests" "$packet/Runner.swift" -o "$scratch/checks" > "$results/tests-build.log" 2>&1
phase=denial-probe-and-tests
/usr/bin/sandbox-exec -f "$packet/deny-network.sb" \
  /opt/homebrew/bin/python3 "$probe" "$scratch/checks" > "$results/tests.log" 2>&1
