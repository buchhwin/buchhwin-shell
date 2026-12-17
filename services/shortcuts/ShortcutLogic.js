.pragma library
.import "ShellShortcuts.js" as Shell

// Settings > Shortcuts and the Super+F1 sheet: readable rows from
// `hyprctl -j binds`. Legacy configs report the dispatcher and argument,
// which are turned into titles here; the Lua config reports `__lua` with a
// reference number instead, so hypr/hyprland.lua gives every bind a
// `description` with the same titles. Unit tested (tests/qml/ShortcutTest.qml).

var groups = [
    { id: "apps", title: "Apps" },
    { id: "panels", title: "Shell panels" },
    { id: "windows", title: "Windows" },
    { id: "workspaces", title: "Workspaces" },
    { id: "screenshots", title: "Screenshots" },
    { id: "system", title: "System & media keys" },
    { id: "other", title: "Other" }
]

// Hyprland modifier bits, in display order.
var modifiers = [
    { name: "SUPER", label: "Super", bit: 64 },
    { name: "CTRL", label: "Ctrl", bit: 4 },
    { name: "ALT", label: "Alt", bit: 8 },
    { name: "SHIFT", label: "Shift", bit: 1 }
]

// Known titles and their groups; hyprland.lua uses the same titles.
var titleGroups = {
    "Terminal": "apps", "Web browser": "apps", "File manager": "apps",
    "Launcher": "panels", "Control center": "panels", "Settings": "panels", "Notification center": "panels",
    "Emoji picker": "panels", "Wallpaper picker": "panels", "Dock": "panels",
    "All keyboard shortcuts": "panels", "Pick a color off the screen": "panels",
    "Dashboard": "panels", "Session menu": "panels", "Overview": "panels", "Clipboard history": "panels",
    "Notch as a bar": "panels",
    "Close window": "windows", "Fullscreen": "windows", "Maximize": "windows", "Toggle floating": "windows",
    "Resize window": "windows", "Move window": "windows", "Next window": "windows", "Previous window": "windows",
    "Switch to selected window": "windows",
    "Screenshot of a region": "screenshots", "Screenshot of the screen": "screenshots", "Screenshot of a window": "screenshots",
    "Copy text from the screen": "screenshots",
    "Lock screen": "system", "Restart buchhwin-shell": "system", "Lid closed": "system", "Lid opened": "system",
    "Volume up": "system", "Volume down": "system", "Mute audio": "system", "Mute microphone": "system",
    "Brightness up": "system", "Brightness down": "system", "Play or pause": "system", "Next track": "system",
    "Previous track": "system", "Exit Hyprland": "system",
    "Next workspace": "workspaces", "Previous workspace": "workspaces",
    "Move window to the next workspace": "workspaces", "Move window to the previous workspace": "workspaces",
    "Keep window on top": "windows",
    "Pass the keys to the window": "windows", "Give the keys back": "windows",
    "Drop-down terminal": "apps",
    "Zoom in": "system", "Zoom out": "system", "Reset zoom": "system",
    "Spread Citrix over the screens": "windows"
}

// The shell actions that are no panel, by what they do: the conf dialect's
// rows (describeExec), which carry no description.
var actionTitles = {
    "workspaces next": "Next workspace", "workspaces previous": "Previous workspace",
    "workspaces moveNext": "Move window to the next workspace",
    "workspaces movePrevious": "Move window to the previous workspace",
    "workspaces scroll down": "Next workspace", "workspaces scroll up": "Previous workspace",
    "zoom increase": "Zoom in", "zoom decrease": "Zoom out", "zoom reset": "Reset zoom",
    "window keepOnTop": "Keep window on top",
    "dropdown toggle": "Drop-down terminal", "citrix span": "Spread Citrix over the screens",
    "audio micMute": "Mute microphone"
}

var panelTitles = {
    launcher: "Launcher", controlCenter: "Control center", settings: "Settings", notifications: "Notification center",
    dashboard: "Dashboard", powerMenu: "Session menu", overview: "Overview", clipboard: "Clipboard history",
    emoji: "Emoji picker", wallpaperPicker: "Wallpaper picker",
    shortcuts: "All keyboard shortcuts", dock: "Dock"
}

