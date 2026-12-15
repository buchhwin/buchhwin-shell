#!/usr/bin/env python3
"""Unit test for scripts/profile-export.py against a temporary HOME.

The export writes into the repository unless it is given --out, so every run
here names a temporary directory, and HOME / XDG_CONFIG_HOME point at fake
files: a weather place with coordinates, a wallpaper under the home directory,
the session's default apps and a fastfetch config with its logo. Coordinates in
these fixtures have at most three decimals side by side and two under a lat/lon
key, or the suite's private-data check (scripts/lib/checks.py private) would
trip over this file.
"""

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import re
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("profile_export", ROOT / "scripts" / "profile-export.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def run(*argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = module.main(list(argv))
    lines = out.getvalue().strip().splitlines()
    return status, json.loads(lines[-1]) if lines else {}


def js_list(name, source=None):
    """The strings of `var NAME = [...]` in services/profile/ProfileLogic.js (or `source`)."""
    text = (source or ROOT / "services" / "profile" / "ProfileLogic.js").read_text(encoding="utf-8")
    match = re.search(r"^var " + name + r" = \[(.*?)\]", text, re.S | re.M)
    return re.findall(r'"([^"]+)"', match.group(1)) if match else []


# ---- the shipped profiles carry no picture by file name -------------------------
# Both shipped ~/Pictures/Desktop/wallpaper_hyprland.webp, a file of the
# owner's old machine: every machine entering them got a dangling path.
for name in ("default", "buchhwin", "nothing"):
    shipped = json.loads((ROOT / "config" / "builtin-profiles" / name / "profile.json").read_text(encoding="utf-8"))
    shipped_settings = shipped.get("settings") or {}
    check((shipped_settings.get("wallpaper") or {}).get("path", "") == "",
          "the shipped %s profile names no wallpaper file" % name)
    check((shipped_settings.get("login") or {}).get("wallpaper", "") == "",
          "the shipped %s profile names no login picture" % name)
    check((shipped_settings.get("appearance") or {}).get("accentFromWallpaper") is False,
          "the shipped %s profile has its accent set, not taken from a wallpaper another machine lacks" % name)
    check((shipped_settings.get("launcher") or {}).get("searchUrl", "") == "",
          "the shipped %s profile has no search address of its own" % name)

# ---- the export leaves out at least what a profile never keeps -----------------
# ProfileLogic.GLOBAL_SETTINGS is the shell's list of settings that belong to
# the machine or the person; a shipped profile carrying one would set it on
# every machine that activates the profile.
global_settings = js_list("GLOBAL_SETTINGS")
check(len(global_settings) > 5, "ProfileLogic.GLOBAL_SETTINGS is found: %r" % global_settings)
for entry in global_settings:
    check(module.dropped(entry) and module.dropped(entry + ".leaf"),
          "the export drops %s (and what is under it), as ProfileLogic.GLOBAL_SETTINGS does" % entry)
check(not module.dropped("displayX") and not module.dropped("notch.dockDuplicates"), "a group is matched whole")
check(js_list("DESKTOP_KEYS", ROOT / "services" / "LayoutLogic.js") == list(module.DESKTOP),
      "the desktop's fields are LayoutLogic.DESKTOP_KEYS")
migrations = (ROOT / "config" / "migrations" / "Migrations.js").read_text(encoding="utf-8")
check(re.search(r"^var CURRENT_VERSION = (\d+)", migrations, re.M).group(1) == str(module.LAYOUT_VERSION),
      "the export reads the layout version the shell writes (Migrations.CURRENT_VERSION)")
logic = (ROOT / "services" / "LayoutLogic.js").read_text(encoding="utf-8")
check(re.search(r"^var BUILTIN_PROFILE_VERSION = (\d+)", logic, re.M).group(1) == str(module.PROFILE_VERSION),
      "and writes the profile.json version the shell reads (LayoutLogic.BUILTIN_PROFILE_VERSION)")

# The shipped profiles themselves: edited by hand as well as written by the
# export, and a global setting in one is set on every machine that uses it.
for shipped in sorted((ROOT / "config" / "builtin-profiles").glob("*/profile.json")):
    carried = [path for path in module.flatten(json.loads(shipped.read_text(encoding="utf-8")).get("settings") or {})
               if module.dropped(path)]
    check(carried == [], "%s carries no global setting: %r" % (shipped.parent.name, carried))
    dead = [path for path in module.flatten(json.loads(shipped.read_text(encoding="utf-8")).get("settings") or {})
            if module.removed(path)]
    check(dead == [], "%s carries no setting of a feature the shell no longer has: %r" % (shipped.parent.name, dead))

# ---- nor what the shell no longer has ------------------------------------------
# settings.json and layout.json's states keep a removed key until the shell
# next writes them; the export reads RemovedLogic.REMOVED itself.
removed_settings = js_list("REMOVED", ROOT / "services" / "settings" / "RemovedLogic.js")
check(len(removed_settings) > 20 and module.REMOVED == removed_settings,
      "the export's removed settings are RemovedLogic.REMOVED: %r" % module.REMOVED)
check(module.removed("audio.micKeyAll") and module.removed("terminal.opacity") and not module.removed("audioX"),
      "a removed group goes whole, a removed key by its path")


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2), encoding="utf-8")


