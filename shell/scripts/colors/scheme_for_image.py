#!/usr/bin/env python3
"""Color scheme type for a wallpaper: neutral for dull images, tonal-spot for the rest."""
import sys
from math import sqrt
from statistics import fmean, pstdev

from PIL import Image

DULL_BELOW = 40


def colorfulness(path, max_dim=128):
    """Hasler and Süsstrunk's metric."""
    with Image.open(path) as image:
        image.draft("RGB", (max_dim * 2, max_dim * 2))      # JPEG: decodes it already reduced
        image = image.convert("RGB")
        image.thumbnail((max_dim, max_dim), Image.Resampling.BOX)
        raw = image.tobytes()
    red, green, blue = raw[0::3], raw[1::3], raw[2::3]
    rg = [abs(r - g) for r, g in zip(red, green, strict=True)]
    yb = [abs((r + g) / 2 - b) for r, g, b in zip(red, green, blue, strict=True)]
    return sqrt(pstdev(rg) ** 2 + pstdev(yb) ** 2) + 0.3 * sqrt(fmean(rg) ** 2 + fmean(yb) ** 2)


def main():
    scheme = "scheme-tonal-spot"
    try:
        if colorfulness(sys.argv[1]) < DULL_BELOW:
            scheme = "scheme-neutral"
    except (IndexError, OSError) as error:
        print(f"scheme_for_image: {error}", file=sys.stderr)
        print(scheme)
        sys.exit(1)
    print(scheme)


if __name__ == "__main__":
    main()
