"""Build the macOS app icon from the Codex master (marketing/aso/art/icon-draft.png).

Crops the squircle, places it on Apple's macOS grid (824 px body on a 1024 canvas, transparent outside),
cuts a clean rounded-rect alpha mask, writes appstore/icon-1024.png and appstore/AppIcon.icns.
Usage: python3 -I appstore/make-icon.py   (run from the repo root)
"""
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


def write_icns(master: Image.Image) -> None:
    iconset = OUT_DIR / "build" / "AppIcon.iconset"
    iconset.mkdir(parents=True, exist_ok=True)
    for size in SIZES:
        master.resize((size, size), Image.LANCZOS).save(iconset / f"icon_{size}x{size}.png")
        master.resize((size * 2, size * 2), Image.LANCZOS).save(iconset / f"icon_{size}x{size}@2x.png")
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(OUT_DIR / "AppIcon.icns")], check=True)


def main() -> None:
    master = build_master()
    master.save(OUT_DIR / "icon-1024.png")
    write_icns(master)
    print(f"wrote {OUT_DIR / 'icon-1024.png'} and {OUT_DIR / 'AppIcon.icns'}")


if __name__ == "__main__":
    main()
