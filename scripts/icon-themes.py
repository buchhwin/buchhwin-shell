#!/usr/bin/env python3
"""The installed icon themes, as KDE's icon settings find them.

Prints a JSON list of {"value": folder, "label": name}, sorted by name: every
folder under the icon directories (XDG_DATA_HOME, ~/.icons, XDG_DATA_DIRS)
whose index.theme has an [Icon Theme] group with Directories - which leaves out
cursor-only themes - and is not Hidden. The first folder of a name wins, as
in the icon lookup. Read-only; the shell's Settings > Theme > Icons runs it
while the page is open.
"""
import configparser
import json
import os
import sys


def icon_dirs():
    home = os.path.expanduser("~")
    data_home = os.environ.get("XDG_DATA_HOME") or os.path.join(home, ".local/share")
    data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    dirs = [os.path.join(data_home, "icons"), os.path.join(home, ".icons")]
    dirs += [os.path.join(entry, "icons") for entry in data_dirs.split(":") if entry]
    return dirs


def read_theme(path):
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            parser.read_file(handle)
    except (OSError, configparser.Error):
        return None
    if not parser.has_section("Icon Theme"):
        return None
    group = parser["Icon Theme"]
    if group.get("Hidden", "false").strip().lower() == "true":
        return None
    if not group.get("Directories", "").strip():
        return None
    return group.get("Name", "").strip()


def themes(dirs):
    found = {}
    for base in dirs:
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for folder in names:
            if folder in found or folder.startswith("."):
                continue
            name = read_theme(os.path.join(base, folder, "index.theme"))
            if name is not None:
                found[folder] = name or folder
    return sorted(({"value": key, "label": label} for key, label in found.items()),
                  key=lambda entry: (entry["label"].lower(), entry["value"]))


def main():
    json.dump(themes(icon_dirs()), sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
