#!/usr/bin/env python3
"""Every link into Settings names a page there is, and a section its page has.

SettingsPanel.openPage lets an unknown page go without a word and lands on
whatever page was open last, and a section title the page does not have is
let go the same way (SettingsPanel.revealAsked) - so a page merged into
another, or a section renamed, broke its links silently: the weather page's
buttons opened Settings on the last page seen. This reads every
`PanelService.open("settings", { page, section })` (and `openOver`) and the
launcher's settings entries with their sections, and holds each against services/settings/SettingsNavLogic.js and the page files.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAGES_DIR = ROOT / "shell" / "settings" / "pages"

nav = (ROOT / "services" / "settings" / "SettingsNavLogic.js").read_text(encoding="utf-8")
pages_block = nav[nav.index("PAGES = ["):nav.index("CATEGORIES = [")]
page_ids = set(re.findall(r'^\s*\{ id: "(\w+)"', pages_block, re.M))
if len(page_ids) < 10:
    print("settings_links_test: the page list did not read (%d pages)" % len(page_ids))
    sys.exit(1)


def page_file(page_id):
    return PAGES_DIR / (page_id[0].upper() + page_id[1:] + "Page.qml")


def section_titles(page_id):
    """The SettingsSection titles of a page, and of the section files and the
    pages it places (`LoginSection {` beside the pages, `DefaultAppsPage {` in
    Installed), as SettingsPanel.findSection sees them."""
    files = [page_file(page_id)]
    for name in re.findall(r"^\s*([A-Z]\w*(?:Section|Page))\s*\{", files[0].read_text(encoding="utf-8"), re.M):
        part = PAGES_DIR / (name + ".qml")
        if part.exists() and part not in files:
            files.append(part)
    titles = set()
    for path in files:
        titles.update(re.findall(r'^\s*title: "([^"]+)"', path.read_text(encoding="utf-8"), re.M))
    return titles


LINK = re.compile(r'"settings",\s*\{\s*page:\s*"(\w+)"(?:\s*,\s*section:\s*"([^"]+)")?')
LAUNCHER = re.compile(r'\{ title: "[^"]+", keywords: "[^"]*", page: "(\w+)"(?:, section: "([^"]+)")?')

problems = []
for path in sorted(list((ROOT / "shell").rglob("*.qml")) + list((ROOT / "services").rglob("*.qml"))
                   + list((ROOT / "services").rglob("*.js")) + [ROOT / "shell.qml"]):
    text = path.read_text(encoding="utf-8")
    links = [(m.group(1), m.group(2)) for m in LINK.finditer(text)]
    if path.name == "LauncherService.qml":
        launcher = [(m.group(1), m.group(2)) for m in LAUNCHER.finditer(text)]
        # The pattern still reads them: the deep links name their sections.
        if not any(section for _, section in launcher):
            problems.append("%s: no launcher entry with a section read" % path.relative_to(ROOT))
        links += launcher
    for page, section in links:
        where = "%s: page %r" % (path.relative_to(ROOT), page)
        if page not in page_ids:
            problems.append(where + " is no settings page")
        elif section and section not in section_titles(page):
            problems.append(where + ": section %r is not a title on that page" % section)

if problems:
    for problem in problems:
        print(problem)
    print("TESTS FAILED settings_links_test (%d)" % len(problems))
    sys.exit(1)
print("TESTS PASSED settings_links_test")
