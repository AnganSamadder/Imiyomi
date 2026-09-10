#!/usr/bin/env python3
"""Select one deterministic iPhone from the newest usable iOS runtime."""

import json
import re
import sys
from typing import Any, Optional


PREFERRED_NAMES = [
    "iPhone 17 Pro",
    "iPhone 17",
    "iPhone 16 Pro",
    "iPhone 16",
    "iPhone 15 Pro",
    "iPhone 15",
]
RUNTIME_PATTERN = re.compile(r"SimRuntime\.iOS-(\d+(?:-\d+)*)$")


def runtime_version(identifier: str) -> Optional[tuple[int, ...]]:
    match = RUNTIME_PATTERN.search(identifier)
    if match is None:
        return None
    return tuple(int(component) for component in match.group(1).split("-"))


def usable_iphones(devices: Any) -> list[tuple[str, str]]:
    if not isinstance(devices, list):
        return []

    candidates = []
    for device in devices:
        if not isinstance(device, dict) or device.get("isAvailable") is not True:
            continue
        name = device.get("name")
        udid = device.get("udid")
        if not isinstance(name, str) or not name.startswith("iPhone "):
            continue
        if not isinstance(udid, str) or not udid:
            continue
        candidates.append((name, udid))
    return candidates


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError as error:
        print(f"Unable to decode simulator list: {error}", file=sys.stderr)
        return 1

    devices_by_runtime = data.get("devices") if isinstance(data, dict) else None
    if not isinstance(devices_by_runtime, dict):
        print("No available iPhone simulator found.", file=sys.stderr)
        return 1

    usable_runtimes = []
    for identifier, devices in devices_by_runtime.items():
        if not isinstance(identifier, str):
            continue
        version = runtime_version(identifier)
        candidates = usable_iphones(devices)
        if version is not None and candidates:
            usable_runtimes.append((version, identifier, candidates))

    if not usable_runtimes:
        print("No available iPhone simulator found.", file=sys.stderr)
        return 1

    _, _, candidates = max(usable_runtimes, key=lambda item: (item[0], item[1]))
    for preferred_name in PREFERRED_NAMES:
        matches = sorted(udid for name, udid in candidates if name == preferred_name)
        if matches:
            print(f"platform=iOS Simulator,id={matches[0]}")
            return 0

    _, udid = min(candidates, key=lambda item: (item[0].casefold(), item[0], item[1]))
    print(f"platform=iOS Simulator,id={udid}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
