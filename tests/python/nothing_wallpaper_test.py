#!/usr/bin/env python3
"""scripts/nothing-wallpaper.py: the Nothing profile's wallpaper, drawn.

The size asked for, black for the most part, a few red dots and nothing
else in red, the same file for the same size (no randomness), sizes outside
the limits refused, and a file that is readable by the session. Skips (77)
without Pillow, which the generator needs and the installers bring.
"""
import hashlib
import importlib.util
import pathlib
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
try:
    from PIL import Image
except ImportError:
    print("skipped: Pillow is not installed")
    sys.exit(77)

spec = importlib.util.spec_from_file_location("nothing_wallpaper", ROOT / "scripts" / "nothing-wallpaper.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


with tempfile.TemporaryDirectory() as temp:
    base = pathlib.Path(temp)
    first = module.write(str(base / "a" / "w.png"), 320, 180)
    second = module.write(str(base / "b.png"), 320, 180)
    digest = lambda path: hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()
    check(digest(first) == digest(second), "the same size draws the same file")
    check((pathlib.Path(first).stat().st_mode & 0o777) == 0o644, "readable by the session, like any wallpaper")
    with Image.open(first) as picture:
        check(picture.size == (320, 180), "the size asked for: %r" % (picture.size,))
        data = picture.convert("RGB").tobytes()
    pixels = [tuple(data[index:index + 3]) for index in range(0, len(data), 3)]
    black = sum(1 for pixel in pixels if max(pixel) < 12)
    check(black / len(pixels) > 0.6, "black for the most part: %.2f" % (black / len(pixels)))
    red = [pixel for pixel in pixels if pixel[0] > 120 and pixel[1] < 80 and pixel[2] < 80]
    check(0 < len(red) < len(pixels) * 0.01, "a few red dots, and only a few: %d" % len(red))
    check(all(max(pixel) - min(pixel) < 24 for pixel in pixels if pixel not in red and not (pixel[0] > pixel[1] + 24)),
          "everything else is grey")
    check(not list(base.glob("**/.nothing-*")), "no temporary file is left behind")

check(module.parse_size("3840x2160") == (3840, 2160), "a size is WxH")
check([module.parse_size(text) for text in ("10x10", "9000x100", "3840*2160", "", None)] == [None] * 5,
      "out of range or not WxH: refused")
check(module.main(["/nonexistent-dir/x.png", "--size", "1x1"]) == 2, "a refused size is exit 2, nothing written")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED nothing_wallpaper_test")
    sys.exit(1)
print("TESTS PASSED nothing_wallpaper_test")
