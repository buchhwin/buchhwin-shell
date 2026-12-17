.pragma library

// Is a screen actually covered by a fullscreen window? The workspace's `hasfullscreen` is wrong
// twice: it is true for maximized windows too, and a client that releases its own fullscreen drops to
// maximized (fullscreen=1, hasfullscreen still true), so anything hidden behind it stays hidden.
// Hyprland's `fullscreen` field would do, but `lastIpcObject` is only filled by `refreshToplevels`; the
// window's Wayland state is the honest source.

// True when one of `windows` ({ workspace, fullscreen }, plain values for the tests) sits on
// workspace `workspaceId` and is really fullscreen. An unknown state is not fullscreen: it must not
// hide the shell.
function hasFullscreenWindow(windows, workspaceId) {
    if (workspaceId === null || workspaceId === undefined) return false
    const wanted = Number(workspaceId)
    for (const window of windows || []) {
        if (!window || window.workspace === null || window.workspace === undefined) continue
        if (Number(window.workspace) !== wanted) continue
        if (window.fullscreen === true) return true
    }
    return false
}