var keyLabels = {
    "return": "Enter", "enter": "Enter", "escape": "Esc", "space": "Space", "tab": "Tab", "backspace": "Backspace",
    "delete": "Delete", "insert": "Insert", "home": "Home", "end": "End", "prior": "Page Up", "next": "Page Down",
    "left": "Left", "right": "Right", "up": "Up", "down": "Down", "print": "Print", "pause": "Pause", "menu": "Menu",
    "comma": ",", "period": ".", "minus": "-", "plus": "+", "slash": "/", "backslash": "\\", "semicolon": ";",
    "apostrophe": "'", "grave": "`", "equal": "=", "less": "<", "greater": ">", "numbersign": "#", "asterisk": "*",
    "bracketleft": "[", "bracketright": "]", "adiaeresis": "Ä", "odiaeresis": "Ö", "udiaeresis": "Ü", "ssharp": "ß",
    "alt_l": "Alt", "alt_r": "Alt (right)", "super_l": "Super", "super_r": "Super (right)", "caps_lock": "Caps Lock",
    "mouse:272": "Left drag", "mouse:273": "Right drag", "mouse:274": "Middle drag",
    "mouse_up": "Scroll up", "mouse_down": "Scroll down", "mouse_left": "Scroll left", "mouse_right": "Scroll right",
    // Keys bound by their place rather than by what they print: the one left
    // of 1 (the drop-down terminal's), ^ on the German layout the session
    // starts with and ` on a US one, and Escape.
    "code:49": "^", "code:9": "Esc",
    "switch:on:lid switch": "Lid closed", "switch:off:lid switch": "Lid opened",
    "xf86audioraisevolume": "Volume up", "xf86audiolowervolume": "Volume down", "xf86audiomute": "Mute",
    "xf86audiomicmute": "Mic mute", "xf86monbrightnessup": "Brightness up", "xf86monbrightnessdown": "Brightness down",
    "xf86audioplay": "Play", "xf86audiopause": "Pause", "xf86audionext": "Next track", "xf86audioprev": "Previous track",
    "xf86audiostop": "Stop"
}

var arrowKeys = ["left", "right", "up", "down"]

function modmask(mods) {
    return modifiers.filter(item => (mods || []).indexOf(item.name) >= 0).reduce((mask, item) => mask | item.bit, 0)
}

function keyLabel(key) {
    const text = String(key || "")
    const known = keyLabels[text.toLowerCase()]
    if (known) return known
    if (/^XF86/i.test(text)) return text.slice(4).replace(/([a-z])([A-Z])/g, "$1 $2")
    if (/^switch:(on|off):/i.test(text)) return text.slice(text.indexOf(":", 7) + 1) + (/^switch:on/i.test(text) ? " on" : " off")
    if (text.length === 1 || /^F\d+$/i.test(text)) return text.toUpperCase()
    return text.charAt(0).toUpperCase() + text.slice(1)
}

function modLabels(mask) {
    return modifiers.filter(item => (mask & item.bit) !== 0).map(item => item.label)
}

function keyParts(mask, key) {
    return modLabels(mask).concat([keyLabel(key)])
}

function parseBinds(text) {
    try {
        const data = JSON.parse(text)
        return Array.isArray(data) ? data.filter(item => item && typeof item === "object" && typeof item.key === "string") : []
    } catch (error) {
        return []
    }
}

function titleOf(title, group, extra) {
    return Object.assign({ title: title, group: group || titleGroups[title] || "other" }, extra || {})
}

