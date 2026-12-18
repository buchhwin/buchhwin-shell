pragma Singleton
import Quickshell
import QtQuick
import qs.services

Singleton {
    readonly property int spaceXxs: 2
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 20
    readonly property int spaceXxl: 28

    // How far a rejected password field shakes; a distance, so the space ladder can change without it.
    readonly property int shakeOffset: 10

    // Corner radii scale with Settings > Appearance > Shell corners (20 = default).
    readonly property real cornerScale: Math.max(0, Math.min(32, SettingsService.value("appearance.shellRadius"))) / 20
    readonly property int radiusXs: Math.round(6 * cornerScale)
    readonly property int radiusSm: Math.round(10 * cornerScale)
    readonly property int radiusMd: Math.round(12 * cornerScale)
    readonly property int radiusLg: Math.round(16 * cornerScale)
    readonly property int radiusPill: 999
    // Semantic radii: every surface picks one, so a highlight never gets rounder than what holds it.
    // A panel's corner is its card's plus the inset, so the two run parallel. The inset
    // scales down with the corner setting (square stays square) but not above the default.
    readonly property int radiusPanel:
        radiusCard + Math.min(panelPadding, Math.round(panelPadding * cornerScale))
    // The same derivation for a panel that insets its cards by something other than panelPadding.
    function panelRadius(inset) {
        return radiusCard + Math.min(inset, Math.round(inset * cornerScale))
    }
    readonly property int radiusCard: radiusLg      // a card, tile, row, field or highlight on a panel
    readonly property int radiusInner: radiusSm     // a thumbnail, bar or swatch inside a card
    readonly property int radiusTiny: radiusXs      // the smallest marks
    // Controls are capsules up to the default corners and flatten below it.
    readonly property real controlRoundness: Math.min(1, cornerScale)
    function pillRadius(size) { return size / 2 * controlRoundness }

    readonly property int borderWidth: 1
    readonly property int focusBorderWidth: 2
    // Focus ring drawn outside a control, plus the gap to the control itself.
    readonly property int focusRingWidth: 2
    readonly property int focusRingGap: 2
    readonly property int controlHeight: 40
    // A trough around full-height parts (the segmented control).
    readonly property int controlHeightLg: controlHeight + spaceSm
    // Past these widths a button's words or a row's trailing note elide instead of widening the row.
    readonly property int buttonTextMax: 260
    readonly property int trailingTextMax: 160
    readonly property int toolTipMaxWidth: 320
    // A named workspace's capsule elides past this, so a long name cannot push the strip apart.
    readonly property int workspaceLabelMax: 96
    readonly property int controlHeightSm: 30
    readonly property int rowHeight: 48
    readonly property int tileHeight: 72
    // Control center tiles: one rounding for all; a switch tile's state circle fills the pill's end.
    readonly property real tileRadius: pillRadius(tileHeight)
    readonly property int tileCircle: tileHeight - spaceMd * 2
    // The colour picker's loupe; the zoom is also the drawn size of one pixel.
    readonly property int colorLoupeSize: 132
    readonly property int colorLoupeZoom: 12
    readonly property int colorSwatch: 40
    // The usage bar a widget shows once it is big enough (WidgetBase.meter).
    readonly property int widgetMeterWidth: 56
    // One row of the control center's grid; a standard tile is two rows plus one gap (72).
    readonly property int quickGridUnit: 30
    // Content width one grid column is worth; the column count is floored, so 4 stays reachable.
    readonly property int quickGridCell: 210
    readonly property int quickGridColumns: 4
    // The hint that a list has more below it.
    readonly property int scrollHintWidth: 3
    // One wheel notch scrolls a browser's distance (Chrome 120, Firefox 132), not Qt's 72.
    readonly property int scrollNotch: 120
    // Touchpad pixels are multiplied by this so a swipe travels as far as in a browser.
    readonly property real scrollFingerFactor: 2
    // Fastest fling start in px/s: a hard throw moves about a page, not to the list's end.
    readonly property int scrollFlingMax: 4800
    readonly property int controlPadding: 20
    readonly property int controlPaddingSm: 14

    readonly property int iconXs: 14
    readonly property int iconSm: 16
    readonly property int iconMd: 20
    readonly property int iconLg: 26
    readonly property int iconXl: 36
    // The lock screen's grid: taller rows than the control center's, read from across a room.
    readonly property int lockGridUnit: 44
    // Two columns so the centred grid's two-wide items sit under the screen's middle.
    readonly property int lockGridCell: 340
    readonly property int lockGridColumns: 2
    readonly property int lockGridWidth: 720
    readonly property int lockFieldWidth: 260
    // The password dots: size and gap land on whole device pixels at 1, 1.5 and 2.
    readonly property int lockDot: 8
    readonly property int lockDotGap: 6
    readonly property int lockDotLimit: 18
    readonly property int lockClockTop: 72
    readonly property int coverSize: 72

    readonly property int toggleWidth: 46
    readonly property int toggleHeight: 26
    readonly property int toggleKnob: 20
    // A knobless capsule slider whose fill is the value; the hit target is never under sliderHit.
    readonly property int sliderTrack: 24
    readonly property int sliderTrackCompact: 16
    // The control center's sliders: thick enough to carry their glyph inside.
    readonly property int sliderStroke: 3
    readonly property int sliderHit: 24
    // A bar widget's level meter (volume, the system meters).
    readonly property int widgetMeterHeight: 8
    // What a slider is worth when nothing tells it to fill its row.
    readonly property int sliderWidth: 160
    // Progress bars that are not sliders (battery, rain, OSD level).
    readonly property int progressTrack: 5
    // A thin level bar (the system meters, the dashboard's rows).
    readonly property int meterHeight: 6

    // Hyprland's gaps_out (checks.py hypr keeps them equal); surfaces reserve that much less.
    readonly property int windowGap: 12
    readonly property int screenMargin: 16
    readonly property int panelTopOffset: 92
    readonly property int panelPadding: 20
    readonly property int panelGap: spaceMd
    // Between a page's cards and sections; the control center grid's step, so pages match it.
    readonly property int pageGap: spaceMd
    // Between the cards of a card grid (control center, dashboard, session menu).
    readonly property int cardGridGap: spaceMd
    readonly property int controlCenterWidth: 640
    // How narrow and how wide the control center may be dragged.
    readonly property int controlCenterMinWidth: 360
    readonly property int controlCenterMaxWidth: 900
    // Emoji picker: ten cells wide.
    readonly property int emojiWidth: 560
    readonly property int emojiHeight: 520
    readonly property int emojiCell: 52
    readonly property int dotSize: 6
    readonly property int toneSelectWidth: 150
    // The clipboard panel and the overview's search field.
    readonly property int launcherWidth: 880
    readonly property int launcherHeight: 600
    // Decode width of the wallpaper picker's pictures; thumbnails are cached at twice it.
    readonly property int wallpaperPickerTile: 260
    // A strip picture at rest (the middle one is drawn Effects.pickerCentreScale larger).
    readonly property int wallpaperStripTile: 240
    readonly property int wallpaperStripWidth: 1240
    // One cell of Settings > Wallpaper's grid; the column count follows the card's width.
    readonly property int wallpaperGridCell: 170
    readonly property int notificationWidth: 380
    readonly property int notificationCenterWidth: 430
    // The notification centre grows with its list up to the max height, then scrolls.
    readonly property int notificationListWidth: 520
    readonly property int notificationListMaxHeight: 720
    // The session menu is large because a wrong click costs a session.
    readonly property int powerMenuWidth: 780
    readonly property int powerMenuTileHeight: 128
    readonly property int powerMenuIcon: 40
    // Settings grows with the interface font rather than squeezing its content.
    readonly property int settingsWidth: Math.round(980 * Typography.scale)
    readonly property int settingsHeight: Math.round(680 * Typography.scale)
    // The least Settings may be pulled to by its grip.
    readonly property int settingsMinWidth: Math.round(720 * Typography.scale)
    readonly property int settingsMinHeight: Math.round(460 * Typography.scale)
    readonly property int settingsSidebarWidth: Math.round(230 * Typography.scale)
    // The shortcut sheet is wide for a third column; ShellPanel clamps it to the screen.
    readonly property int shortcutSheetWidth: Math.round(1320 * Typography.scale)
    readonly property int shortcutSheetHeight: Math.round(760 * Typography.scale)
    // What one sheet column needs before a third column is worth having.
    readonly property int shortcutColumnWidth: Math.round(380 * Typography.scale)
    // The dashboard's grid is coarser than the control center's: a layout caps a cell at six rows.
    readonly property int dashboardMinWidth: 420
    readonly property int dashboardMaxWidth: 1600
    readonly property int dashboardGridUnit: 64
    readonly property int dashboardGridCell: 420
    readonly property int dashboardGridColumns: 3
    // The day pane beside it (a day's events, the event form): a card as wide as the month's,
    // wider with the interface text.
    readonly property int dayPaneWidth: Math.round(dashboardGridCell * Math.max(1, Typography.scale))
    readonly property int formLabelWidth: 64
    readonly property int timeFieldWidth: 84
    readonly property int dateFieldWidth: 116
    // Small popups opened from a pill or widget (Wi-Fi, Bluetooth, media …).
    readonly property int popupWidth: 380
    // Settings' spacing scale.
    readonly property int settingsNavIcon: 28
    readonly property int settingsNavRow: settingsNavIcon + spaceSm * 2
    readonly property int settingsHistory: 30
    readonly property int settingsContentMax: Math.round(760 * Typography.scale)
    readonly property int settingsGroupGap: spaceXl
    readonly property int settingsPageGap: spaceXxl
    readonly property int settingsCardPadX: spaceLg
    readonly property int settingsCardPadY: spaceXs
    // Between two rows of a card, the hairline in its middle.
    readonly property int settingsRowGap: spaceMd
    readonly property int settingsRowIcon: iconMd
    // A slider or a text field at a row's end.
    readonly property int settingsWideControl: Math.round(300 * Typography.scale)
    // A dropdown at a row's end.
    readonly property int selectMinWidth: Math.round(120 * Typography.scale)
    readonly property int selectMaxWidth: Math.round(280 * Typography.scale)
    // The launcher's simple style.
    readonly property int launcherSimpleWidth: 600
    readonly property int launcherSimpleRows: 7
    readonly property int launcherSimpleEmptyRows: 2
    readonly property int launcherSimpleRow: 62
    readonly property int launcherSimpleTile: 46
    readonly property int launcherSimpleMark: 3
    // A popup whose list is the point (Wi-Fi, Bluetooth): wide, the list in two columns.
    readonly property int popupWideWidth: 620
    // The system popup, its three cards side by side.
    readonly property int popupSystemWidth: 980
    // A popup that puts two columns side by side (weather).
    readonly property int popupSplitWidth: 660
    readonly property int popupListHeight: 270
    readonly property int popupIconTile: 36
    readonly property int popupPlayButton: 52
    readonly property int popupMediaWidth: 580
    readonly property int popupMediaCover: 168
    readonly property int popupMediaVolume: 90

    // Content-width breakpoints for responsive panel layouts.
    readonly property int compactWidth: 520

    // Snap distance for a dragged display, and how far a press moves before it is a drag.
    readonly property int snapThreshold: 12
    readonly property int dragThreshold: 3

    // Gaps along the bar and dock follow the space ladder; sizes across them keep window room fixed.
    readonly property int pillHeight: 32
    readonly property int pillPadding: 12
    readonly property int pillItemGap: spaceSm
    // Gap between a round cover and the pill edge, equal on all sides.
    readonly property int pillCoverInset: 4
    // Bar style "bar": the hover highlight is inset from the bar edge.
    readonly property int barHighlightInset: spaceXs
    readonly property int barSegmentPadding: spaceSm
    readonly property int barSegmentGap: 2
    readonly property int barGroupGap: spaceSm
    readonly property int barSeparatorWidth: 1
    readonly property int barSeparatorHeight: 14
    // One arrow-key press on the display arrangement; also its snap distance, so a press never stops short.
    readonly property int nudgeStep: 10
    readonly property int nudgeFineStep: 1
    // Decode width of an overview card's wallpaper; a wallpaper can be 5120 px across.
    readonly property int overviewCardSourceWidth: 480

    // Notch: the surface is sized for the expanded shape; input only reaches the drawn shape.
    readonly property int notchHeight: 32
    readonly property int notchMinWidth: 164
    readonly property int notchPadding: 16
    // The stroke of the strip's countdown ring.
    readonly property int notchRingStroke: 3
    // The countdown's ring in the strip.
    readonly property int notchTimerRing: 16
    // How much room a track title in the open notch gets before it elides.
    readonly property int notchDisplayTextWidth: 260
    // The ears follow the shell-corner setting, so a square shell gets a square notch.
    readonly property int notchEar: Math.round(7 * cornerScale)
    readonly property int notchRadius: 11
    // Workspace dots; the active capsule's neighbours sit closer, it takes some of their air.
    readonly property int workspaceBarWidth: 9
    readonly property int workspaceBarActiveWidth: 26
    readonly property int workspaceBarHeight: 13
    readonly property int workspaceBarGap: 8
    readonly property int workspaceBarActiveGap: 5
    // The active capsule's halo: how far its blur reaches.
    readonly property int workspaceGlowRadius: 10
    // The island's drawn glyphs (WidgetBase.glyph), sized to the notch's clock.
    readonly property int signalBarWidth: 3
    readonly property int signalBarMin: 4
    readonly property int signalBarStep: 2
    readonly property int batteryGlyphNub: 2
    // The drawn battery (BatteryCapsule): its case.
    readonly property int batteryCapsuleWidth: 22
    readonly property int batteryCapsuleHeight: 12
    // The wired connection's drawn screen (NetworkWidget).
    readonly property int wiredGlyphWidth: 18
    readonly property int wiredGlyphHeight: 14
    // A status widget's switch (WidgetSwitch): the settings' toggle at this share.
    readonly property real widgetSwitchScale: 0.7
    // The simple overview.
    readonly property int notchSimpleWidth: 640
    readonly property int notchSimpleRule: 240
    readonly property int notchSimpleCover: 56
    readonly property int notchSimpleSide: spaceMd
    // The open notch's pages share one size (tall enough for a six-week month),
    // so turning pages never resizes the notch.
    readonly property int notchPageWidth: notchSimpleWidth
    readonly property int notchPageHeight: 236
    readonly property int notchPageDot: 5
    readonly property int notchPageDotLong: 14
    readonly property int notchPageButton: 34
    readonly property int notchPageButtonLarge: 46
    readonly property int notchPageDay: 26
    readonly property int notchPageMeter: 8
    readonly property int notchPageCover: 168
    readonly property int notchRing: 112
    readonly property int notchRingLarge: 156
    readonly property int notchRingThickness: 10
    readonly property int notchPageWeatherNow: 176
    readonly property int notchPageWeatherIcon: 56
    readonly property int notchPageWeatherDay: 44
    readonly property int notchPageWeatherTemp: 40
    readonly property int notchPageCalendarDay: 150
    readonly property int notchPageEventCard: 56
    readonly property int notchPageCheckRow: 28
    readonly property int notchPageCheck: 18
    readonly property int notchPageCheckBorder: 2
    readonly property int notchPageStatName: 120
    readonly property int notchWideWidth: 700
    // The widest the open notch may be, so the width the surface must hold.
    readonly property int notchMaxExpandedWidth: notchWideWidth
    readonly property int notchExpandedEar: Math.round(14 * cornerScale)
    // Follows its fields the way a panel follows its cards (34 at the default corners).
    readonly property int notchExpandedRadius: panelRadius(18)
    // Kept small: it counts twice, above the pill and below it.
    readonly property int notchPillMargin: 6
    // A generous home anchor, so a dragged notch is easy to put back.
    readonly property int notchHomeSnap: 100
    // How far past its drawn edge a SUPER press still takes the notch: a side's tab is narrow.
    readonly property int notchGrabReach: 8
    // How far a press on the open notch moves up or down to turn a page.
    readonly property int notchSwipeStep: 28
    // A side notch: its least distance from the screen's ends, and its dot.
    readonly property int notchSideMargin: 8
    readonly property int notchEdgeDot: 6
    // Wider than the drawn tab, so a drag inward starts before the pointer leaves it.
    readonly property int notchSideGrab: 32
    readonly property int notchSideMinWidth: 220
    readonly property int notchSideMaxWidth: 360
    readonly property int notchExpandedPadding: panelPadding
    // Generous: the surface is transparent and masked to the shape, so height costs nothing.
    readonly property int notchSurfaceHeight: 600

    readonly property int overviewCardWidth: 420
    // Narrowest a workspace card gets so a monitor's row fits one line; below it, wrap.
    readonly property int overviewCardMinWidth: 210
    // The workspaces of one monitor in sight at once; a row with more scrolls.
    readonly property int overviewColumns: 4

    // Alt+Tab window switcher cards.
    readonly property int switcherCardWidth: 208
    readonly property int switcherPreviewHeight: 128
    readonly property int switcherIconSize: 48

    // On-screen display for volume and brightness.
    readonly property int osdWidth: 300
    // A message OSD grows with its words up to this instead of cutting them off.
    readonly property int osdMessageMaxWidth: 480
    readonly property int osdBottomMargin: 96
    readonly property int osdTimeout: 1400
    // Widget content inside a pill is drawn slightly smaller than on the desktop.
    readonly property real pillContentScale: 0.88

    // Sizes derived from unrelated tokens, named so they can be changed in one place.
    readonly property real clipboardThumbWidth: coverSize * 1.6
    readonly property real trayIconCell: tileHeight * 1.3
    readonly property real forecastNarrowWidth: iconXl * 11
    readonly property real forecastDayWidth: iconXl * 1.4
    readonly property real forecastTempWidth: iconXl * 2
    readonly property real weatherNowIcon: iconXl * 1.5
    readonly property real weatherNowColumn: iconXl * 4
    readonly property real notificationImageSize: iconXl * 2
    readonly property real coverFallbackGlyph: iconXl * 2
    readonly property real statColumnWidth: iconXl * 1.5
    readonly property real overviewSearchWidth: launcherWidth * 0.7

    // An open select's list: five rows and part of a sixth, so it visibly scrolls.
    readonly property int selectListHeight: 220

    // The dock: icon size, body padding, gap between icons.
    readonly property int dockIconSize: 48
    readonly property int dockPadding: 6
    readonly property int dockGap: spaceSm
    // Room before the first unpinned running app, where the separator stands.
    readonly property int dockSeparatorRoom: 10
    readonly property int dockSeparatorLength: 28
    // The strip at the screen edge that still takes the pointer while the dock is hidden.
    readonly property int dockEdgeStrip: 2
    // The hot corner's pointer square, and the control center's one-column width when it opens there.
    readonly property int hotCornerSize: 4
    readonly property int quickCornerWidth: controlCenterMinWidth
    // The name above an icon; the surface includes it so a label never resizes it.
    readonly property int dockLabelHeight: 28
    readonly property int dockLabelGap: 8
    readonly property int dockLabelMaxWidth: 260
    // Running dots: the dot, the active app's wider bar, the gap between.
    readonly property int dockDot: 4
    readonly property int dockDotActive: 12
    readonly property int dockDotGap: spaceXs
    readonly property int dockMaxDots: 3
    // An icon edge to edge stands on the dock's border, so it fills only part of its slot.
    readonly property real dockIconFill: 0.78
    readonly property real dockGlyphFill: 0.6
    // Dock widgets scale with its thickness, up to the ceiling.
    readonly property real dockWidgetFill: 0.62
    readonly property real dockWidgetScaleMax: 1.3
    // A floating dock's distance from the screen edge, and how near a window
    // may come before it counts as touching the dock.
    readonly property int dockMargin: 8
    readonly property int dockCoverSlack: 4
    // The app menu.
    readonly property int dockMenuWidth: 300
    readonly property int dockMenuWindows: 6
    // A panel opened from the dock keeps the screen margin off its body, so its gaps match.
    readonly property int dockPanelGap: screenMargin
    // A pinned app dropped this many icon sizes off the dock is unpinned.
    readonly property real dockUnpinReach: 1.5

    // The marks in a wallpaper thumbnail's corners (current tick, star, slideshow tick).
    readonly property int thumbBadge: iconMd + spaceXs

    // A list fades out at an edge it continues past instead of ending in a hard cut.
    readonly property int listEdgeFade: spaceLg
}
