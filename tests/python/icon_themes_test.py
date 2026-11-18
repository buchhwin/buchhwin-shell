#!/usr/bin/env python3
"""scripts/icon-themes.py: which folders count as icon themes (round 20)."""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(ROOT, "scripts", "icon-themes.py")


def theme(base, folder, body):
    os.makedirs(os.path.join(base, folder), exist_ok=True)
    with open(os.path.join(base, folder, "index.theme"), "w", encoding="utf-8") as handle:
        handle.write(body)


def main():
    with tempfile.TemporaryDirectory() as scratch:
        home = os.path.join(scratch, "home")
        user = os.path.join(scratch, "data", "icons")
        system = os.path.join(scratch, "system", "icons")
        theme(user, "Zeta", "[Icon Theme]\nName=Zeta Icons\nDirectories=16x16/apps\n")
        theme(system, "Zeta", "[Icon Theme]\nName=System Zeta\nDirectories=16x16/apps\n")
        theme(system, "alpha", "[Icon Theme]\nName=Alpha\nDirectories=scalable/apps\n")
        theme(system, "cursors", "[Icon Theme]\nName=Cursors only\nInherits=alpha\n")
        theme(system, "hidden", "[Icon Theme]\nName=Hidden\nHidden=true\nDirectories=a\n")
        theme(system, "noname", "[Icon Theme]\nDirectories=a\n")
        theme(system, "broken", "not an ini file\n")
        os.makedirs(os.path.join(system, "empty"))
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=os.path.join(scratch, "data"),
                   XDG_DATA_DIRS=os.path.join(scratch, "system"))
        out = subprocess.run([sys.executable, "-I", SCRIPT], env=env, capture_output=True, text=True, check=True).stdout
    got = json.loads(out)
    want = [{"value": "alpha", "label": "Alpha"}, {"value": "noname", "label": "noname"},
            {"value": "Zeta", "label": "Zeta Icons"}]
    if got != want:
        print(f"FAIL icon_themes_test: expected {want}, got {got}")
        return 1
    print("TESTS PASSED icon_themes_test (user folder wins, cursor-only/hidden/broken left out, sorted by name)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
