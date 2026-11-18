#!/usr/bin/env python3
"""A black wallpaper drawn as a dot matrix, for the Nothing look.

    nothing-wallpaper.py OUT.png [--size WxH]

Two large half rings and a band of dots in greys on black, the dots growing
and shrinking with their distance from each ring's centre line like a
halftone, and one short run of red - the look's danger colour, used once.
Drawn here from geometry alone (no picture is shipped, no randomness: the
same size gives the same file), at twice the size and scaled down so the dots
are round. Pillow is the only thing it needs; the file is written beside its
target and moved into place.
"""
import argparse
import math
import os
import re
import sys
import tempfile

BLACK = (0, 0, 0)
RED = (0xD7, 0x19, 0x21)
# Greys of the matrix, dark to light: the dots are a texture, not a picture.
# Dark enough that text over the desktop stays the brightest thing on it.
GREYS = [(0x16, 0x16, 0x16), (0x20, 0x20, 0x20), (0x2B, 0x2B, 0x2B), (0x36, 0x36, 0x36)]
# Dots per screen height; the pitch follows from it.
ROWS = 54
SUPERSAMPLE = 2
SIZE = re.compile(r"^([0-9]{2,5})x([0-9]{2,5})$")
LIMITS = (64, 7680)


def ring_weight(distance, radius, width):
    """How strongly a point at `distance` from a ring's centre belongs to a
    ring of `radius` and band `width`: 1 on its centre line, 0 outside."""
    offset = abs(distance - radius) / (width / 2)
    return max(0.0, 1.0 - offset * offset)


def dots(width, height):
    """Every dot as (x, y, radius, colour), in the picture's own pixels."""
    pitch = height / ROWS
    full = pitch * 0.38
    cols = int(width / pitch) + 2
    # Two half rings: a large one rising from the bottom left, a smaller one
    # hanging from the top right; a level band across the lower third.
    rings = [
        (width * 0.30, height * 1.02, height * 0.62, height * 0.16, 3),
        (width * 0.80, height * -0.05, height * 0.36, height * 0.10, 1),
    ]
    band_y, band_h = height * 0.70, height * 0.05
    out = []
    crown = []
    for row in range(ROWS + 1):
        y = (row + 0.5) * pitch
        for col in range(cols):
            x = (col + 0.5) * pitch
            weight, shade = 0.0, 0
            ring = -1
            for index, (cx, cy, radius, ring_w, level) in enumerate(rings):
                upper = cy > height and y <= cy or cy < 0 and y >= cy
                if not upper:
                    continue
                w = ring_weight(math.hypot(x - cx, y - cy), radius, ring_w)
                if w > weight:
                    weight, shade, ring = w, level, index
            band = max(0.0, 1.0 - abs(y - band_y) / band_h) * 0.55
            if band > weight and x > width * 0.52:
                weight, shade = band, 1
            if weight <= 0.08:
                continue
            # The large ring's centre line, left of its crown: where the red goes.
            if ring == 0 and weight > 0.9 and rings[0][0] - rings[0][2] * 0.45 < x < rings[0][0] - rings[0][2] * 0.1:
                crown.append((col, weight, len(out)))
            out.append((x, y, full * (0.35 + 0.65 * weight), GREYS[min(shade, len(GREYS) - 1)]))
    # The one red: five dots of the matrix itself, on the large ring's crown.
    # One dot a column - the one nearest the centre line - so they run
    # along the ring rather than across it.
    best = {}
    for col, weight, index in crown:
        if col not in best or weight > best[col][0]:
            best[col] = (weight, index)
    columns = sorted(best)
    for col in columns[len(columns) // 2 - 2:len(columns) // 2 + 3]:
        index = best[col][1]
        x, y, radius, _ = out[index]
        out[index] = (x, y, full * 0.9, RED)
    return out


def draw(width, height):
    from PIL import Image, ImageDraw  # imported here: --help needs no Pillow

    scale = SUPERSAMPLE
    image = Image.new("RGB", (width * scale, height * scale), BLACK)
    pen = ImageDraw.Draw(image)
    for x, y, radius, colour in dots(width, height):
        x, y, radius = x * scale, y * scale, radius * scale
        pen.ellipse((x - radius, y - radius, x + radius, y + radius), fill=colour)
    return image.resize((width, height), Image.LANCZOS)


def write(path, width, height):
    """Draws the wallpaper and moves it into place; returns the path."""
    target = os.path.abspath(path)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    picture = draw(width, height)
    handle, temporary = tempfile.mkstemp(dir=os.path.dirname(target), prefix=".nothing-", suffix=".png")
    try:
        with os.fdopen(handle, "wb") as stream:
            picture.save(stream, "PNG", optimize=True)
        os.chmod(temporary, 0o644)
        os.replace(temporary, target)
    except BaseException:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise
    return target


def parse_size(text):
    match = SIZE.match(text or "")
    if not match:
        return None
    width, height = int(match.group(1)), int(match.group(2))
    if not all(LIMITS[0] <= value <= LIMITS[1] for value in (width, height)):
        return None
    return width, height


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("out")
    parser.add_argument("--size", default="3840x2160")
    args = parser.parse_args(argv)
    size = parse_size(args.size)
    if size is None:
        print("a size is WxH, each from %d to %d" % LIMITS, file=sys.stderr)
        return 2
    try:
        print(write(args.out, *size))
    except ImportError:
        print("Pillow is not installed", file=sys.stderr)
        return 1
    except OSError as error:
        print("cannot write %s: %s" % (args.out, error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
