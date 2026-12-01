#!/usr/bin/env python3
"""Normalize a host app icon into the shell's style-aware icon cache."""
import hashlib
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageOps


def main():
    if len(sys.argv) != 4:
        print("usage: cache_external_icon.py <source> <app-id> <icon-dir>", file=sys.stderr)
        return 2
    source, app_id, icon_dir = sys.argv[1:]
    os.makedirs(icon_dir, exist_ok=True)
    key = hashlib.sha256((app_id + "\0" + os.path.realpath(source)).encode()).hexdigest()[:20]
    target = os.path.join(icon_dir, "runtime-" + key + ".png")

    with tempfile.TemporaryDirectory(prefix="qs-icon-") as temp_dir:
        input_path = source
        if source.lower().endswith(".svg"):
            input_path = os.path.join(temp_dir, "source.png")
            subprocess.run(["rsvg-convert", "-w", "512", "-h", "512", "-o", input_path, source], check=True)
        with Image.open(input_path) as opened:
            image = opened.convert("RGBA")
        image = ImageOps.contain(image, (256, 256), method=Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        canvas.alpha_composite(image, ((256 - image.width) // 2, (256 - image.height) // 2))
        canvas.save(target)
    print(target)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print("icon import failed: %s" % exc, file=sys.stderr)
        raise SystemExit(1)
