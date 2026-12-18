.pragma library

// DBusMenu marks a mnemonic with "_" and writes a real underscore as "__": the marker goes, a pair
// becomes one underscore ("snake__case" stays "snake_case").
function label(text) {
    return String(text === undefined || text === null ? "" : text)
        .replace(/__|_(?=\S)/g, match => match === "__" ? "_" : "")
}

// The submenu stack's moves. Back pops a level, and at the top the menu is done.
function back(stack) {
    return stack.length ? { stack: stack.slice(0, -1), done: false } : { stack: stack, done: true }
}

// A chosen entry: a submenu opens on the stack under its label, a leaf is triggered and the menu
// is done; a disabled entry or a separator does nothing.
function choose(stack, entry) {
    if (!entry || entry.isSeparator || !entry.enabled) return { stack: stack, trigger: false, done: false }
    if (entry.hasChildren) return { stack: stack.concat([{ handle: entry, text: label(entry.text) }]), trigger: false, done: false }
    return { stack: stack, trigger: true, done: true }
}
