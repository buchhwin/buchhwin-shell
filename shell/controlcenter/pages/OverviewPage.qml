import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.editor
import "../../../services/quick/QuickLogic.js" as Quick
import "../../../services/arrange/ArrangeLogic.js" as Arrange
import "../../../services/arrange/FitLogic.js" as Fit

// The control center's front page. Which tiles it shows and in which order is
// the user's (LayoutService.quick, same zone -> pill -> item model as the
// bar); the tiles themselves are the components at the bottom of this file and
// keep their own conditions, so one with nothing to show still hides itself.
//
// "Arrange" turns the panel into its own editor: the tiles lean, a tile can be
// dropped on another one to take its place, a tile can be taken off, and the
// ones that are off can be put back. It is edited here rather than in the
// layout editor because both are full-screen surfaces with exclusive keyboard
// focus, and two of those at once is the trap that keeps Alt+Tab out of the
// panel system.
ColumnLayout {
    id: root
    signal openPage(string name)
    // The panel this page sits in, for its unclipped overlay: the drag ghost
    // has to be able to leave the card, which clips.
    property var panel: null
    spacing: Metrics.pageGap
    // The columns follow the panel's width, so a panel dragged wider gets
    // another column rather than wider tiles.
    readonly property int columns: Arrange.columnsFor(width, Metrics.quickGridCell, Metrics.quickGridColumns)
    readonly property bool editing: LayoutService.quickEditing
    readonly property var tiles: LayoutService.quick.quick
    // The panel's own tiles that are not on it, and then every desktop widget
    // that is not either - the notch has always offered both and there was no
    // reason this one should not.
    readonly property var missing: LayoutService.tileChoices(
        Quick.missing(LayoutService.quickTypes), LayoutService.quickTypes)

    // The page stays built between opens (ControlCenter.keepOverview), so
    // what it asks of the services follows the panel, not the page: `live`
    // while the panel is shown on this page, and only for a tile that is on
    // it (QuickLogic.watches).
    readonly property bool live: visible && (panel ? panel.shown : true)
    readonly property var watched: Quick.watches(LayoutService.quickTypes, live)
    readonly property bool tracksPhone: watched.phone
    readonly property bool readsFingerprint: watched.fingerprint
    property bool phoneTracked: false
    function syncPhone() {
        if (tracksPhone === phoneTracked) return
        phoneTracked = tracksPhone
        if (phoneTracked) KdeConnectService.track()
        else KdeConnectService.untrack()
    }
    onTracksPhoneChanged: syncPhone()
    // The reader and the lid; the service keeps its answer for five minutes.
    onReadsFingerprintChanged: if (readsFingerprint) FingerprintService.peek()
    // The cells are the shown overview's: closed, or behind a detail page,
    // there are none to report.
    onLiveChanged: {
        settled = false
        if (live) {
            reportTimer.restart()
            settleTimer.restart()
        } else {
            settleTimer.stop()
            LayoutService.reportQuickCells({})
            releaseFocus()
        }
    }
    // A hidden item keeps the keyboard focus and still takes the keys: the
    // tile that opened a detail page would go on taking Space behind it and
    // turn Bluetooth off on a page that does not show it. The card takes the
    // focus instead; Escape and the arrows still reach the panel from there,
    // and Tab goes on from the first control.
    function releaseFocus() {
        if (!panel || !panel.shown) return
        for (let item = root.Window.activeFocusItem; item; item = item.parent) {
            if (item === root) { panel.card.forceActiveFocus(); return }
        }
    }
    // The tiles glide only once the panel is in. ArrangeArea draws its first
    // placement in place for as long as a panel takes to open - but only
    // when the area itself appears, and a kept page never disappears: what
    // changed while the panel was closed (another profile's tiles, another
    // screen's width) would glide into place on every open instead.
    property bool settled: false
    Timer {
        id: settleTimer
        interval: Animations.popupOpen
        onTriggered: root.settled = true
    }
    Component.onCompleted: {
        syncPhone()
        if (readsFingerprint) FingerprintService.peek()
        if (live) {
            reportTimer.restart()
            settleTimer.restart()
        }
    }
    // Reported from the layout's resting cells, not from the items: an item
    // springs to its new place (ArrangeItem) and a report would fire
    // long before it arrived, describing where it was halfway there.
    function reportCells() {
        const cells = {}
        for (const item of LayoutService.quickItems) {
            const cell = tileArea.cellOf(item.id)
            if (cell) cells[item.id] = { x: Math.round(cell.x), y: Math.round(cell.y),
                                         width: Math.round(cell.width), height: Math.round(cell.height),
                                         w: cell.w, h: cell.h }
        }
        LayoutService.reportQuickCells(cells)
    }

    Timer {
        id: reportTimer
        interval: Animations.hover
        onTriggered: if (root.live) root.reportCells()
    }

    Component.onDestruction: {
        LayoutService.reportQuickCells({})
        if (phoneTracked) KdeConnectService.untrack()
        LayoutService.quickEditing = false
    }

    function componentFor(type) {
        switch (type) {
        case "wifi": return wifiTile
        case "bluetooth": return bluetoothTile
        case "vpn": return vpnTile
        case "dnd": return dndTile
        case "stayAwake": return stayAwakeTile
        case "microphone": return microphoneTile
        case "fingerprint": return fingerprintTile
        case "brightness": return brightnessTile
        case "battery": return batteryTile
        case "media": return mediaTile
        case "audio": return audioTile
        case "drives": return drivesTile
        case "phone": return phoneTile
        case "shortcuts": return shortcutsTile
        case "zoom": return zoomTile
        case "colorFilter": return colorFilterTile
        }
        // Not one of the panel's own tiles: a desktop widget it accepts.
        return WidgetRegistry.isAvailable(type) ? widgetTile : null
    }

    // Opened from the hot corner (round 22, the user: too much in it): the
    // volume, Wi-Fi and Bluetooth, and the way to the whole control center -
    // the same tiles, whatever the arranged panel holds.
    readonly property bool corner: panel ? panel.corner === true : false
    // A cell of `h` grid rows, as ArrangeLogic.gridLayout makes it.
    function cornerHeight(h) { return h * Metrics.quickGridUnit + (h - 1) * Metrics.cardGridGap }
    component CornerTile: Loader {
        required property string tileType
        property int gridW: 1
        property int gridH: 2
        property string fitClass: "small"
        Layout.fillWidth: true
        Layout.preferredHeight: root.cornerHeight(gridH)
        active: root.corner
        clip: true
        sourceComponent: root.componentFor(tileType)
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.corner
        spacing: Metrics.cardGridGap
        // One below the other, at the panel's width: side by side in its
        // 360 px the two switches cut their own names to "Wi…" and "Bl…".
        CornerTile { tileType: "audio"; gridW: 2; fitClass: "wide" }
        CornerTile { tileType: "wifi"; gridW: 2; fitClass: "wide" }
        CornerTile { tileType: "bluetooth"; gridW: 2; fitClass: "wide" }
        ShellButton {
            Layout.fillWidth: true
            icon: Icons.controlCenter
            text: "Control center"
            onClicked: {
                PanelService.close()
                Qt.callLater(() => PanelService.open("controlCenter"))
            }
        }
    }

    // The tiles place themselves from ArrangeLogic rather than from a layout:
    // a layout owns its children's geometry and cannot let them glide aside.
    ArrangeArea {
        id: tileArea
        visible: !root.corner
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        columns: root.columns
        gap: Metrics.cardGridGap
        unit: Metrics.quickGridUnit
        editing: root.editing
        // The same ceiling the layout file clamps a stored size to, so a
        // corner cannot be pulled to a height the write then takes back.
        maxRows: LayoutService.gridMaxRows
        // While the panel's own corner is being pulled every cell changes in
        // every frame; gliding behind that reads as lag, not as motion.
        animated: root.settled && !(root.panel && root.panel.sizing)
        dragLayer: root.panel ? root.panel.overlay : null
        model: LayoutService.quickItems.map(item => ({ id: item.id, w: item.w, h: item.h,
            minW: Quick.minSize(item.type).w, minH: Quick.minSize(item.type).h }))
        onCommitted: (id, index) => LayoutService.quickMoveTo(id, index)

        onPlacementChanged: reportTimer.restart()
        onWidthChanged: reportTimer.restart()

        Repeater {
            model: root.tiles
            TileSlot {
                required property var modelData
                required property int index
                area: tileArea
                surface: "quick"
                itemId: modelData.id
                type: modelData.items[0].type
                slotIndex: index
                content: root.componentFor(modelData.items[0].type)
            }
        }
    }

    // ---- arranging -------------------------------------------------------

    // One compact row: the tiles that are off, a reset and the way out. The
    // arrange button in the header is the Done button, so there is not a
    // second one, and there is no sentence explaining the drag either - the
    // wiggling tiles and the handles on them say it, and the row is read on
    // every visit.
    CardSection {
        Layout.fillWidth: true
        visible: root.editing
        padding: Metrics.spaceSm
        spacing: Metrics.spaceXs

        Flow {
            Layout.fillWidth: true
            spacing: Metrics.spaceXs
            Repeater {
                model: root.missing
                ShellButton {
                    focusOnTab: false
                    required property var modelData
                    icon: modelData.icon
                    variant: "surface"
                    compact: true
                    toolTip: modelData.label
                    onClicked: LayoutService.quickAdd(modelData.type)
                }
            }
            // Arranging pushes undo steps like every other editor does, so it
            // offers the way back like every other editor does.
            ShellButton {
                focusOnTab: false
                icon: Icons.undo
                variant: "ghost"
                compact: true
                enabledState: LayoutService.undoStack.length > 0
                toolTip: "Undo"
                onClicked: LayoutService.undo()
            }
            ShellButton {
                focusOnTab: false
                icon: Icons.reset
                variant: "ghost"
                compact: true
                // It discards an arrangement the user built by hand. One undo
                // step covers it, but only if they notice in time.
                confirm: true
                confirmText: "Reset?"
                toolTip: "Back to the default tiles"
                onClicked: LayoutService.quickReset()
            }
        }
    }

    Component {
        id: wifiTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            // The switch is Wi-Fi's, so the glyph is too: off, on and
            // searching, or the signal of the network it is on. It drew the
            // Ethernet plug while the wire carried the connection - a Wi-Fi
            // switch with a cable on it.
            // Under the title only what the glyph cannot say (round 21, the
            // user: "Off", "Wired" under a glyph that shows it is noise): the
            // network's name and a limited internet.
            icon: NetworkService.wifiIcon
            // Switched, the glyph holds the asked state's plain one until the
            // radio is on a network (or off) and changes once then.
            heldIcon: requested ? NetworkService.wifiOnIcon : NetworkService.wifiOffIcon
            iconSettled: requested ? NetworkService.current !== null : !NetworkService.wifiUsable
            title: "Wi-Fi"
            subtitle: NetworkService.current
                ? NetworkService.current.name + (NetworkService.note.length ? " \u00b7 " + NetworkService.note : "")
                : NetworkService.note
            checked: NetworkService.wifiEnabled
            // The adapter, not its radio's block: NetworkManager reports the
            // block lifted only on the way on (the tile went dim-bright-lit
            // in steps); a block that stays is a request that goes back.
            available: NetworkService.wifiDevice !== null
            showChevron: true
            onToggled: value => NetworkService.setWifiEnabled(value)
            onDetailsRequested: root.openPage("network")
        }
    }

    Component {
        id: bluetoothTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: BluetoothService.icon
            heldIcon: requested ? BluetoothService.enabledIcon : BluetoothService.disabledIcon
            title: "Bluetooth"
            // What is connected, not whether it is on (the glyph says that).
            subtitle: BluetoothService.connected.length === 1 ? BluetoothService.connected[0].name
                : BluetoothService.connected.length > 1 ? BluetoothService.connected.length + " devices" : ""
            checked: BluetoothService.enabled
            available: BluetoothService.available
            showChevron: true
            onToggled: value => BluetoothService.setEnabled(value)
            onDetailsRequested: root.openPage("bluetooth")
        }
    }

    // One switch for the tunnels: off takes every active one down, on brings
    // up the one used last (NetworkService.preferredVpnUuid, else the first).
    // Without a tunnel it stays, as the way to add one: hidden, a tile the
    // user placed looked broken, and there was no way to find where tunnels
    // come from.
    Component {
        id: vpnTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: "󰖂"
            title: "VPN"
            subtitle: !NetworkService.vpns.length ? "Add a tunnel"
                : NetworkService.vpnPendingText.length ? NetworkService.vpnPendingText
                : NetworkService.activeVpns.length ? NetworkService.activeVpns[0].name : ""
            checked: NetworkService.activeVpns.length > 0
            // Without a tunnel the switch opens Settings: nothing to hold.
            holdsRequest: NetworkService.vpns.length > 0
            showChevron: true
            onToggled: value => {
                if (!NetworkService.vpns.length) PanelService.open("settings", { page: "network" })
                else if (value) NetworkService.setVpn(NetworkService.preferredVpnUuid, true)
                else for (const tunnel of NetworkService.activeVpns) NetworkService.setVpn(tunnel.uuid, false)
            }
            onDetailsRequested: root.openPage("network")
        }
    }

    // The screen zoom (Super and + / - / 0): on at 2× and off again; the
    // keys step it finer (ScreenEffectsService).
    Component {
        id: zoomTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: ScreenEffectsService.zoomed ? "󰍋" : "󰍊"
            title: "Zoom"
            subtitle: ScreenEffectsService.zoomed ? ScreenEffectsService.zoomLabel : ""
            checked: ScreenEffectsService.zoomed
            onToggled: value => ScreenEffectsService.setZoom(value ? 2 : 1)
        }
    }

    // The color filter chosen in Settings > Appearance, on and off; the
    // chevron goes there (ScreenEffectsService).
    Component {
        id: colorFilterTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: "󰌁"
            title: "Color filter"
            subtitle: ScreenEffectsService.filterOn ? ScreenEffectsService.filterLabel : ""
            checked: ScreenEffectsService.filterOn
            showChevron: true
            leavesPanel: true
            onToggled: value => ScreenEffectsService.setFilterOn(value)
            onDetailsRequested: PanelService.open("settings", { page: "appearance", section: "Color filter" })
        }
    }

    Component {
        id: dndTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: NotificationService.dndActive ? "󰂛" : "󰂚"
            title: "Do Not Disturb"
            // Its end, when it has one ("Until 14:00", "Until Focus ends");
            // "Until turned off" is what the lit circle says already.
            subtitle: NotificationService.dndActive && (NotificationService.dndTimed || NotificationService.dndBy === "focus")
                ? NotificationService.dndLabel : ""
            checked: NotificationService.dndActive
            showChevron: true
            onToggled: value => NotificationService.setDnd(value ? "manual" : "off")
            onDetailsRequested: root.openPage("dnd")
        }
    }

    // Stay awake (IdleService): the switch starts the hold the last choice
    // ended with (an hour until one was made), the chevron goes to the Power
    // page and its list of the other ways. A chip beside Power, Dark mode,
    // Displays and Focus did not fit: five need 744 px of the 608 the row has.
    Component {
        id: stayAwakeTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: IdleService.stayAwakeIcon
            title: "Stay awake"
            subtitle: IdleService.stayAwake ? IdleService.stayAwakeSubtitle : ""
            checked: IdleService.stayAwake
            showChevron: true
            onToggled: value => { if (value !== IdleService.stayAwake) IdleService.toggleStayAwake() }
            onDetailsRequested: root.openPage("power")
        }
    }

    Component {
        id: microphoneTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: true
            icon: AudioService.micMuted ? "󰍭" : "󰍬"
            title: "Microphone"
            subtitle: !AudioService.micMuted && AudioService.micInUse ? "In use" : ""
            checked: !AudioService.micMuted
            available: AudioService.source !== null
            showChevron: true
            onToggled: AudioService.toggleMute(AudioService.source)
            onDetailsRequested: root.openPage("audio")
        }
    }

    Component {
        id: fingerprintTile
        QuickTile {
            shape: fitClass
            readonly property bool shown: FingerprintService.ready
            icon: "󰈷"
            title: "Fingerprint"
            subtitle: FingerprintService.mode === "on" || FingerprintService.mode === "off" ? "" : FingerprintService.modeLabel
            checked: FingerprintService.mode !== "off"
            showChevron: true
            leavesPanel: true
            onToggled: value => FingerprintService.setMode(value ? "auto" : "off")
            onDetailsRequested: PanelService.open("settings", { page: "lockScreen" })
        }
    }

    // The sliders' tiles (round 24, after the user's reference): one thick
    // bar with its glyph inside - no title over it, no figure beside it - and
    // what else the tile leads to as a small glyph at its end. Centred in the
    // cell, the bar as far from the tile's edges as the pill's round end
    // leaves it; a taller cell gives it more air, not another form.
    readonly property real barInset: (Metrics.tileHeight - Metrics.sliderTrackLarge) / 2

    Component {
        id: brightnessTile
        ShellCard {
            readonly property bool shown: BrightnessService.available
            implicitHeight: Metrics.tileHeight
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: root.barInset
                anchors.rightMargin: Metrics.spaceSm
                spacing: Metrics.spaceSm
                ShellSlider {
                    focusOnTab: false
                    Layout.fillWidth: true
                    large: true
                    glyph: "󰃟"
                    accessibleName: "Brightness"
                    value: BrightnessService.value
                    onMoved: value => BrightnessService.set(value)
                }
                // Night Light, lit while it is on.
                ShellButton {
                    focusOnTab: false
                    icon: Icons.nightLight
                    compact: true
                    variant: NightLightService.mode !== "off" ? "accent" : "ghost"
                    toolTip: "Night Light"
                    onClicked: NightLightService.toggle()
                }
            }
        }
    }

    Component {
        id: batteryTile
        ShellCard {
            readonly property bool shown: true
            implicitHeight: Metrics.tileHeight
            id: batteryCard
            interactive: true
            hovered: batteryMouse.containsMouse
            pressed: batteryMouse.pressed && batteryMouse.containsMouse
            MouseArea { id: batteryMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openPage("power") }
            // A stop for the panel's keys like the QuickTiles around it
            // (NavLogic stops on `focusOnTab`): Return or Space does the click.
            property bool focusOnTab: false
            activeFocusOnTab: focusOnTab
            Keys.onReturnPressed: root.openPage("power")
            Keys.onEnterPressed: root.openPage("power")
            Keys.onSpacePressed: root.openPage("power")
            Accessible.role: Accessible.Button
            Accessible.name: PowerService.hasBattery ? "Battery" : "Power supply"
            Accessible.description: PowerService.hasBattery ? PowerService.percent + "%" : PowerService.stateShort
            Accessible.onPressAction: root.openPage("power")
            FocusRing { active: batteryCard.activeFocus; controlRadius: batteryCard.radius }
            // The sliders' bar beside them, shown only: the level is the
            // fill, charging its green (or the accent, Settings > Power >
            // Status colors), low the red. The figure stays - it is what this
            // tile is for; without a battery the plug and what powers it.
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: root.barInset
                anchors.rightMargin: Metrics.spaceLg
                spacing: Metrics.spaceMd
                LevelBar {
                    Layout.fillWidth: true
                    visible: PowerService.hasBattery
                    large: true
                    glyph: PowerService.icon
                    level: PowerService.percent / 100
                    // The charge limit as a tick (round 24).
                    mark: PowerService.chargeLimit.active ? PowerService.chargeLimit.end / 100 : -1
                    fillColor: PowerService.charging ? Colors.positiveFill
                        : PowerService.low ? Colors.danger : Colors.accentFill
                }
                ShellIcon {
                    visible: !PowerService.hasBattery
                    glyph: PowerService.icon
                    size: Metrics.iconMd
                    color: Colors.mutedText
                }
                ShellText {
                    Layout.fillWidth: !PowerService.hasBattery
                    text: PowerService.hasBattery ? PowerService.percent + "%" : PowerService.stateShort  // digits: font - beside its own level
                    role: "small"; muted: true
                    elide: Text.ElideRight
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    Component {
        id: mediaTile
        MediaCard {
            shape: fitClass
            readonly property bool shown: true
            // The tile is a summary; the player is a surface of its own, and
            // the bar's media pill has always opened it. Closing it comes back
            // here rather than to the desktop.
            clickOpens: true
            onClicked: PanelService.openOver("mediaPopup", {}, {})
        }
    }

    Component {
        id: audioTile
        AudioCard { onOpenDetails: root.openPage("audio")
            shape: fitClass
            rows: gridH
            readonly property bool shown: true
        }
    }

    Component {
        id: drivesTile
        ShellCard {
            readonly property bool shown: DrivesService.drives.length > 0 || DrivesService.phones.length > 0
            implicitHeight: drivesRow.implicitHeight + Metrics.spaceMd * 2
            id: drivesCard
            interactive: true
            hovered: drivesMouse.containsMouse
            pressed: drivesMouse.pressed && drivesMouse.containsMouse
            MouseArea { id: drivesMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openPage("drives") }
            // One stop for the keys, as on the battery tile. Eject is on the
            // page it opens, with every other drive action.
            property bool focusOnTab: false
            activeFocusOnTab: focusOnTab
            Keys.onReturnPressed: root.openPage("drives")
            Keys.onEnterPressed: root.openPage("drives")
            Keys.onSpacePressed: root.openPage("drives")
            Accessible.role: Accessible.Button
            Accessible.name: "Drives"
            Accessible.description: DrivesService.summary
            Accessible.onPressAction: root.openPage("drives")
            FocusRing { active: drivesCard.activeFocus; controlRadius: drivesCard.radius }
            RowLayout {
                id: drivesRow
                // Centred in the cell, not stretched across it: a layout that
                // fills its cell hands every spare pixel to whichever child is
                // itself a layout, which pinned the text to the top of a tall
                // tile and left a growing band under it. A cell too short
                // overflows instead, and TileSlot clips it.
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Metrics.spaceMd
                anchors.rightMargin: Metrics.spaceMd
                spacing: Metrics.spaceMd
                // One grid row is 30 px: a title over a subtitle does not fit
                // in it, nor does a button beside them. What is left is what
                // the tile is - a glyph, a name and the way on.
                readonly property bool tight: gridH <= 1
                readonly property var single: DrivesService.drives.length === 1 && DrivesService.phones.length === 0
                    ? DrivesService.drives[0] : null
                readonly property bool onlyPhone: DrivesService.drives.length === 0 && DrivesService.phones.length === 1
                // The switch tiles' circle, quiet: nothing here is on or off.
                Rectangle {
                    Layout.preferredWidth: drivesRow.tight ? Metrics.controlHeightSm - Metrics.spaceXs : Metrics.tileCircle
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: Colors.surface2
                    ShellIcon {
                        anchors.centerIn: parent
                        glyph: drivesRow.single ? DrivesService.icon(drivesRow.single)
                            : drivesRow.onlyPhone ? DrivesService.phoneIcon() : "󰋊"
                        size: Metrics.iconMd
                        color: Colors.text
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    ShellText { Layout.fillWidth: true; text: "Drives"; font.weight: Typography.semibold }
                    ShellText {
                        Layout.fillWidth: true
                        visible: !drivesRow.tight
                        text: drivesRow.single && DrivesService.isBusy(drivesRow.single) ? DrivesService.driveSubtitle(drivesRow.single) : DrivesService.summary
                        role: "small"; muted: true
                    }
                }
                ShellButton {
                    focusOnTab: false
                    icon: "󰇪"; text: "Eject"; compact: true; variant: "ghost"
                    visible: !drivesRow.tight
                    enabledState: drivesRow.single !== null && !DrivesService.isBusy(drivesRow.single)
                    onClicked: { DrivesService.eject(drivesRow.single); root.openPage("drives") }
                }
                ShellIcon { glyph: Icons.forward; size: Metrics.iconXs; color: Colors.mutedText }
            }
        }
    }

    Component {
        id: phoneTile
        ShellCard {
            readonly property bool shown: KdeConnectService.phone !== null
            implicitHeight: phoneRow.implicitHeight + Metrics.spaceMd * 2
            id: phoneCard
            interactive: true
            hovered: phoneMouse.containsMouse
            pressed: phoneMouse.pressed && phoneMouse.containsMouse
            function activate() { PanelService.open("settings", { page: "kdeConnect" }) }
            MouseArea {
                id: phoneMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: phoneCard.activate()
            }
            // One stop for the keys, as on the battery tile; Ring is on the
            // page it opens too.
            property bool focusOnTab: false
            activeFocusOnTab: focusOnTab
            Keys.onReturnPressed: phoneCard.activate()
            Keys.onEnterPressed: phoneCard.activate()
            Keys.onSpacePressed: phoneCard.activate()
            Accessible.role: Accessible.Button
            Accessible.name: KdeConnectService.phone ? KdeConnectService.phone.name : "Phone"
            Accessible.onPressAction: phoneCard.activate()
            FocusRing { active: phoneCard.activeFocus; controlRadius: phoneCard.radius }
            RowLayout {
                id: phoneRow
                // Centred in the cell, not stretched across it: a layout that
                // fills its cell hands every spare pixel to whichever child is
                // itself a layout, which pinned the text to the top of a tall
                // tile and left a growing band under it. A cell too short
                // overflows instead, and TileSlot clips it.
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Metrics.spaceMd
                anchors.rightMargin: Metrics.spaceMd
                spacing: Metrics.spaceMd
                // The same rule as the drives tile above it.
                readonly property bool tight: gridH <= 1
                readonly property var phone: KdeConnectService.phone
                // The switch tiles' circle, quiet: nothing here is on or off.
                Rectangle {
                    Layout.preferredWidth: phoneRow.tight ? Metrics.controlHeightSm - Metrics.spaceXs : Metrics.tileCircle
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: Colors.surface2
                    ShellIcon {
                        anchors.centerIn: parent
                        glyph: phoneRow.phone ? KdeConnectService.deviceIcon(phoneRow.phone) : "󰄜"
                        size: Metrics.iconMd
                        color: Colors.text
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    ShellText { Layout.fillWidth: true; text: phoneRow.phone ? phoneRow.phone.name : "Phone"; font.weight: Typography.semibold }
                    ShellText {
                        Layout.fillWidth: true
                        visible: !phoneRow.tight
                        text: phoneRow.phone ? KdeConnectService.detailText(phoneRow.phone) : ""
                        role: "small"; muted: true
                    }
                }
                ShellButton {
                    focusOnTab: false
                    icon: "󰂞"; text: "Ring"; compact: true; variant: "ghost"
                    visible: !phoneRow.tight
                    onClicked: KdeConnectService.run("ring", phoneRow.phone)
                }
                ShellIcon { glyph: Icons.forward; size: Metrics.iconXs; color: Colors.mutedText }
            }
        }
    }

    // A round button of the shortcuts row (round 24): the switch tiles'
    // circle - filled while `active` - and no card and no word: the name is
    // its tooltip and what a screen reader says, with what a chip's second
    // line said (the profile, the screens, Focus's end).
    component RoundChip: Item {
        id: chip
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property bool active: false
        property bool compact: false
        property bool focusOnTab: false
        signal clicked()
        readonly property bool down: chipMouse.pressed && chipMouse.containsMouse
        readonly property real diameter: compact ? Math.min(Metrics.controlHeightSm, height) : Metrics.tileCircle
        implicitWidth: diameter
        implicitHeight: diameter
        activeFocusOnTab: focusOnTab
        Keys.onSpacePressed: chip.clicked()
        Keys.onReturnPressed: chip.clicked()
        Keys.onEnterPressed: chip.clicked()
        Accessible.role: Accessible.Button
        Accessible.name: chip.title
        Accessible.description: chip.subtitle
        Accessible.onPressAction: chip.clicked()
        Rectangle {
            id: circle
            anchors.centerIn: parent
            width: chip.diameter
            height: chip.diameter
            radius: width / 2
            color: chip.active ? (chipMouse.containsMouse ? Colors.accentFillHover : Colors.accentFill)
                : chipMouse.containsMouse ? Colors.trackHover : Colors.track
            scale: chip.down ? Effects.pressScaleWide : 1
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
            ShellIcon {
                anchors.centerIn: parent
                glyph: chip.icon
                size: Metrics.iconMd
                color: chip.active ? Colors.accentFillText : Colors.text
            }
            FocusRing { active: chip.activeFocus; controlRadius: circle.radius }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: circle
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: chipTip.arm()
            onExited: chipTip.release()
            onClicked: { chipTip.release(); chip.clicked() }
        }
        ToolTipHost {
            id: chipTip
            anchorItem: circle
            text: chip.subtitle.length ? chip.title + " · " + chip.subtitle : chip.title
        }
    }

    Component {
        id: shortcutsTile
        Item {
            readonly property bool shown: true

            // The only tile with no card of its own: four round buttons,
            // shared evenly across the cell and centred in it.
            RowLayout {
                id: chipRow
                // One grid row is 30 px: the circles alone, without names.
                readonly property bool tight: gridH <= 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Metrics.spaceSm

                RoundChip {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: chipRow.tight
                    icon: PowerService.profileIcon
                    title: "Power"
                    subtitle: PowerService.profileLabel
                    active: PowerService.profile !== 1
                    onClicked: root.openPage("power")
                }
                RoundChip {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: chipRow.tight
                    // The moon whatever the theme: the circle says whether it
                    // is on (a sun beside "Dark mode" read as its opposite).
                    icon: "󰖔"
                    title: "Dark mode"
                    active: Colors.dark
                    onClicked: SettingsService.set("appearance.theme", Colors.dark ? "light" : "dark")
                }
                RoundChip {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: chipRow.tight
                    icon: Icons.monitor
                    title: "Displays"
                    subtitle: Quickshell.screens.length + " connected"
                    onClicked: PanelService.open("settings", { page: "displays" })
                }
                RoundChip {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: chipRow.tight
                    icon: Icons.focus
                    title: "Focus"
                    // "→ 14:25" during a Focus session (FocusLogic.focusLabel).
                    subtitle: AdaptiveService.focusActive && AdaptiveService.focusLabel !== "On" ? AdaptiveService.focusLabel : ""
                    active: AdaptiveService.focusActive
                    onClicked: AdaptiveService.setFocus(!AdaptiveService.focusActive)
                }
            }
        }
    }

    // Anything not in the catalogue is a desktop widget - the same file the
    // desktop, the bar and the notch load. It is drawn on a card like every
    // other tile, in the theme's own ink (this is an ordinary panel surface,
    // unlike the notch), and it is clickable when the registry names a panel
    // for it: a widget that only looked like a control was the thing that went
    // wrong when the notch first allowed them.
    Component {
        id: widgetTile
        ShellCard {
            id: widgetCard
            // `tileType` comes from the Loader that created this component,
            // like `gridW` and `fitClass` beside it.
            readonly property string typeName: tileType
            readonly property var entry: WidgetRegistry.type(typeName)
            readonly property string action: entry ? entry.action : ""
            readonly property bool hasData: widget.item ? widget.item.hasData !== false : false
            readonly property bool shown: true

            interactive: action.length > 0
            hovered: widgetMouse.containsMouse
            pressed: widgetMouse.pressed && widgetMouse.containsMouse

            // A stop for the panel's keys when it opens something, as the
            // other tiles are; one that only shows a value is not a control
            // (NavLogic skips what is not `available`).
            property bool focusOnTab: false
            readonly property bool available: action.length > 0
            activeFocusOnTab: focusOnTab && available
            function activate() {
                if (!available) return
                PanelService.open(widgetCard.action,
                                  widgetCard.entry && widgetCard.entry.actionArgs ? widgetCard.entry.actionArgs : {})
            }
            Keys.onReturnPressed: widgetCard.activate()
            Keys.onEnterPressed: widgetCard.activate()
            Keys.onSpacePressed: widgetCard.activate()
            Accessible.role: available ? Accessible.Button : Accessible.StaticText
            Accessible.name: entry ? entry.label : typeName
            Accessible.onPressAction: widgetCard.activate()
            FocusRing { active: widgetCard.activeFocus; controlRadius: widgetCard.radius }

            Loader {
                id: widget
                anchors.centerIn: parent
                // Only while the overview is shown, as when the page itself
                // went with the panel: a widget samples, polls or keeps the
                // calendar's backend up for as long as it exists.
                active: root.live
                visible: widgetCard.hasData
                source: WidgetRegistry.source(widgetCard.typeName)
                onLoaded: {
                    // Which readout this is: three registry types share one
                    // file and tell themselves apart by `options.metric`.
                    // `screen` as well as `type`: a workspace widget filters
                    // the compositor's workspaces by it, and without one it
                    // shows a single placeholder pip. The panel can move
                    // between monitors, so it is a binding.
                    item.instance = Qt.binding(() => ({
                        id: widgetCard.typeName, type: widgetCard.typeName,
                        screen: PanelService.screen ? PanelService.screen.name : "",
                        options: widgetCard.entry && widgetCard.entry.options
                            ? widgetCard.entry.options : {} }))
                }
            }
            // A binding, not a line in `onLoaded`: the cell keeps changing
            // after the widget is loaded, and an assignment never arrives
            // twice.
            Binding {
                target: widget.item
                property: "sizeClass"
                value: Fit.widgetSize(widgetCard.width, widgetCard.height)
                when: widget.item !== null
            }

            // A widget with nothing to say says its name, the way an empty
            // block does on the notch, rather than leaving a blank card.
            Row {
                anchors.centerIn: parent
                visible: !widgetCard.hasData
                spacing: Metrics.spaceSm
                ShellIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: widgetCard.entry ? widgetCard.entry.icon : ""
                    size: Metrics.iconMd
                    color: Colors.mutedText
                }
                ShellText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: widgetCard.entry ? widgetCard.entry.label : widgetCard.typeName
                    muted: true
                }
            }

            MouseArea {
                id: widgetMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: widgetCard.action.length > 0
                cursorShape: Qt.PointingHandCursor
                // `actionArgs` says *where* in a panel the widget means, the
                // way `options` says which readout it is. Four surfaces load
                // widgets and the first pass taught only two of them - which
                // is the same mistake `options.metric` made, where every
                // system readout on the notch was the CPU.
                onClicked: widgetCard.activate()
            }
        }
    }
}
