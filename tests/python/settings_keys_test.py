#!/usr/bin/env python3
"""Every setting the code names by a literal key is one SettingsService has.

SettingsService.value() answers a key missing from `defaults` with undefined
and no warning, so a key dropped from the defaults while one reader still
names it turns that binding quietly false or 0 (a switch that always reads
off), and every other test passes. This reads `defaults` out of
SettingsService.qml and every literal key the shell names: value(), set(),
reset() and defaultOf() calls, the keys of a setAll({ ... }) on one line, a
settings page's `path: "group.key"` and LayoutLogic's first-start settings.
Each must be a leaf of the defaults.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SERVICE = ROOT / "services" / "SettingsService.qml"


def strip_comments(text):
    """The text without // and /* */ comments; strings are kept as they are."""
    out = []
    index = 0
    quote = None
    while index < len(text):
        char = text[index]
        if quote:
            out.append(char)
            if char == "\\" and index + 1 < len(text):
                out.append(text[index + 1])
                index += 2
                continue
            if char == quote:
                quote = None
        elif char in "\"'":
            quote = char
            out.append(char)
        elif text.startswith("//", index):
            end = text.find("\n", index)
            index = len(text) if end < 0 else end
            continue
        elif text.startswith("/*", index):
            end = text.find("*/", index + 2)
            index = len(text) if end < 0 else end + 2
            continue
        else:
            out.append(char)
        index += 1
    return "".join(out)


def defaults():
    text = strip_comments(SERVICE.read_text(encoding="utf-8"))
    start = text.index("property var defaults: (") + len("property var defaults: (")
    depth = 0
    for index in range(start, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                body = text[start:index + 1]
                break
    # Trailing commas are JavaScript, not JSON.
    return json.loads(re.sub(r",(\s*[}\]])", r"\1", body))


def leaves(node, prefix=""):
    found = set()
    for key, value in node.items():
        path = prefix + key
        if isinstance(value, dict):
            found |= leaves(value, path + ".")
        else:
            found.add(path)
    return found


KEY = r'"([A-Za-z]\w*(?:\.\w+)+)"'
CALL = re.compile(r"SettingsService\.(?:value|set|reset|defaultOf)\(\s*" + KEY)
SET_ALL = re.compile(r"SettingsService\.setAll\(\{([^\n]*)\}\)")
OBJECT_KEY = re.compile(KEY + r"\s*:")
PATH = re.compile(r"(?:^|[\s{;])path:\s*" + KEY)


def named_keys():
    """(key, file:line) for every literal key the shell names."""
    files = [ROOT / "shell.qml"] + sorted((ROOT / "shell").rglob("*.qml")) \
        + sorted((ROOT / "services").rglob("*.qml")) + sorted((ROOT / "services").rglob("*.js"))
    for path in files:
        text = strip_comments(path.read_text(encoding="utf-8"))
        settings_page = "settings" in path.parts
        for number, line in enumerate(text.split("\n"), 1):
            where = "%s:%d" % (path.relative_to(ROOT), number)
            for match in CALL.finditer(line):
                yield match.group(1), where
            for match in SET_ALL.finditer(line):
                for key in OBJECT_KEY.finditer(match.group(1)):
                    yield key.group(1), where
            if settings_page:
                for match in PATH.finditer(line):
                    yield match.group(1), where
    logic = strip_comments((ROOT / "services" / "LayoutLogic.js").read_text(encoding="utf-8"))
    block = re.search(r"FIRST_START_SETTINGS\s*=\s*\{(.*?)\n\}", logic, re.S)
    if block:
        for key in OBJECT_KEY.finditer(block.group(1)):
            yield key.group(1), "services/LayoutLogic.js FIRST_START_SETTINGS"


def main():
    known = leaves(defaults())
    failures = []
    named = list(named_keys())
    if len(known) < 50:
        failures.append("the defaults are read (%d keys)" % len(known))
    if len(named) < 50:
        failures.append("the named keys are found (%d) - did a pattern go stale?" % len(named))
    for key, where in named:
        if key not in known:
            failures.append("%s names %s, which SettingsService.defaults does not have" % (where, key))
    if failures:
        for failure in failures:
            print("FAIL settings_keys:", failure)
        print("TESTS FAILED settings_keys_test (%d failed)" % len(failures))
        return 1
    print("TESTS PASSED settings_keys_test (%d keys named, %d defaults)" % (len(named), len(known)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
