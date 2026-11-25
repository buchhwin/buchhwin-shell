#!/usr/bin/env python3
"""hypr/hyprland.lua's keyboard layout until the shell is up.

The layout chosen in Settings > Input (settings.json's input.kbLayout), else
the system's - /etc/vconsole.conf's XKBLAYOUT, else the XkbLayout of
/etc/X11/xorg.conf.d/00-keyboard.conf, as localectl writes them - else "us".
A fixed "de" left a fresh US system with a lock screen its password could not
be typed into (round 24). The block is run by a Lua of this machine with
its paths moved into a sandbox; nothing in it may stop the configuration, so
an unreadable file or a broken one is "us" too. Skips (77) without a Lua.
"""
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
lua = next((shutil.which(name) for name in ("lua5.4", "lua", "luajit", "lua5.3") if shutil.which(name)), None)
if not lua:
    print("skipped: no Lua interpreter (package lua)")
    sys.exit(77)

config = (ROOT / "hypr" / "hyprland.lua").read_text()
match = re.search(r"^local keyboard = .*?^end\n", config, re.S | re.M)
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


check(match is not None, "hyprland.lua has its keyboard block")
check('kb_layout = keyboard.layout,' in config and 'kb_variant = keyboard.variant,' in config,
      "and the input section takes its answer")
check('kb_layout = "de"' not in config, "no fixed layout is left")


def run(files):
    """The block's answer as "layout|variant", with FILES (path below the
    sandbox -> text) in place of the machine's."""
    with tempfile.TemporaryDirectory() as sandbox:
        base = pathlib.Path(sandbox)
        for name, text in files.items():
            path = base / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        block = match.group(0).replace('"/etc/', '"' + sandbox + '/etc/')
        script = "local home = %r\n%s\nprint(keyboard.layout .. '|' .. keyboard.variant)\n" % (sandbox + "/home", block)
        script = script.replace("os.getenv(\"XDG_CONFIG_HOME\")", "nil")
        result = subprocess.run([lua, "-"], input=script, capture_output=True, text=True, timeout=10)
        check(result.returncode == 0, "the block runs (%s)" % result.stderr.strip())
        return result.stdout.strip()


settings = "home/.config/buchhwin-shell/settings.json"
check(run({}) == "us|", "nothing anywhere is us")
check(run({"etc/vconsole.conf": "KEYMAP=de\nXKBLAYOUT=de\nXKBMODEL=pc105\n"}) == "de|", "vconsole.conf's XKBLAYOUT")
check(run({"etc/vconsole.conf": 'XKBLAYOUT="us,de"\nXKBVARIANT=",nodeadkeys"\n'}) == "us,de|,nodeadkeys",
      "quoted, with several layouts and their variants")
check(run({"etc/X11/xorg.conf.d/00-keyboard.conf":
           'Section "InputClass"\n        Option "XkbLayout" "fr"\n        Option "XkbVariant" "azerty"\nEndSection\n'})
      == "fr|azerty", "the X11 keyboard file where vconsole.conf names none")
check(run({"etc/vconsole.conf": "KEYMAP=de\n", "etc/X11/xorg.conf.d/00-keyboard.conf": 'Option "XkbLayout" "ch"\n'}) == "ch|",
      "a console keymap alone is no X11 layout")
check(run({settings: '{\n  "input": {\n    "kbLayout": "de",\n    "kbVariant": ""\n  }\n}\n',
           "etc/vconsole.conf": "XKBLAYOUT=us\n"}) == "de|", "the layout chosen in Settings wins over the system's")
check(run({settings: '{"input": {"kbLayout": "", "kbVariant": ""}}', "etc/vconsole.conf": "XKBLAYOUT=us\n"}) == "us|",
      "an empty choice is the system's")
check(run({settings: '{"input": {"kbLayout": "de; exec rm"}}'}) == "us|", "a layout that is not one is not taken")
check(run({"etc/vconsole.conf": "XKBLAYOUT=de$(reboot)\n"}) == "us|", "nor from the system")

for failure in failures:
    print("FAIL hypr_keyboard:", failure)
if failures:
    sys.exit(1)
print("TESTS PASSED hypr_keyboard (%s)" % pathlib.Path(lua).name)
