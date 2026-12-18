import Quickshell
import QtQuick
import qs.theme
import qs.shell.components
import "Harness.js" as T

// ListRow's trailing slot takes the room of the controls it shows, not of hidden ones: an
// open network's row (its padlock hidden) keeps its title as wide as a row with nothing
// trailing, and a control shown again gets its room and gap back.
ShellRoot {
    id: root
    FloatingWindow {
        visible: true
        implicitWidth: 400
        implicitHeight: 300
        Column {
            width: 400
            ListRow { id: bare; width: 400; title: "Network" }
            ListRow {
                id: open
                width: 400
                title: "Network"
                ShellIcon { id: lock; visible: false; glyph: Icons.lock; size: Metrics.iconXs }
            }
            ListRow {
                id: chevron
                width: 400
                title: "Network"
                chevron: true
                ShellIcon { visible: false; glyph: Icons.lock; size: Metrics.iconXs }
            }
            ListRow { id: chevronOnly; width: 400; title: "Network"; chevron: true }
        }
    }
    function titleWidth(row) {
        const find = item => {
            if (item.titleColor !== undefined && item.subtitleColor !== undefined) return item
            for (let i = 0; i < item.children.length; ++i) {
                const found = find(item.children[i])
                if (found) return found
            }
            return null
        }
        return find(row).width
    }
    property int step: 0
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 1:
                T.ok(root.titleWidth(bare) > 300, "a bare row's title takes the row")
                T.eq(root.titleWidth(open), root.titleWidth(bare), "a hidden trailing control takes no room")
                T.eq(root.titleWidth(chevron), root.titleWidth(chevronOnly), "nor beside a chevron")
                lock.visible = true
                break
            case 3:
                T.near(root.titleWidth(open), root.titleWidth(bare) - lock.width - Metrics.spaceMd,
                       "shown again, it gets its room and the gap back (whole pixels)", 1)
                T.finish("ListRowTest")
                running = false
                break
            }
        }
    }
}
