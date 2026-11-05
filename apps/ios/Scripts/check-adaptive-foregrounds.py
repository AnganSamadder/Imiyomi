#!/usr/bin/env python3
"""Keep fixed black text out of views; audit intentional palette/artwork uses."""
from pathlib import Path
import re
import sys


def main():
    source = Path(__file__).resolve().parents[1] / "WaniKani"
    failures = []
    for path in sorted(source.rglob("*.swift")):
        relative = path.relative_to(source).as_posix()
        for number, line in enumerate(path.read_text().splitlines(), 1):
            if line.lstrip().startswith("//"):
                continue
            # Heatmap labels pair with known colored cells, independently of theme.
            if relative == "FeaturesApp/Statistics/Views/ReviewHeatmapView.swift":
                continue
            # Black paint is intentional for shadows, borders, scrims and a template fixture.
            if "Color.black.opacity(" in line and relative in {
                "Shared/Theme/WKTheme.swift", "SharedApp/Theme/CoreTheme.swift",
                "SharedApp/AppComponents.swift",
            }:
                continue
            if "UIColor.black.setFill()" in line and relative == "AppFlow/AppContainer.swift":
                continue
            # These contrast policies choose label ink from the actual colored fill.
            # Keep the exception expression-scoped; fixed black view text still fails.
            contrast_policies = {
                "Shared/Theme/AppColorTheme.swift": "return blackContrast >= whiteContrast ? .black : .white",
                "SharedApp/AppAppearance.swift": "return luminance > 0.179 ? .black : .white",
            }
            if line.strip() == contrast_policies.get(relative):
                continue
            if re.search(r"\.black\b|(?:primary|secondary)Text\(for:\s*\.light\)", line):
                failures.append(f"{path}:{number}: use an adaptive semantic foreground: {line.strip()}")
    for failure in failures:
        print(failure, file=sys.stderr)
    if failures:
        return 1
    print("Adaptive foreground audit passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
