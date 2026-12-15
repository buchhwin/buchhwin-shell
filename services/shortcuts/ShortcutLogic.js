.pragma library
.import "ShellShortcuts.js" as Shell
.import "../launcher/LaunchLogic.js" as Launch
.import "../hypr/HyprCommands.js" as Hypr

// Settings > Shortcuts: readable rows from `hyprctl -j binds` and the user's
// own shortcuts in ~/.config/buchhwin-shell/shortcuts.json. Legacy configs
// report the dispatcher and argument, which are turned into titles here; the
// Lua config reports `__lua` with a reference number instead, so
// hypr/hyprland.lua gives every bind a `description` with the same titles.
// Custom shortcuts are bound with the description "Custom: …", which is how
// the shell recognises its own binds. Unit tested (tests/qml/ShortcutTest.qml).

var customPrefix = "Custom: "

var groups = [
    { id: "apps", title: "Apps" },
    { id: "custom", title: "Custom" },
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
    "Emoji picker": "panels", "Wallpaper picker": "panels", "Profiles": "panels", "Dock": "panels",
    "Start menu": "panels", "Display switcher": "panels",
    "All keyboard shortcuts": "panels", "Pick a color off the screen": "panels",
    "Desktop mode: bar, notch, none": "workspaces", "Next profile": "workspaces",
    "Dashboard": "panels", "Session menu": "panels", "Overview": "panels", "Clipboard history": "panels",
    "Layout editor": "panels", "Notch as a bar": "panels",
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
    "Keep window on top": "windows", "Minimize window": "windows", "Restore minimized window": "windows",
    "Pass the keys to the window": "windows", "Give the keys back": "windows",
    "Drop-down terminal": "apps",
    "Zoom in": "system", "Zoom out": "system", "Reset zoom": "system", "Color filter on or off": "system",
    "Spread Citrix over the screens": "windows",
    "Push to talk (hold)": "system", "Caps Lock message": "system"
}

// The shell actions that are no panel, by what they do: a custom shortcut's
// title (shellTitle) and the conf dialect's rows (describeExec), which carry
// no description.
var actionTitles = {
    "workspaces next": "Next workspace", "workspaces previous": "Previous workspace",
    "workspaces moveNext": "Move window to the next workspace",
    "workspaces movePrevious": "Move window to the previous workspace",
    "workspaces scroll down": "Next workspace", "workspaces scroll up": "Previous workspace",
    "zoom increase": "Zoom in", "zoom decrease": "Zoom out", "zoom reset": "Reset zoom",
    "colorFilter toggle": "Color filter on or off", "window keepOnTop": "Keep window on top",
    "window minimize": "Minimize window", "window restore": "Restore minimized window",
    "dropdown toggle": "Drop-down terminal", "citrix span": "Spread Citrix over the screens",
    "audio micMute": "Mute microphone", "audio talk": "Push to talk (hold)", "osd capsLock": "Caps Lock message"
}

