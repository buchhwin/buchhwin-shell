.pragma library

// Hyprland commands in both configuration worlds: a legacy .conf takes `dispatch workspace 3` and
// `keyword a:b value`; a Lua config (required from Hyprland 0.57) takes Lua expressions:
// `dispatch hl.dsp.focus({ workspace = 3 })` and `eval hl.config({...})`. Every builder returns
// { legacy, lua }. Unit tested.

function luaString(value) {
    const text = String(value)
    if (/[\x00-\x1f]/.test(text)) throw new Error("control characters are not allowed")
    return "\"" + text.replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\""
}

function luaValue(value) {
    if (typeof value === "boolean") return value ? "true" : "false"
    if (typeof value === "number") {
        if (!isFinite(value)) throw new Error("invalid number")
        return String(value)
    }
    return luaString(value)
}

function legacyValue(value) {
    if (typeof value === "boolean") return value ? "true" : "false"
    const text = String(value)
    if (/[;\n]/.test(text)) throw new Error("invalid legacy value")
    return text
}

function checkWord(text) {
    if (!/^[A-Za-z0-9_:.@x,-]+$/.test(String(text))) throw new Error("invalid identifier: " + text)
    return String(text)
}

// { "decoration:blur:size": 6, "input:touchpad:tap-to-click": true }
// Empty values cannot go through `hyprctl --batch` (a literal "" is kept as
// two quote characters, which resets kb_variant and falls back to the US
// layout); they are listed in `legacyEmpty` and set with separate calls.
function options(map) {
    const keys = Object.keys(map)
    const legacy = keys.filter(key => map[key] !== "").map(key => "keyword " + checkWord(key) + " " + legacyValue(map[key])).join(" ; ")
    const legacyEmpty = keys.filter(key => map[key] === "").map(checkWord)
    // Build a nested Lua table; Lua option names use underscores. A dot is a
    // level too: `general:col.active_border` is `general = { col = {
    // active_border = ... } }`, where a key `col.active_border` would not
    // even parse.
    const tree = {}
    for (const key of keys) {
        const parts = checkWord(key).split(/[:.]/).map(part => part.replace(/-/g, "_"))
        let node = tree
        for (let i = 0; i < parts.length - 1; ++i) node = node[parts[i]] = node[parts[i]] || {}
        node[parts[parts.length - 1]] = { leaf: map[key] }
    }
    const render = node => "{ " + Object.keys(node).map(name => name + " = "
        + (node[name].leaf !== undefined ? luaValue(node[name].leaf) : render(node[name]))).join(", ") + " }"
    return { legacy: legacy, legacyEmpty: legacyEmpty, lua: "hl.config(" + render(tree) + ")" }
}

// A monitor of its own, on. hl.monitor keeps what an earlier call for the same output said and the
// new one leaves out (an "off" or a mirror stayed), so both are said every time. The legacy keyword
// replaces the whole rule.
function monitor(entry) {
    const name = checkWord(entry.name)
    if (entry.disabled) return { legacy: "keyword monitor " + name + ",disable", legacyEmpty: [], lua: "hl.monitor({ output = " + luaString(name) + ", disabled = true })" }
    const mode = Math.round(entry.width) + "x" + Math.round(entry.height) + "@" + Number(entry.refresh).toFixed(2)
    const position = Math.round(entry.x) + "x" + Math.round(entry.y)
    const scale = Math.round(Number(entry.scale) * 100) / 100
    return {
        legacyEmpty: [],
        legacy: "keyword monitor " + name + "," + mode + "," + position + "," + scale + ",transform," + Number(entry.transform) + ",vrr," + Number(entry.vrr),
        lua: "hl.monitor({ output = " + luaString(name) + ", mode = " + luaString(mode) + ", position = " + luaString(position)
            + ", scale = " + scale + ", transform = " + Number(entry.transform) + ", vrr = " + Number(entry.vrr)
            + ", disabled = false, mirror = \"\" })"
    }
}

