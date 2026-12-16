import Quickshell
import QtQuick
import "Harness.js" as T

// The pattern DockService's pins are resolved with (entriesRevision), with
// stand-ins: DesktopEntries.byId() notifies no binding when the entries
// arrive; a binding that also reads a revision the service moves on every
// scan resolves again.
ShellRoot {
    id: root

    // The entries as DesktopEntries holds them: filled without telling anyone.
    property var entries: ({ map: {} })
    function byId(id) { return entries.map[id] || null }
    property int revision: 0
    // How often each binding ran, kept where writing it notifies nothing.
    property var runs: ({ plain: 0, revised: 0 })
    readonly property var plain: { root.runs.plain += 1; return root.byId("org.kde.dolphin") }
    readonly property var revised: { root.runs.revised += 1; const unused = root.revision; return root.byId("org.kde.dolphin") }

    Component.onCompleted: {
        T.eq(root.plain, null, "no entries yet")
        root.entries.map["org.kde.dolphin"] = { id: "org.kde.dolphin" }
        const plainBefore = root.runs.plain
        root.revision += 1
        T.eq(root.revised !== null && root.revised.id, "org.kde.dolphin", "a binding that reads the revision resolves again")
        T.eq(root.runs.plain, plainBefore, "one that does not never does")
        T.eq(root.plain, null, "and keeps what it found before the scan")
        T.finish("DockEntriesTest")
    }
}
