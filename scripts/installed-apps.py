#!/usr/bin/env python3
"""The installed programs, for Settings > Installed (services/InstalledService.qml).

  installed-apps.py --json [--console] [--refresh]   the list, as JSON
  installed-apps.py --remove-web ID                  delete a web app's desktop file

Every visible desktop entry (Type=Application, neither NoDisplay nor Hidden)
is a program, and the list says where each one came from: "pacman" or "aur"
(a package of the repositories or a foreign one, `pacman -Qm`), "rpm" on
Fedora and openSUSE, "flatpak" (an exports directory or `flatpak run`),
"web" (a browser started with --app=… or --app-id=…, as Brave and Chrome
write their web apps) or "other" (an AppImage, a program in /opt that no
package owns, a shortcut of the user's own). With --console the explicitly
installed packages that have no desktop entry come along too (`console:
true`): htop, a compiler, a font. The page's "Uninstall" needs the package
or the Flatpak id, so each row carries it, with the version, the installed
size in bytes and what else needs the package (pacman's "Required By").

One `pacman -Qo` over every program's path, one `pacman -Qi` over the owning
packages, one `pacman -Qm`, one `flatpak list`: never one process per entry.
The result is kept in ${XDG_CACHE_HOME:-~/.cache}/buchhwin-shell/
installed-apps.json with the modification times of pacman's database, the
Flatpak app directories and every applications directory, and comes from
there while none of them changed (--refresh asks anew). Nothing here runs
with sudo, and nothing here installs or removes a package: that is the
terminal's, through Settings.

--remove-web deletes the desktop file of a web app - a file in the user's
own applications directory whose command runs a browser with --app - and
the icon the browser put beside it. The site stays in the browser; only the
launcher entry goes. Any other file is refused.
"""

import importlib.util
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

# default-apps.py knows the XDG data directories and how a desktop id is made
# from a file's place in one; the same walk gives the same ids as the shell.
_spec = importlib.util.spec_from_file_location("default_apps", pathlib.Path(__file__).with_name("default-apps.py"))
default_apps = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(default_apps)

CACHE_VERSION = 1
CACHE_NAME = "installed-apps.json"

# Names pacman and Flatpak allow, so nothing else reaches a command line.
PACKAGE_NAME = re.compile(r"^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$")
FLATPAK_ID = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]*$")

# Chromium's family, as services/launcher/LaunchLogic.js knows it: a web app
# is one of these started with --app=URL or --app-id=ID.
BROWSER_PROGRAMS = {"brave", "brave-browser", "brave-browser-stable", "google-chrome", "google-chrome-stable",
                    "chromium", "chromium-browser"}
WEB_FLAGS = ("--app=", "--app-id=")
# Firefox's web apps (the firefoxpwa extension) run through its own helper.
WEB_PROGRAMS = {"firefoxpwa"}

# Wrappers whose first argument is the program: the program after them is
# the one a package owns.
ENV_PROGRAMS = {"env"}
SHELL_PROGRAMS = {"sh", "bash", "zsh", "dash"}
INTERPRETERS = {"python", "python2", "python3", "perl", "ruby", "node", "lua", "wine"}

FIELD_CODE = re.compile(r"%[a-zA-Z%]")


def cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return pathlib.Path(base) / "buchhwin-shell"


def cache_path():
    return cache_dir() / CACHE_NAME


def flatpak_app_dirs():
    return [pathlib.Path("/var/lib/flatpak/app"), default_apps.data_home() / "flatpak" / "app"]


def stamp():
    """What the list depends on, by modification time. A package installed
    or removed changes pacman's local database (a directory per package),
    a Flatpak its installation's app directory, and a web app written by
    the browser its applications directory."""
    watched = [pathlib.Path("/var/lib/pacman/local"), pathlib.Path("/var/lib/rpm"), pathlib.Path("/usr/lib/sysimage/rpm")]
    watched += flatpak_app_dirs()
    watched += [base / "applications" for base in default_apps.data_dirs()]
    times = {}
    for path in watched:
        try:
            times[str(path)] = os.stat(path).st_mtime_ns
        except OSError:
            continue
    return times