// One animation leaf. The style may carry a space ("popin 96%"), so the line
// is built by hand rather than through `options()`, which takes single words.
function animation(entry) {
    const leaf = checkWord(entry.leaf)
    const speed = Number(entry.speed)
    if (!isFinite(speed) || speed <= 0) throw new Error("invalid animation speed")
    const bezier = checkWord(entry.bezier)
    const style = String(entry.style || "")
    if (/[;\n"]/.test(style)) throw new Error("invalid animation style")
    const on = entry.enabled ? "1" : "0"
    const tail = style.length ? "," + style : ""
    // The Lua dialect animates with the leaf's spring where it has one; the
    // legacy one has no springs and uses the bezier.
    const spring = entry.spring ? checkWord(entry.spring) : ""
    return {
        legacy: "keyword animation " + leaf + "," + on + "," + speed + "," + bezier + tail,
        legacyEmpty: [],
        lua: "hl.animation({ leaf = " + luaString(leaf) + ", enabled = " + (entry.enabled ? "true" : "false")
            + ", speed = " + speed + (spring.length ? ", spring = " + luaString(spring) : ", bezier = " + luaString(bezier))
            + (style.length ? ", style = " + luaString(style) : "") + " })"
    }
}

// One spring curve. Lua only: the legacy dialect has no springs, and its
// leaves name beziers instead.
function springCurve(curve) {
    const name = checkWord(curve.name)
    const numbers = [curve.mass, curve.stiffness, curve.dampening].map(Number)
    if (numbers.some(value => !isFinite(value) || value < 0.5)) throw new Error("invalid spring")
    return {
        legacy: "",
        legacyEmpty: [],
        lua: "hl.curve(" + luaString(name) + ", { type = \"spring\", mass = " + numbers[0]
            + ", stiffness = " + numbers[1] + ", dampening = " + numbers[2] + " })"
    }
}

// Everything the animation mode changes on the compositor: whether animations
// run at all, how long each leaf takes, and whether a window dragged or
// resized with the pointer interpolates toward it.
function animationMode(entries, on, pointer, springs) {
    return combine([options({
        "animations:enabled": on,
        "misc:animate_mouse_windowdragging": pointer,
        "misc:animate_manual_resizes": pointer
    })].concat(on ? (springs || []).map(springCurve).concat(entries.map(animation)) : []))
}

function env(name, value) {
    return { legacy: "keyword env " + checkWord(name) + "," + legacyValue(value), legacyEmpty: [], lua: "hl.env(" + luaString(checkWord(name)) + ", " + luaString(value) + ")" }
}

function address(value) {
    if (!/^0x[0-9a-fA-F]+$/.test(String(value))) throw new Error("invalid window address")
    return String(value)
}

function focusMonitor(name) {
    const monitor = checkWord(name)
    return { legacy: "focusmonitor " + monitor, lua: "hl.dsp.focus({ monitor = " + luaString(monitor) + " })" }
}

function workspace(id) {
    const number = Math.round(Number(id))
    return { legacy: "workspace " + number, lua: "hl.dsp.focus({ workspace = " + number + " })" }
}

function focusWindow(windowAddress) {
    const target = address(windowAddress)
    return { legacy: "focuswindow address:" + target, lua: "hl.dsp.focus({ window = \"address:" + target + "\" })" }
}

// Move the *active* window, which is what a key press means: no address at
// all, exactly as the checked-in `Super+Shift+N` binds do it.
function moveActiveSilent(id) {
    const number = Math.round(Number(id))
    return {
        legacy: "movetoworkspacesilent " + number,
        lua: "hl.dsp.window.move({ workspace = " + number + ", follow = false })"
    }
}

// A workspace rule saying which monitor an id belongs to: after an unplug Hyprland moves workspaces
// to a survivor, and with the rule the returning monitor takes its block back. Not `persistent`, which
// would create every id of every block; the rule only says where a workspace belongs *if* it exists.
function workspaceRule(id, monitorName) {
    const number = Math.round(Number(id))
    const name = checkWord(monitorName)
    return {
        legacy: "keyword workspace " + number + ",monitor:" + name,
        legacyEmpty: [],
        lua: "hl.workspace_rule({ workspace = " + luaString(String(number))
            + ", monitor = " + luaString(name) + " })"
    }
}

// A configuration change and then dispatchers (`dispatchBatch`) in one request, so they can rely on
// it (two `hyprctl` runs are not ordered): the blocks' rules, then the moves and what each screen shows
// (HyprlandService.applyWorkspaceRules). Lua: one eval, rules applied at once
// (`exec_scheduled_prop_refresh_immediately`); legacy: one batch, `keyword` applied before dispatches.
function withDispatches(config, list) {
    const batch = dispatchBatch(list)
    const legacy = [config.legacy, batch.legacy].filter(text => text.length)
    const lua = config.lua.length && batch.lua.length ? [config.lua, "hl.exec_scheduled_prop_refresh_immediately()"] : [config.lua]
    return {
        legacy: legacy.join(" ; "),
        legacyEmpty: config.legacyEmpty || [],
        lua: lua.concat([batch.lua]).filter(text => text.length).join("\n")
    }
}

// Dispatchers one after the other in one request (a `hyprctl` per step costs ~20 ms each). Legacy:
// one `--batch`, run in order (the builders never put a `;` in a dispatcher); a failing step does not
// stop the rest, so the focus still comes back last. Lua: one eval of `hl.dispatch(...)` lines.
function dispatchBatch(list) {
    const commands = (Array.isArray(list) ? list : []).filter(command => command && command.legacy !== undefined)
    for (const command of commands)
        if (/[;\n]/.test(String(command.legacy))) throw new Error("invalid dispatcher")
    return {
        legacy: commands.map(command => "dispatch " + command.legacy).join(" ; "),
        lua: commands.map(command => "hl.dispatch(" + command.lua + ")").join("\n")
    }
}

// A workspace onto a monitor: what a rule would have done had the workspace been created after it.
// `hl.dsp.workspace.move` is the dispatcher's Lua name (listed from `hl.dsp.workspace` in a running
// compositor; the wiki names none).
function moveWorkspaceToMonitor(id, monitorName) {
    const number = Math.round(Number(id))
    const name = checkWord(monitorName)
    return {
        legacy: "moveworkspacetomonitor " + number + " " + name,
        lua: "hl.dsp.workspace.move({ workspace = " + number + ", monitor = " + luaString(name) + " })"
    }
}

function moveWindowSilent(id, windowAddress) {
    const target = address(windowAddress)
    const number = Math.round(Number(id))
    return {
        legacy: "movetoworkspacesilent " + number + ",address:" + target,
        lua: "hl.dsp.window.move({ workspace = " + number + ", window = \"address:" + target + "\", follow = false })"
    }
}

// The active window to a workspace, the view going with it: what
// Super+Shift+Page Down means by "take the window along" (the Super+Shift+N
// keys stay where they are; moveActiveSilent).
function moveActive(id) {
    const number = Math.round(Number(id))
    return { legacy: "movetoworkspace " + number, lua: "hl.dsp.window.move({ workspace = " + number + " })" }
}

// Floating and pinned are toggled, never set: the shell reads the state from `hyprctl -j clients`
// first, and a toggle is the one form both dialects are known to take.
function toggleFloating(windowAddress) {
    const target = address(windowAddress)
    return { legacy: "togglefloating address:" + target,
             lua: "hl.dsp.window.float({ action = \"toggle\", window = \"address:" + target + "\" })" }
}

function pixels(value) {
    const number = Math.round(Number(value))
    if (!isFinite(number)) throw new Error("invalid size")
    return number
}

// A floating window to an exact size and place, in the global layout's
// logical pixels (the space `hyprctl monitors` and Quickshell's screens use).
function resizeExact(windowAddress, width, height) {
    const target = address(windowAddress)
    const w = pixels(width), h = pixels(height)
    if (w < 1 || h < 1) throw new Error("invalid size")
    return { legacy: "resizewindowpixel exact " + w + " " + h + ",address:" + target,
             lua: "hl.dsp.window.resize({ x = " + w + ", y = " + h + ", relative = false, window = \"address:" + target + "\" })" }
}

function moveExact(windowAddress, x, y) {
    const target = address(windowAddress)
    const left = pixels(x), top = pixels(y)
    return { legacy: "movewindowpixel exact " + left + " " + top + ",address:" + target,
             lua: "hl.dsp.window.move({ x = " + left + ", y = " + top + ", relative = false, window = \"address:" + target + "\" })" }
}

// Into a submap of binds, or back to the normal ones with "reset" (the
// keyboard passthrough).
function submap(name) {
    const word = String(name || "")
    if (!/^[A-Za-z0-9_-]+$/.test(word)) throw new Error("invalid submap: " + word)
    return { legacy: "submap " + word, lua: "hl.dsp.submap(" + luaString(word) + ")" }
}

function closeWindow(windowAddress) {
    const target = address(windowAddress)
    return { legacy: "closewindow address:" + target, lua: "hl.dsp.window.close({ window = \"address:" + target + "\" })" }
}

// All monitors, or only `monitorName` (Lua takes `monitor`; `output` would
// address every monitor).
function dpms(on, monitorName) {
    const action = on ? "on" : "off"
    if (!monitorName) return { legacy: "dpms " + action, lua: "hl.dsp.dpms({ action = \"" + action + "\" })" }
    const name = checkWord(monitorName)
    return { legacy: "dpms " + action + " " + name, lua: "hl.dsp.dpms({ action = \"" + action + "\", monitor = " + luaString(name) + " })" }
}

function exit() {
    return { legacy: "exit", lua: "hl.dsp.exit()" }
}

// Join several { legacy, lua } config commands (keyword/eval kinds).
function combine(list) {
    return {
        legacy: list.map(item => item.legacy).filter(text => text.length).join(" ; "),
        legacyEmpty: list.reduce((keys, item) => keys.concat(item.legacyEmpty || []), []),
        lua: list.map(item => item.lua).join("\n")
    }
}
