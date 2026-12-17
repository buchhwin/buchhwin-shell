#!/usr/bin/env python3
"""Every lazy Settings section names its rows in `keywords`.

A section built only once it is first opened (CardSection.lazyBody) holds no
rows while folded, and a Settings search opens the sections whose words name
what was searched for (SettingsPanel.sectionNames). A word only a folded lazy
section's rows had - "conversions" on Launcher, "random" on Wallpaper's
Slideshow - found the page and opened its first section instead. So each
lazy section carries the words of its rows (SettingsSection.keywords), and
this holds them to the rows: every word of a literal label or title inside
the lazy body is in the section's title, hint or keywords, as the search
reads them (lowercase, a word anywhere in the text).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAGES = ROOT / "shell" / "settings" / "pages"

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def body_end(lines, start):
    """The index of the line that closes the block opened on lines[start]."""
    indent = len(lines[start]) - len(lines[start].lstrip())
    for index in range(start + 1, len(lines)):
        if lines[index].strip() == "}" and len(lines[index]) - len(lines[index].lstrip()) == indent:
            return index
    return len(lines)


sections = 0
for path in sorted(PAGES.glob("*.qml")):
    lines = path.read_text(encoding="utf-8").split("\n")
    for index, line in enumerate(lines):
        if not re.match(r"^\s*lazyBody: ColumnLayout \{", line):
            continue
        sections += 1
        start = index
        while start > 0 and not re.match(r"^\s*SettingsSection \{", lines[start]):
            start -= 1
        head = "\n".join(lines[start:index])
        title = re.search(r'^\s*title: "([^"]*)"', head, re.M)
        name = "%s: %s" % (path.name, title.group(1) if title else "line %d" % (index + 1))
        hint = re.search(r'^\s*hint: "([^"]*)"', head, re.M)
        keywords = re.search(r'^\s*keywords: "([^"]*)"', head, re.M)
        check(keywords is not None and keywords.group(1).strip(), name + ": a lazy section has keywords")
        known = " ".join(part.group(1) for part in (title, hint, keywords) if part).lower()
        body = "\n".join(lines[index + 1:body_end(lines, index)])
        # A title ending in "…" is a state on its way ("Loading …"), not a row.
        for text in re.findall(r'\b(?:label|title): "([^"]+)"', body):
            if text.endswith("\u2026"):
                continue
            for word in re.findall(r"[^\W\d_][\w'-]*", text.lower()):
                check(len(word) < 3 or word in known, "%s: its row %r is in its keywords (%r)" % (name, text, word))

check(sections >= 10, "the lazy sections are found: %d" % sections)
panel = (ROOT / "shell" / "settings" / "SettingsPanel.qml").read_text(encoding="utf-8")
names = re.search(r"function sectionNames\(section, words\) \{(.*?)\n    \}", panel, re.S)
check(names is not None and "section.keywords" in names.group(1), "SettingsPanel.sectionNames reads a section's keywords")

if failures:
    for failure in failures:
        print("FAIL " + failure)
    print("TESTS FAILED settings_keywords_test")
    sys.exit(1)
print("TESTS PASSED settings_keywords_test (%d lazy sections)" % sections)
