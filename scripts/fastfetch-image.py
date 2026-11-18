#!/usr/bin/env python3
"""Read the logo of the session's Fastfetch configuration (the lock screen's avatar).

  fastfetch-image.py get          print {"kind": "builtin"|"image"|"text", "source": …, "width": …}

A text logo of one's own (fastfetch's "file" type, like the Saturn the
buchhwin profile ships) is a third kind: neither the distribution's logo nor
an image.

The configuration is ${XDG_CONFIG_HOME:-~/.config}/buchhwin-shell/fastfetch.jsonc
(JSON with comments); it is only read.
"""

import json
import os
import pathlib
import sys

SIGNATURES = (b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff", b"BM")
# fastfetch's logo types by what they draw. "auto" (or no type) decides by the
# source, and so does `logo_kind` below.
IMAGE_TYPES = ("kitty", "kitty-direct", "kitty-icat", "sixel", "iterm", "chafa", "raw")
TEXT_TYPES = ("file", "file-raw", "data", "data-raw")
NAMED_TYPES = ("builtin", "small", "none")
IMAGE_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif")


def config_path():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return pathlib.Path(base) / "buchhwin-shell" / "fastfetch.jsonc"


def strip_jsonc(text):
    """Remove // and /* */ comments and trailing commas outside strings."""
    out = []
    pending_comma = False
    i = 0
    while i < len(text):
        char = text[i]
        if char == '"':
            end = i + 1
            while end < len(text) and text[end] != '"':
                end += 2 if text[end] == "\\" else 1
            if pending_comma:
                out.append(",")
                pending_comma = False
            out.append(text[i:end + 1])
            i = end + 1
            continue
        if text.startswith("//", i):
            end = text.find("\n", i)
            i = len(text) if end < 0 else end
            continue
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            i = len(text) if end < 0 else end + 2
            continue
        if char == ",":
            if pending_comma:
                out.append(",")
            pending_comma = True
        elif char.isspace():
            out.append(char)
        else:
            if pending_comma and char not in "}]":
                out.append(",")
            pending_comma = False
            out.append(char)
        i += 1
    if pending_comma:
        out.append(",")
    return "".join(out)


def load(path):
    if not path.exists():
        return {}
    data = json.loads(strip_jsonc(path.read_text(encoding="utf-8")))
    if not isinstance(data, dict):
        raise ValueError("configuration is not an object")
    return data


def is_image(path):
    try:
        with open(path, "rb") as handle:
            head = handle.read(12)
    except OSError:
        return False
    if head.startswith(b"RIFF") and head[8:12] == b"WEBP":
        return True
    return any(head.startswith(signature) for signature in SIGNATURES)


def logo_kind(logo):
    """"builtin", "image" or "text": what the logo object draws.

    A text logo used to count as an image because it has a source, and the
    settings page then tried to decode saturn.txt as a picture and called it
    "Image" - with "System logo" one click away from dropping it unasked.
    """
    source = logo.get("source", "")
    source = source if isinstance(source, str) else ""
    kind = logo.get("type")
    kind = kind.lower() if isinstance(kind, str) and kind else "auto"
    if not source or kind in NAMED_TYPES:
        return "builtin"
    if kind in TEXT_TYPES:
        return "text"
    if kind in IMAGE_TYPES:
        return "image"
    # "auto": a file is drawn as what it is, a path that is gone by its name
    # (a chosen image that was deleted is still the image setting), and a bare
    # word is the name of one of fastfetch's own logos.
    file = os.path.expanduser(source)
    if os.path.isfile(file):
        return "image" if is_image(file) else "text"
    if source.lower().endswith(IMAGE_SUFFIXES):
        return "image"
    return "text" if "/" in source else "builtin"


def get(path):
    logo = load(path).get("logo")
    logo = logo if isinstance(logo, dict) else {}
    source = logo.get("source", "")
    source = source if isinstance(source, str) else ""
    width = logo.get("width")
    # Which state the configuration is in. Without this the caller could only
    # guess from an empty source, and "no source", "an image that was deleted"
    # and "a text logo" are not the same thing to a settings page.
    kind = logo_kind(logo)
    return {"kind": kind,
            "source": source if kind != "builtin" else "",
            "width": width if isinstance(width, int) else 0}


def main(argv):
    try:
        if argv == ["get"]:
            result = get(config_path())
        else:
            print(__doc__, file=sys.stderr)
            return 2
    except (OSError, ValueError) as error:
        print(json.dumps({"error": str(error)}))
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
