#!/usr/bin/env python3
"""The bind reader behind `checks.py binds`: hyprland.lua's `hl.bind` calls.

The check itself runs against the real hypr/hyprland.lua in scripts/test.sh;
this holds the reading of it to account, in the shapes that used to be
misread or not read at all (the workspace loop, a submap, options after the
action).
"""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts" / "lib"))
import checks  # noqa: E402

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


# ---- the calls -------------------------------------------------------------
LUA = '''
local ipc = "quickshell --path " .. projectPath .. " ipc call "
local function exec(command) return hl.dsp.exec_cmd(command) end
-- hl.bind("SUPER + X", exec(ipc .. "commented out"), { description = "no" })
hl.bind("SUPER + RETURN", exec(terminal), { description = "Terminal" })
hl.bind("SUPER + CTRL + R", exec(projectPath .. "/scripts/reload-shell.sh"), { description = "Restart" })
hl.bind("SUPER + D", exec(ipc .. "launcher toggle"), { description = "Launcher" })
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Close window" })
hl.bind("ALT + ALT_L", exec(ipc .. "switcher confirm"), { release = true, transparent = true, description = "Switch" })
hl.bind("Print", exec(projectPath .. "/scripts/screenshot.sh region"), { description = "Screenshot" })
for i = 1, 3 do
    hl.bind("SUPER + " .. i, exec(ipc .. "workspaces switchTo " .. i .. " || hyprctl dispatch workspace " .. i),
            { description = "Go to workspace " .. i })
end
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Move window" })
hl.bind("switch:on:Lid Switch", exec(ipc .. "power lidClosed"), { locked = true, description = "Lid closed" })
'''
lua = checks.lua_binds(LUA)
by_combo = {combo: (namespace, action, where) for namespace, combo, action, where in lua}
check(len(lua) == 11, f"every call is read, the loop once per round, the comment not at all: {len(lua)}")
check(by_combo.get(("SUPER", "D")) == (("key", "SUPER", "D"), "launcher toggle", "hyprland.lua:7"),
      f"combo, action and line of a plain call: {by_combo.get(('SUPER', 'D'))}")
check(by_combo.get(("CTRL SUPER", "R"), (None, 1))[1] is None, "an exec that is not an ipc call has no action")
check(by_combo.get(("SUPER", "RETURN"), (None, 1))[1] is None, "an exec of a bare name has no action")
check(by_combo.get(("SUPER", "Q"), (None, 1))[1] is None, "a dispatcher call has no action")
check(by_combo.get(("ALT", "ALT_L"), (None, None))[1] == "switcher confirm", "options after the action do not hide it")
check(("", "PRINT") in by_combo, f"a key without modifiers: {sorted(by_combo)}")
check(("", "SWITCH:ON:LID SWITCH") in by_combo, "a key with a space in its name")
check(by_combo.get(("SUPER", "MOUSE:272"), (None,))[0] == ("mouse", "SUPER", "MOUSE:272"), "a mouse binding has its own namespace")
for round_ in (1, 2, 3):
    check(by_combo.get(("SUPER", str(round_)), (None, None))[1] == f"workspaces switchTo {round_}",
          f"the loop's round {round_} is one binding with its own action, the fallback after || not part of it")

# Global shortcuts: `shell("…")` and `shellOr("…", fallback)` carry the action.
shortcuts = checks.lua_binds('hl.bind("SUPER + O", shell("controlCenter toggle"), { description = "CC" })\n'
                             'hl.bind("SUPER + 4", shellOr("workspaces switchTo 4", hl.dsp.focus({ workspace = 4 })), { description = "W" })\n')
check([action for _, _, action, _ in shortcuts] == ["controlCenter toggle", "workspaces switchTo 4"],
      f"a global shortcut is the IPC call it names: {shortcuts}")
check(checks.shortcut_problems('hl.bind("SUPER + Z", shell("launcher nonsense"))\n') != [],
      "a shortcut the shell does not register is a problem")
check(checks.shortcut_problems('hl.bind("SUPER + D", shell("launcher toggle"))\n') == [],
      "a registered one with its IpcHandler function is not")

same = [(("key", "SUPER", "D"), ("SUPER", "D"), "launcher toggle", "hyprland.lua:1"),
        (("key", "SUPER", "1"), ("SUPER", "1"), "workspaces switchTo 1", "hyprland.lua:2"),
        (("mouse", "SUPER", "MOUSE:272"), ("SUPER", "MOUSE:272"), None, "hyprland.lua:3")]

