pragma Singleton
import Quickshell

// One glyph per action or direction, so a meaning never gets two glyphs. Data
// icons (weather, battery level, volume) stay with the service that knows them.
Singleton {
    // Doing something
    readonly property string add: "󰐕"
    readonly property string remove: "󰆴"          // deletes for good
    readonly property string close: "󰅖"           // closes or dismisses, never deletes
    readonly property string reset: "󰑓"
    readonly property string refresh: "󰑐"
    readonly property string copy: "󰅌"
    readonly property string search: "󰍉"
    // Outlined, to match the power ring beside it in headers.
    readonly property string settings: "󰢻"
    // Settings as an app: the filled cog on its dock tile, among app icons.
    readonly property string settingsApp: "󰒓"
    readonly property string location: "󰍎"
    readonly property string folder: "󰉋"
    // Arranging tiles, cards and widgets; renaming or editing is `modify`.
    readonly property string arrange: "\u{f11d9}"
    // The control center, wherever something opens it.
    readonly property string controlCenter: "\u{f056e}"
    // Changing something that is already there (renaming, editing an event): a pencil.
    readonly property string modify: "󰏫"
    // Showing a password and hiding it again: the open eye and the closed one.
    readonly property string reveal: "󰈈"
    readonly property string conceal: "󰈉"

    // Playing something
    readonly property string play: "󰐊"
    readonly property string pause: "󰏤"
    readonly property string previous: "󰒮"
    readonly property string next: "󰒭"

    // Saying something
    readonly property string check: "󰄬"
    readonly property string warning: "󰀦"
    readonly property string busy: "󰔟"
    // The mark after a name that has more to say: outlined, since it is a hover target, not a button.
    readonly property string info: "󰋼"

    // Going somewhere
    readonly property string back: "󰅁"
    readonly property string forward: "󰅂"         // one more page of this panel
    readonly property string collapse: "󰅀"
    readonly property string raise: "\u{f0143}"        // the other way from collapse
    readonly property string leavesPanel: "󰏌"     // opens Settings instead

    // Things. A generic window (no preview yet, none open).
    readonly property string window: "󰖲"
    // The launcher's own: its "All" category.
    readonly property string apps: "󰀻"
    // A computer, as a Bluetooth device that is one.
    readonly property string computer: "\u{f07c0}"
    // A screen: the Displays page, and a wired connection shown as a glyph.
    readonly property string monitor: "\u{f0379}"
    // The dock: a row of apps on a base.
    readonly property string dock: "\u{f1888}"
    // Pinning an app to the dock and the launcher.
    readonly property string pin: "󰐃"
    readonly property string unpin: "󰐄"
    // Sending a reply, and stopping what runs (a timer).
    readonly property string send: "\u{f048a}"
    readonly property string stop: "\u{f04db}"
    // Joining a meeting: a camera with a person, since the plain camera means videos.
    readonly property string join: "\u{f0919}"

    // Leaving the session, and what is locked (also a secured network or encrypted drive).
    readonly property string lock: "󰍁"
    readonly property string unlock: "󰍀"
    // A security key (FIDO2): a shield with a key, unlike the bare key of a passphrase.
    readonly property string securityKey: "\u{f0bc4}"
    // The fingerprint reader, wherever it is offered or asks.
    readonly property string fingerprint: "\u{f0237}"
    // Caps Lock on while a password is typed.
    readonly property string capsLock: "\u{f0632}"
    // Sending what was typed to be checked (the lock's password).
    readonly property string submit: "\u{f0054}"
    // Stay awake: the coffee cup.
    readonly property string stayAwake: "\u{f0176}"
    // Font Awesome's outlined crescent: mdi has only a filled moon, which clashes with the line glyphs.
    readonly property string suspend: "\u{f186}"
    readonly property string logout: "󰍃"
    readonly property string reboot: "󰜉"
    readonly property string poweroff: "󰐥"
    // The battery as a subject, not a level (PowerService has those). Font Awesome's,
    // lying down like the drawn capsule; mdi's stand upright.
    readonly property string battery: "\u{f240}"
}