# ---- desktop entries -----------------------------------------------------------

def read_entry(path):
    """The [Desktop Entry] group's keys the list needs, or None for a file
    that is not a visible application."""
    entry = {}
    in_group = False
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        return None
    for line in lines:
        text = line.strip()
        if text.startswith("[") and text.endswith("]"):
            in_group = text == "[Desktop Entry]"
        elif in_group and "=" in text and not text.startswith("#"):
            key, value = text.split("=", 1)
            entry.setdefault(key.strip(), value.strip())
    if not entry or entry.get("Type", "Application") != "Application":
        return None
    if entry.get("Hidden", "false") == "true" or entry.get("NoDisplay", "false") == "true":
        return None
    return {
        "name": entry.get("Name", ""),
        "icon": entry.get("Icon", ""),
        "exec": entry.get("Exec", ""),
        "flatpak": entry.get("X-Flatpak", ""),
    }


def entries():
    """Desktop id → (entry, path, user-made): every visible entry, earlier
    data directories winning as in the XDG spec. An entry hidden in an
    earlier directory hides the copies below it too. `user-made` says the
    file is in the user's own directory with no copy of the id anywhere
    else: a shortcut the user (or a browser) wrote, not a package's."""
    found = {}
    seen = set()
    home = default_apps.data_home() / "applications"
    for base in default_apps.data_dirs():
        root = base / "applications"
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*.desktop")):
            if not path.is_file():
                continue
            desktop_id = str(path.relative_to(root)).replace(os.sep, "-")[:-len(".desktop")]
            if desktop_id in seen:
                if desktop_id in found and found[desktop_id][2]:
                    found[desktop_id] = (found[desktop_id][0], found[desktop_id][1], False)
                continue
            seen.add(desktop_id)
            entry = read_entry(path)
            if entry:
                found[desktop_id] = (entry, path, root == home)
    return found


def argv_of(exec_line):
    """The command line of an Exec= value without its field codes (%u, %F,
    %k …); [] for one that cannot be read."""
    text = FIELD_CODE.sub(lambda match: "%" if match.group(0) == "%%" else "", exec_line)
    try:
        return [word for word in shlex.split(text) if word]
    except ValueError:
        return []


def program_of(argv):
    """The program a command line runs, past the wrappers: `env VAR=x prog`,
    `sh -c "prog …"`, `python3 /path/script.py`."""
    words = list(argv)
    for _ in range(4):
        if not words:
            return ""
        name = os.path.basename(words[0])
        if name in ENV_PROGRAMS:
            rest = words[1:]
            while rest and ("=" in rest[0] or rest[0].startswith("-")):
                if rest[0] in ("-u", "--unset", "-C", "--chdir", "-S", "--split-string") and len(rest) > 1:
                    rest = rest[2:]
                else:
                    rest = rest[1:]
            words = rest
        elif name in SHELL_PROGRAMS and "-c" in words[1:]:
            script = words[words.index("-c") + 1:]
            words = argv_of(script[0]) if script else []
        elif name in INTERPRETERS:
            files = [word for word in words[1:] if not word.startswith("-")]
            # The interpreter itself when it runs no file (`python3 -m x`):
            # the file is what a package owns, the interpreter is python's.
            words = files[:1] if files else []
        else:
            return words[0]
    return words[0] if words else ""


def resolve(program):
    """The program's path on disk: as written when absolute, else on PATH."""
    if not program:
        return ""
    if os.path.isabs(program):
        return program if os.path.exists(program) else ""
    if "/" in program:
        return ""
    return shutil.which(program) or ""


def web_app(argv):
    """Whether a command line starts a browser's web app."""
    if not argv:
        return False
    name = os.path.basename(argv[0])
    if name in WEB_PROGRAMS:
        return True
    return any(word.startswith(WEB_FLAGS) for word in argv[1:])