# ---- duplicates --------------------------------------------------------------
problems, _, _ = checks._bind_problems(same + [(("key", "SUPER", "D"), ("SUPER", "D"), None, "hyprland.lua:9")])
check(problems == ["duplicate binding SUPER + D at hyprland.lua:9 and hyprland.lua:1"], f"a duplicate combo: {problems}")
problems, _, _ = checks._bind_problems(same + [(("key", "SUPER", "O"), ("SUPER", "O"), "launcher toggle", "hyprland.lua:9")])
check(problems == ["two bindings call the same action 'launcher toggle' at hyprland.lua:9 and hyprland.lua:1"],
      f"two keys for one action: {problems}")
media = [(("key", "", "XF86AUDIOPLAY"), ("", "XF86AUDIOPLAY"), "media toggle", "hyprland.lua:5"),
         (("key", "", "XF86AUDIOPAUSE"), ("", "XF86AUDIOPAUSE"), "media toggle", "hyprland.lua:6")]
problems, _, _ = checks._bind_problems(same + media)
check(problems == [], f"Play and Pause may share their action: {problems}")

# ---- submaps -----------------------------------------------------------------
# A bind inside a submap is a key of that submap: the keyboard passthrough's
# way out is the key that leads into it, and no duplicate of it.
SUBMAP_LUA = '''
hl.bind("SUPER + Escape", hl.dsp.submap("passthrough"), { description = "In" })
hl.define_submap("passthrough", function()
    hl.bind("SUPER + Escape", hl.dsp.submap("reset"), { description = "Out" })
end)
hl.bind("SUPER + F", hl.dsp.window.fullscreen(), { description = "After" })
'''
SUBMAPPED = [("key", "SUPER", "ESCAPE"), ("key", "SUPER", "ESCAPE", "passthrough"), ("key", "SUPER", "F")]
submapped = checks.lua_binds(SUBMAP_LUA)
check([namespace for namespace, _, _, _ in submapped] == SUBMAPPED,
      f"a Lua bind in a submap is that submap's, the one after it the normal map's: {submapped}")
check(checks._bind_problems(submapped)[0] == [], "the same key in and out of a submap is no duplicate")
# ---- the shell's side of a key ----------------------------------------------
# A key reaches the shell as a global shortcut, which shell.qml answers
# through `shortcutTargets`: an IpcHandler left out of it is a key that only
# logs "unknown shortcut".
TARGETS_QML = """ShellRoot {
    IpcHandler {
        id: alphaIpc
        target: "alpha"
        function go(): void {}
    }
    IpcHandler {
        id: betaIpc
        target: "beta"
        function go(): void {}
    }
    readonly property var shortcutTargets: ({
        alpha: alphaIpc
    })
}
"""
with tempfile.TemporaryDirectory() as folder:
    (Path(folder) / "services" / "shortcuts").mkdir(parents=True)
    (Path(folder) / "services" / "shortcuts" / "ShellShortcuts.js").write_text('var ACTIONS = [\n    "alpha go", "beta go"\n]\n\n')
    (Path(folder) / "shell.qml").write_text(TARGETS_QML)
    root, checks.ROOT = checks.ROOT, Path(folder)
    try:
        unreached = checks.shortcut_problems('hl.bind("SUPER + A", shell("alpha go"), {})\n'
                                             'hl.bind("SUPER + B", shellOr("beta go", x), {})\n')
    finally:
        checks.ROOT = root
check(len(unreached) == 1 and '"beta"' in unreached[0] and "shortcutTargets" in unreached[0],
      f"a handler missing from shortcutTargets is named, the one in it is not: {unreached}")

# ---- the real file -----------------------------------------------------------
real_lua = checks.lua_binds((checks.ROOT / "hypr" / "hyprland.lua").read_text())
check(len(real_lua) > 60, f"the shipped file's keys are read, the loop expanded: {len(real_lua)}")
check(checks._bind_problems(real_lua)[0] == [], f"and hold no duplicate: {checks._bind_problems(real_lua)[0]}")

if failures:
    for failure in failures:
        print("FAIL checks_binds: " + failure)
    print(f"TESTS FAILED checks_binds ({len(failures)} failed)")
    sys.exit(1)
print("TESTS PASSED checks_binds")
