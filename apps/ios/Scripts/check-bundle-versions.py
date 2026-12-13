#!/usr/bin/env python3
"""Catch XcodeGen target defaults that override the app's shared version."""
import json
from pathlib import Path
import subprocess


def verify(project):
    objects = json.loads(subprocess.check_output(
        ["plutil", "-convert", "json", "-o", "-", str(project / "project.pbxproj")]
    ))["objects"]

    def settings(owner):
        identifiers = objects[owner["buildConfigurationList"]]["buildConfigurations"]
        return {objects[key]["name"]: objects[key]["buildSettings"] for key in identifiers}

    root, = (item for item in objects.values() if item["isa"] == "PBXProject")
    shared = settings(root)
    targets = {objects[key]["name"]: objects[key] for key in root["targets"]}
    for name in ("Imiyomi", "ImiyomiCore"):
        target = settings(targets[name])
        if target.keys() != shared.keys() or "Release" not in target:
            raise SystemExit(f"{project} {name} is missing a build configuration")
        for config, overrides in target.items():
            for key in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
                expected = shared[config].get(key)
                actual = overrides.get(key, expected)
                if not expected or actual != expected:
                    raise SystemExit(
                        f"{project} {config} {name} {key} is {actual}, expected {expected}"
                    )
    return shared["Release"]["MARKETING_VERSION"], shared["Release"]["CURRENT_PROJECT_VERSION"]


if __name__ == "__main__":
    ios = Path(__file__).resolve().parents[1]
    local = verify(ios / "Imiyomi.xcodeproj")
    root = verify(ios.parents[1] / "Imiyomi.xcodeproj")
    if local != root:
        raise SystemExit("The two Imiyomi projects disagree on the Release version")
    print(f"App and framework versions match in both projects. Release {local[0]} ({local[1]})")
