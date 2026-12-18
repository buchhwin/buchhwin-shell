import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
// Registers the widget module so pill items can share WidgetBase.
import qs.shell.widgets
import "../../services/bar/BarLogic.js" as BarLogic
import "../../services/dock/DockLogic.js" as DockLogic
import "../../services/LayoutLogic.js" as LayoutLogic
import "../../services/model/KeyedLogic.js" as Keyed

// One group of the dock or of the band the notch grows into, with one or more widget items.
// Items reuse the desktop widget files in their compact form (inGroup, sizeClass "small" or
// "icon"). No background of its own: every item is a segment with its own hover highlight,
// and a click runs the item's registry action and opens its panel centred on that item. The
// group hides while none of its items has data.
Item {
    id: root
    required property var pill
    required property string screenName
    property real scaleFactor: 1
    // Whether the bar this pill sits in runs down the screen. Everything that
    // has a direction below turns on it.
    property bool vertical: false
    // Radius of the surrounding bar, so the hover highlight stays concentric.
    property real barRadius: 0
    // How thick the bar is, for a highlight that has to span it.
    property real barThickness: 0
    property int showingCount: 0
    readonly property bool hasContent: showingCount > 0
    // Which surface holds this pill: the dock (shell/dock/Dock.qml), whose pills open their
    // panels beside the dock on `dockEdge`, or the band the notch grows into
    // (shell/notch/NotchBar.qml): on the notch's black, its panels below it under the item.
    property string surface: "dock"
    property string dockEdge: "bottom"
    // The notch's band is the notch's black in both themes, so its widgets take the notch's
    // inks as the notch's strip hands them (NotchStrip).
    property bool darkInk: false

    // Where the pill's surface sits on the screen. Mapping to `null` maps to
    // the *window*, and a window that is only as thick as the dock hangs from
    // its own edge - so on a bottom or a right dock every rectangle this pill
    // reports would be a screen's width out.
    property var reportOrigin: ({ x: 0, y: 0 })
    // What the places are measured in: the window (null), or on the dock its
    // drawn content, which slides out over the edge as the dock hides - the
    // place an item has while shown is the one that is wanted.
    property Item reportFrame: null

    function recount() {
        let count = 0
        for (let i = 0; i < itemRepeater.count; ++i) {
            const segment = itemRepeater.itemAt(i)
            if (segment && segment.showing) count += 1
        }
        showingCount = count
    }

    // Each item with a key that is all of it; the count after `#` keeps two
    // equal items (two clocks) apart.
    // What the model below was handed last, kept outside any binding's
    // dependencies: each change hands back the very same objects for the
    // entries that stayed, which is the only way Quickshell's ScriptModel
    // matches them right (services/model/KeyedLogic.js).
    property var lastItems: ({ list: [] })
    function keptItems(next) {
        const list = Keyed.keepList(lastItems.list, next, "itemKey")
        lastItems.list = list
        return list
    }
    function itemKeys(list) {
        const seen = {}
        return (list || []).map(item => {
            const text = JSON.stringify(item)
            seen[text] = (seen[text] || 0) + 1
            return Object.assign({ itemKey: text + "#" + seen[text] }, item)
        })
    }

    readonly property real highlightInset: Metrics.barHighlightInset * scaleFactor

    // The thickness is the bar's; the length is what the items need. Which of width and
    // height is which turns with the bar.
    // On a vertical bar the items do not turn and the bar does not grow: the icons stay the
    // right way up and a short readout sits straight on the bar; only the ones too wide for
    // a strip change shape (the clock stacks its hours over its minutes). `vertical` is how
    // a widget is told which it is.
    readonly property real thickness: Metrics.pillHeight * scaleFactor
    readonly property real contentLength: vertical ? content.implicitHeight : content.implicitWidth
    // On the dock: whether the apps are among the items, and the pill's
    // length without them - the room the apps are fitted into is measured
    // from the rest (Dock.qml's appsRoom), never from the apps.
    readonly property bool holdsApps: pill.items.some(item => item.type === "apps")
    readonly property real lengthBesideApps: {
        if (!holdsApps) return 0
        const unused = showingCount
        let length = 0
        let shown = 0
        for (let index = 0; index < itemRepeater.count; ++index) {
            const segment = itemRepeater.itemAt(index)
            if (!segment || !segment.showing) continue
            shown += 1
            length += segment.lengthBesideApps
        }
        return length + Math.max(0, shown - 1) * content.columnSpacing
    }
    readonly property real length: contentLength
    implicitHeight: vertical ? length : thickness
    implicitWidth: vertical ? thickness : length
    visible: hasContent
    // A spring rather than a duration: a pill whose text changes again half-way (a clock)
    // is redirected from where it is instead of restarting a fixed-length glide.
    // Not on the dock's apps pill: the dock's body and its centring follow its length and
    // the icons are placed at once, so a springing pill let a new icon stand outside the
    // body.
    readonly property bool snapsLength: (surface === "dock" && holdsApps)
        || pill.items.some(item => item.type === "workspace")
    Behavior on implicitWidth {
        enabled: Animations.motionEnabled && !root.vertical && !root.snapsLength
        SpringMotion {}
    }
    Behavior on implicitHeight {
        enabled: Animations.motionEnabled && root.vertical && !root.snapsLength
        SpringMotion {}
    }

    // A ColumnLayout when the bar is vertical and a RowLayout when it is not: one
    // GridLayout, so the items are not built twice and their state is not thrown away on a
    // change of edge.
    GridLayout {
        id: content
        columns: root.vertical ? 1 : 1000
        rows: root.vertical ? 1000 : 1
        x: root.vertical ? Math.round((root.width - implicitWidth) / 2) : 0
        y: root.vertical ? 0 : Math.round((root.height - implicitHeight) / 2)
        columnSpacing: Metrics.barSegmentGap * root.scaleFactor
        rowSpacing: columnSpacing

        Repeater {
            id: itemRepeater
            // Matched, not rebuilt: a pill the dock keeps is handed a new but
            // equal `pill` on every write of the layout, and a plain array
            // would load all of its widgets again. Kept only while equal.
            model: ScriptModel { values: root.keptItems(root.itemKeys(root.pill.items)); objectProp: "itemKey" }
            onItemAdded: root.recount()
            onItemRemoved: Qt.callLater(root.recount)

            // One item: a padded segment with a hover highlight.
            delegate: Item {
                id: segment
                required property var modelData
                required property int index
                readonly property var entry: WidgetRegistry.type(modelData.type)
                readonly property bool showing: loader.item !== null && loader.item.hasData !== false
                readonly property bool clickable: entry !== null && entry.action.length > 0
                readonly property bool hovered: segmentHover.hovered
                // A widget can say its panel is open (a menu out of it) and
                // that the keys are on it: the segment then keeps its
                // backing, and the keys their ring.
                readonly property bool held: loader.item !== null && loader.item.panelOpen === true
                readonly property bool keyFocus: loader.item !== null && loader.item.keyFocus === true
                // Its length without the apps widget in it, for the dock's
                // room (Pill.lengthBesideApps): the apps' padding only.
                readonly property real lengthBesideApps: modelData.type !== "apps" ? (root.vertical ? implicitHeight : implicitWidth)
                    : pads.start + pads.end
                readonly property var pads: BarLogic.segmentPadding(coverAt(false), coverAt(true), {
                    cover: Metrics.pillCoverInset * root.scaleFactor, highlight: root.highlightInset,
                    plain: Metrics.barSegmentPadding * root.scaleFactor
                })

                function coverAt(rightEnd) {
                    const widget = loader.item
                    if (widget === null || widget.compactCover !== true || !showing) return false
                    return !rightEnd || (widget.showTitle === false && widget.expanded !== true)
                }

                visible: showing
                // The padding is at the two ends *along* the bar; across it the segment is
                // as thick as the bar. Which of width and height is which turns with the
                // bar, and nothing else does.
                implicitWidth: root.vertical ? root.width : loader.implicitWidth + pads.start + pads.end
                implicitHeight: root.vertical ? loader.implicitHeight + pads.start + pads.end : root.height
                Layout.alignment: Qt.AlignCenter
                onShowingChanged: root.recount()

                HoverHandler { id: segmentHover }

                Rectangle {
                    visible: segment.clickable
                    // Across the bar the highlight spans the bar, not the segment: a
                    // highlight that hugged a glyph would read as a chip rather than as the
                    // row being pointed at. Inset across the bar, full length along it.
                    x: root.vertical ? Math.round((segment.width - width) / 2) : 0
                    y: root.vertical ? 0 : root.highlightInset
                    width: root.vertical ? Math.max(0, root.barThickness - root.highlightInset * 2) : segment.width
                    height: root.vertical ? segment.height : Math.max(0, segment.height - root.highlightInset * 2)
                    radius: BarLogic.highlightRadius(root.barRadius, root.highlightInset,
                                                     root.vertical ? width : height,
                                                     segment.coverAt(false) || segment.coverAt(true))
                    color: root.darkInk ? Colors.notchHover : Colors.barItemHover
                    opacity: segment.hovered || segment.held || segment.keyFocus ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

                    FocusRing {
                        active: segment.keyFocus
                        controlRadius: parent.radius
                    }
                }

                // Below the widget so its own buttons (media controls, volume
                // wheel) receive input first.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    enabled: segment.clickable
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: segment.open()
                    // The wheel over the whole lit segment, not only over the widget's own
                    // glyph: a widget that takes it (`takeWheel`, the volume) is handed it.
                    onWheel: event => {
                        const widget = loader.item
                        if (widget && typeof widget.takeWheel === "function") widget.takeWheel(event)
                        else event.accepted = false
                    }
                }
                function open() {
                    const box = segment
                    const mapped = box.mapToItem(root.reportFrame, 0, 0)
                    // On the screen, not in the bar's own surface.
                    const topLeft = { x: mapped.x + root.reportOrigin.x,
                                      y: mapped.y + root.reportOrigin.y }
                    // The place along the bar the panel centres on: x when
                    // the bar runs across the screen, y when it runs down
                    // it. A vertical bar sends `anchorY` instead, which
                    // ShellPanel reads as "beside me, centred here".
                    const along = root.vertical ? BarLogic.anchorAlong(topLeft.y, segment.height)
                        : BarLogic.anchorAlong(topLeft.x, segment.width)
                    // Out of the dock: above it at the bottom, beside it on a
                    // side, a gap off the dock's body rather than the item
                    // inside it - and on the dock's own screen, which need not
                    // be the focused one (the dock stays shown for a panel it
                    // opened only on its screen, Dock.qml `panelFromHere`).
                    const anchor = root.surface === "notchBar" ? { anchorX: along, fromBar: true, onScreen: root.screenName }
                        : Object.assign(DockLogic.panelAnchor(root.dockEdge, { x: topLeft.x, y: topLeft.y, width: box.width, height: box.height },
                                                              Metrics.dockPanelGap, DockService.placeOf(root.screenName)),
                                        { onScreen: root.screenName })
                    PanelService.toggle(WidgetRegistry.actionOf(segment.modelData.type), Object.assign(anchor, {
                        originX: topLeft.x, originY: topLeft.y,
                        originWidth: box.width, originHeight: box.height
                    }))
                }

                // Each item carries its own size on top of the bar's scale. It scales the
                // item, not the capsule: the bar is a layer surface of a fixed height, so a
                // taller pill would be clipped, and one tile must not change the space
                // reserved for every window.
                readonly property real itemScale: root.scaleFactor * LayoutLogic.sizeScale(segment.modelData.size)

                Loader {
                    id: loader
                    x: root.vertical ? Math.round((segment.width - implicitWidth) / 2) : segment.pads.start
                    y: root.vertical ? segment.pads.start : Math.round((segment.height - implicitHeight) / 2)
                    source: WidgetRegistry.isAvailable(segment.modelData.type) ? WidgetRegistry.source(segment.modelData.type) : ""

                    onLoaded: {
                        item.instance = Qt.binding(() => ({
                            id: root.pill.id + "-" + segment.index,
                            type: segment.modelData.type,
                            screen: root.screenName,
                            options: Object.assign({}, segment.entry && segment.entry.options ? segment.entry.options : {}, segment.modelData.options)
                        }))
                        item.scaleFactor = Qt.binding(() => segment.itemScale * Metrics.pillContentScale)
                        item.sizeClass = Qt.binding(() => segment.modelData.display === "icon" ? "icon"
                            : segment.modelData.display === "expanded" ? "expanded" : "small")
                        item.hovered = Qt.binding(() => segment.hovered)
                        item.alignment = "center"
                        item.inGroup = true
                        // Which way the bar runs, for the readouts that have
                        // a second shape for a strip - the clock stacks its
                        // hours over its minutes. A widget that has nothing
                        // to change simply ignores it.
                        if (item.vertical !== undefined) item.vertical = Qt.binding(() => root.vertical)
                        // The inks of the surface it is on: bound, since the dock's shape
                        // can change under a loaded widget. Only on the dock and the band.
                        // The glyph ink follows the text by itself (WidgetBase).
                        if (root.surface === "dock" || root.surface === "notchBar") {
                            if (item.textColor !== undefined) item.textColor = Qt.binding(() => root.darkInk ? Colors.notchText : Colors.text)
                            if (item.mutedTextColor !== undefined) item.mutedTextColor = Qt.binding(() => root.darkInk ? Colors.notchMutedText : Colors.mutedText)
                            if (item.trackColor !== undefined) item.trackColor = Qt.binding(() => root.darkInk ? Colors.notchTrack : Colors.track)
                            if (item.onDark !== undefined) item.onDark = Qt.binding(() => root.darkInk)
                        }
                    }
                }
            }
        }
    }
}