def flatpak_id(entry, argv, desktop_id):
    """The Flatpak an entry runs: its X-Flatpak key, the ref after `flatpak
    run`, or the id of an entry exported by Flatpak."""
    if entry.get("flatpak") and FLATPAK_ID.match(entry["flatpak"]):
        return entry["flatpak"]
    if argv and os.path.basename(argv[0]) == "flatpak" and "run" in argv[1:]:
        for word in argv[argv.index("run") + 1:]:
            if not word.startswith("-") and FLATPAK_ID.match(word):
                return word.split("/")[0]
    return desktop_id if FLATPAK_ID.match(desktop_id) else ""


def in_flatpak_exports(path):
    return "/flatpak/exports/" in str(path)


# ---- the package managers ------------------------------------------------------

def run(command, env=None):
    """stdout of a command that may fail (pacman -Qo exits 1 when one path
    has no owner and still answers for the rest); "" when it is not there."""
    environment = dict(os.environ)
    environment["LC_ALL"] = "C"
    if env:
        environment.update(env)
    try:
        done = subprocess.run(command, capture_output=True, text=True, env=environment, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return done.stdout


def pacman_owners(paths):
    """path → package for the paths a package owns (`pacman -Qo` lines:
    "PATH is owned by NAME VERSION")."""
    owners = {}
    if not paths:
        return owners
    for line in run(["pacman", "-Qo", "--"] + paths).splitlines():
        match = re.match(r"^(.*) is owned by (\S+) (\S+)$", line.strip())
        if match and PACKAGE_NAME.match(match.group(2)):
            owners[match.group(1)] = match.group(2)
    return owners


def pacman_info(names):
    """name → {version, size, requiredBy, explicit} from one `pacman -Qi`."""
    info = {}
    if not names:
        return info
    for block in re.split(r"\n\s*\n", run(["pacman", "-Qi", "--"] + sorted(names))):
        fields = {}
        for line in block.splitlines():
            key, colon, value = line.partition(":")
            # A field starts at the line's start; indented lines continue
            # the one before (a long "Required By").
            if colon and key.strip() and not line[:1].isspace():
                fields[key.strip()] = value.strip()
            elif fields and line[:1].isspace() and line.strip():
                last = list(fields)[-1]
                fields[last] = (fields[last] + " " + line.strip()).strip()
        name = fields.get("Name", "")
        if not PACKAGE_NAME.match(name):
            continue
        required = fields.get("Required By", "None")
        info[name] = {
            "version": fields.get("Version", ""),
            "size": size_bytes(fields.get("Installed Size", "")),
            "requiredBy": [] if required == "None" else [word for word in required.split() if PACKAGE_NAME.match(word)],
            "explicit": fields.get("Install Reason", "").startswith("Explicitly"),
        }
    return info


def pacman_foreign():
    """The packages of no repository (`pacman -Qm`): the AUR's, and local builds."""
    names = set()
    for line in run(["pacman", "-Qm"]).splitlines():
        name = line.split()[0] if line.split() else ""
        if PACKAGE_NAME.match(name):
            names.add(name)
    return names


def pacman_explicit():
    """What was installed by name (`pacman -Qqe`), for the console list."""
    return [name for name in run(["pacman", "-Qqe"]).split() if PACKAGE_NAME.match(name)]


UNITS = {"B": 1, "KIB": 1024, "MIB": 1024 ** 2, "GIB": 1024 ** 3, "TIB": 1024 ** 4,
         "BYTES": 1, "KB": 1000, "MB": 1000 ** 2, "GB": 1000 ** 3, "TB": 1000 ** 4}


def size_bytes(text):
    """"480.84 MiB" (pacman, binary) or "263.4 MB" (flatpak, decimal) → bytes."""
    match = re.match(r"^\s*([\d.,]+)\s*([A-Za-z]+)\s*$", str(text or ""))
    if not match:
        return 0
    try:
        number = float(match.group(1).replace(",", "."))
    except ValueError:
        return 0
    return int(round(number * UNITS.get(match.group(2).upper(), 0)))


def rpm_owners(paths):
    """path → (package, version, size) from one `rpm -qf`. rpm answers in
    order, a record per owned path and "file … is not owned by any package"
    for the rest; when the lines and the paths do not match up (a path owned
    by two packages), nothing is claimed."""
    owners = {}
    if not paths:
        return owners
    lines = [line for line in run(["rpm", "-qf", "--qf", "%{NAME}\t%{VERSION}-%{RELEASE}\t%{SIZE}\n", "--"] + paths).splitlines()
             if line.strip()]
    if len(lines) != len(paths):
        return owners
    for path, line in zip(paths, lines):
        parts = line.split("\t")
        if len(parts) == 3 and PACKAGE_NAME.match(parts[0]):
            try:
                size = int(parts[2])
            except ValueError:
                size = 0
            owners[path] = (parts[0], parts[1], size)
    return owners


def flatpak_apps():
    """app id → {name, version, installation, size} from one `flatpak list`."""
    apps = {}
    for line in run(["flatpak", "list", "--app", "--columns=application,name,version,installation,size"]).splitlines():
        parts = line.rstrip("\n").split("\t")
        if len(parts) < 4 or not FLATPAK_ID.match(parts[0]):
            continue
        apps[parts[0]] = {
            "name": parts[1],
            "version": parts[2],
            "installation": "user" if parts[3].strip() == "user" else "system",
            "size": size_bytes(parts[4]) if len(parts) > 4 else 0,
        }
    return apps


# ---- the list ------------------------------------------------------------------

def app_record(desktop_id, entry):
    return {
        "id": desktop_id,
        "name": entry.get("name") or desktop_id,
        "icon": entry.get("icon", ""),
        "exec": "",
        "source": "other",
        "package": "",
        "version": "",
        "size": 0,
        "installation": "",
        "requiredBy": [],
        "web": False,
        "console": False,
        "shortcut": False,
    }


def build():
    """The whole list, from the desktop entries and the package managers."""
    tools = {"pacman": shutil.which("pacman") is not None, "rpm": shutil.which("rpm") is not None,
             "flatpak": shutil.which("flatpak") is not None}
    apps = []
    flatpaks = flatpak_apps() if tools["flatpak"] else {}
    by_path = {}
    for desktop_id, (entry, path, user_made) in entries().items():
        app = app_record(desktop_id, entry)
        argv = argv_of(entry["exec"])
        program = program_of(argv)
        if web_app(argv):
            app["source"] = "web"
            app["web"] = True
            app["exec"] = resolve(program)
            browser = os.path.basename(argv[0]) if argv else ""
            app["package"] = browser if browser in BROWSER_PROGRAMS or browser in WEB_PROGRAMS else ""
        elif in_flatpak_exports(path) or (argv and os.path.basename(argv[0]) == "flatpak") or entry.get("flatpak"):
            ref = flatpak_id(entry, argv, desktop_id)
            app["source"] = "flatpak"
            app["package"] = ref
            known = flatpaks.get(ref) or {}
            app["version"] = known.get("version", "")
            # Without `flatpak list` the file's place says it: the user
            # installation exports under the user's data directory.
            app["installation"] = known.get("installation", "user" if path.is_relative_to(default_apps.data_home()) else "system")
            app["size"] = known.get("size", 0)
        else:
            app["exec"] = resolve(program)
            app["shortcut"] = user_made
            if app["exec"]:
                by_path.setdefault(app["exec"], []).append(app)
        apps.append(app)

    paths = sorted(by_path)
    if tools["pacman"]:
        owners = pacman_owners(paths)
        foreign = pacman_foreign()
        explicit = pacman_explicit()
        owned = set(owners.values())
        info = pacman_info(owned | set(explicit))
        for path, owner in owners.items():
            for app in by_path.get(path, []):
                app["package"] = owner
                app["source"] = "aur" if owner in foreign else "pacman"
                app.update({key: info.get(owner, {}).get(key, app[key]) for key in ("version", "size", "requiredBy")})
                # A shortcut of the user's own that runs a packaged program
                # (a Citrix store's entries run storebrowse, a Wine shortcut
                # runs wine): the package is said, the row offers no
                # uninstall - removing wine for one of its shortcuts is not
                # what anyone meant.
                if app["shortcut"]:
                    app["source"] = "other"
        # The console programs: installed by name, with no visible entry of
        # their own.
        for name in explicit:
            if name in owned:
                continue
            app = app_record("pkg:" + name, {"name": name})
            app["console"] = True
            app["package"] = name
            app["source"] = "aur" if name in foreign else "pacman"
            app.update({key: info.get(name, {}).get(key, app[key]) for key in ("version", "size", "requiredBy")})
            apps.append(app)
    elif tools["rpm"]:
        for path, (owner, version, size) in rpm_owners(paths).items():
            for app in by_path.get(path, []):
                app["package"] = owner
                app["version"] = version
                app["size"] = size
                app["source"] = "other" if app["shortcut"] else "rpm"

    apps.sort(key=lambda app: (app["name"].casefold(), app["id"]))
    return {"apps": apps, "tools": tools}


# ---- the cache -----------------------------------------------------------------

def read_cache(current):
    try:
        with open(cache_path(), encoding="utf-8") as stream:
            data = json.load(stream)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("version") != CACHE_VERSION or data.get("stamp") != current:
        return None
    result = data.get("result")
    if not isinstance(result, dict) or not isinstance(result.get("apps"), list):
        return None
    return result


def write_cache(current, result):
    directory = cache_dir()
    try:
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        handle, temporary = tempfile.mkstemp(dir=directory, prefix="." + CACHE_NAME + "-")
        try:
            with os.fdopen(handle, "w", encoding="utf-8") as stream:
                json.dump({"version": CACHE_VERSION, "stamp": current, "result": result}, stream)
            os.replace(temporary, cache_path())
        except BaseException:
            if os.path.exists(temporary):
                os.unlink(temporary)
            raise
    except OSError:
        # A cache that cannot be written only costs the next run its time.
        pass


def drop_cache():
    try:
        cache_path().unlink()
    except OSError:
        pass


def listing(console, refresh):
    current = stamp()
    result = None if refresh else read_cache(current)
    cached = result is not None
    if result is None:
        result = build()
        write_cache(current, result)
    apps = result["apps"] if console else [app for app in result["apps"] if not app.get("console")]
    return {"apps": apps, "tools": result.get("tools", {}), "cached": cached}


# ---- removing a web app --------------------------------------------------------

def remove_web(desktop_id):
    """Delete the desktop file of a web app in the user's own applications
    directory, and the icon the browser wrote for it. Anything else - a
    package's entry, a shortcut that runs a program - is refused."""
    name = desktop_id[:-len(".desktop")] if desktop_id.endswith(".desktop") else desktop_id
    if not name or "/" in name or name.startswith(".") or name == "..":
        raise ValueError("not a desktop id: " + desktop_id)
    root = default_apps.data_home() / "applications"
    path = root / (name + ".desktop")
    if path.is_symlink() or not path.is_file():
        raise ValueError("no web app of yours is called " + name)
    entry = read_entry(path)
    if not entry or not web_app(argv_of(entry["exec"])):
        raise ValueError(name + " is not a web app")
    icon = entry.get("icon", "")
    path.unlink()
    icons = default_apps.data_home() / "icons"
    if icon.startswith("/"):
        icon_path = pathlib.Path(icon)
        try:
            icon_path.relative_to(icons)
            inside = True
        except ValueError:
            inside = False
        if inside and icon_path.name.startswith(name) and icon_path.is_file() and not icon_path.is_symlink():
            try:
                icon_path.unlink()
            except OSError:
                pass
    drop_cache()
    return {"ok": True, "removed": name}


def main(argv):
    args = list(argv)
    try:
        if args and args[0] == "--json":
            flags = set(args[1:])
            if flags - {"--console", "--refresh"}:
                print(__doc__, file=sys.stderr)
                return 2
            print(json.dumps(listing("--console" in flags, "--refresh" in flags)))
            return 0
        if len(args) == 2 and args[0] == "--remove-web":
            print(json.dumps(remove_web(args[1])))
            return 0
    except (OSError, ValueError) as error:
        print(json.dumps({"error": str(error)}))
        return 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
