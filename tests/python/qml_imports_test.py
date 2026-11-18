#!/usr/bin/env python3
"""A QML file that declares a Qt type imports the module that has it.

shell.qml imports Quickshell and the shell's own modules, and none of them
hands on Qt's types: a `Connections` added there without `import QtQml` was
"Connections is not a type" at load, and the whole shell did not start. The
offscreen tests never load shell.qml, and qmllint does not fail on it, so only
a nested start would have shown it. This fails on a .qml file that declares an
object of a QtQml or QtQuick type without importing QtQml or QtQuick (either
brings QtQml's types).

The same for the shell's shared controls: a file outside shell/components
that declares one of them (`DigitText {`) imports `qs.shell.components`. The
notch strip drew its time with DigitText without the import (round 19) - in a
Component only a Loader makes, so no offscreen test ever compiled it.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
# The types such a file is most likely to reach for: QtQml's own, and the
# QtQuick items every other file draws with.
QT_TYPES = ("Connections", "Timer", "QtObject", "Binding", "Instantiator", "Component",
            "Item", "Rectangle", "Text", "MouseArea", "Loader", "Repeater")
DECLARES = re.compile(r"^\s*(%s)\s*\{" % "|".join(QT_TYPES), re.M)
IMPORTS = re.compile(r"^\s*import\s+(QtQml|QtQuick)\b", re.M)
COMPONENTS = ROOT / "shell" / "components"
SHARED = sorted(path.stem for path in COMPONENTS.glob("*.qml") if path.stem[:1].isupper())
DECLARES_SHARED = re.compile(r"^\s*(?:component\s+\w+\s*:\s*)?(%s)\s*\{" % "|".join(SHARED), re.M)
# By module name, or by path - a test imports the folder with a string.
IMPORTS_SHARED = re.compile(r"^\s*import\s+(qs\.shell\.components\b|\"[./]*shell/components/?\")", re.M)


def files():
    yield from sorted(ROOT.glob("*.qml"))
    for folder in ("services", "shell", "theme", "tests/qml"):
        yield from sorted((ROOT / folder).rglob("*.qml"))


def main():
    failures = []
    checked = 0
    for path in files():
        text = path.read_text(encoding="utf-8")
        checked += 1
        found = DECLARES.search(text)
        if found and not IMPORTS.search(text):
            line = text.count("\n", 0, found.start(1)) + 1
            failures.append("%s:%d: `%s` without `import QtQml` or `import QtQuick` - it does not load"
                            % (path.relative_to(ROOT), line, found.group(1)))
        if path.parent == COMPONENTS:
            continue
        shared = [match for match in DECLARES_SHARED.finditer(text)
                  if not (path.parent / (match.group(1) + ".qml")).exists()]
        if shared and not IMPORTS_SHARED.search(text):
            line = text.count("\n", 0, shared[0].start(1)) + 1
            failures.append("%s:%d: `%s` without `import qs.shell.components` - it does not load"
                            % (path.relative_to(ROOT), line, shared[0].group(1)))
    if len(SHARED) < 20:
        failures.append("only %d shared controls found in shell/components" % len(SHARED))
    if checked < 100:
        failures.append("only %d QML files found - did the folders move?" % checked)
    for failure in failures:
        print("FAIL", failure)
    if failures:
        print("TESTS FAILED qml_imports_test")
        return 1
    print("TESTS PASSED qml_imports_test (%d files)" % checked)
    return 0


if __name__ == "__main__":
    sys.exit(main())
