#!/usr/bin/env python3
"""Unit test for scripts/fastfetch-image.py with temporary files."""

import contextlib
import importlib.util
import io
import json
import pathlib
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("fastfetch_image", ROOT / "scripts" / "fastfetch-image.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


jsonc = """{
  // comment with "quotes", and a comma,
  "$schema": "https://example.invalid/a//b",
  "logo": { "type": "kitty-direct", "source": "/old/x.png", "width": 30, /* inline */ },
  "display": { "separator": "a,}\\\\" },
  "modules": ["title", "os",],
}
"""
parsed = json.loads(module.strip_jsonc(jsonc))
check(parsed["$schema"] == "https://example.invalid/a//b", "// inside strings kept")
check(parsed["display"]["separator"] == "a,}\\", "commas, braces and escaped backslashes inside strings kept")
check(parsed["modules"] == ["title", "os"], "trailing commas removed")

with tempfile.TemporaryDirectory() as directory:
    base = pathlib.Path(directory)
    config = base / "fastfetch.jsonc"
    config.write_text(jsonc, encoding="utf-8")
    png = base / "logo.png"
    png.write_bytes(b"\x89PNG\r\n\x1a\n" + bytes(16))
    webp = base / "logo.webp"
    webp.write_bytes(b"RIFF\x00\x00\x00\x00WEBPVP8 ")
    text = base / "notes.png"
    text.write_text("not an image", encoding="utf-8")

    check(module.get(config) == {"kind": "image", "source": "/old/x.png", "width": 30},
          "get reads the current logo")
    check(module.is_image(png) and module.is_image(webp) and not module.is_image(text), "PNG and WebP by their bytes, not by the name")
    missing = base / "new" / "fastfetch.jsonc"
    check(module.get(missing) == {"kind": "builtin", "source": "", "width": 0},
          "missing config has no logo")
    check(not missing.parent.exists(), "get writes nothing")
    named = base / "named.jsonc"
    named.write_text('{"logo": {"padding": {"left": 1}}, "display": {"separator": "  "}}', encoding="utf-8")
    check(module.get(named) == {"kind": "builtin", "source": "", "width": 0}, "no source is the system logo")

    # A text logo of one's own (the Saturn the buchhwin profile ships) is its
    # own kind: not an image to decode, not the system logo.
    saturn = base / "saturn.txt"
    saturn.write_text("  .-.\n ( o )\n  '-'\n", encoding="utf-8")
    text_logo = base / "text.jsonc"
    text_logo.write_text('{"logo": {"type": "file", "source": "%s", "color": {"1": "38;5;75"},'
                         ' "padding": {"right": 3}}}' % saturn, encoding="utf-8")
    check(module.get(text_logo) == {"kind": "text", "source": str(saturn), "width": 0}, "a file logo is a text logo")
    check(module.logo_kind({"type": "file", "source": "~/gone.txt"}) == "text", "a missing text file is still the text setting")
    check(module.logo_kind({"type": "data-raw", "source": "$1>_<"}) == "text", "inline text is a text logo")
    check(module.logo_kind({"source": str(saturn)}) == "text", "auto with a text file is a text logo")
    check(module.logo_kind({"source": str(png)}) == "image", "auto with an image is an image")
    check(module.logo_kind({"source": "/gone/logo.png"}) == "image", "auto with a deleted image is still the image setting")
    check(module.logo_kind({"source": "arch_small"}) == "builtin", "auto with a logo name is one of fastfetch's own")
    check(module.logo_kind({"type": "small", "source": "arch"}) == "builtin", "a named builtin logo is fastfetch's own")
    check(module.logo_kind({"type": "kitty-direct", "source": str(saturn)}) == "image", "an image type stays an image")
    check(module.logo_kind({"padding": {"right": 3}}) == "builtin", "no source is the system logo")
    with contextlib.redirect_stderr(io.StringIO()):
        check(module.main(["set", str(png)]) == 2 and module.main([]) == 2, "only get is a command")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED fastfetch_image_test")
    sys.exit(1)
print("TESTS PASSED fastfetch_image_test")
