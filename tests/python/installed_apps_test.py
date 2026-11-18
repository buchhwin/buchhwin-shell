#!/usr/bin/env python3
"""Unit test for scripts/installed-apps.py: a temporary XDG tree of desktop
files and stand-in pacman, flatpak and rpm on a PATH of their own. No real
package manager is asked, and the cache goes to a temporary directory."""

import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "installed-apps.py"
spec = importlib.util.spec_from_file_location("installed_apps", SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def desktop(directory, name, body):
    path = directory / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("[Desktop Entry]\nType=Application\n" + body, encoding="utf-8")


def program(directory, name):
    path = directory / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("#!/bin/sh\nexit 0\n")
    path.chmod(0o755)
    return path


# pacman's answers, by package: the -Qi block each one gets.
QI = {
    "firefox": "Version         : 128.0-1\nRequired By     : None\nInstalled Size  : 307.15 MiB\nPackager        : Someone <someone@example.org>\nInstall Reason  : Explicitly installed\nValidated By    : Signature",
    "kitty": "Version         : 0.50.0-1\nRequired By     : kitty-terminfo\nInstalled Size  : 81.33 MiB\nInstall Reason  : Explicitly installed\nValidated By    : Signature",
    "brave-bin": "Version         : 1:1.99.57-1\nRequired By     : None\nInstalled Size  : 480.84 MiB\nPackager        : Unknown Packager\nInstall Reason  : Explicitly installed\nValidated By    : None",
    "icaclient": "Version         : 26.04.10.1-1\nRequired By     : None\nInstalled Size  : 726.29 MiB\nInstall Reason  : Explicitly installed\nValidated By    : None",
    "python-eduvpn-client": "Version         : 4.7.2-1\nRequired By     : None\nInstalled Size  : 3.18 MiB\nInstall Reason  : Explicitly installed\nValidated By    : None",
    "pyapp": "Version         : 1.0-1\nRequired By     : one two three four\n                  five six seven\nInstalled Size  : 12.00 KiB\nInstall Reason  : Installed as a dependency\nValidated By    : Signature",
    "htop": "Version         : 3.4.1-1\nRequired By     : None\nInstalled Size  : 469.00 KiB\nInstall Reason  : Explicitly installed\nValidated By    : Signature",
    "base": "Version         : 3-2\nRequired By     : None\nInstalled Size  : 0.00 B\nInstall Reason  : Explicitly installed\nValidated By    : Signature",
}


def pacman_stub():
    blocks = "\n".join('%s) printf "%%s\\n" "Name            : %s" "%s" "" ;;' % (name, name, block.replace('"', '\\"').replace("\n", '" "'))
                       for name, block in QI.items())
    return r'''#!/bin/sh
printf 'pacman %s\n' "$*" >> "$CALLS"
mode=$1; shift
[ "$1" = "--" ] && shift
case $mode in
  -Qo)
    status=0
    for path in "$@"; do
      case $path in
        */firefox) echo "$path is owned by firefox 128.0-1" ;;
        */kitty) echo "$path is owned by kitty 0.50.0-1" ;;
        */brave) echo "$path is owned by brave-bin 1:1.99.57-1" ;;
        */storebrowse) echo "$path is owned by icaclient 26.04.10.1-1" ;;
        */eduvpn-gui) echo "$path is owned by python-eduvpn-client 4.7.2-1" ;;
        */pyapp.py) echo "$path is owned by pyapp 1.0-1" ;;
        *) echo "error: No package owns $path" >&2; status=1 ;;
      esac
    done
    exit $status ;;
  -Qi)
    for name in "$@"; do
      case $name in
''' + blocks + r'''
        *) echo "error: package '$name' was not found" >&2 ;;
      esac
    done ;;
  -Qm) printf '%s\n' "brave-bin 1:1.99.57-1" "icaclient 26.04.10.1-1" "python-eduvpn-client 4.7.2-1" ;;
  -Qqe) printf '%s\n' firefox kitty brave-bin htop base python-eduvpn-client ;;
  *) echo "unexpected pacman $mode" >&2; exit 1 ;;
esac
'''


FLATPAK_STUB = r'''#!/bin/sh
printf 'flatpak %s\n' "$*" >> "$CALLS"
case "$*" in
  "list --app --columns=application,name,version,installation,size")
    printf 'com.spotify.Client\tSpotify\t1.2.95\tsystem\t14.1 MB\n'
    printf 'org.user.App\tUser App\t2.0\tuser\t1.5 kB\n' ;;
  *) echo "unexpected flatpak $*" >&2; exit 1 ;;
esac
'''

RPM_STUB = r'''#!/bin/sh
printf 'rpm %s\n' "$*" >> "$CALLS"
[ "$1" = "-qf" ] || { echo "unexpected rpm $*" >&2; exit 1; }
shift; shift; shift
[ "$1" = "--" ] && shift
for path in "$@"; do
  case $path in
    */firefox) printf 'firefox\t128.0-1.fc44\t322080604\n' ;;
    */kitty) printf 'kitty\t0.50.0-1.fc44\t85280686\n' ;;
    */storebrowse) printf 'ICAClient\t26.04-1\t761507348\n' ;;
    *) echo "file $path is not owned by any package" ;;
  esac
done
'''


def stub(directory, name, text):
    path = directory / name
    path.write_text(text)
    path.chmod(0o755)


def listing(console=False, refresh=False):
    return module.listing(console, refresh)


def by_id(result):
    return {app["id"]: app for app in result["apps"]}


with tempfile.TemporaryDirectory(prefix="buchhwin-installed.") as temp:
    base = pathlib.Path(temp)
    bin_dir, data, system, exports, cache, home = (base / "bin", base / "data", base / "system",
                                                   base / "flatpak" / "exports" / "share", base / "cache", base / "home")
    for directory in (bin_dir, data / "applications", system / "applications", exports / "applications", cache, home):
        directory.mkdir(parents=True, exist_ok=True)
    calls = base / "calls.log"
    calls.write_text("")
    os.environ.update({"XDG_DATA_HOME": str(data), "XDG_DATA_DIRS": "%s:%s" % (system, exports),
                       "XDG_CACHE_HOME": str(cache), "HOME": str(home), "CALLS": str(calls),
                       "PATH": str(bin_dir)})
    stub(bin_dir, "pacman", pacman_stub())
    stub(bin_dir, "flatpak", FLATPAK_STUB)
    for name in ("firefox", "kitty", "brave", "storebrowse", "eduvpn-gui", "pyapp.py", "konsole-missing"):
        program(bin_dir, name)
    (bin_dir / "konsole-missing").unlink()
    appimage = program(home / "Applications", "Foo.AppImage")

    apps = system / "applications"
    desktop(apps, "firefox.desktop", "Name=Firefox\nExec=%s %%u\nIcon=firefox\n" % (bin_dir / "firefox"))
    desktop(apps, "kitty.desktop", "Name=kitty\nExec=kitty\nIcon=kitty\n")
    desktop(apps, "brave-browser.desktop", "Name=Brave\nExec=%s %%U\n" % (bin_dir / "brave"))
    desktop(apps, "eduvpn.desktop", "Name=eduVPN\nExec=env GDK_BACKEND=x11 eduvpn-gui\n")
    desktop(apps, "pyapp.desktop", "Name=Py App\nExec=python3 %s --flag\n" % (bin_dir / "pyapp.py"))
    desktop(apps, "module.desktop", "Name=Module\nExec=python3 -m something\n")
    desktop(apps, "shell.desktop", "Name=Shell wrapped\nExec=sh -c \"kitty --hold\"\n")
    desktop(apps, "hidden.desktop", "Name=Hidden\nNoDisplay=true\nExec=kitty\n")
    desktop(apps, "gone.desktop", "Name=Gone\nHidden=true\nExec=kitty\n")
    desktop(apps, "link.desktop", "Name=Link\nExec=kitty\n")
    (apps / "link.desktop").write_text("[Desktop Entry]\nType=Link\nName=Link\nURL=https://example.org\n")
    desktop(apps, "kde4/konsole.desktop", "Name=Konsole\nExec=konsole-missing\n")
    desktop(apps, "cups.desktop", "Name=Manage Printing\nExec=xdg-open http://localhost:631/\n")
    # The user's own: a web app the browser wrote, a Citrix store's
    # shortcut, an AppImage, a copy of kitty's entry, a user Flatpak.
    icon = data / "icons" / "hicolor" / "256x256" / "apps" / "brave-xyz-Default.png"
    icon.parent.mkdir(parents=True)
    icon.write_bytes(b"png")
    desktop(data / "applications", "brave-xyz-Default.desktop",
            "Name=Outlook (PWA)\nExec=%s --profile-directory=Default --app-id=xyz\nIcon=%s\n" % (bin_dir / "brave", icon))
    desktop(data / "applications", "Citrix Pooltest.desktop",
            "Name=Pooltest\nExec=%s -L \"XenApp 7.x.Pooltest \\\\$S82-215\" -f %%k https://example.org/store\n" % (bin_dir / "storebrowse"))
    desktop(data / "applications", "foo.desktop", "Name=Foo\nExec=%s %%F\n" % appimage)
    desktop(data / "applications", "kitty.desktop", "Name=kitty (mine)\nExec=kitty --single-instance\n")
    desktop(data / "applications", "org.user.App.desktop", "Name=User App\nExec=flatpak run --branch=stable org.user.App %U\n")
    desktop(exports / "applications", "com.spotify.Client.desktop",
            "Name=Spotify\nExec=/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=spotify --file-forwarding com.spotify.Client @@u %U @@\nX-Flatpak=com.spotify.Client\n")

    # ---- the list ------------------------------------------------------------
    result = listing()
    apps_by_id = by_id(result)
    check(result["tools"] == {"pacman": True, "rpm": False, "flatpak": True}, "the tools found: " + str(result["tools"]))
    check(result["cached"] is False, "the first run builds the list")
    check(sorted(apps_by_id) == sorted(["firefox", "kitty", "brave-browser", "eduvpn", "pyapp", "module", "shell", "kde4-konsole", "cups",
                                        "brave-xyz-Default", "Citrix Pooltest", "foo", "org.user.App", "com.spotify.Client"]),
          "every visible entry once, hidden and link entries left out: " + str(sorted(apps_by_id)))
    check([app["name"] for app in result["apps"]] == sorted((app["name"] for app in result["apps"]), key=str.casefold), "sorted by name, case aside")

    firefox = apps_by_id["firefox"]
    check(firefox["source"] == "pacman" and firefox["package"] == "firefox" and firefox["version"] == "128.0-1", "a repository package: " + str(firefox))
    check(firefox["size"] == int(round(307.15 * 1024 * 1024)) and firefox["requiredBy"] == [], "size in bytes, nothing needs it")
    check(firefox["exec"] == str(bin_dir / "firefox") and not firefox["web"] and not firefox["console"] and not firefox["shortcut"], "the program's path, flags off")
    kitty = apps_by_id["kitty"]
    check(kitty["source"] == "pacman" and kitty["requiredBy"] == ["kitty-terminfo"] and kitty["name"] == "kitty (mine)",
          "a bare program name is found on PATH; the user's copy of a packaged entry is no shortcut: " + str(kitty))
    brave = apps_by_id["brave-browser"]
    check(brave["source"] == "aur" and brave["package"] == "brave-bin" and brave["version"] == "1:1.99.57-1", "a foreign package is the AUR's: " + str(brave))
    check(apps_by_id["eduvpn"]["package"] == "python-eduvpn-client" and apps_by_id["eduvpn"]["source"] == "aur", "env VAR=x prog: the program after the wrapper")
    pyapp = apps_by_id["pyapp"]
    check(pyapp["package"] == "pyapp" and pyapp["requiredBy"] == ["one", "two", "three", "four", "five", "six", "seven"],
          "python3 FILE: the file's owner, Required By read over its continuation line: " + str(pyapp))
    check(pyapp["size"] == 12 * 1024, "KiB")
    check(apps_by_id["module"]["source"] == "other" and apps_by_id["module"]["exec"] == "", "python3 -m: no file, no owner")
    check(apps_by_id["shell"]["package"] == "kitty", "sh -c: the first word of the script")
    check(apps_by_id["kde4-konsole"]["source"] == "other" and apps_by_id["kde4-konsole"]["exec"] == "", "a subdirectory's id; a program not on PATH is nobody's")
    check(apps_by_id["cups"]["source"] == "other", "xdg-open is not on this PATH")
    web = apps_by_id["brave-xyz-Default"]
    check(web["source"] == "web" and web["web"] and web["package"] == "brave" and web["name"] == "Outlook (PWA)", "a browser with --app-id is a web app: " + str(web))
    citrix = apps_by_id["Citrix Pooltest"]
    check(citrix["source"] == "other" and citrix["shortcut"] and citrix["package"] == "icaclient" and citrix["version"] == "26.04.10.1-1",
          "the user's shortcut of a packaged program: other, with the package named: " + str(citrix))
    check(apps_by_id["foo"]["source"] == "other" and apps_by_id["foo"]["shortcut"] and apps_by_id["foo"]["package"] == "", "an AppImage")
    spotify = apps_by_id["com.spotify.Client"]
    check(spotify["source"] == "flatpak" and spotify["package"] == "com.spotify.Client" and spotify["installation"] == "system"
          and spotify["version"] == "1.2.95" and spotify["size"] == 14100000, "an exported Flatpak: " + str(spotify))
    user_app = apps_by_id["org.user.App"]
    check(user_app["source"] == "flatpak" and user_app["installation"] == "user" and user_app["size"] == 1500 and user_app["package"] == "org.user.App",
          "flatpak run in the user's directory: the ref after run: " + str(user_app))
    check(not any(app["console"] for app in result["apps"]), "no console programs unless asked")
    log = calls.read_text()
    check(log.count("pacman -Qo") == 1 and log.count("pacman -Qi") == 1 and log.count("pacman -Qm") == 1 and log.count("pacman -Qqe") == 1
          and log.count("flatpak list") == 1, "one question each: " + log)
    qo = next(line for line in log.splitlines() if line.startswith("pacman -Qo"))
    check(str(bin_dir / "kitty") in qo and str(bin_dir / "pyapp.py") in qo and str(appimage) in qo, "every program's path in the one -Qo")
    qi = next(line for line in log.splitlines() if line.startswith("pacman -Qi"))
    check(all(name in qi.split() for name in ("firefox", "kitty", "brave-bin", "icaclient", "htop", "base")), "the owners and the explicit packages in the one -Qi: " + qi)

    # ---- console programs ---------------------------------------------------------
    with_console = listing(console=True)
    console = {app["id"]: app for app in with_console["apps"] if app["console"]}
    check(with_console["cached"] is True, "the console list comes from the cache")
    check(sorted(console) == ["pkg:base", "pkg:htop"], "explicit packages without an entry, none that owns one: " + str(sorted(console)))
    htop = console["pkg:htop"]
    check(htop["name"] == "htop" and htop["package"] == "htop" and htop["source"] == "pacman" and htop["size"] == 469 * 1024 and htop["version"] == "3.4.1-1",
          "a console program's row: " + str(htop))
    check(len(with_console["apps"]) == len(result["apps"]) + 2, "the console programs come on top")

    # ---- the cache ----------------------------------------------------------------
    calls.write_text("")
    again = listing()
    check(again["cached"] is True and by_id(again).keys() == apps_by_id.keys(), "the second run answers from the cache")
    check(calls.read_text() == "", "and asks pacman nothing")
    forced = listing(refresh=True)
    check(forced["cached"] is False and "pacman -Qo" in calls.read_text(), "--refresh asks anew")
    calls.write_text("")
    desktop(data / "applications", "brave-new-Default.desktop", "Name=New web app\nExec=%s --app=https://example.org\n" % (bin_dir / "brave"))
    os.utime(data / "applications", (1, 1))
    changed = listing()
    check(changed["cached"] is False and "brave-new-Default" in by_id(changed), "an applications directory that changed is read again")
    check(by_id(changed)["brave-new-Default"]["source"] == "web", "--app=URL is a web app too")
    check((cache / "buchhwin-shell" / "installed-apps.json").is_file(), "the cache file is where Paths.cacheDir looks")
    stored = json.loads((cache / "buchhwin-shell" / "installed-apps.json").read_text())
    check(stored.get("version") == module.CACHE_VERSION and str(data / "applications") in stored.get("stamp", {}), "with its stamp")

    # ---- removing a web app -----------------------------------------------------
    answer = module.remove_web("brave-xyz-Default")
    check(answer == {"ok": True, "removed": "brave-xyz-Default"}, "a web app's entry is removed: " + str(answer))
    check(not (data / "applications" / "brave-xyz-Default.desktop").exists() and not icon.exists(), "the file and the browser's icon are gone")
    check(not (cache / "buchhwin-shell" / "installed-apps.json").exists(), "the cache is dropped with it")
    check("brave-xyz-Default" not in by_id(listing()), "and the list no longer has it")
    for bad in ("kitty", "firefox", "Citrix Pooltest", "foo", "../system/applications/firefox", "", "pkg:htop", "brave-xyz-Default"):
        try:
            module.remove_web(bad)
            check(False, "refused: " + bad)
        except ValueError:
            pass
    check((data / "applications" / "kitty.desktop").is_file() and (system / "applications" / "firefox.desktop").is_file()
          and (data / "applications" / "Citrix Pooltest.desktop").is_file(), "nothing else was touched")
    answer = module.remove_web("brave-new-Default.desktop")
    check(answer["ok"] is True, "the id may carry its suffix")

    # ---- the command line ---------------------------------------------------------
    env = dict(os.environ)
    done = subprocess.run([sys.executable, str(SCRIPT), "--json", "--console"], capture_output=True, text=True, env=env)
    check(done.returncode == 0 and "pkg:htop" in {app["id"] for app in json.loads(done.stdout)["apps"]}, "--json --console on the command line")
    done = subprocess.run([sys.executable, str(SCRIPT), "--remove-web", "firefox"], capture_output=True, text=True, env=env)
    check(done.returncode == 1 and json.loads(done.stdout)["error"], "a refused removal is an error line and exit 1: " + done.stdout)
    done = subprocess.run([sys.executable, str(SCRIPT), "--bogus"], capture_output=True, text=True, env=env)
    check(done.returncode == 2 and done.stdout == "", "unknown arguments: usage, exit 2")
    done = subprocess.run([sys.executable, str(SCRIPT), "--json", "--bogus"], capture_output=True, text=True, env=env)
    check(done.returncode == 2, "and an unknown flag after --json")

    # ---- an rpm system ------------------------------------------------------------
    rpm_bin = base / "rpmbin"
    rpm_bin.mkdir()
    for name in ("firefox", "kitty", "brave", "storebrowse", "eduvpn-gui", "pyapp.py"):
        program(rpm_bin, name)
    stub(rpm_bin, "rpm", RPM_STUB)
    stub(rpm_bin, "flatpak", FLATPAK_STUB)
    os.environ["PATH"] = str(rpm_bin)
    calls.write_text("")
    for name in ("firefox.desktop", "brave-browser.desktop"):
        desktop(apps, name, (apps / name).read_text().split("\n", 2)[2].replace(str(bin_dir), str(rpm_bin)))
    desktop(data / "applications", "Citrix Pooltest.desktop",
            "Name=Pooltest\nExec=%s -L store -f %%k https://example.org/store\n" % (rpm_bin / "storebrowse"))
    rpm_result = listing(refresh=True)
    rpm_apps = by_id(rpm_result)
    check(rpm_result["tools"] == {"pacman": False, "rpm": True, "flatpak": True}, "rpm without pacman: " + str(rpm_result["tools"]))
    check(rpm_apps["firefox"]["source"] == "rpm" and rpm_apps["firefox"]["package"] == "firefox" and rpm_apps["firefox"]["version"] == "128.0-1.fc44"
          and rpm_apps["firefox"]["size"] == 322080604, "an rpm's package, version and size: " + str(rpm_apps["firefox"]))
    check(rpm_apps["kitty"]["source"] == "rpm", "and the next in the same answer")
    check(rpm_apps["brave-browser"]["source"] == "other", "a path rpm does not own")
    check(rpm_apps["Citrix Pooltest"]["source"] == "other" and rpm_apps["Citrix Pooltest"]["package"] == "ICAClient", "a shortcut names its program's package here too")
    check(rpm_apps["com.spotify.Client"]["source"] == "flatpak", "Flatpaks as before")
    check(calls.read_text().count("rpm -qf") == 1 and "pacman" not in calls.read_text(), "one rpm -qf, no pacman: " + calls.read_text())
    check(not any(app["console"] for app in listing(console=True)["apps"]), "no console list without pacman")

    # ---- no package manager at all ----------------------------------------------
    bare = base / "barebin"
    bare.mkdir()
    program(bare, "kitty")
    os.environ["PATH"] = str(bare)
    bare_result = listing(refresh=True)
    check(bare_result["tools"] == {"pacman": False, "rpm": False, "flatpak": False}, "nothing found")
    check(all(app["source"] in ("other", "web", "flatpak") for app in bare_result["apps"]), "every program is other, a web app or a Flatpak")
    check(by_id(bare_result)["com.spotify.Client"]["installation"] == "system", "an exported Flatpak's installation from its place without flatpak")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED installed_apps_test")
    sys.exit(1)
print("TESTS PASSED installed_apps_test")
