import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.notch
import "../../../services/notch/NotchLogic.js" as NotchLogic
import "../../../services/LayoutLogic.js" as LayoutLogic

// The bar's or the notch's layout, edited where it is shown (round 20: "Bar &
// notch" are arranged in Settings, Super+Alt+E is for widgets only).
// The notch is the real one (round 21, the user: the preview's sizes and
// glyphs were not the notch's, and its black slab and round chips were its
// own): the notch's own strip and overview, drawn by their own files at
// their own size on the notch's black body, hanging from a screen edge -
// only made smaller where the page is narrower. The overview is arranged on
// it in place, through a grid laid exactly over its own; the strip's items
// are picked and moved in the row under it. The bar's pills are a row of
// chips. A click selects, a drag moves, × removes and "+" adds from the
// catalogue. Every change is a LayoutService call, one undo step each, as
// the editor's were.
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

    // Undo here undoes a change here (round 22): the step on top of the one
    // shared stack, only while it is this preview's place's - the notch (its
    // layout and options) or the bar (its pills and the desktop mode). It
    // used to pop whatever was on top: a control center or lock screen edit
    // made elsewhere went back without a word. Read once the stack or the
    // layout has settled, not as a binding: one over the notch's settings
    // ran again on every settings write anywhere.
    property bool undoable: false
    function readUndo() {
        undoable = LayoutLogic.undoesOnly(LayoutService.undoStack, notch ? "notch" : "bar", LayoutService.config,
                                          LayoutService.activeProfile, LayoutService.notchSnapshot(), key => SettingsService.value(key))
    }
    Connections {
        target: LayoutService
        function onUndoStackChanged() { Qt.callLater(root.readUndo) }
        function onRevisionChanged() { Qt.callLater(root.readUndo) }
    }
    Component.onCompleted: readUndo()

    // A cell of the real notch overview by its item id (its ArrangeItem).
    function findCell(item, id) {
        if (!item) return null
        if (item.itemId === id && item.area !== undefined && item !== null) return item
        for (const kid of (item.children || [])) {
            const found = findCell(kid, id)
            if (found) return found
        }
        return null
    }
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

    // ---- the notch, as it is ---------------------------------------------
    // The screen's top edge as a hairline and the notch's body hanging from
    // it: square at the top, rounded below - a capsule all round for the
    // pill shape - in the size the notch has on screen.
    Item {
        id: stage
        visible: root.notch
        Layout.fillWidth: true
        // Made smaller, never larger, where the page is narrower.
        readonly property real fit: Math.min(1, width / Math.max(1, body.width))
        implicitHeight: (body.height + Metrics.borderWidth) * fit
        readonly property bool expanded: root.zone === "expanded"
        // The real strip and overview are made only for the shape on show,
        // and only for a notch preview that is seen (round 22): the bar's
        // preview and the notch's in bar mode built both, hidden, with every
        // widget the notch holds - the overview's calendar demand started
        // KDE's calendar backend for a page about the bar.
        readonly property bool built: root.notch && root.visible
        readonly property real overviewHeight: realOverview.item ? realOverview.item.implicitHeight : 0
        readonly property real collapsedWidth: NotchLogic.collapsedWidth(realStrip.item ? realStrip.item.implicitWidth : 0, NotchService.storedCollapsedWidth,
                                                                       Metrics.notchMinWidth, expandedWidth, NotchService.bodyPadding)
        // The width does not depend on the overview's height.
        readonly property int expandedWidth: NotchLogic.expandedSize(NotchService.expandedWidth, NotchService.storedExpandedHeight,
            overviewHeight, { minWidth: Metrics.notchMinExpandedWidth, maxWidth: Metrics.notchMaxExpandedWidth,
                              maxHeight: overviewHeight, width: Metrics.notchExpandedWidth }).width

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            height: Metrics.borderWidth
            color: Colors.border
        }
        Item {
            id: body
            y: Metrics.borderWidth
            x: (stage.width - width * stage.fit) / 2
            width: stage.expanded ? stage.expandedWidth : stage.collapsedWidth
            height: stage.expanded ? stage.overviewHeight : NotchService.bodyHeight
            scale: stage.fit
            transformOrigin: Item.TopLeft
            readonly property real radius: NotchService.pill
                ? NotchLogic.pillRadius(height, NotchService.drawnBodyRadius, Metrics.notchExpandedRadius, stage.expanded)
                : stage.expanded ? Metrics.notchExpandedRadius : NotchLogic.collapsedRadius(NotchService.drawnBodyRadius, height)
            // The body: rounded all round, and for the notch a square top
            // laid over the upper half.
            Rectangle { anchors.fill: parent; radius: body.radius; color: Colors.notch }
            Rectangle {
                visible: !NotchService.pill
                width: parent.width
                height: Math.min(body.radius, parent.height / 2)
                color: Colors.notch
            }

            // The strip, the notch's own file at the notch's own size step.
            Loader {
                id: realStrip
                active: stage.built && !stage.expanded
                anchors.centerIn: parent
                sourceComponent: NotchStrip { scaleFactor: NotchService.sizeScale }
            }
            // The overview, the notch's own file. Nothing in it is a control
            // here: the grid laid over it takes every click.
            Loader {
                id: realOverview
                active: stage.built && stage.expanded
                sourceComponent: NotchOverview { notch: null; width: stage.expandedWidth }
            }
            // Arranged in place: a grid of the overview's own measures over
            // its body (NotchOverview's ArrangeArea), each cell a frame to
            // take, drop and size by its corner dot.
            ArrangeArea {
                id: grid
                visible: stage.expanded
                x: Metrics.notchExpandedPadding
                y: Metrics.notchExpandedPadding
                width: stage.expandedWidth - Metrics.notchExpandedPadding * 2
                columns: Math.max(1, NotchService.columns)
                gap: Metrics.notchColumnGap
                unit: Metrics.notchGridUnit
                editing: visible
                maxRows: Metrics.layoutPreviewRows
                dragLayer: body
                model: visible ? root.items.map(item => ({ id: item.id, w: item.w, h: item.h,
                    minW: LayoutLogic.notchMinSize(item.type).w, minH: LayoutLogic.notchMinSize(item.type).h })) : []
                onCommitted: (id, index) => LayoutService.notchMoveTo(id, "expanded", index)
                Repeater {
                    model: ScriptModel { values: grid.visible ? root.items.map(item => item.id) : [] }
                    ArrangeItem {
                        id: cellItem
                        required property string modelData
                        readonly property var entry: root.items.find(item => item.id === modelData) || ({ id: modelData, label: "", icon: "" })
                        readonly property bool chosen: root.selected === modelData
                        itemId: modelData
                        area: grid
                        // A frame has no height of its own; the area places
                        // only what reports one (as NotchOverview's cells do).
                        contentHeight: 1
                        onResized: (w, h) => LayoutService.notchSetSize(cellItem.itemId, w, h)
                        onTapped: root.selected = chosen ? "" : modelData
                        // The real block, drawn here as a live picture of
                        // itself (round 21, the user: a drag showed nothing
                        // moving): the cell carries it while it is taken,
                        // dropped or sized, and the block itself is hidden
                        // under it. The cells of the real overview are found
                        // by their item id, again whenever its list changes.
                        property Item realCell: null
                        function findReal() { realCell = root.findCell(realOverview.item, modelData) }
                        Component.onCompleted: Qt.callLater(findReal)
                        Connections {
                            target: NotchService
                            function onExpandedItemsChanged() { Qt.callLater(cellItem.findReal) }
                        }
                        Connections {
                            target: realOverview
                            function onItemChanged() { Qt.callLater(cellItem.findReal) }
                        }
                        ShaderEffectSource {
                            anchors.fill: parent
                            sourceItem: cellItem.realCell
                            hideSource: true
                            live: true
                            visible: sourceItem !== null
                        }
                        // And a frame, the notch's ink, on the chosen one.
                        Rectangle {
                            anchors.fill: parent
                            radius: Metrics.notchFieldRadius
                            color: "transparent"
                            border.width: cellItem.chosen ? Metrics.borderWidth * 2 : 0
                            border.color: Colors.notchText
                        }
                        ShellButton {
                            z: 5
                            visible: cellItem.chosen
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: -Metrics.spaceXs
                            icon: Icons.close; compact: true; variant: "surface"
                            toolTip: "Remove"
                            onClicked: root.remove(cellItem.entry)
                        }
                    }
                }
            }
        }
    }

    // ---- the chips: the bar's pills, the strip's items --------------------
    Rectangle {
        id: surface
        visible: !root.notch || root.zone === "collapsed"
        Layout.fillWidth: true
        implicitHeight: row.implicitHeight + (root.notch ? 0 : Metrics.spaceLg * 2)
        radius: Metrics.radiusCard
        // The strip's items sit on the page under the notch; the bar's pills
        // on a panel, as the bar is one.
        color: root.notch ? "transparent" : Colors.surface2
        readonly property color ink: Colors.text
        readonly property color mutedInk: Colors.mutedText

        Flow {
            id: row
            anchors.centerIn: parent
            width: parent.width - (root.notch ? 0 : Metrics.spaceLg * 2)
            spacing: Metrics.spaceSm
            Repeater {
                model: ScriptModel { values: surface.visible ? root.items.map(item => item.id) : [] }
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
            implicitWidth: Metrics.layoutPreviewChipWide
            implicitHeight: Metrics.layoutPreviewChip
            radius: Metrics.radiusSm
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
                    const container = row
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
        Item { Layout.fillWidth: true }
        ShellButton {
            icon: Icons.undo; text: "Undo"; compact: true; variant: "ghost"
            enabledState: root.undoable && !LayoutService.readOnly
            onClicked: if (root.undoable) LayoutService.undo()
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
