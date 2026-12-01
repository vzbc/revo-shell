#!/usr/bin/env python3
"""Generate subdued Dark-style PNGs for icons without authored dark artwork.

Existing appearance-aware files in assets/icons/dark are never overwritten.
The source icon's shape, hue and alpha are preserved; a restrained luminance
reduction supplies the macOS Dark appearance fallback for remaining apps.
"""
import glob
import os
import sys

from PIL import Image, ImageEnhance


def main():
    if len(sys.argv) != 3:
        print("usage: generate_dark_icon_fallbacks.py <source-icons> <dark-icons>", file=sys.stderr)
        return 2

    source_dir, dark_dir = sys.argv[1:]
    os.makedirs(dark_dir, exist_ok=True)
    made = 0
    for src in glob.glob(os.path.join(source_dir, "*.png")):
        name = os.path.basename(src)
        dst = os.path.join(dark_dir, name)
        if os.path.exists(dst):
            continue
        try:
            with Image.open(src) as original:
                image = original.convert("RGBA")
            rgb = Image.new("RGB", image.size, (0, 0, 0))
            rgb.paste(image, mask=image.getchannel("A"))
            # Keep hue and shape, but soften brightness and saturation as the
            # native Dark icon appearance does for legacy, non-layered icons.
            rgb = ImageEnhance.Color(rgb).enhance(0.92)
            rgb = ImageEnhance.Brightness(rgb).enhance(0.78)
            rgb.putalpha(image.getchannel("A"))
            rgb.save(dst)
            made += 1
        except Exception as exc:
            print("skip %s: %s" % (name, exc), file=sys.stderr)
    print("generated %d dark fallbacks" % made, file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
