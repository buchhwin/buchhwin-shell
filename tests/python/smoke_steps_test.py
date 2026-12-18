#!/usr/bin/env python3
"""What scripts/smoke-session.sh walks through exists, and its log filter.

The nested smoke test opens every surface that is built only when it opens -
the settings pages, the control center's pages, the popups, the panels - by
the names written in the script. A name that drifted from the shell (a page
renamed, a popup taken out) would make the session run fail on the test, not
on the shell, and only there; here it fails at once, statically.

The log filter: a nested shell never asks for the notification name, so the
two lines of a shell queueing for it are a defect in a nested run (the test
shell lost BUCHHWIN_NESTED) and are filtered only in the live session's run.
"""

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
smoke = (ROOT / "scripts" / "smoke-session.sh").read_text()
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def loop_names(variable):
    match = re.search(r"^\s*for %s in ([\w ]+); do$" % variable, smoke, re.M)
    return match.group(1).split() if match else []


# The settings pages, read from SettingsNavLogic.js with the script's own
# pattern; each has its page file (SettingsPanel loads pages/<Id>Page.qml).
nav = (ROOT / "services" / "settings" / "SettingsNavLogic.js").read_text()
check("'/^const PAGES/,/^]/s/^[[:space:]]*{ id: \"\\([A-Za-z]*\\)\"" in smoke,
      "the smoke test reads the page ids from PAGES alone, with the pattern this test checks")
# PAGES alone: the categories after it are entries with ids too, and no page
# file stands behind theirs.
pages_block = re.search(r"^const PAGES = \[\n(.*?)^\]", nav, re.M | re.S)
check(pages_block is not None, "SettingsNavLogic.js has its PAGES list")
pages = re.findall(r'^\s*\{ id: "([A-Za-z]*)"', pages_block.group(1) if pages_block else "", re.M)
check(len(pages) >= 10, f"the settings page ids are found in SettingsNavLogic.js ({len(pages)})")
for page in pages:
    file = ROOT / "shell" / "settings" / "pages" / (page[0].upper() + page[1:] + "Page.qml")
    check(file.is_file(), f"settings page {page} has {file.relative_to(ROOT)}")

control_center = (ROOT / "shell" / "controlcenter" / "ControlCenter.qml").read_text()
cc_pages = loop_names("page")
check(cc_pages, "the smoke test walks the control center's pages")
# And `controlCenter openPage` takes it: shell.qml answers false for an id not in
# IpcLogic's list (the keys of QuickLogic.PAGES) and opens nothing.
quick_logic = (ROOT / "services" / "quick" / "QuickLogic.js").read_text()
ipc_list = re.search(r"var PAGES = \{(.*?)\n\}", quick_logic, re.S)
ipc_pages = re.findall(r'^\s*"?(\w+)"?\s*:', ipc_list.group(1), re.M) if ipc_list else []
check(ipc_pages, "QuickLogic.js has its PAGES table")
for page in cc_pages:
    check(f'page === "{page}"' in control_center, f"the control center has a page {page}")
    check(page in ipc_pages, f"`controlCenter openPage {page}` is one the IPC takes")

shell = (ROOT / "shell.qml").read_text()
popup_list = re.search(r"function isPopup\(name: string\): bool \{\s*return \[(.*?)\]", shell, re.S)
known_popups = re.findall(r'"(\w+)"', popup_list.group(1)) if popup_list else []
popups = loop_names("popup")
check(popups, "the smoke test walks the popups")
for popup in popups:
    check(popup in known_popups, f"popup {popup} is one `popup open` knows")

panels = loop_names("panel")
check(panels, "the smoke test walks the panels")
for panel in panels:
    handler = re.search(r'target: "%s"(.*?)\n    \}' % re.escape(panel), shell, re.S)
    check(handler and "function open()" in handler.group(1) and "function close()" in handler.group(1),
          f"IPC target {panel} has open() and close()")

# The lazy panels the walk opens by their own IPC calls: each is one
# PanelService builds on demand (shell.qml names it by file).
panel_service = (ROOT / "services" / "PanelService.qml").read_text()
lazy_list = re.search(r"readonly property var lazyPanels: \[(.*?)\]", panel_service, re.S)
lazy_ids = re.findall(r'"(\w+)"', lazy_list.group(1)) if lazy_list else []
lazies = loop_names("lazy")
check(lazies, "the smoke test walks the lazy panels the panel loop leaves out")
for lazy in lazies:
    check(lazy in lazy_ids, f"{lazy} is one of PanelService.lazyPanels")
    check(re.search(r"^\s*%s\) ipc_call " % re.escape(lazy), smoke, re.M), f"the smoke test says how {lazy} opens")


def filtered(line, *args):
    """Whether the smoke test's known_warnings (as set up for ARGS) drop LINE."""
    block = re.search(r"^known_warnings=.*?^fi$", smoke, re.M | re.S)
    if not block:
        return None
    script = block.group(0) + '\nprintf "%s\\n" "$LINE" | grep -qE "$known_warnings"\n'
    result = subprocess.run(["bash", "-c", script, "smoke", *args], env={"LINE": line, "PATH": "/usr/bin:/bin"})
    return result.returncode == 0


register = "WARN: Could not register notification server: name taken, queueing"
again = "WARN: Registration will be attempted again"
check(filtered(register, "--nested") is False, "a nested run reports a shell asking for the notification name")
check(filtered(again, "--nested") is False, "a nested run reports the retry too")
check(filtered(register) is True, "the live session's run still filters another owner of the name")
check(filtered("WARN: QSettings::value: Empty key passed", "--nested") is True,
      "a nested run still filters the environment's own noise")

if failures:
    for failure in failures:
        print(f"FAIL smoke_steps: {failure}")
    print(f"TESTS FAILED smoke_steps ({len(failures)} failed)")
    sys.exit(1)
print(f"TESTS PASSED smoke_steps ({len(pages)} pages, {len(cc_pages)} control center pages, "
      f"{len(popups)} popups, {len(panels)} panels, {len(lazies)} lazy panels)")
