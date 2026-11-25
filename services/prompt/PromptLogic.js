.pragma library

// The Starship prompt in the shell's accent (PromptService): a copy of the
// user's own starship.toml whose [os] and [directory] styles - the Arch logo
// and the home symbol in front of the path - take the accent. Only those two
// `style` values change; the rest of the file is the user's, line for line.
// The user's file itself is never written (it may live in a dotfiles repo of
// its own), and outside this session nothing reads the copy.

var TABLES = ["os", "directory"]
// Starship's style words that are not a colour; kept as they were.
var MODIFIERS = ["bold", "italic", "underline", "dimmed", "inverted", "blink", "hidden", "strikethrough"]

// Where the user's own file is: one they pointed STARSHIP_CONFIG at before
// the session set it (hypr/hyprland.lua keeps it in BUCHHWIN_STARSHIP_SOURCE),
// a STARSHIP_CONFIG that is not the copy, else Starship's own place - in the
// home directory, not XDG_CONFIG_HOME (Starship does not read that).
function sourcePath(kept, starshipConfig, copy, home) {
    if (typeof kept === "string" && kept.length) return kept
    if (typeof starshipConfig === "string" && starshipConfig.length && starshipConfig !== copy) return starshipConfig
    return home + "/.config/starship.toml"
}

// A style with the accent as its colour: its modifiers and a background
// (`bg:`) stay, any foreground colour goes.
function styleWith(style, accent) {
    const kept = [], back = []
    for (const word of String(style).trim().split(/\s+/)) {
        const lower = word.toLowerCase()
        if (MODIFIERS.indexOf(lower) >= 0) {
            if (kept.indexOf(lower) < 0) kept.push(lower)
        } else if (lower.indexOf("bg:") === 0) {
            back.push(word)
        }
    }
    return kept.concat([accent], back).join(" ")
}

// The delimiter of a multi-line string a line opens or closes, or "": the
// prompt's `format = """ ... """` holds `$os` and `$directory`, and nothing
// inside such a string is a table header.
function multiLineDelimiter(line) {
    for (const mark of ['"""', "'''"]) {
        if (line.split(mark).length % 2 === 0) return mark
    }
    return ""
}

// `text` (the user's starship.toml) with the accent in the two tables'
// styles; `note` a comment line put on top (or none). A table without a
// style gets one in bold, Starship's own weight for both; a table that is
// not there stays away. An accent that is no #rrggbb leaves every style as
// it is. Not a string in: null out.
function derive(text, accent, note) {
    if (typeof text !== "string") return null
    const colour = typeof accent === "string" && /^#[0-9a-f]{6}$/i.test(accent) ? accent.toLowerCase() : ""
    const lines = text.split("\n")
    const out = typeof note === "string" && note.length ? ["# " + note] : []
    let table = ""
    let header = -1
    let styled = false
    let open = ""
    function closeTable() {
        if (table.length && !styled && colour.length)
            out.splice(header + 1, 0, 'style = "' + styleWith("bold", colour) + '"')
        table = ""
    }
    for (const line of lines) {
        if (open.length) {
            if (line.split(open).length % 2 === 0) open = ""
            out.push(line)
            continue
        }
        const head = /^\s*(\[\[?)\s*([^\]]*?)\s*\]\]?\s*(#[^\r]*)?\r?$/.exec(line)
        if (head) {
            closeTable()
            const name = head[2].replace(/^"(.*)"$/, "$1").replace(/^'(.*)'$/, "$1")
            if (head[1] === "[" && TABLES.indexOf(name) >= 0) {
                table = name
                header = out.length
                styled = false
            }
            out.push(line)
            continue
        }
        const style = table.length ? /^(\s*style\s*=\s*)("(?:[^"\\]|\\.)*"|'[^']*')(\s*(?:#.*)?\r?)$/.exec(line) : null
        if (style) {
            styled = true
            out.push(colour.length ? style[1] + '"' + styleWith(style[2].slice(1, -1), colour) + '"' + style[3] : line)
            continue
        }
        open = multiLineDelimiter(line)
        out.push(line)
    }
    closeTable()
    return out.join("\n")
}
