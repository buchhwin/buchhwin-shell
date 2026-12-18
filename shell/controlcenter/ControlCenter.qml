import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "pages"
import "../../services/arrange/ArrangeLogic.js" as Arrange
import "../../services/quick/QuickLogic.js" as Quick
import "../../services/notch/NotchLogic.js" as NotchLogic

// Super+O control center: quick tiles, sliders, media, audio and status chips
// with detail pages for network, Bluetooth, audio, DND, power and tray.
// Which tiles it shows is the stored list (see OverviewPage).
ShellPanel {
    id: root
    keyNavigation: true
    panelId: "controlCenter"
    placement: "top-right"
    // The panel's own width is the one settings.json keeps (desktop.quickWidth; 0 is its
    // designed width), clamped to what it may be. Its height follows the page, up to the
    // room below its own top edge (the list below scrolls the rest).
    sizeBounds: ({ minWidth: Metrics.controlCenterMinWidth,
                                         maxWidth: Metrics.controlCenterMaxWidth,
                                         width: Metrics.controlCenterWidth })
    readonly property var box: Arrange.panelBox(SettingsService.value("desktop.quickWidth"), sizeBounds)
    // Its pages differ in height; the surface stays put while they switch
    // (see ShellPanel.stableSurfaceHeight).
    stableSurfaceHeight: true
    outOfNotch: true
    scrimColor: Colors.scrim
    cardWidth: box.width
    property string page: ""
    // The overview is kept once it has been built: it was most of what an open cost (some
    // 1600 objects, 22-26 ms of the GUI thread before the first frame), and kept it
    // measured no more memory while closed. What it asks of the services follows the panel
    // rather than the page (OverviewPage.live). The detail pages are built per visit and
    // let go on close, so their scans and discovery stop. `false` builds the overview on
    // every open again.
    property bool keepOverview: true
    property bool overviewBuilt: false

    // ---- the clock that travels ----------------------------------------------
    // The header's time is the notch's own clock (ShellPanel.clockItem): it flies in from
    // the notch (or the panel before) and back into it. A click on it sends the panel back
    // into the open notch, the time flying down into its place there.
    clockItem: page.length === 0 ? quickClock : null
    // With the band out (SUPER+R) it goes back into the band instead, as it came out of it
    // (ShellPanel.heldOrigin).
    readonly property bool bandHere: screen !== null && NotchService.bandRect(screen.name) !== null
    readonly property bool clockReturns: fromNotch && screen !== null
    function returnToNotch() {
        if (!clockReturns) return
        if (bandHere) { PanelService.close("controlCenter"); return }
        const name = screen.name
        NotchService.returnTo(name)
        const shape = NotchService.expandedRect(name)
        if (Animations.motionEnabled && shape) closeInto = shape
        PanelService.close("controlCenter")
    }

    onWantedChanged: {
        if (wanted) {
            page = PanelService.args.page || ""
            BrightnessService.refresh()
            // Only when NetworkManager said something since the last read: its monitor
            // keeps the list current, so an open need not run nmcli again.
            NetworkService.refreshIfStale()
            // Every open starts at the top: the overview is kept, and its list kept the
            // offset it was left at.
            scroll.view.contentY = 0
        }
    }
    // The page is let go once the panel is really gone, not when it starts to
    // close: the card is still drawn through the close animation, so clearing
    // it any earlier flashes the overview page back for those frames.
    onShownChanged: if (!shown) page = ""
    // Which page is shown, for the OSD (OsdLogic.suppressed): the overview has the tiles'
    // levels, the audio page the output's and the microphone's, and the other pages none.
    // A page starts at its top, not at the offset the page before was scrolled to.
    onPageChanged: {
        AudioService.controlCenterPage = page
        scroll.view.contentY = 0
    }
    Connections {
        target: PanelService
        function onArgsChanged() { if (root.wanted) root.page = PanelService.args.page || "" }
    }

    // Escape on a detail page goes back to the overview and keeps the panel - after the
    // page's own steps, such as an app's menu open on the background apps page
    // (`stepBack`); on the overview it closes the panel. A handler, not `onEscapePressed`:
    // that runs before the close, never instead of it. A page opened over another panel (the
    // notification centre's Do Not Disturb) closes and hands back to it.
    escapeHandler: () => {
        const handsBack = !!(PanelService.args && PanelService.args.returnTo)
        const next = Quick.escapeStep(root.page, detailLoader.item, handsBack)
        if (next === null) return false
        root.page = next
        return true
    }

    ColumnLayout {
        width: parent.width
        spacing: Metrics.panelGap

        PanelHeader {
            id: header
            Layout.fillWidth: true
            showBack: root.page.length > 0
            onBackPressed: root.page = ""
            // On the overview the time stands where a name would: the notch's own, bold and
            // a little let through - one item, so it can travel between the two.
            showLeading: root.page.length === 0
            leading: DigitText {
                id: quickClock
                objectName: "quickClock"
                Layout.alignment: Qt.AlignVCenter
                text: NotchLogic.timeText(WallClock.minute, SettingsService.twelveHourClock)
                color: Colors.text
                opacity: root.clockFlying ? 0 : clockMouse.pressed ? Effects.mutedOpacity : Effects.notchClockGlass
                pixelSize: Typography.headlineSize
                weight: Typography.bold
                letterSpacing: Typography.pillClockTracking
                // Out of the open notch, a click goes back into it.
                MouseArea {
                    id: clockMouse
                    anchors.fill: parent
                    enabled: root.clockReturns
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.returnToNotch()
                }
            }
            title: Quick.pageTitle(root.page)

            // The battery at the top right: its drawing, and the figure as
            // long as no battery tile on the panel shows it.
            RowLayout {
                visible: root.page.length === 0 && PowerService.hasBattery
                Layout.rightMargin: Metrics.spaceSm
                spacing: Metrics.spaceXs
                ShellText {
                    visible: LayoutService.quickTypes.indexOf("battery") < 0
                    text: PowerService.percent + "%"  // digits: font - beside its own level
                    role: "small"
                    muted: true
                    font.features: { "tnum": 1 }
                }
                BatteryIcon { size: Metrics.iconMd }
            }
            // The bar's own glyph for the background apps (WidgetRegistry's "tray"): 3x3
            // dots.
            ShellButton {
                focusOnTab: false
                visible: root.page.length === 0 && TrayService.items.length > 0
                icon: "󰍜"; variant: "ghost"; iconSize: Metrics.iconMd
                toolTip: "Background apps"
                onClicked: root.page = "tray"
            }
            // On a detail page, the Settings page of that page (the only way
            // there from the Audio and Power pages); on the overview, Settings
            // where it was left.
            ShellButton {
                focusOnTab: false
                icon: Icons.settings; variant: "ghost"; iconSize: Metrics.iconMd; toolTip: "Settings"
                onClicked: {
                    const target = Quick.settingsPage(root.page)
                    if (target.length) PanelService.open("settings", { page: target })
                    else PanelService.open("settings")
                }
            }
            ShellButton { focusOnTab: false; icon: Icons.poweroff; variant: "ghost"; iconSize: Metrics.iconMd; toolTip: "Power"; onClicked: PanelService.open("powerMenu") }
        }

        // The panel caps its own height at the room below its top edge, so the pages
        // scroll rather than running off the bottom of the screen. The floor is one grid
        // row, so the body can never compute to nothing.
        ScrollList {
            id: scroll
            Layout.fillWidth: true
            card: false
            maxHeight: Math.max(Metrics.quickGridUnit,
                root.roomBelowTop - header.height - Metrics.panelPadding * 2 - Metrics.panelGap)

            // The overview, kept between opens (keepOverview) and hidden behind a detail
            // page; a hidden item takes no room in the list. A page name it does not know
            // shows the overview. Each fades in when the page changes while the panel is
            // open (PageFade): the card's height glides between pages, and the content
            // would otherwise swap in one frame.
            Loader {
                id: overviewLoader
                width: parent.width
                active: root.shown || (root.keepOverview && root.overviewBuilt)
                visible: root.detailPage === null
                sourceComponent: overview
                onLoaded: root.overviewBuilt = true
                PageFade { target: overviewLoader; key: root.page; live: root.openProgress === 1 }
            }
            // A detail page: unloaded while hidden, so pages stop scans and
            // discovery on close.
            Loader {
                id: detailLoader
                width: parent.width
                active: root.shown && root.detailPage !== null
                visible: active
                sourceComponent: root.detailPage
                PageFade { target: detailLoader; key: root.page; live: root.openProgress === 1 }
            }
        }
    }

    readonly property Component detailPage: page === "network" ? networkPage
        : page === "bluetooth" ? bluetoothPage
        : page === "audio" ? audioPage
        : page === "dnd" ? dndPage
        : page === "power" ? powerPage
        : page === "tray" ? trayPage : null
    Component { id: overview; OverviewPage { panel: root; onOpenPage: name => root.page = name } }
    Component { id: networkPage; NetworkPage {} }
    Component { id: bluetoothPage; BluetoothPage {} }
    // The app streams are bound while the page lists them (AudioService.trackNodes).
    Component {
        id: audioPage
        AudioPage {
            Component.onCompleted: AudioService.trackNodes()
            Component.onDestruction: AudioService.untrackNodes()
        }
    }
    Component { id: dndPage; DndPage {} }
    Component { id: powerPage; PowerPage {} }
    Component { id: trayPage; TrayPage {} }
}
