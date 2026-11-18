import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/notch/NotchLogic.js" as NotchLogic

// The bar's or the notch's layout, large, edited where it is shown (round 20:
// "Bar & notch" are arranged in Settings, Super+Alt+E is for widgets only).
// What is on it is drawn as its glyph in a big chip on the surface's own
// colour - the notch black, the bar a panel. A click selects, a drag moves
// (along its row, or to another cell of the overview's grid), × removes and
// "+" adds from the catalogue. Every change is a LayoutService call, one
// undo step each, as the editor's were.
ColumnLayout {
    id: root
    // "notch" or "bar".
    property string target: "notch"
    // The notch's two shapes: "collapsed" (the strip) or "expanded" (the
    // overview).
    property string zone: "collapsed"
    property string selected: ""
    property bool adding: false
    spacing: Metrics.spaceMd

    readonly property bool notch: target === "notch"
    // One list of { id, type, label, icon, w, h, zone } for what is shown.
    readonly property var items: notch ? notchEntries(zone === "collapsed" ? NotchService.collapsedItems : NotchService.expandedItems)
                                       : barEntries()
    function notchEntries(list) {
        return list.map(item => {
            const entry = NotchService.entry(item.type)
            // The strip is one row: an item's grid size is the overview's.
            const grid = root.zone === "expanded"
            return { id: item.id, type: item.type, label: entry.label, icon: entry.icon,
                     w: grid ? item.w || 1 : 1, h: grid ? item.h || 1 : 1, zone: root.zone }
        })
    }
    function barEntries() {
        const out = []
        for (const zoneName of LayoutService.zones) {
            for (const pill of (LayoutService.bar[zoneName] || [])) {
                const types = pill.items.map(item => item.type)
                const first = WidgetRegistry.type(types[0]) || {}
                out.push({ id: pill.id, type: types[0], types: types, label: types.map(type => (WidgetRegistry.type(type) || {}).label || type).join(" · "),
                           icon: first.icon || "", w: 1, h: 1, zone: zoneName })
            }
        }
        return out
    }
    // What "+" offers: for the notch what is not on it yet (a type sits in
    // one shape or the other, NotchLogic.offered), for the bar every widget
    // that is not the dock's own.
    readonly property var offered: notch
        ? NotchLogic.offered(NotchService.catalogue(), NotchService.collapsedTypes.concat(NotchService.expandedTypes), zone)
        : Object.keys(WidgetRegistry.types).filter(type => !WidgetRegistry.isDockOnly(type))
            .map(type => ({ type: type, label: WidgetRegistry.types[type].label, icon: WidgetRegistry.types[type].icon }))

    function remove(entry) {
        if (notch) LayoutService.notchRemove(entry.id)
        else LayoutService.barRemovePill(entry.id)
        if (selected === entry.id) selected = ""
    }
    function add(type) {
        if (notch) LayoutService.notchAdd(type, zone)
        else LayoutService.barAddPill(LayoutService.zones[LayoutService.zones.length - 1], type)
        adding = false
    }
    // A drop at `index` of the same list. The bar moves a pill a step at a
    // time (LayoutService.barMovePill), across a zone's end into the next.
    function moveTo(entry, index) {
        const from = items.findIndex(item => item.id === entry.id)
        if (from < 0 || index === from) return
        if (notch) {
            LayoutService.notchMoveTo(entry.id, zone, index)
            return
        }
        const step = index > from ? 1 : -1
        for (let at = from; at !== index; at += step) LayoutService.barMovePill(entry.id, step)
    }

    // The notch's two shapes.
    SegmentedControl {
        Layout.fillWidth: true
        visible: root.notch
        current: root.zone
        options: [{ value: "collapsed", label: "Strip" }, { value: "expanded", label: "Overview" }]
        onSelected: value => { root.zone = value; root.selected = ""; root.adding = false }
    }

    // ---- the surface ----------------------------------------------------
    Rectangle {
        id: surface
        // The strip is a capsule as wide as what it holds, as on screen;
        // the overview and the bar take the row.
        readonly property bool capsule: root.notch && root.zone === "collapsed"
        Layout.fillWidth: !capsule
        Layout.alignment: Qt.AlignHCenter
        // Counted from the chips, not read from the Flow (whose width is
        // bound to this).
        Layout.preferredWidth: capsule ? Math.min(root.width, stripRow.implicitWidth + implicitHeight) : -1
        implicitHeight: (capsule ? Metrics.layoutPreviewChip : root.notch ? grid.implicitHeight : row.implicitHeight) + Metrics.spaceLg * 2
        radius: capsule ? height / 2 : Metrics.radiusCard
        color: root.notch ? Colors.notch : Colors.surface2
        readonly property color ink: root.notch ? Colors.notchText : Colors.text
        readonly property color mutedInk: root.notch ? Colors.notchMutedText : Colors.mutedText

        // The strip: one row, never wrapped, the capsule around it.
        Row {
            id: stripRow
            visible: surface.capsule
            anchors.centerIn: parent
            spacing: Metrics.spaceSm
            Repeater {
                model: ScriptModel { values: stripRow.visible ? root.items.map(item => item.id) : [] }
                delegate: chip
            }
        }
        // The bar: its pills in order, wrapped where the page is narrow.
        Flow {
            id: row
            visible: !root.notch
            anchors.centerIn: parent
            width: root.width - Metrics.spaceLg * 2
            spacing: Metrics.spaceSm
            Repeater {
                model: ScriptModel { values: row.visible ? root.items.map(item => item.id) : [] }
                delegate: chip
            }
        }
        // The overview: the grid as the notch lays it out.
        GridLayout {
            id: grid
            visible: root.notch && root.zone === "expanded"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Metrics.spaceLg
            columns: Math.max(1, NotchService.columns)
            columnSpacing: Metrics.spaceSm
            rowSpacing: Metrics.spaceSm
            Repeater {
                model: ScriptModel { values: grid.visible ? root.items.map(item => item.id) : [] }
                delegate: chip
            }
        }
    }

    Component {
        id: chip
        Rectangle {
            id: chipItem
            required property string modelData
            required property int index
            readonly property var entry: root.items.find(item => item.id === modelData) || ({ id: modelData, label: "", icon: "", w: 1, h: 1 })
            readonly property bool chosen: root.selected === modelData
            Layout.columnSpan: Math.min(entry.w, grid.columns)
            Layout.rowSpan: entry.h
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: root.notch && root.zone === "expanded" ? Metrics.layoutPreviewChip : Metrics.layoutPreviewChipWide
            implicitHeight: Metrics.layoutPreviewChip * entry.h
            radius: Metrics.radiusMd
            color: chosen ? Qt.rgba(surface.ink.r, surface.ink.g, surface.ink.b, 0.22) // style: the surface's ink as a tint
                : chipMouse.containsMouse ? Qt.rgba(surface.ink.r, surface.ink.g, surface.ink.b, 0.12) // style: as above
                : Qt.rgba(surface.ink.r, surface.ink.g, surface.ink.b, 0.06) // style: as above
            border.width: chosen ? Metrics.borderWidth * 2 : 0
            border.color: surface.ink
            // Lifted while it is dragged, over its neighbours.
            z: drag.active ? 2 : 0
            transform: Translate { x: drag.active ? drag.translation.x : 0; y: drag.active ? drag.translation.y : 0 }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: Metrics.spaceXxs
                ShellIcon {
                    Layout.alignment: Qt.AlignHCenter
                    glyph: chipItem.entry.icon || Icons.grid
                    size: Metrics.iconLg
                    color: surface.ink
                }
                ShellText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: chipItem.width - Metrics.spaceSm
                    text: chipItem.entry.label
                    role: "caption"
                    color: surface.mutedInk
                    elide: Text.ElideRight
                }
            }
            MouseArea {
                id: chipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onClicked: root.selected = chipItem.chosen ? "" : chipItem.modelData
            }
            DragHandler {
                id: drag
                target: null
                onActiveChanged: {
                    if (active) { root.selected = chipItem.modelData; return }
                    // Where it was let go: the item under the chip's centre.
                    const container = surface.capsule ? stripRow : root.notch ? grid : row
                    const centre = chipItem.mapToItem(container, chipItem.width / 2 + translation.x, chipItem.height / 2 + translation.y)
                    let best = chipItem.index, distance = Infinity
                    for (let at = 0; at < container.children.length; ++at) {
                        const other = container.children[at]
                        if (!other || other.index === undefined || !other.visible) continue
                        const dx = other.x + other.width / 2 - centre.x, dy = other.y + other.height / 2 - centre.y
                        const d = dx * dx + dy * dy
                        if (d < distance) { distance = d; best = other.index }
                    }
                    root.moveTo(chipItem.entry, best)
                }
            }
            // × on the chosen one.
            ShellButton {
                visible: chipItem.chosen
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: -Metrics.spaceXs
                icon: Icons.close; compact: true; variant: "surface"
                toolTip: "Remove"
                onClicked: root.remove(chipItem.entry)
            }
        }
    }

    // ---- the actions ------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceSm
        ShellButton {
            icon: Icons.add; text: "Add"; compact: true
            variant: root.adding ? "accent" : "surface"
            enabledState: root.offered.length > 0 && !LayoutService.readOnly
            onClicked: root.adding = !root.adding
        }
        ShellButton {
            icon: Icons.back; compact: true; variant: "ghost"; toolTip: "Move earlier"
            visible: root.selected.length > 0
            onClicked: {
                const entry = root.items.find(item => item.id === root.selected)
                if (entry) root.moveTo(entry, Math.max(0, root.items.indexOf(entry) - 1))
            }
        }
        ShellButton {
            icon: Icons.forward; compact: true; variant: "ghost"; toolTip: "Move later"
            visible: root.selected.length > 0
            onClicked: {
                const entry = root.items.find(item => item.id === root.selected)
                if (entry) root.moveTo(entry, Math.min(root.items.length - 1, root.items.indexOf(entry) + 1))
            }
        }
        // A block's size in the overview's grid (the editor's corner drag
        // before round 20): columns and rows, one step at a time; the
        // layout keeps it at its least (LayoutLogic.setNotchItemSize).
        RowLayout {
            readonly property var entry: root.items.find(item => item.id === root.selected) || null
            visible: root.notch && root.zone === "expanded" && entry !== null
            spacing: Metrics.spaceXxs
            ShellText { text: "Width"; role: "small"; muted: true }
            ShellButton {
                icon: Icons.remove; compact: true; variant: "ghost"; toolTip: "Narrower"
                onClicked: LayoutService.notchSetSize(parent.entry.id, parent.entry.w - 1, parent.entry.h)
            }
            ShellButton {
                icon: Icons.add; compact: true; variant: "ghost"; toolTip: "Wider"
                onClicked: LayoutService.notchSetSize(parent.entry.id, parent.entry.w + 1, parent.entry.h)
            }
            ShellText { text: "Height"; role: "small"; muted: true }
            ShellButton {
                icon: Icons.remove; compact: true; variant: "ghost"; toolTip: "Lower"
                onClicked: LayoutService.notchSetSize(parent.entry.id, parent.entry.w, parent.entry.h - 1)
            }
            ShellButton {
                icon: Icons.add; compact: true; variant: "ghost"; toolTip: "Taller"
                onClicked: LayoutService.notchSetSize(parent.entry.id, parent.entry.w, parent.entry.h + 1)
            }
            ShellText { text: parent.entry ? parent.entry.w + " \u00d7 " + parent.entry.h : ""; role: "small" }
        }
        Item { Layout.fillWidth: true }
        ShellButton {
            icon: Icons.undo; text: "Undo"; compact: true; variant: "ghost"
            enabledState: LayoutService.undoStack.length > 0
            onClicked: LayoutService.undo()
        }
    }
    // The catalogue: big glyphs with their names.
    Flow {
        Layout.fillWidth: true
        visible: root.adding
        spacing: Metrics.spaceSm
        Repeater {
            model: root.adding ? root.offered : []
            ShellCard {
                id: offer
                required property var modelData
                level: 2
                interactive: true
                hovered: offerMouse.containsMouse
                implicitWidth: Metrics.layoutPreviewOffer
                implicitHeight: Metrics.layoutPreviewChip
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Metrics.spaceXxs
                    ShellIcon { Layout.alignment: Qt.AlignHCenter; glyph: offer.modelData.icon || Icons.grid; size: Metrics.iconLg }
                    ShellText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: offer.width - Metrics.spaceSm
                        text: offer.modelData.label; role: "caption"; muted: true; elide: Text.ElideRight
                    }
                }
                MouseArea {
                    id: offerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.add(offer.modelData.type)
                }
            }
        }
    }
}
