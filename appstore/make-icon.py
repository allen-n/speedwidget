"""Build the macOS app icon from the Codex master (marketing/aso/art/icon-draft.png).

Crops the squircle, places it on Apple's macOS grid (824 px body on a 1024 canvas, transparent outside),
cuts a clean rounded-rect alpha mask, writes appstore/icon-1024.png, appstore/AppIcon.icns and appstore/Assets.car
(asset catalog compiled by actool: the Mac App Store rejects bundles without one, ITMS-90546).
Usage: python3 -I appstore/make-icon.py   (run from the repo root)
"""
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

CANVAS = 1024
BODY = 824  # Apple macOS icon template: 824 x 824 shape centred on 1024
RADIUS = 185  # corner radius of the template shape at 824 px
SIZES = [16, 32, 128, 256, 512]
ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "marketing/aso/art/icon-draft.png"
OUT_DIR = ROOT / "appstore"


def body_box(img: Image.Image) -> tuple[int, int, int, int]:
    """Bounding box of everything brighter than the black surround."""
    gray = img.convert("L").point(lambda v: 255 if v > 24 else 0)
    box = gray.getbbox()
    if box is None:
        sys.exit("icon source is empty")
    return box


def build_master() -> Image.Image:
    src = Image.open(SOURCE).convert("RGB")
    body = src.crop(body_box(src)).resize((BODY, BODY), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (BODY * 4, BODY * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, BODY * 4 - 1, BODY * 4 - 1), RADIUS * 4, fill=255)
    body.putalpha(ImageChops.multiply(body.getchannel("A"), mask.resize((BODY, BODY), Image.LANCZOS)))
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    offset = (CANVAS - BODY) // 2
    canvas.alpha_composite(body, (offset, offset))
    return canvas


def write_icon_files(master: Image.Image) -> None:
    """iconset -> AppIcon.icns, and the same PNGs as an asset catalog -> Assets.car via actool."""
    build = OUT_DIR / "build"
    iconset = build / "AppIcon.iconset"
    appiconset = build / "AppIcon.xcassets" / "AppIcon.appiconset"
    for folder in (iconset, appiconset):
        folder.mkdir(parents=True, exist_ok=True)
    images = []
    for size in SIZES:
        for scale in (1, 2):
            name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
            png = master.resize((size * scale, size * scale), Image.LANCZOS)
            png.save(iconset / name)
            png.save(appiconset / name)
            images.append({"size": f"{size}x{size}", "idiom": "mac", "filename": name, "scale": f"{scale}x"})
    master.save(appiconset / "icon_1024x1024.png")
    images.append({"size": "1024x1024", "idiom": "mac-app-store", "filename": "icon_1024x1024.png", "scale": "1x"})
    info = {"version": 1, "author": "xcode"}
    (appiconset / "Contents.json").write_text(json.dumps({"images": images, "info": info}, indent=2))
    (appiconset.parent / "Contents.json").write_text(json.dumps({"info": info}))
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(OUT_DIR / "AppIcon.icns")], check=True)
    compiled = build / "actool-out"
    compiled.mkdir(exist_ok=True)
    subprocess.run(["xcrun", "actool", "--compile", str(compiled), "--platform", "macosx",
                    "--minimum-deployment-target", "14.0", "--app-icon", "AppIcon", "--include-all-app-icons",
                    "--output-partial-info-plist", str(build / "actool-Info.plist"), str(appiconset.parent)],
                   check=True, stdout=subprocess.DEVNULL)
    (OUT_DIR / "Assets.car").write_bytes((compiled / "Assets.car").read_bytes())


def main() -> None:
    master = build_master()
    master.save(OUT_DIR / "icon-1024.png")
    write_icon_files(master)
    print(f"wrote icon-1024.png, AppIcon.icns, Assets.car in {OUT_DIR}")


if __name__ == "__main__":
    main()
