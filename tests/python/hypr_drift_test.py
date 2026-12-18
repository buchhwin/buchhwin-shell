#!/usr/bin/env python3
"""The parser behind `checks.py hypr`: hyprland.lua read as the check needs it.

The check itself runs against the real hypr/hyprland.lua in scripts/test.sh.
This holds the reading of it to account, because a parser that quietly
returns nothing would make the check pass for the wrong reason.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts" / "lib"))
import checks  # noqa: E402

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


LUA = """
hl.config({
    general = {
        gaps_in = 6,
        border_size = 1,
        col = { active_border = "rgba(4f8ff7cc)" },
        layout = "dwindle",
    },
    decoration = {
        rounding = 16,
        blur = { enabled = true, size = 6 },
    },
    misc = {
        -- a comment that mentions size = 99 is not a setting
        --[[ and a block comment
             with force_default_wallpaper = 1 is not one either ]]
        animate_mouse_windowdragging = true,
    },
    render = { new_render_scheduling = false },
    animations = { enabled = true },
})
hl.curve("curveA", { type = "bezier", points = { {0.22, 1.0}, {0.36, 1.0} } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.0, bezier = "curveA", style = "popin 96%" })
hl.animation({ leaf = "border", enabled = true, speed = 2.0, bezier = "curveA" })
hl.animation({ leaf = "borderangle", enabled = false, speed = 1, bezier = "curveA" })
"""

lua = checks._hypr_lua(LUA)

check(lua, "the lua parser returns something")
check(lua.get("general:col:active_border") == "rgba(4f8ff7cc)", "a nested table flattens to a dotted key")
check(lua.get("decoration:blur:size") == 6, "and so does a deeper one")
check(lua.get("animation:windows") == "1,2.0,curveA,popin 96%", f"a style with a space survives: {lua.get('animation:windows')!r}")
check(lua.get("animation:border") == "1,2.0,curveA", "a leaf without a style has no trailing comma")
check(lua.get("animation:borderangle") == "0,1.0,curveA", f"an off leaf keeps its flag: {lua.get('animation:borderangle')!r}")
check(lua.get("bezier:curveA") == "0.22,1.0,0.36,1.0", f"the curve's points are read: {lua.get('bezier:curveA')!r}")

# A comment must not be read as a value.
check(lua.get("misc:animate_mouse_windowdragging") == "true", "a commented block still yields its keys")
check("misc:size" not in lua, f"a `--` comment inside a section is not a setting: {sorted(lua)}")
check("misc:force_default_wallpaper" not in lua, "nor is a `--[[ ]]` comment")
check(lua.get("animations:enabled") == "true", "the animations switch is read")
check(lua.get("render:new_render_scheduling") == "false", "and the frame scheduling flag")

# The config table is taken by brace count: a `})` later in the file - a
# window rule's - must not pull that rule into the config.
lua_with_rule = LUA + '\nhl.window_rule({ name = "r", match = { class = "^(x)$" }, misc = { size = 7 },\n})\n'
check(checks._hypr_lua(lua_with_rule).get("misc:size") is None, "a table after hl.config is not part of it")

# ---- the shell's copy of the animation table ---------------------------
JS = """
var BASE = [
    { leaf: "windows", speed: 2.0, bezier: "curveA", style: "popin 96%" },
    // fields in another order, and a comment with leaf: "not one" in it
    { style: "", bezier: "curveA", speed: 2.0, leaf: "border" },
    { leaf: "borderangle", speed: 1, bezier: "curveA", style: "", off: true }
]
function entries() { return BASE.map(entry => ({ leaf: entry.leaf })) }
"""
table = checks.animation_table(JS)
check([entry["leaf"] for entry in table] == ["windows", "border", "borderangle"],
      f"entries are read by field name, whatever the order: {table}")
check(table[2]["off"] is True and table[1]["off"] is False, "the off flag is read")
check(checks.animation_drift(lua, JS) == [], f"a table that matches the config has no drift: {checks.animation_drift(lua, JS)}")
missing = checks.animation_drift(lua, JS.replace('    { style: "", bezier: "curveA", speed: 2.0, leaf: "border" },\n', ""))
check(missing == ["animation:border: in hyprland.lua but not in HyprAnimations.js"],
      f"a leaf the config has and the table lacks is reported: {missing}")
extra = checks.animation_drift(lua, JS.replace('leaf: "border" }', 'leaf: "border" },\n    { leaf: "fade", speed: 1, bezier: "curveA", style: "" }'))
check(extra == ["animation:fade: in HyprAnimations.js but not in hyprland.lua"],
      f"a leaf the table has and the config lacks is reported: {extra}")
changed = checks.animation_drift(lua, JS.replace("speed: 2.0, leaf: \"border\"", "speed: 3.0, leaf: \"border\""))
check(len(changed) == 1 and changed[0].startswith("animation:border: HyprAnimations.js '1,3.0,curveA'"),
      f"a changed speed is reported: {changed}")
unreadable = checks.animation_drift(lua, JS.replace('{ leaf: "windows",', '{ leaf: "windows", extra: { nested: 1 },'))
check(len(unreadable) == 1 and "3 leaves but 2 entries" in unreadable[0],
      f"an entry the reader cannot parse is an error, not a shorter table: {unreadable}")

# ---- springs: a leaf's curve is its spring where it has one ----------------
SPRING_LUA = LUA.replace('hl.animation({ leaf = "windows", enabled = true, speed = 2.0, bezier = "curveA", style = "popin 96%" })',
                         'hl.curve("springA", { type = "spring", mass = 1, stiffness = 380, dampening = 34 })\n'
                         'hl.animation({ leaf = "windows", enabled = true, speed = 2.0, spring = "springA", style = "popin 96%" })')
spring_lua = checks._hypr_lua(SPRING_LUA)
check(spring_lua.get("spring:springA") == "1.0,380.0,34.0", f"a spring curve is read by field name: {spring_lua.get('spring:springA')!r}")
check(spring_lua.get("animation:windows") == "1,2.0,springA,popin 96%", f"a leaf with a spring names it: {spring_lua.get('animation:windows')!r}")
SPRING_JS = JS.replace('{ leaf: "windows", speed: 2.0, bezier: "curveA", style: "popin 96%" }',
                       '{ leaf: "windows", speed: 2.0, spring: "springA", bezier: "curveA", style: "popin 96%" }') + \
    '\nvar SPRINGS = [\n    { name: "springA", mass: 1, stiffness: 380, dampening: 34 }\n]\n'
check(checks.animation_drift(spring_lua, SPRING_JS) == [],
      f"the config's spring and the table's agree: {checks.animation_drift(spring_lua, SPRING_JS)}")
stiffer = checks.animation_drift(spring_lua, SPRING_JS.replace("stiffness: 380", "stiffness: 400"))
check(len(stiffer) == 1 and stiffer[0].startswith("spring:springA"), f"a spring that drifts is reported: {stiffer}")
wrong_curve = checks.animation_drift(lua, SPRING_JS)
check(any("animates with 'curveA'" in p for p in wrong_curve), f"a leaf on the bezier where the table has a spring is reported: {wrong_curve}")
faster = checks.animation_drift(checks._hypr_lua(SPRING_LUA.replace("speed = 2.0, spring", "speed = 3.0, spring")), SPRING_JS)
check(any(p.startswith("animation:windows") for p in faster), f"and so is a different speed: {faster}")

# The window rules, the panels' no_anim rule and the hidden helpers'
# classes, which the settings above do not cover.
RULES_LUA = """hl.window_rule({
    name = "buchhwin-hidden-windows",
    match = { class = "^(helper|other)$" },
    workspace = "special:hidden silent",
    float = true,
    opacity = "0.0 override",
})
"""
rules = checks._lua_window_rules(RULES_LUA)
rule = rules.get("buchhwin-hidden-windows", {})
check(rule.get("match:class") == "^(helper|other)$" and len(rule) == 4, f"a window rule is read field by field: {rules}")
check(checks.hidden_window_problems(["helper"], rules) == [], "a hidden class the rule matches passes")
hidden = checks.hidden_window_problems(["helper", "bridge"], rules)
check(len(hidden) == 1 and "bridge" in hidden[0], f"a class the rule does not match is reported: {hidden}")
check(checks.hidden_window_problems(["helper"], {}) != [], "and so is a missing rule")
check(checks.hidden_window_classes('var classes = ["a", "b"]\n') == ["a", "b"], "HiddenWindows.js's classes are read")

layers = checks._lua_layer_rules('hl.layer_rule({ name = "panels", match = { namespace = "^(buchhwin-(launcher|osd))$" }, no_anim = true })\n')
check(checks.no_anim_problems({"launcher"}, layers, "hyprland.lua") == [],
      "a panel in the no_anim rule passes")
check(len(checks.no_anim_problems({"launcher", "colorPicker"}, layers, "hyprland.lua")) == 1,
      "the colour picker is a panel like any other since its overlay has a namespace of its own")
missing_panel = checks.no_anim_problems({"launcher", "dockMenu"}, layers, "hyprland.lua")
check(len(missing_panel) == 1 and "dockMenu" in missing_panel[0], f"a panel outside it is reported: {missing_panel}")

# The file's look against the shell's defaults (SettingsService.qml).
SETTINGS = """
    readonly property var defaults: ({
        "appearance": {
            // "gapsIn": 99 in a comment is no default
            "blurStrength": 0.5,
            "windowAnimation": "gnomed",
            "windowRadius": 16,
            "borderEnabled": false,
            "borderSize": 1,
            "gapsIn": 4,
            "gapsOut": 8
        }
    })