// What a scripts/launch-terminal.sh bind runs, for its title, from the rest
// of the line after the script: the file name of the command's first word,
// past the script's own options (`launch-terminal.sh --hold -- /usr/bin/btop`
// is "btop"), or "" when the bind only opens the terminal. Words in plain sh
// quotes, which is all a bind line holds.
function terminalProgram(rest) {
    const words = []
    const pattern = /'([^']*)'|"((?:[^"\\]|\\.)*)"|(\S+)/g
    let match
    // A quoted script path leaves its closing quote in front.
    const text = String(rest || "").replace(/^['"]/, "")
    while ((match = pattern.exec(text)) !== null)
        words.push(match[1] !== undefined ? match[1] : match[2] !== undefined ? match[2].replace(/\\(.)/g, "$1") : match[3])
    let index = 0
    while (index < words.length) {
        const word = words[index]
        if (word === "--") { index += 1; break }
        if (word === "--unit" || word === "--title") index += 2
        else if (word === "--hold") index += 1
        else break
    }
    const program = index < words.length ? words[index] : ""
    return program.slice(program.lastIndexOf("/") + 1)
}

function describeExec(arg) {
    const text = String(arg || "")
    let match = text.match(/ipc call (\w+) (\w+)/)
    if (match) {
        if (match[1] === "switcher") return titleOf(match[2] === "next" ? "Next window" : match[2] === "previous" ? "Previous window" : "Switch to selected window")
        if (match[1] === "power") return titleOf(match[2] === "lidClosed" ? "Lid closed" : "Lid opened")
        if (match[1] === "colorPicker") return titleOf("Pick a color off the screen")
        if (panelTitles[match[1]]) return titleOf(panelTitles[match[1]])
    }
    match = text.match(/ipc call (workspaces (?:next|previous|moveNext|movePrevious)|workspaces scroll (?:up|down)|zoom (?:increase|decrease|reset)|window keepOnTop|dropdown toggle|citrix span|audio micMute)\b/)
    if (match && actionTitles[match[1]]) return titleOf(actionTitles[match[1]])
    // The workspace binds carry their number and a `||` fallback to Hyprland's
    // own dispatcher, so they need the number out of the text rather than a
    // fixed title. Nine of each: without these, eighteen of the session's
    // seventy-five shortcuts land in Other as raw command lines.
    match = text.match(/ipc call workspaces (switchTo|move) (\d+)/)
    if (match) {
        return titleOf((match[1] === "move" ? "Move window to workspace " : "Go to workspace ") + match[2],
            "workspaces")
    }
    match = text.match(/launch-default\.sh (terminal|browser|files)\b/)
    if (match) return titleOf(match[1] === "terminal" ? "Terminal" : match[1] === "browser" ? "Web browser" : "File manager")
    match = text.match(/screenshot\.sh (region|screen|window|text)\b/)
    if (match) return titleOf(match[1] === "region" ? "Screenshot of a region" : match[1] === "screen" ? "Screenshot of the screen"
        : match[1] === "text" ? "Copy text from the screen" : "Screenshot of a window")
    if (/reload-shell\.sh\b/.test(text)) return titleOf("Restart buchhwin-shell")
    if (/session-action\.sh lock\b/.test(text)) return titleOf("Lock screen")
    match = text.match(/launch-terminal\.sh\b(.*)$/)
    if (match) {
        const program = terminalProgram(match[1])
        return program.length ? titleOf(program + " in the terminal", "apps") : titleOf("Terminal")
    }
    if (/launch-alacritty\.sh\b/.test(text)) return titleOf("Alacritty", "apps")
    if (/launch-brave\.sh\b/.test(text)) return titleOf("Brave", "apps")
    if (/launch-chrome\.sh\b/.test(text)) return titleOf("Google Chrome", "apps")
    if (/launch-chromium-browser\.sh\b/.test(text)) return titleOf("Chromium", "apps")
    match = text.match(/^gtk-launch ([A-Za-z0-9._-]+)$/)
    if (match) return titleOf("Open " + match[1], "apps")
    if (/^wpctl set-volume\b.*\+$/.test(text)) return titleOf("Volume up")
    if (/^wpctl set-volume\b.*-$/.test(text)) return titleOf("Volume down")
    if (/^wpctl set-mute @DEFAULT_AUDIO_SINK@/.test(text)) return titleOf("Mute audio")
    if (/^wpctl set-mute @DEFAULT_AUDIO_SOURCE@/.test(text)) return titleOf("Mute microphone")
    if (/^brightnessctl\b.*\+$/.test(text)) return titleOf("Brightness up")
    if (/^brightnessctl\b.*-$/.test(text)) return titleOf("Brightness down")
    match = text.match(/^playerctl (play-pause|next|previous)$/)
    if (match) return titleOf(match[1] === "play-pause" ? "Play or pause" : match[1] === "next" ? "Next track" : "Previous track")
    return titleOf(text, "other", { raw: true })
}

var focusDirections = { l: "left", r: "right", u: "up", d: "down" }

// { title, group, raw } for one bind of `hyprctl -j binds`.
function describe(bind) {
    const arg = String(bind.arg || "")
    if (bind.has_description && bind.description) {
        const text = String(bind.description)
        const workspace = /^(Go to|Move window to) workspace \d+$/.test(text)
        return titleOf(text, workspace ? "workspaces" : /^Move (focus|window) (left|right|up|down)$/.test(text) ? "windows" : undefined)
    }
    switch (bind.dispatcher) {
    case "exec": return describeExec(arg)
    case "killactive": return titleOf("Close window")
    case "fullscreen": return titleOf(arg === "1" ? "Maximize" : "Fullscreen")
    case "togglefloating": return titleOf("Toggle floating")
    case "resizeactive": return titleOf("Resize window")
    case "movefocus": return titleOf("Move focus " + (focusDirections[arg] || arg), "windows")
    case "movewindow": return titleOf("Move window " + (focusDirections[arg] || arg), "windows")
    case "workspace": return titleOf("Go to workspace " + arg, "workspaces")
    case "movetoworkspace": return titleOf("Move window to workspace " + arg + " and follow", "workspaces")
    case "movetoworkspacesilent": return titleOf("Move window to workspace " + arg, "workspaces")
    case "exit": return titleOf("Exit Hyprland")
    case "submap": return titleOf(arg === "reset" ? "Give the keys back" : "Pass the keys to the window")
    case "mouse": return titleOf(arg === "movewindow" ? "Move window" : arg === "resizewindow" ? "Resize window" : arg, "windows")
    // A conf dialect's bind on the shell's own global shortcuts:
    // `buchhwin:audio.micMute` is "audio micMute".
    case "global": {
        const action = arg.indexOf(Shell.APPID + ":") === 0 ? arg.slice(Shell.APPID.length + 1).split(".").join(" ") : ""
        return actionTitles[action] ? titleOf(actionTitles[action]) : titleOf(("global " + arg).trim(), "other", { raw: true })
    }
    case "__lua": return titleOf("Lua action", "other", { raw: true })
    default: return titleOf((bind.dispatcher + " " + arg).trim(), "other", { raw: true })
    }
}

// The key of a bind as the configuration wrote it: its name, or `code:N`
// for one bound by its place on the keyboard (the drop-down terminal's key
// left of 1), which `hyprctl -j binds` reports as a keycode and no name. The
// Lua dialect reports neither for such a bind (key "", keycode 0: Settings
// showed Super and an empty cap): the shell's own binds by place are known
// by their description, and the key comes from here.
var KEYS_BY_PLACE = { "Drop-down terminal": "code:49" }
function bindKey(bind) {
    const key = String(bind && bind.key !== undefined && bind.key !== null ? bind.key : "")
    if (key.length) return key
    const code = Number(bind && bind.keycode)
    if (isFinite(code) && code > 0) return "code:" + Math.round(code)
    const known = bind && bind.has_description ? KEYS_BY_PLACE[String(bind.description || "")] : undefined
    return known || ""
}

// A release bind on the combo of a press bind is the other half of one
// gesture (the notch's drag: SUPER+ALT+left drag starts it, letting go drops
// it, round 25): one row, the press's.
// And a release bind that takes the release from nobody (non_consuming) is
// no key of its own either: it only listens (the notch's drop on any left
// button release, round 25).
function halfOfGesture(bind, binds) {
    if (bind.release === true && bind.non_consuming === true) return true
    return bind.release === true && (binds || []).some(other => other !== bind && other.release !== true
        && !other.submap && Number(other.modmask) === Number(bind.modmask) && bindKey(other) === bindKey(bind))
}

function rows(binds) {
    return (binds || []).filter(bind => !bind.submap && !halfOfGesture(bind, binds)).map(bind => {
        const mask = Number(bind.modmask) || 0
        const key = bindKey(bind)
        const info = describe(bind)
        // Alt_L with the Alt modifier (the switcher's release bind) reads "Release Alt".
        let keys = keyParts(mask, key)
        if (keys.length > 1 && keys.indexOf(keys[keys.length - 1]) < keys.length - 1) keys = keys.slice(0, -1)
        if (bind.release) keys = keys.slice(0, -1).concat(["Release " + keys[keys.length - 1]])
        return {
            modmask: mask, key: key, keys: keys, combo: keys.join("+"),
            title: info.title, group: info.group, raw: info.raw === true,
            // What the search matches besides the title.
            command: bind.dispatcher === "exec" ? String(bind.arg || "") : ""
        }
    })
}

// Several binds of one family (workspaces 1–9, arrow keys) become one row.
function family(row) {
    const key = String(row.key).toLowerCase()
    let match = row.title.match(/^(Go to workspace|Move window to workspace) (\d+)$/)
    if (match && /^\d$/.test(key)) return { id: match[1], title: match[1], kind: "digits" }
    match = row.title.match(/^(Move focus|Move window) (left|right|up|down)$/)
    if (match && arrowKeys.indexOf(key) >= 0) return { id: match[1], title: match[1], kind: "arrows" }
    if (row.title === "Resize window" && arrowKeys.indexOf(key) >= 0) return { id: row.title, title: row.title, kind: "arrows" }
    return null
}

function condense(list) {
    const result = []
    const merged = {}
    for (const row of list) {
        const info = family(row)
        if (!info) { result.push(row); continue }
        const id = info.id + "|" + row.modmask + "|" + row.group
        if (!merged[id]) {
            merged[id] = { info: info, members: [] }
            result.push(merged[id])
        }
        merged[id].members.push(row)
    }
    return result.reduce((out, item) => {
        if (!item.members) return out.concat([item])
        if (item.members.length < 2) return out.concat(item.members)
        const first = item.members[0]
        let keyText = "Arrows"
        let title = item.info.title
        if (item.info.kind === "digits") {
            const digits = item.members.map(row => Number(row.key)).sort((a, b) => a - b)
            keyText = digits[0] + "–" + digits[digits.length - 1]
            title += " " + keyText
        }
        return out.concat([Object.assign({}, first, {
            keys: modLabels(first.modmask).concat([keyText]),
            combo: modLabels(first.modmask).concat([keyText]).join("+"),
            title: title, command: ""
        })])
    }, [])
}

// [{ id, title, rows }] in group order, filtered by the search text.
function grouped(list, query) {
    const q = String(query || "").trim().toLowerCase()
    const condensed = condense(list)
    return groups.map(group => ({
        id: group.id, title: group.title,
        rows: condensed.filter(row => row.group === group.id
            && (!q.length || (row.title + " " + row.combo + " " + row.command + " " + group.title).toLowerCase().indexOf(q) >= 0))
    })).filter(group => group.rows.length > 0)
}

// A string per row that stays the same while the row does, so a Repeater can
// be keyed by them (testing.md pitfall 76, the string-key way): narrowing the
// search on Settings > Shortcuts then only takes rows away, where a model of
// the rows themselves built every row still shown again on each letter. Two
// rows that read the same (one combination bound twice) get a count.
function rowKeys(list) {
    const seen = {}
    return (list || []).map(row => {
        const base = row.group + "|" + row.combo + "|" + row.title
        seen[base] = (seen[base] || 0) + 1
        return seen[base] > 1 ? base + "#" + seen[base] : base
    })
}

// The sheet lays the groups out in columns, and a grid is the wrong tool for
// it. In a `GridLayout` every row is as tall as its tallest cell, so a group
// of three rows beside one of eleven leaves eight rows of nothing under it -
// which is what "there are a lot of gaps" describes, with Apps (3) next to
// Shell panels (11) at the top of the sheet.
//
// So the groups are dealt into columns here instead, each column packed tight
// from the top. The weight of a group is its rows plus one for its own
// heading, which is what stops four groups of one landing in a single column
// beside one group of four.
//
// **Heaviest first, not in reading order.** Walking the list in order and
// dropping each group into the shortest column sounds right and balances
// badly: the biggest group is as likely to come last as first, and by then
// there is nowhere level to put it. With the real eight groups in two columns
// that gave 14 rows against 27. Taking the heaviest first gives 19 against 22,
// and reading order is restored inside each column afterwards, so a column
// still reads top to bottom in the order the groups are declared.
//
// Empty columns are kept, so the caller can rely on the length: a sheet three
// columns wide with two groups in it still returns three.
function columnise(list, count) {
    const total = Math.max(1, Math.floor(count) || 1)
    const columns = []
    const weights = []
    for (let index = 0; index < total; index++) { columns.push([]); weights.push(0) }
    const weigh = group => ((group && group.rows) ? group.rows.length : 0) + 1
    const order = (list || []).map((group, index) => ({ group: group, index: index }))
    order.sort((a, b) => weigh(b.group) - weigh(a.group) || a.index - b.index)
    for (const entry of order) {
        let pick = 0
        for (let index = 1; index < total; index++) {
            if (weights[index] < weights[pick]) pick = index
        }
        columns[pick].push(entry)
        weights[pick] += weigh(entry.group)
    }
    return columns.map(column => column
        .sort((a, b) => a.index - b.index)
        .map(entry => entry.group))
}

// Key combinations as hyprland.lua writes them ("SUPER + SHIFT + C").
var MOD_NAMES = ["SUPER", "SHIFT", "CTRL", "ALT"]

// A combination as the configuration writes it ("SUPER + SHIFT + C"), in the
// words hints use: ["Super", "Shift", "C"], modifiers in display order and
// keys named as on the sheet (keyParts).
function comboParts(combo) {
    const parts = String(combo || "").split("+").map(part => part.trim()).filter(part => part.length)
    const mods = parts.filter(part => MOD_NAMES.indexOf(part.toUpperCase()) >= 0).map(part => part.toUpperCase())
    const keys = parts.filter(part => MOD_NAMES.indexOf(part.toUpperCase()) < 0)
    return keys.length ? keyParts(modmask(mods), keys.join("+")) : []
}

// The same as one hint: "Super + Shift + C", or "Super+Shift+C" compact.
function comboLabel(combo, compact) {
    return comboParts(combo).join(compact ? "+" : " + ")
}
