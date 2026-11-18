.pragma library

// Shown or hidden at a screen edge: the rule the dock (shell/dock/Dock.qml)
// and an auto-hidden notch (shell/notch/Notch.qml) share. Arithmetic on a
// plain state object, so both surfaces and the tests ask it the same thing.

// Shown or not. Fullscreen hides it whatever else; a drag, an open menu (or
// anything else that must keep it: an expanded notch, a display in it, a
// panel out of it, the layout editor) and the keyboard keep it; "always"
// shows it; the pointer at the edge (`pointer`: held there long enough, or
// still on the surface) and the key show it; intellihide shows it while no
// window touches it; "hidden" (the edge or the key alone) hides it otherwise.
function wantRevealed(state) {
    const s = state || {}
    if (!s.enabled || s.fullscreen) return false
    if (s.dragging || s.menuOpen || s.keyboard) return true
    if (s.mode === "always") return true
    if (s.pointer || s.hotkey) return true
    return s.mode === "intellihide" ? !s.covered : false
}

// Where input lands: nowhere under a fullscreen window, the body while shown,
// a thin strip at the edge while hidden - unless the surface reserves its
// room, where nothing else could be under it anyway.
function maskKind(state) {
    const s = state || {}
    if (!s.active) return "none"
    // A drag on it keeps the whole surface: a pointer that left the body
    // would be a leave, and Qt cancels the drag at a leave.
    if (s.dragging) return "window"
    if (s.revealed) return "body"
    return s.reserves ? "none" : "strip"
}