var panelTitles = {
    launcher: "Launcher", controlCenter: "Control center", settings: "Settings", notifications: "Notification center",
    dashboard: "Dashboard", powerMenu: "Session menu", overview: "Overview", clipboard: "Clipboard history",
    editor: "Layout editor", emoji: "Emoji picker", wallpaperPicker: "Wallpaper picker",
    profile: "Profiles", shortcuts: "All keyboard shortcuts", dock: "Dock", startMenu: "Start menu", displays: "Display switcher"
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

function modNames(mask) {
    return modifiers.filter(item => (mask & item.bit) !== 0).map(item => item.name)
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

function comboText(mask, key) {
    return keyParts(mask, key).join("+")
}

// Same combination as Hyprland compares it (keys are case-insensitive).
function sameCombo(bind, mask, key) {
    return bind.modmask === mask && String(bind.key).toLowerCase() === String(key).toLowerCase()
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
        if (match[1] === "kbdBacklight") return titleOf(match[2] === "up" ? "Keyboard light up"
            : match[2] === "down" ? "Keyboard light down" : "Keyboard light on or off")
        if (match[1] === "colorPicker") return titleOf("Pick a color off the screen")
        if (match[1] === "desktop") return titleOf("Desktop mode: bar, notch, none")
        if (match[1] === "profile" && match[2] === "cycle") return titleOf("Next profile")
        if (panelTitles[match[1]]) return titleOf(panelTitles[match[1]])
    }
    match = text.match(/ipc call (workspaces (?:next|previous|moveNext|movePrevious)|workspaces scroll (?:up|down)|zoom (?:increase|decrease|reset)|colorFilter toggle|window keepOnTop|window minimize|window restore|dropdown toggle|citrix span|audio micMute)\b/)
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
        if (text.indexOf(customPrefix) === 0) return titleOf(text.slice(customPrefix.length), "custom")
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
    // The conf dialect's binds on the shell's own global shortcuts (push to
    // talk, Caps Lock's message): `buchhwin:audio.talk` is "audio talk".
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

// Rows for the overview; custom shortcuts from the store take their titles
// from `labelFor(entry)` (app name or command).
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

function rows(binds, custom, labelFor) {
    return (binds || []).filter(bind => !bind.submap && !halfOfGesture(bind, binds)).map(bind => {
        const mask = Number(bind.modmask) || 0
        const key = bindKey(bind)
        const entry = (custom || []).find(item => sameCombo(bind, modmask(item.mods), item.key))
        const info = entry ? titleOf(labelFor ? labelFor(entry) : entryLabel(entry), "custom") : describe(bind)
        // Alt_L with the Alt modifier (the switcher's release bind) reads "Release Alt".
        let keys = keyParts(mask, key)
        if (keys.length > 1 && keys.indexOf(keys[keys.length - 1]) < keys.length - 1) keys = keys.slice(0, -1)
        if (bind.release) keys = keys.slice(0, -1).concat(["Release " + keys[keys.length - 1]])
        return {
            modmask: mask, key: key, keys: keys, combo: keys.join("+"),
            title: info.title, group: info.group, raw: info.raw === true,
            // What the search matches besides the title: a Lua bind cannot
            // say what it runs, so a custom one offers its app id or command.
            command: bind.dispatcher === "exec" ? String(bind.arg || "") : entry ? entryLabel(entry) : ""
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

// Custom shortcuts ------------------------------------------------------------

function validKey(key) {
    return /^[A-Za-z0-9_]+$/.test(String(key || ""))
}

// Keys that make sense without a modifier (anything else would stop typing).
function standaloneKey(key) {
    return /^(F([1-9]|1\d|2[0-4])|XF86\w+|Print|Pause|Menu|Insert|Scroll_Lock)$/i.test(String(key))
}

function comboError(mods, key) {
    if (!validKey(key)) return "Press a key combination"
    if (!(mods || []).length && !standaloneKey(key)) return "Add Super, Ctrl or Alt to this key"
    if ((mods || []).length === 1 && mods[0] === "SHIFT" && !standaloneKey(key)) return "Add Super, Ctrl or Alt to this key"
    return ""
}

function commandError(command) {
    const text = String(command || "").trim()
    if (!text.length) return "Enter a command"
    if (/[\x00-\x1f]/.test(text)) return "Commands must be on one line"
    if (text.indexOf(";") >= 0) return "Use && instead of ; or put the commands in a script"
    if (text.length > 400) return "The command is too long"
    return ""
}

// A desktop id as a bind can carry it. The command line quotes it
// (shellWord), so a space or a `$` is fine: the three Citrix entries here are
// "Citrix_subscribed_XenApp 7.x.RDS-Buchhwin $S101-255" and the like, and
// were refused. Not a control character or `;` (a bind line holds
// neither), not a `/` (no desktop id has one) and no `-` first
// (launch-app.sh would take the id for one of its options).
function validAppId(id) {
    return typeof id === "string" && /^[^\x00-\x1f\x7f;\/-][^\x00-\x1f\x7f;\/]{0,254}$/.test(id)
}

// { mods, key, app }, { mods, key, shell } (a shell action from
// ShellShortcuts.BINDABLE: "startMenu key") or { mods, key, command }. A
// shortcut stored as "startMenu toggle" (offered for a few hours once)
// is read as the key's action.
function normalizeEntry(item) {
    if (!item || typeof item !== "object" || !Array.isArray(item.mods)) return null
    const mods = modifiers.map(mod => mod.name).filter(name => item.mods.map(mod => String(mod).toUpperCase()).indexOf(name) >= 0)
    if (item.mods.length !== mods.length || comboError(mods, item.key)) return null
    const key = String(item.key)
    if (typeof item.app === "string" && validAppId(item.app)) return { mods: mods, key: key, app: item.app }
    const shell = item.shell === "startMenu toggle" ? "startMenu key" : item.shell
    if (typeof shell === "string" && Shell.bindable(shell)) return { mods: mods, key: key, shell: shell }
    if (typeof item.command === "string" && !commandError(item.command)) return { mods: mods, key: key, command: item.command.trim() }
    return null
}

// What a shell action is called on the sheet and in the list: the panel it
// opens ("startMenu key" is "Start menu"), or what it does ("citrix span").
function shellTitle(action) {
    const text = String(action || "").trim().split(/\s+/).join(" ")
    if (Object.prototype.hasOwnProperty.call(actionTitles, text)) return actionTitles[text]
    const target = text.split(" ")[0]
    return Object.prototype.hasOwnProperty.call(panelTitles, target) ? panelTitles[target] : String(action || "")
}

// The shell actions Settings > Shortcuts offers, as { value, label }.
function shellActions() {
    return Shell.BINDABLE.map(action => ({ value: action, label: shellTitle(action) }))
}

function parseStore(text) {
    let data = null
    try { data = JSON.parse(text) } catch (error) { return [] }
    const list = data && Array.isArray(data.custom) ? data.custom : []
    const result = []
    for (const item of list) {
        const entry = normalizeEntry(item)
        if (entry && !result.some(other => sameCombo({ modmask: modmask(other.mods), key: other.key }, modmask(entry.mods), entry.key)))
            result.push(entry)
    }
    return result
}

function serializeStore(list) {
    return JSON.stringify({ configVersion: 1, custom: list }, null, 2) + "\n"
}

// Whether a read of shortcuts.json is news. Before the first read every
// answer is; after it, not an empty read (the file caught while it is being
// replaced) and not the text this shell wrote last, which the watch reads
// back after every save (docs/testing.md, pitfall 77): parsed again it handed
// out a new list, rebuilt every row and ran one more `hyprctl -j binds`.
function storeReadIsNews(loaded, text, written) {
    if (!loaded) return true
    const value = String(text || "")
    return value.trim().length > 0 && value !== written
}

function entryLabel(entry) {
    return entry.app ? entry.app : entry.shell ? shellTitle(entry.shell) : entry.command
}

function comboOf(entry) {
    return comboText(modmask(entry.mods), entry.key)
}

// One word of a bind's command line for sh: bare when it is plain, else in
// single quotes. A `$` goes outside them as "$": the conf dialect writes
// `$NAME` as `${NAME}` (HyprCommands.legacyExec), which sh reads the same only
// outside single quotes - inside them the Citrix entry's "$S101-255" would
// have arrived as "${S101-255}".
function shellWord(word) {
    const text = String(word)
    if (/^[A-Za-z0-9_\/.,:=@%+-]+$/.test(text)) return text
    return "'" + text.replace(/'/g, "'\\''").replace(/\$/g, "'\"$\"'") + "'"
}

// A launch context (LaunchLogic: { command, workingDirectory }) as the one
// line a bind runs through `sh -c`.
function commandLine(context) {
    const line = context.command.map(shellWord).join(" ")
    return context.workingDirectory ? "cd -- " + shellWord(context.workingDirectory) + " && " + line : line
}

// What a custom shortcut runs. An app starts the way the launcher starts it
// (LaunchLogic.launchContext): a web app or a browser through its session
// launcher (launch-brave.sh: the wallet and --password-store, testing.md
// pitfalls 32 and 98), a Terminal=true entry in the session's terminal
// (launch-terminal.sh - GLib knows no terminal installed here, so gtk-launch
// started nothing), anything else in a unit of its own (launch-app.sh). It
// was a bare `gtk-launch ID`, past all three. Only an id the desktop entries
// do not know (yet) keeps gtk-launch, in launch-app.sh's unit.
// `start`: { app (the DesktopEntry, or null), overrides (LauncherService.
// appOverrides), script (name -> path in scripts/) }. A shell action runs no
// command (globalBind); this names what its bind sends.
function commandFor(entry, start) {
    const how = start || {}
    if (entry.shell) return "global " + Shell.shortcutName(entry.shell)
    if (!entry.app) return entry.command
    const script = typeof how.script === "function" ? how.script : name => name
    const context = how.app ? Launch.launchContext(how.app, how.overrides || {}, script) : null
    return commandLine(context || { command: [script("launch-app.sh"), entry.app, "gtk-launch", entry.app] })
}

// A shell action's bind: the global shortcut itself, the way hypr/
// hyprland.lua's `shell("…")` binds send theirs - pressed and released like
// any key, so the shell acts on the press. Not `exec hyprctl dispatch
// global`: a dispatch from outside sends only one of the two, and which one
// is Hyprland's to say. { legacy, legacyEmpty, lua } for HyprCompat, checked
// by HyprCommands' own rules.
function globalBind(entry) {
    const combo = Hypr.bindCombo(entry.mods, entry.key)
    const name = Shell.shortcutName(entry.shell)
    const label = descriptionFor(entry)
    if (!Shell.bindable(entry.shell) || /[,;#$\x00-\x1f]/.test(label)) throw new Error("invalid shell shortcut")
    return {
        legacy: "keyword bindd " + combo.mods.join(" ") + "," + combo.key + "," + label + ",global," + name,
        legacyEmpty: [],
        lua: "hl.bind(" + Hypr.luaString(combo.mods.concat([combo.key]).join(" + ")) + ", hl.dsp.global(" + Hypr.luaString(name)
            + "), { description = " + Hypr.luaString(label) + " })"
    }
}

// Bind description; the prefix marks the shell's own binds. Hyprlang
// separators and variables are replaced so the legacy form stays intact.
function descriptionFor(entry) {
    const text = entryLabel(entry).replace(/[,;#$\x00-\x1f]/g, " ").replace(/\s+/g, " ").trim()
    return customPrefix + (text.length > 60 ? text.slice(0, 59) + "…" : text)
}

// Title of the bind already using this combination, or "".
function conflictFor(binds, mods, key) {
    const mask = modmask(mods)
    const bind = (binds || []).find(item => !item.submap && sameCombo(item, mask, key))
    return bind ? describe(bind).title : ""
}

function ownBind(bind) {
    return bind.has_description === true && String(bind.description || "").indexOf(customPrefix) === 0
}

// What to change so Hyprland matches the store: remove stale own binds (never
// a combination that another bind also uses), add missing ones, and report
// entries whose combination is taken by a bind from the config.
// `upToDate(entry)`: whether the bind an entry has runs what the entry would
// run now. A bind cannot say (a Lua bind reports `__lua`), so the service
// remembers what it bound; one made by an older shell, or before the app's
// desktop entry was read, is bound again. Without it a bind with the right
// description counts as current.
function syncPlan(binds, custom, upToDate) {
    const fresh = typeof upToDate === "function" ? upToDate : () => true
    const active = (binds || []).filter(bind => !bind.submap)
    const wanted = (custom || []).map(entry => ({ entry: entry, mask: modmask(entry.mods), description: descriptionFor(entry),
                                                  fresh: fresh(entry) }))
    const unbind = []
    const bind = []
    const conflicts = []
    for (const current of active.filter(ownBind)) {
        const keep = wanted.some(item => sameCombo(current, item.mask, item.entry.key) && item.description === current.description
                                         && item.fresh)
        const foreign = active.some(other => !ownBind(other) && sameCombo(other, current.modmask, current.key))
        if (!keep && !foreign && !unbind.some(item => sameCombo({ modmask: modmask(item.mods), key: item.key }, current.modmask, current.key)))
            unbind.push({ mods: modNames(current.modmask), key: current.key })
    }
    for (const item of wanted) {
        const same = active.filter(current => sameCombo(current, item.mask, item.entry.key))
        if (same.some(current => !ownBind(current))) conflicts.push(comboOf(item.entry))
        else if (!item.fresh || !same.some(current => current.description === item.description)) bind.push(item.entry)
    }
    return { unbind: unbind, bind: bind, conflicts: conflicts }
}

// Default key combinations --------------------------------------------------

// What each built-in shortcut sits on *by default*, read out of
// `hypr/hyprland.lua`.
//
// It has to be read rather than asked for. With a Lua configuration every bind
// is a closure, so `hyprctl -j binds` answers `dispatcher: "__lua"` and an
// internal index: the *name* of a shortcut is readable from outside, the
// *action* is not, and neither is the combination it started on once it has
// been moved. The configuration is therefore the only place that knows, and
// the string has to match it exactly - which is why this reads the file rather
// than rebuilding the combination from a modmask and hoping the spelling and
// the order of the modifiers agree.
//
// Descriptions are deliberately **not** the key: four bindings are called
// "Resize window".
// One spelling to compare two combinations by. The configuration writes
// "SUPER + D" and "Print"; `hyprctl -j binds` answers a modmask and "D" or
// "PRINT". Neither the case nor the order of the modifiers can be relied on,
// so both sides are reduced to sorted modifiers plus an upper-case key.
// Measured against the real configuration: all 56 built-in bindings match this
// way, and none of them matched by order or by description.
var MOD_NAMES = ["SUPER", "SHIFT", "CTRL", "ALT"]

function canonicalCombo(text) {
    const parts = String(text || "").split("+").map(part => part.trim().toUpperCase()).filter(part => part.length)
    const mods = parts.filter(part => MOD_NAMES.indexOf(part) >= 0).sort()
    const keys = parts.filter(part => MOD_NAMES.indexOf(part) < 0)
    return mods.concat(keys).join("+")
}

// The same, from what the compositor reports.
function canonicalBind(modmask, key) {
    const mask = Number(modmask) || 0
    const mods = []
    if (mask & 64) mods.push("SUPER")
    if (mask & 1) mods.push("SHIFT")
    if (mask & 4) mods.push("CTRL")
    if (mask & 8) mods.push("ALT")
    return mods.sort().concat([String(key || "").toUpperCase()]).join("+")
}

function parseDefaults(text) {
    const result = []
    const pattern = /hl\.bind\(keyFor\("([^"]+)"\)[\s\S]*?description\s*=\s*"([^"]*)"/g
    let match
    while ((match = pattern.exec(String(text || ""))) !== null) {
        const combo = match[1].trim()
        if (!combo.length || result.some(item => item.combo === combo)) continue
        // `combo` verbatim, because hyprland.lua looks the override up by the
        // exact string it wrote; `canon` for comparing against a live bind.
        result.push({ combo: combo, canon: canonicalCombo(combo), description: match[2] })
    }
    return result
}

// `default = replacement` per line, the format hyprland.lua parses by hand.
// Comments and blank lines are ignored on both sides, so a file a person has
// edited survives a round trip through the shell.
function parseKeyOverrides(text) {
    const result = {}
    for (const line of String(text || "").split("\n")) {
        if (/^\s*#/.test(line)) continue
        const match = line.match(/^\s*([^=]+?)\s*=\s*(.+?)\s*$/)
        if (!match) continue
        const from = match[1].trim(), to = match[2].trim()
        if (from.length && to.length) result[from] = to
    }
    return result
}

// Where a built-in shortcut sits now, by the combination hyprland.lua starts
// it on: the user's move if there is one - the same lookup as keyFor() there.
function currentCombo(overrides, combo) {
    const wanted = (overrides || {})[combo]
    return typeof wanted === "string" && wanted.trim().length ? wanted.trim() : String(combo || "")
}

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

function serializeKeyOverrides(map) {
    const lines = ["# buchhwin-shell: where a shortcut sits, written by Settings > Shortcuts.",
                   "# One `default = replacement` per line. What a shortcut does stays in",
                   "# hypr/hyprland.lua; this file only moves it."]
    for (const from of Object.keys(map || {}).sort()) {
        const to = String(map[from] || "").trim()
        if (to.length && to !== from) lines.push(from + " = " + to)
    }
    return lines.join("\n") + "\n"
}

// Key capture ----------------------------------------------------------------

// Qt key codes (Qt::Key) → keysym names Hyprland understands.
var qtNames = {
    0x01000001: "Tab", 0x01000002: "Tab", 0x01000003: "BackSpace", 0x01000004: "Return", 0x01000005: "Return",
    0x01000006: "Insert", 0x01000007: "Delete", 0x01000008: "Pause", 0x01000009: "Print", 0x01000010: "Home",
    0x01000011: "End", 0x01000012: "Left", 0x01000013: "Up", 0x01000014: "Right", 0x01000015: "Down",
    0x01000016: "Prior", 0x01000017: "Next", 0x01000055: "Menu", 0x20: "space",
    0x2c: "comma", 0x2d: "minus", 0x2e: "period", 0x2f: "slash", 0x3b: "semicolon", 0x3c: "less", 0x3d: "equal",
    0x3e: "greater", 0x5b: "bracketleft", 0x5c: "backslash", 0x5d: "bracketright", 0x27: "apostrophe",
    0x60: "grave", 0x23: "numbersign", 0x2b: "plus", 0x2a: "asterisk",
    0xc4: "adiaeresis", 0xd6: "odiaeresis", 0xdc: "udiaeresis", 0xdf: "ssharp",
    0x01000070: "XF86AudioLowerVolume", 0x01000071: "XF86AudioMute", 0x01000072: "XF86AudioRaiseVolume",
    0x01000080: "XF86AudioPlay", 0x01000081: "XF86AudioStop", 0x01000082: "XF86AudioPrev", 0x01000083: "XF86AudioNext",
    0x01000085: "XF86AudioPause", 0x01000086: "XF86AudioPlay", 0x010000b2: "XF86MonBrightnessUp",
    0x010000b3: "XF86MonBrightnessDown"
}
// Shift, Control, Meta, Alt, CapsLock, NumLock, ScrollLock, Super, Hyper, AltGr.
var qtModifierKeys = [0x01000020, 0x01000021, 0x01000022, 0x01000023, 0x01000024, 0x01000025, 0x01000026,
                      0x01000053, 0x01000054, 0x01000056, 0x01000057, 0x01001103]

// { cancel } for Escape, { waiting } while only modifiers are held,
// { mods, key } for a combination, { unsupported } otherwise. Shifted
// number-row symbols fall back to the digit through the xkb keycode.
function captureKey(qtKey, qtModifiers, nativeScanCode) {
    const mods = []
    if (qtModifiers & 0x10000000) mods.push("SUPER")
    if (qtModifiers & 0x04000000) mods.push("CTRL")
    if (qtModifiers & 0x08000000) mods.push("ALT")
    if (qtModifiers & 0x02000000) mods.push("SHIFT")
    if (qtKey === 0x01000000 && !mods.length) return { cancel: true }
    if (qtModifierKeys.indexOf(qtKey) >= 0) return { waiting: true, mods: mods }
    let key = ""
    if ((qtKey >= 0x41 && qtKey <= 0x5a) || (qtKey >= 0x30 && qtKey <= 0x39)) key = String.fromCharCode(qtKey)
    else if (qtKey >= 0x01000030 && qtKey <= 0x01000047) key = "F" + (qtKey - 0x01000030 + 1)
    else if (nativeScanCode >= 10 && nativeScanCode <= 19 && mods.indexOf("SHIFT") >= 0) key = String((nativeScanCode - 9) % 10)
    else key = qtNames[qtKey] || ""
    return key.length ? { mods: mods, key: key } : { unsupported: true, mods: mods }
}
