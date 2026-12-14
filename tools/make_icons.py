#!/usr/bin/env python3
"""
Draws the Arthiq icon and writes every Android launcher size.

Needs Pillow:  pip install pillow
Run from the project root:  python tools/make_icons.py

Writes:
  assets/icon/arthiq_icon.png               1024px, used in the About card
  android_patch/res/mipmap-*/ic_launcher.png            legacy launcher icons
  android_patch/res/mipmap-*/ic_launcher_foreground.png adaptive foreground
  android_patch/res/mipmap-anydpi-v26/ic_launcher.xml   adaptive icon
  android_patch/res/values/ic_launcher_background.xml   background colour
tools/setup_android.py copies android_patch/res into the Android project.
"""
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOGO = ROOT / "assets" / "brand" / "mark.png"
PAPER = (247, 242, 231)  # ivory, so the green and gold mark reads clearly
S = 1024


def mark(scale):
    """The Arthiq logo mark, centred on a transparent square of S*scale."""
    size = round(S * scale)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    m = Image.open(LOGO).convert("RGBA")
    box = round(size * 0.78)
    m.thumbnail((box, box), Image.LANCZOS)
    layer.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
    return layer


def background(size):
    return Image.new("RGB", (size, size), PAPER)


def save(img, path, px=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    if px:
        img = img.resize((px, px), Image.LANCZOS)
    img.save(path, optimize=True)


def main():
    if not LOGO.exists():
        raise SystemExit("Missing " + str(LOGO))

    # Full-bleed icon (About card, store listing).
    full = background(S).convert("RGBA")
    full.alpha_composite(mark(1.0))
    save(full, ROOT / "assets" / "icon" / "arthiq_icon.png")

    res = ROOT / "android_patch" / "res"
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    fore = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}

    # Legacy icon: rounded square so old launchers look right.
    rounded = full.copy()
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, S - 1, S - 1], radius=round(S * 0.22), fill=255)
    rounded.putalpha(m)
    for k, px in legacy.items():
        save(rounded, res / f"mipmap-{k}" / "ic_launcher.png", px)

    # Adaptive foreground: the mark sits inside the central 66% safe zone.
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    inner = mark(0.62)
    off = (S - inner.width) // 2
    canvas.alpha_composite(inner, (off, off))
    for k, px in fore.items():
        save(canvas, res / f"mipmap-{k}" / "ic_launcher_foreground.png", px)

    (res / "mipmap-anydpi-v26").mkdir(parents=True, exist_ok=True)
    (res / "mipmap-anydpi-v26" / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    (res / "values").mkdir(parents=True, exist_ok=True)
    (res / "values" / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#F7F2E7</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )
    print("Icons written.")


if __name__ == "__main__":
    main()
