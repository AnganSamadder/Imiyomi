"""Render the approved editable icon with macOS sips and Pillow."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/brand/imiyomi-vertical-no-dot.svg"
CATALOG = ROOT / "apps/ios/Imiyomi/Assets.xcassets/AppIcon.appiconset"
DIGEST = "0df0726a259e022c2f8ec752bf6f436fb0ee4f3d2f98ee1534e7ae29409fefe9"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare decoded pixels without writing the catalog")
    args = parser.parse_args()
    if hashlib.sha256(SOURCE.read_bytes()).hexdigest() != DIGEST:
        raise SystemExit("SVG differs from the approved source")
    entries = json.loads((CATALOG / "Contents.json").read_text())["images"]
    if [item for item in entries if item.get("platform") == "ios"] != [
        dict(idiom="universal", platform="ios", size="1024x1024", filename="AppIcon.png")
    ]:
        raise SystemExit("Expected one universal iOS icon")
    target = CATALOG / "AppIcon.png"
    mark = CATALOG.parent / "ImiyomiMark.imageset" / "ImiyomiMark.png"
    with tempfile.TemporaryDirectory() as scratch:
        png = Path(scratch) / "render.png"
        subprocess.run(["sips", "-s", "format", "png", SOURCE, "--out", png], check=True, stdout=subprocess.DEVNULL)
        with Image.open(png) as image:
            if image.size != (1024, 1024) or image.convert("RGBA").getextrema()[3] != (255, 255):
                raise SystemExit("Expected opaque 1024 × 1024 artwork")
            rgb = image.convert("RGB")
        if not args.check:
            rgb.save(target, compress_level=9)
            shutil.copyfile(target, mark)
        if mark.read_bytes() != target.read_bytes():
            raise SystemExit("About icon differs from the approved app icon")
        with Image.open(target) as saved:
            if (saved.format, saved.mode, saved.size) != ("PNG", "RGB", rgb.size) or saved.tobytes() != rgb.tobytes():
                raise SystemExit("Catalog pixels or format differ from the source render")
        print("AppIcon.png RGB pixel SHA-256", hashlib.sha256(rgb.tobytes()).hexdigest())


if __name__ == "__main__":
    main()
