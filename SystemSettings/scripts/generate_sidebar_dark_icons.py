#!/usr/bin/env python3
"""Generate appearance-specific dark sidebar artwork from the light PNGs.

System Settings' asset catalog keeps color artwork in appearance-aware layers
(including a system-dark variant). Our Qt resource bundle uses PNGs instead,
so this script bakes a restrained dark appearance into each *_dk icon while
preserving transparent pixels and near-white symbol highlights.
"""

from pathlib import Path
from PIL import Image


ROOT = Path(__file__).resolve().parents[1] / "icons"
FACTOR = 0.88
WHITE_PRESERVE = 242


def main() -> None:
    count = 0
    for source in sorted(ROOT.glob("sb_*@[0-9]*.png")):
        if "_dk@" in source.name:
            continue
        target = source.with_name(source.name.replace("@", "_dk@", 1))
        image = Image.open(source).convert("RGBA")
        raw = image.tobytes()
        pixels = []
        for offset in range(0, len(raw), 4):
            red, green, blue, alpha = raw[offset:offset + 4]
            if alpha == 0 or min(red, green, blue) >= WHITE_PRESERVE:
                pixels.append((red, green, blue, alpha))
            else:
                pixels.append((round(red * FACTOR), round(green * FACTOR),
                               round(blue * FACTOR), alpha))
        image.putdata(pixels)
        image.save(target)
        count += 1
    print(f"generated {count} dark sidebar icon variants")


if __name__ == "__main__":
    main()
