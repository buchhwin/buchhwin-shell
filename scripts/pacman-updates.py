#!/usr/bin/env python3
"""Arch's update list in the shape of dnf5's, for scripts/updates-check.sh.

Settings > Updates parses `dnf5 check-upgrade --json` (services/updates/
UpdatesLogic.js). On Arch the same sections are filled from `checkupdates`
(pacman-contrib) and an AUR helper's `-Qua`, both "name old -> new" lines,
converted here, so the parser and the page stay one and the same on every
distribution:

    pacman-updates.py json CHECKUPDATES [AUR]
        {"upgrades": [{"name", "arch", "evr"}]}: the page shows names and
        versions only.

pacman lists no architecture per update, so every entry carries the
machine's (`uname -m`).
Exits 1 without output when a file cannot be read.
"""

import json
import platform
import re
import sys

# pacman's own rule for package names, so nothing else reaches the page.
NAME = re.compile(r"^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$")
LINE = re.compile(r"^(\S+)\s+(\S+)\s+->\s+(\S+)")


def updates(text):
    """"name old -> new" lines → [(name, old, new)]; anything else is skipped
    (warnings, the helper's chatter). A package held back with IgnorePkg is
    marked "[ignored]" and is not an update anyone is going to install, so it
    is left out too - a client pinned to a version that works, say."""
    result = []
    for line in str(text or "").splitlines():
        match = LINE.match(line.strip())
        if match and NAME.match(match.group(1)) and not line.rstrip().endswith("[ignored]"):
            result.append(match.groups())
    return result


def convert(pacman_text, aur_text="", arch=None):
    arch = arch or platform.machine() or "x86_64"
    upgrades, seen = [], set()
    for text in (pacman_text, aur_text):
        for name, _old, new in updates(text):
            if name in seen:
                continue
            seen.add(name)
            upgrades.append({"name": name, "arch": arch, "evr": new})
    return {"upgrades": upgrades}


def read(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        return handle.read()


def main(argv):
    try:
        if len(argv) in (3, 4) and argv[1] == "json":
            aur = read(argv[3]) if len(argv) == 4 else ""
            print(json.dumps(convert(read(argv[2]), aur)))
            return 0
    except OSError as error:
        print(error, file=sys.stderr)
        return 1
    print("usage: pacman-updates.py json CHECKUPDATES [AUR]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