"""
LOOK = """
hl.config({
    general = { gaps_in = 4, gaps_out = 8, border_size = 0 },
    decoration = { rounding = 16, blur = { enabled = true, size = 7 } },
})
hl.animation({ leaf = "windows", enabled = true, speed = 2.0, bezier = "curveA", style = "gnomed" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.7, bezier = "curveA", style = "gnomed" })
"""
check(checks.look_drift(checks._hypr_lua(LOOK), SETTINGS) == [], f"the defaults' look passes: {checks.look_drift(checks._hypr_lua(LOOK), SETTINGS)}")
drift = checks.look_drift(lua, SETTINGS)
check(any("gaps_in 6" in line for line in drift) and any("border_size 1" in line for line in drift)
      and any("blur:size 6" in line for line in drift) and any("gaps_out" in line for line in drift)
      and any("animation:windows style 'popin'" in line for line in drift),
      f"gaps, border, blur, a missing gap and the window style are reported: {drift}")
bordered = SETTINGS.replace('"borderEnabled": false', '"borderEnabled": true')
check(any("border_size 0.0 vs the shell's default 1.0" in line for line in checks.look_drift(checks._hypr_lua(LOOK), bordered)),
      "a border that is on is its size")
check(checks.look_drift(checks._hypr_lua(LOOK), "{}") == ["services/SettingsService.qml: no default for gapsIn, gapsOut, "
                                                         "borderEnabled, borderSize, blurStrength, windowRadius, windowAnimation"],
      "missing defaults are named")

if failures:
    for failure in failures:
        print("FAIL hypr_drift: " + failure)
    print(f"TESTS FAILED hypr_drift ({len(failures)} failed)")
    sys.exit(1)
print("TESTS PASSED hypr_drift")
