.pragma library

// A command as Settings shows it (About's health findings): a break allowed
// after each "/" inside a path (a zero-width space), so an absolute path
// wraps at a folder: without one in the ~85 characters, the monospace line
// broke in the middle of a name. Shown only: what is copied is the command
// itself. (The login screen's install commands it was made for went with
// that section in round 26: install/system-install.sh --sddm-theme.)
function shown(command) {
    return String(command === undefined || command === null ? "" : command).replace(/(\S)\/(?=[^\s\/])/g, "$1/\u200B")
}
