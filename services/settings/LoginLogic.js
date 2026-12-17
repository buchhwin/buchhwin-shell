.pragma library

// A zero-width space after each "/" lets a long path wrap at a folder; only the display changes,
// what is copied is the command itself.
function shown(command) {
    return String(command === undefined || command === null ? "" : command).replace(/(\S)\/(?=[^\s\/])/g, "$1/\u200B")
}
