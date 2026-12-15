#!/usr/bin/env python3
"""The KDE QML modules are imported in one file, the calendar's backend.

services/calendar/CalendarBackend.qml is loaded by its path when an events
view first wants it (CalendarService's `backend`). Every other QML file is
compiled at the start - a singleton of qs.services always, a panel as soon as
a file that names it is - and an `import org.kde...` there takes the whole
shell down on a system without that module: Fedora 44 without
plasma-workspace did not load the shell at all (round 24). And the backend is
named by its path, never as a type, which would compile it with the service.
The same goes for the two files the backend makes by their paths, one per
name of the PIM calendar module (kdepim-addons renamed it with 26.12).
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
BACKEND = ROOT / "services" / "calendar" / "CalendarBackend.qml"
KDE_IMPORT = re.compile(r"^\s*import\s+org\.kde\.", re.M)
# Made by their paths from the backend (Qt.createComponent), never named.
BY_PATH = [ROOT / "services" / "calendar" / name
           for name in ("PimCalendarsModel.qml", "PimCalendarsModelOld.qml")]
NAMED_AS_TYPE = re.compile(r"^\s*(CalendarBackend|PimCalendarsModel|PimCalendarsModelOld)\s*\{", re.M)


def files():
    yield from sorted(ROOT.glob("*.qml"))
    for folder in ("services", "shell", "theme"):
        yield from sorted((ROOT / folder).rglob("*.qml"))


def main():
    failures = []
    checked = 0
    for path in files():
        if path == BACKEND or path in BY_PATH:
            continue
        text = path.read_text(encoding="utf-8")
        checked += 1
        found = KDE_IMPORT.search(text)
        if found:
            line = text.count("\n", 0, found.start()) + 1
            failures.append("%s:%d: a KDE module imported outside the calendar's backend"
                            % (path.relative_to(ROOT), line))
        if NAMED_AS_TYPE.search(text):
            failures.append("%s: a calendar backend file named as a type, which compiles it at the start"
                            % path.relative_to(ROOT))
    backend = BACKEND.read_text(encoding="utf-8") if BACKEND.exists() else ""
    if not KDE_IMPORT.search(backend):
        failures.append("services/calendar/CalendarBackend.qml imports no KDE module - the test looks at the wrong file")
    service = (ROOT / "services" / "CalendarService.qml").read_text(encoding="utf-8")
    if '"calendar/CalendarBackend.qml"' not in service:
        failures.append("CalendarService.qml no longer loads calendar/CalendarBackend.qml by its path")
    if checked < 100:
        failures.append("only %d QML files found" % checked)
    for failure in failures:
        print("FAIL kde_imports:", failure)
    if failures:
        sys.exit(1)
    print("TESTS PASSED kde_imports (%d files)" % checked)


if __name__ == "__main__":
    main()