with tempfile.TemporaryDirectory() as temp:
    base = pathlib.Path(temp)
    home = base / "home"
    config = home / ".config"
    shell = config / "buchhwin-shell"
    os.environ.update({"HOME": str(home), "XDG_CONFIG_HOME": str(config)})

    settings = {
        "configVersion": 1,
        "appearance": {"accent": "#50e2cb", "accentFromWallpaper": True, "blurStrength": 0.9, "gapsIn": 3,
                       "theme": "dark", "appsFollowTheme": True},
        "calendar": {"eventHint": True},
        "audio": {"micKeyAll": True},
        "weather": {"enabled": True, "locationName": "Exampletown", "lat": 12.34, "lon": 56.78, "unit": "celsius"},
        "wallpaper": {"path": str(home / "Pictures" / "w.webp"), "folder": str(home / "Pictures" / "Walls"),
                      "recentFolders": str(home / "Pictures")},
        "login": {"wallpaper": str(home / "Pictures" / "login.png"), "blur": True},
        "onboarding": {"completed": True},
        "colorPicker": {"history": "#112233,#445566"},
        "input": {"kbLayout": "de", "repeatRate": 30, "tapToClick": False, "touchpadScrollFactor": 1.5},
        "launcher": {"searchEngine": "custom", "searchUrl": "https://intranet.corp.invalid/search?q=%s",
                     "pinned": "org.kde.dolphin.desktop,firefox.desktop"},
        "autostart": {"apps": "Citrix_subscribed_XenApp 7.x.RDS-Example $S1-2", "system": False},
        "clipboard": {"history": False, "maxAgeHours": 24},
        "updates": {"checkHours": 6, "shellAuto": True},
        "drives": {"autoOpen": True},
        "terminal": {"alacrittyDaemon": False, "fontSize": 12, "opacity": 0.8},
        "display": {"x11Scale": 1.5},
        "notch": {"bodyHeight": 32},
        "power": {"lowBatteryLevel": 20, "ac": {"lidAction": "nothing"}},
        "lock": {"fingerprint": "on", "showStatus": True},
    }
    layout = {
        "configVersion": 5, "activeProfile": "default",
        "profiles": {"default": {"label": "Default", "quick": {"quick": []}, "dashboard": {"dashboard": []}}},
        "notch": {"collapsed": [], "expanded": []}, "lock": {"lock": []},
    }
    write_json(shell / "settings.json", settings)
    write_json(shell / "layout.json", layout)
    (config / "buchhwin-shell-xdg-terminals.list").write_text("# chosen in Settings\nAlacritty.desktop\n", encoding="utf-8")
    (config / "buchhwin-shell-mimeapps.list").write_text(
        "[Default Applications]\ninode/directory=org.kde.dolphin.desktop;\n", encoding="utf-8")
    (config / "fastfetch").mkdir(parents=True)
    (config / "fastfetch" / "saturn.txt").write_text("  ( o )\n", encoding="utf-8")
    (config / "fastfetch" / "config.jsonc").write_text(
        '{\n  // the planet\n  "logo": { "type": "file", "source": "~/.config/fastfetch/saturn.txt" },\n'
        '  "modules": ["os"]\n}\n', encoding="utf-8")

    # ---- a clean export --------------------------------------------------------
    out = base / "out"
    status, answer = run("--name", "test", "--out", str(out))
    check(status == 0 and answer.get("ok") is True, "a clean setup exports: %r" % answer)
    profile = json.loads((out / "profile.json").read_text(encoding="utf-8"))
    check(profile["id"] == "test" and profile["configVersion"] == 2, "under the name asked for, with a configVersion")
    weather = profile["settings"]["weather"]
    check("lat" not in weather and "lon" not in weather and "locationName" not in weather,
          "the place and its coordinates are dropped")
    check(weather.get("unit") == "celsius", "the rest of the weather group stays")
    check(profile["settings"]["wallpaper"]["folder"] == "~/Pictures/Walls", "a folder under the home directory is contracted to ~")
    check(profile["settings"]["wallpaper"]["path"] == "" and profile["settings"]["login"]["wallpaper"] == "",
          "a picture chosen by name is this machine's file and ships empty")
    check(profile["settings"]["login"]["blur"] is True, "the rest of the login group stays")
    check("recentFolders" not in profile["settings"]["wallpaper"], "recent folders are this machine's")
    check("onboarding" not in profile["settings"] and "colorPicker" not in profile["settings"],
          "onboarding and the colour history are dropped")
    check("configVersion" not in profile["settings"], "settings.json's own version is not a setting")
    check(profile["settings"]["appearance"].get("blurStrength") == 0.9 and profile["settings"]["appearance"].get("gapsIn") == 3,
          "the blur and the gaps are settings like the rest since the modes went")
    check(profile["settings"]["appearance"]["accent"] == "#50e2cb", "the accent is a setting")
    check(profile["settings"]["appearance"]["accentFromWallpaper"] is False,
          "as it is set: taken from the wallpaper, it would be another machine's first image's")
    check(profile["settings"]["input"] == {"repeatRate": 30},
          "the keyboard layout and the pointer are this machine's, the repeat rate is not")
    launcher = profile["settings"]["launcher"]
    check(launcher.get("searchUrl") == "" and "searchEngine" not in launcher,
          "a search address of the user's own ships empty, and its custom engine gives way to the default")
    check(launcher.get("pinned") == "org.kde.dolphin.desktop,firefox.desktop", "the launcher's pins are a profile's")
    check(not {"autostart", "clipboard", "updates", "drives"} & set(profile["settings"]),
          "what the login starts, the clipboard history, updates and drives are this machine's")
    check("terminal" not in profile["settings"],
          "how Alacritty runs is this machine's, and the terminal's look rows are gone from the shell")
    check("appsFollowTheme" not in profile["settings"]["appearance"] and "calendar" not in profile["settings"]
          and "audio" not in profile["settings"],
          "a setting of a feature the shell no longer has is not shipped, by its key or its whole group")
    check("display" not in profile["settings"], "the screens are this machine's")
    check("power" not in profile["settings"], "power - the lid, sleep, the battery - is this machine's")
    check(profile["settings"]["lock"] == {"showStatus": True}, "and so is the fingerprint reader, the rest of the lock screen is not")
    check("autoLocate" not in weather, "asking where this machine is goes with the place")
    check(profile["label"] == "Default", "the label is the profile's own")
    check("modes" not in profile and profile["quick"] == {"quick": []} and profile["dashboard"] == {"dashboard": []},
          "the desktop's fields at the top, as the profile has them")
    check("desktopMode" not in profile and "bar" not in profile, "no desktop mode and no bar (round 26)")
    check(not any(key in profile for key in ("widgets", "groups", "screens", "notchPresets"))
          and profile["notch"] == {"collapsed": []},
          "no desktop widgets, no notch presets and no arranged open notch (round 26)")
    check(profile["defaultApps"] == {"terminal": "Alacritty.desktop", "files": "org.kde.dolphin.desktop"},
          "the session's terminal and file manager")
    check(profile.get("fastfetch") == {"config": "fastfetch.jsonc", "logo": "saturn.txt"}, "fastfetch named")
    fastfetch = (out / "fastfetch.jsonc").read_text(encoding="utf-8")
    check('"source": "~/.config/buchhwin-shell/saturn.txt"' in fastfetch, "the logo points at the shell's copy")
    check("// the planet" in fastfetch, "comments in the fastfetch config survive")
    check((out / "saturn.txt").read_text(encoding="utf-8") == "  ( o )\n", "the logo is written beside it")
    check(str(home) not in (out / "profile.json").read_text(encoding="utf-8"), "the home directory appears nowhere")

    check("dock" not in profile and "dock" not in profile["settings"], "the dock off: no dock shipped, its settings stay defaults")

    # ---- a profile with the dock on ships it -------------------------------------
    docked_settings = dict(settings, dock={"enabled": True, "visibility": "hidden", "iconSize": 48, "screens": ["DP-1"]})
    docked_layout = dict(layout, dock={
        "left": [], "right": [],
        "center": [{"id": "dock-apps", "items": [{"type": "apps", "options": {}}]}],
        "pins": ["@files", "org.kde.dolphin.desktop", str(home / "bin" / "tool.desktop"),
                 "Citrix_subscribed_XenApp 7.x.RDS-Example $S1-2", 42]})
    write_json(shell / "settings.json", docked_settings)
    write_json(shell / "layout.json", docked_layout)
    docked_out = base / "docked"
    status, answer = run("--name", "docked", "--out", str(docked_out))
    check(status == 0, "a docked profile exports: %r" % answer)
    shipped = json.loads((docked_out / "profile.json").read_text(encoding="utf-8"))
    check(shipped["settings"].get("dock") == {"enabled": True, "visibility": "hidden", "iconSize": 48},
          "the dock's settings go with it, the screens it is on are this machine's")
    check(shipped.get("dock", {}).get("center") == docked_layout["dock"]["center"], "and its zones")
    check(shipped.get("dock", {}).get("pins") == ["@files", "org.kde.dolphin.desktop"],
          "its pins as tokens and desktop ids - no path, no Citrix id, nothing that is no name")
    check(str(home) not in (docked_out / "profile.json").read_text(encoding="utf-8"), "the home directory appears nowhere")
    write_json(shell / "settings.json", settings)
    write_json(shell / "layout.json", layout)

    # ---- --dry-run writes nothing ----------------------------------------------
    dry = base / "dry"
    status, answer = run("--out", str(dry), "--dry-run")
    check(status == 0 and answer.get("dryRun") is True and not dry.exists(), "a dry run writes nothing")

    # ---- an unexpected private value stops the export --------------------------
    def refused(field, value, label):
        changed = json.loads(json.dumps(settings))
        group, leaf = field.split(".")
        changed.setdefault(group, {})[leaf] = value
        write_json(shell / "settings.json", changed)
        target = base / ("refused-" + label)
        status, answer = run("--out", str(target))
        check(status == 1 and answer.get("ok") is False, label + ": the export refuses")
        check(not target.exists(), label + ": and writes nothing")
        return answer.get("error", "")

    # Fields the export keeps: one of a removed feature (terminal.symbol) is
    # not exported at all.
    error = refused("weather.unit", "someone@example.org", "email")
    check("e-mail" in error, "an e-mail address in a field is named: %r" % error)
    error = refused("launcher.pinned", "/home/someone/bin/tool.desktop", "home")
    check("/home/<user>" in error, "another user's /home path in a field is named: %r" % error)
    error = refused("weather.unit", "12.345, 67.890", "coordinate")
    check("coordinate" in error, "a coordinate pair in a field is named: %r" % error)
    # Put together from pieces, so this file passes the suite's own check.
    error = refused("launcher.pinned", "lat=12." + "345&lon=67." + "890", "coordinate-keys")
    check("coordinate" in error, "a coordinate under a lat/lon key is named: %r" % error)
    error = refused("launcher.pinned", str(home / "bin" / "x.desktop"), "own-home")
    check(str(home) in error or "/home" in error or "path under" in error,
          "a path under the home directory outside the known path fields is named: %r" % error)
    error = refused("launcher.pinned", "firefox.desktop,Citrix_subscribed_XenApp 7.x.RDS-Example $S1-2", "citrix")
    check("Citrix" in error, "a Citrix app's id, which names the employer's farm, is named: %r" % error)

    # ---- a profile that is not in use: its own state -----------------------------
    stored = {"settings": {"appearance": {"accent": "#0a0b0c", "panelColor": "#202020"},
                           "wallpaper": {"path": str(home / "Pictures" / "other.webp")}},
              "notch": {"collapsed": [{"id": "n1", "items": [{"type": "clock"}]}], "expanded": []},
              "lock": {"lock": [{"id": "l1", "items": [{"type": "clock"}]}]}}
    two = dict(layout, profiles=dict(layout["profiles"], studio={"label": "Studio", "state": stored},
                                     bare={"label": "Bare"}))
    write_json(shell / "layout.json", two)
    write_json(shell / "settings.json", settings)
    status, answer = run("--name", "studio", "--profile", "studio", "--out", str(base / "studio"))
    check(status == 0 and answer.get("ok") is True, "a profile not in use exports: %r" % answer)
    exported = json.loads((base / "studio" / "profile.json").read_text(encoding="utf-8"))
    check(exported["settings"]["appearance"] == {"accent": "#0a0b0c", "panelColor": "#202020"},
          "with the settings it keeps, not the ones in use")
    check(exported["settings"]["wallpaper"]["path"] == "", "its wallpaper's file name is left out there too")
    check(exported["notch"] == {"collapsed": stored["notch"]["collapsed"]} and exported["lock"] == stored["lock"],
          "its notch's strip and lock screen")
    check(exported["label"] == "Studio", "under its label")
    status, answer = run("--profile", "bare", "--out", str(base / "bare"))
    check(status == 1 and "no state" in answer.get("error", "") and not (base / "bare").exists(),
          "one that keeps no state yet is refused rather than given the settings in use: %r" % answer)

    # ---- a layout from before v5 ------------------------------------------------
    write_json(shell / "layout.json", dict(layout, configVersion=3, activeMode="work",
                                           profiles={"default": {"label": "Default", "modes": {"work": {}}}}))
    status, answer = run("--out", str(base / "old"))
    check(status == 1 and "before v5" in answer.get("error", "") and not (base / "old").exists(),
          "a layout with modes is refused until the shell has migrated it: %r" % answer)
    write_json(shell / "layout.json", dict(layout, configVersion=4,
                                           profiles={"default": {"label": "Default", "widgets": [], "desktopMode": "pills"}}))
    status, answer = run("--out", str(base / "four"))
    check(status == 1 and "before v5" in answer.get("error", "") and not (base / "four").exists(),
          "and so is one with a desktop mode: %r" % answer)

    # ---- nothing to export -----------------------------------------------------
    write_json(shell / "layout.json", dict(layout, activeProfile="gone", profiles={}))
    write_json(shell / "settings.json", settings)
    status, answer = run("--out", str(base / "none"))
    check(status == 1 and "no profile" in answer.get("error", ""), "a layout without the profile is an error, not an empty export")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED profile_export_test")
    sys.exit(1)
print("TESTS PASSED profile_export_test")
