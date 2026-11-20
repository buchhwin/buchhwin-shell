import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "pages"
import "../../services/settings/SettingsNavLogic.js" as Nav
import "../../services/settings/SettingsFieldLogic.js" as Fields

// Settings app (Super+I): sidebar with search, content pages on the right.
// A window of its own (round 20, the user): Hyprland moves it with Super +
// left button and sizes it with Super + right, as any window - the panel's
// own drag strip and corner grip stuttered and got lost. It opens floating
// and centred (the "buchhwin-settings" window rule), sized as it was last
// closed; Escape or the window's close shuts it (PanelService.settingsOpen).
FloatingWindow {
    id: root
    title: "Settings"
    // PanelService's name for it (its loader, `settings open PAGE`).
    readonly property string panelId: "settings"
    visible: PanelService.settingsOpen
    color: "transparent"
    implicitWidth: SettingsService.value("desktop.settingsWidth") > 0 ? SettingsService.value("desktop.settingsWidth") : Metrics.settingsWidth
    implicitHeight: SettingsService.value("desktop.settingsHeight") > 0 ? SettingsService.value("desktop.settingsHeight") : Metrics.settingsHeight
    minimumSize: Qt.size(Metrics.settingsMinWidth, Metrics.settingsMinHeight)
    // What the page code reads from the panel it used to be.
    readonly property bool wanted: PanelService.settingsOpen
    readonly property bool shown: visible
    // The size it was left at is where it opens next time - its floating
    // size only (round 22): closed fullscreen (Super+F) or tiled, that size
    // came back as the next floating window, as large as a 4K screen and
    // centred on a laptop's.
    onVisibleChanged: if (!visible && width > 0 && height > 0 && freeSized(toplevel()))
        SettingsService.setAll({ "desktop.settingsWidth": Math.round(width), "desktop.settingsHeight": Math.round(height) })
    // This window as Hyprland lists it (as shell.qml's Super+I finds it).
    function toplevel() {
        return Hyprland.toplevels.values.find(window => window.title === "Settings"
            && (window.wayland ? window.wayland.appId : (window.lastIpcObject || {}).class) === "org.quickshell") || null
    }
    function freeSized(window) {
        if (!window) return true
        if (window.wayland && (window.wayland.fullscreen || window.wayland.maximized)) return false
        return (window.lastIpcObject || {}).floating !== false
    }
    // Whether the window is seen: its workspace is the one a screen shows
    // (round 22). A FloatingWindow left open on another workspace stays
    // "visible", and the pages' scans and polls ran on for as long as it was
    // left there (PageActivity reads this). Let go ten seconds after it went
    // out of sight, so a glance at another workspace does not restart a Wi-Fi
    // scan or Bluetooth discovery; back at once when it is seen again.
    // Unknown (no Hyprland, no record yet, a special workspace) is seen.
    readonly property var hyprWindow: visible ? toplevel() : null
    readonly property bool workspaceShown: {
        const workspace = hyprWindow ? hyprWindow.workspace : null
        if (!workspace || workspace.id < 0 || !workspace.monitor || !workspace.monitor.activeWorkspace) return true
        return workspace.monitor.activeWorkspace.id === workspace.id
    }
    property bool inSight: true
    onWorkspaceShownChanged: {
        if (workspaceShown) { sightTimer.stop(); inSight = true }
        else sightTimer.restart()
    }
    Timer { id: sightTimer; interval: 10000; onTriggered: root.inSight = root.workspaceShown }
    // Closed by the compositor (Super + Q, the window's close).
    onClosed: PanelService.close("settings")
    // The panels' surface, so it reads as the shell's.
    // Square and without a border of its own (round 21): Hyprland rounds and
    // borders it as every window. The panel's radius inside the window's
    // smaller one left transparent, blurred corners - a light seam.
    // Opaque since round 22, the user's choice after a nested measurement:
    // translucent, Hyprland blurred all of a nearly screen-sized window on
    // every frame (page switches 15-16 of 284 frames over 16 ms and 30 % GPU,
    // opaque 3-4 and 17 %). The panels' colour without their transparency;
    // the window rule says opaque and no blur (hyprland.lua, windowrules.conf).
    Rectangle {
        anchors.fill: parent
        color: Colors.panelHex
    }
    property string page: "theme"
    property string search: ""
    // Once a page has been shown it stays while the panel comes and goes: see
    // the page Loader below. A minute after it closed for good it is let go,
    // which is the memory a page holds - unless it still has something the
    // user typed and did not hand on (a field with a draft, a display change
    // waiting for its answer), which a reload would throw away. A draft holds
    // it for half an hour at most (SettingsFieldLogic): it used to hold it for
    // the session, and any text did - a search, a test line, a field emptied.
    property bool pageKept: false
    property real closedAt: 0
    onShownChanged: {
        if (shown) { releaseTimer.stop(); pageKept = true }
        else { closedAt = Date.now(); releaseTimer.restart() }
    }
    Timer {
        id: releaseTimer
        interval: Fields.CHECK_MS
        repeat: true
        onTriggered: {
            if (root.shown || !root.pageKept) { stop(); return }
            if (!Fields.releaseNow(Date.now() - root.closedAt, DisplayService.confirming, root.pendingEdits(pageLoader.item))) return
            root.pageKept = false
            stop()
        }
    }
    // The kept page goes first when the window does (round 21). A window
    // hides without destroying what it holds, so a page kept after Settings
    // closed was still there at the shell's exit, and the rows a Repeater made
    // re-ran their bindings in contexts already let go - "Unable to assign
    // [undefined]", once per row (About's nine, Apps' ten), which failed the
    // deploy's smoke. Let go here, the page is destroyed while it is whole.
    // (Qt.application's aboutToQuit comes too late for it.)
    Component.onDestruction: pageKept = false
    function pendingEdits(item) {
        if (!item) return false
        if (item.objectName === "shellTextField" && Fields.holdsDraft(item)) return true
        for (const child of item.children) if (pendingEdits(child)) return true
        return false
    }
    // Sidebar rows (group headings and pages) filtered by the search, and
    // their keys, which is what the sidebar's Repeater runs over (Nav.rowKey).
    readonly property var rows: Nav.rows(search)
    readonly property var rowKeys: rows.map(row => Nav.rowKey(row))
    readonly property var rowByKey: Nav.rowsByKey(rows)
    // What a delegate reads in the moment between its key leaving the list
    // and the delegate going with it.
    readonly property var blankRow: ({ kind: "page", id: "", title: "", icon: "", first: false, last: false })
    readonly property var visiblePageIds: Nav.pageIds(rows)
    readonly property var current: Nav.pageById(page) || Nav.PAGES[0]

    // Up and Down in the search field walk the pages. A held key repeats
    // some thirty times a second, and every step built the page it landed on
    // (in one go, up to ~100 ms for a large page) only for the next step to
    // throw it away. While the key repeats, the sidebar's selection walks on
    // its own and the page follows once the key has rested; a single press
    // still shows its page at once.
    property string steppedTo: ""
    readonly property string selectedPage: steppedTo.length ? steppedTo : page
    function stepPage(delta, repeating) {
        settleSearch()
        const next = Nav.step(rows, selectedPage, delta) || selectedPage
        if (repeating) {
            steppedTo = next
            stepRest.restart()
        } else {
            choosePage(next)
        }
    }
    // The pages visited, for the back and forward arrows over the page (and
    // Alt+Left/Right, the mouse's side buttons), as a browser keeps them.
    property var backPages: []
    property var forwardPages: []
    function choosePage(id, fromHistory) {
        stepRest.stop()
        if (fromHistory !== true && id !== page) {
            backPages = backPages.concat([page]).slice(-Metrics.settingsHistory)
            forwardPages = []
        }
        page = id
        steppedTo = ""
    }
    function goBack() {
        if (!backPages.length) return
        const id = backPages[backPages.length - 1]
        backPages = backPages.slice(0, -1)
        forwardPages = forwardPages.concat([page])
        choosePage(id, true)
    }
    function goForward() {
        if (!forwardPages.length) return
        const id = forwardPages[forwardPages.length - 1]
        forwardPages = forwardPages.slice(0, -1)
        backPages = backPages.concat([page])
        choosePage(id, true)
    }
    Timer { id: stepRest; interval: 150; onTriggered: if (root.steppedTo.length) root.choosePage(root.steppedTo) }
    onSteppedToChanged: Qt.callLater(revealPage)

    // The search starts empty on every open, as in the launcher, the overview
    // and the other searchable panels: a kept one reopened Settings on a
    // filtered sidebar, and Escape (ShellTextField: back to the text at
    // focus) then closed Settings instead of clearing it. The page stays -
    // the selection the cleared text would make is not wanted.
    onWantedChanged: if (wanted) {
        if (searchInput.text.length) {
            searchInput.text = ""
            selectTimer.stop()
        }
        openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section, PanelService.settingsArgs.filter)
        Qt.callLater(revealPage)
        // The window takes the keys, not the search field (round 21): a
        // field with the focus blinks its cursor, and every blink redrew the
        // whole window - and Hyprland its blur behind it - twice a second for
        // as long as Settings was open (44 wakeups/s against 3, nested; the
        // user felt it as everything lagging slightly). Typing still searches:
        // the first character hands over to the field (keyScope below).
        Qt.callLater(() => keyScope.forceActiveFocus())
    }
    // A page asked for by name (`buchhwin settings open PAGE`, a link from
    // another panel). Only a page Settings has: the name used to go straight
    // into the page Loader's path, so `settings open foo` showed Appearance's
    // title over an empty body, logged a load error, and the bad name stuck
    // for every later open.
    function openPage(asked, section, filter) {
        // An old page's id opens the page that holds it now (Nav.ALIASES).
        if (typeof asked === "string" && Nav.pageById(asked)) choosePage(Nav.pageById(asked).id)
        if ((typeof section !== "string" || !section.length) && typeof asked === "string") section = Nav.aliasSection(asked)
        askedFilter = typeof filter === "string" ? filter : ""
        Qt.callLater(applyFilter)
        if (typeof section === "string" && section.length) {
            askedSection = section
            sectionTries = 0
            sectionReveal.restart()
        }
    }
    // A filter asked for with the page (`{ page: "installed", filter: name }`
    // from the start menu's and the dock's Uninstall …): handed to a page
    // that has a filter (`filterBy`) once it is loaded, and then forgotten.
    property string askedFilter: ""
    function applyFilter() {
        const item = pageLoader.item
        if (!askedFilter.length || !item || typeof item.filterBy !== "function") return
        item.filterBy(askedFilter)
        askedFilter = ""
    }
    // A section asked for by its title (`{ page, section }`: a panel's
    // Settings button): scrolled to the top of the page's view once the page
    // has laid it out. Desktop extras has seven sections, and a link to the
    // last one landed at the first. Tried for a moment while the page loads
    // and lays out; a title the page does not have is let go.
    property string askedSection: ""
    property int sectionTries: 0
    Timer {
        id: sectionReveal
        interval: 60
        repeat: true
        onTriggered: {
            root.sectionTries += 1
            if (root.revealSection() || root.sectionTries >= 20) {
                stop()
                root.askedSection = ""
            }
        }
    }
    function findSection(item, title) {
        if (!item || item.visible === false) return null
        if (item.title === title && item.scope !== undefined) return item
        for (const child of item.children) {
            const found = findSection(child, title)
            if (found) return found
        }
        return null
    }
    // A page opens on its first section; the others are titles to open
    // (round 20).
    //
    // A page found by a search opens the sections that name what was
    // searched for - in their title, description, hint, keywords or the
    // rows they have built - and the first where none does. It used to open them all,
    // which built every lazy body (Theme went back to its 1572 items) and
    // opened Calendar's KDE PIM section, whose accounts poll then ran every
    // 10 s for a weather search. `keepOpen`: the page shown already, whose
    // sections the user may have opened, only opens more.
    function openFirstSection(item, keepOpen) {
        const sections = collapsibles(item, [])
        const words = root.search.toLowerCase().split(/\s+/).filter(word => word.length > 0)
        if (words.length) {
            const found = sections.filter(section => sectionNames(section, words))
            sections.forEach((section, index) => {
                const wanted = found.length ? found.indexOf(section) >= 0 : index === 0
                if (wanted || !keepOpen) section.expanded = wanted
            })
            return
        }
        const open = Nav.openSections(root.current.id)
        sections.forEach((section, index) => section.expanded = open.length ? open.indexOf(section.title) >= 0 : index === 0)
    }
    // Every search word is in the section's own words or in a row it has
    // built. A folded lazy one has built none yet and names its rows in
    // `keywords` (SettingsSection) - building them all for a search is
    // what this was to avoid.
    function sectionNames(section, words) {
        const parts = [section.title, section.description, section.hint, section.keywords || ""]
        const walk = item => {
            for (const child of item.children) {
                for (const key of ["label", "title", "text", "hint"])
                    if (typeof child[key] === "string" && child[key].length) parts.push(child[key])
                walk(child)
            }
        }
        walk(section)
        const text = parts.join(" ").toLowerCase()
        return words.every(word => text.indexOf(word) >= 0)
    }
    function collapsibles(item, found) {
        if (!item) return found
        if (item.collapsible === true && item.scope !== undefined) found.push(item)
        for (const child of item.children) collapsibles(child, found)
        return found
    }
    function revealSection() {
        if (!askedSection.length || !pageLoader.item || contentFlick.height <= 0) return false
        const section = findSection(pageLoader.item, askedSection)
        if (!section || section.height <= 0) return false
        // A link to a section opens it, and is scrolled to on the next try,
        // once its rows are laid out (a lazy one builds them as it opens):
        // scrolled at once, the page was still as short as with it folded,
        // and a section near the end was not brought to the top.
        if (section.collapsible && !section.expanded) {
            section.expanded = true
            return false
        }
        const top = section.mapToItem(contentFlick.contentItem, 0, 0).y - Metrics.spaceLg
        const maxY = Math.max(0, contentFlick.contentHeight - contentFlick.height)
        contentFlick.contentY = Math.max(0, Math.min(maxY, top))
        return true
    }
    onPageChanged: {
        contentFlick.contentY = 0
        Qt.callLater(revealPage)
    }

    // The first page the search leaves visible becomes the page.
    function selectFirstMatch() {
        selectTimer.stop()
        if (!visiblePageIds.length) return
        // The page shown already is not loaded again, and its sections
        // stayed folded over what was searched for (round 22: "night light"
        // on Theme): they open here as on a page that loads.
        if (visiblePageIds[0] === page && root.search.length) openFirstSection(pageLoader.item, true)
        choosePage(visiblePageIds[0])
    }
    // A selection the timer has not made yet, made now.
    function settleSearch() {
        if (selectTimer.running) selectFirstMatch()
    }

    // Scroll the sidebar so the selected page row is visible (the one the
    // arrow keys are on while they repeat).
    function revealPage() {
        const target = root.selectedPage
        const index = rows.findIndex(item => item.kind === "page" && item.id === target)
        const row = index >= 0 ? sidebarRepeater.itemAt(index) : null
        // Before the panel is laid out the list has no height yet.
        if (!row || sidebarFlick.height <= 0) return
        const maxY = Math.max(0, sidebarFlick.contentHeight - sidebarFlick.height)
        const bottom = row.y + row.height
        // The page comes in with its group's heading above it whenever the
        // two fit together: only the first page of a group used to bring its
        // heading, and scrolled to the row alone, the group's card was cut
        // square under the search field. A group too long for
        // that brings the row to the edge.
        const headingAt = Nav.headingIndex(rows, target)
        const heading = headingAt >= 0 ? sidebarRepeater.itemAt(headingAt) : null
        const withHeading = heading !== null && bottom - heading.y <= sidebarFlick.height
        const top = withHeading ? heading.y : row.y
        if (top < sidebarFlick.contentY) sidebarFlick.contentY = top
        else if (bottom > sidebarFlick.contentY + sidebarFlick.height)
            sidebarFlick.contentY = Math.min(maxY, withHeading ? top : bottom - sidebarFlick.height)
    }
    // The same for the page: Tab walked to a control below the fold and left
    // it there, focused and out of sight. Whatever takes the focus inside the
    // page is scrolled into view, with a little air around it.
    function revealFocus(item) {
        let inside = false
        for (let walk = item; walk; walk = walk.parent)
            if (walk === contentFlick.contentItem) { inside = true; break }
        if (!inside || contentFlick.height <= 0) return
        const top = item.mapToItem(contentFlick.contentItem, 0, 0).y - Metrics.spaceLg
        const bottom = top + item.height + Metrics.spaceLg * 2
        const maxY = Math.max(0, contentFlick.contentHeight - contentFlick.height)
        if (top < contentFlick.contentY) contentFlick.contentY = Math.max(0, top)
        else if (bottom > contentFlick.contentY + contentFlick.height)
            contentFlick.contentY = Math.min(maxY, bottom - contentFlick.height)
    }
    readonly property Item focusedItem: contentFlick.Window.activeFocusItem
    onFocusedItemChanged: if (focusedItem) revealFocus(focusedItem)
    Connections {
        target: PanelService
        function onSettingsSerialChanged() { if (root.wanted) root.openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section, PanelService.settingsArgs.filter) }
    }

    // The window is its own: it needs a tooltip layer of its own (round 21 -
    // ShellPanel brought one, and since Settings became a window no "i" and
    // no button tip showed), and Escape is taken here, after it has passed
    // the focused control: a Shortcut fired before the search field, a
    // select's open list or a field's draft could take it, and closed the
    // whole window instead.
    ToolTipLayer { id: tips; z: 100 }
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        readonly property Item toolTipLayer: tips
        Keys.onEscapePressed: PanelService.close("settings")
        // Type to search: a character nothing focused took goes to the search
        // field, which takes the focus from there.
        Keys.onPressed: event => {
            if (searchInput.inputActiveFocus || event.text.length !== 1 || event.text.trim().length === 0
                || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                || event.text.charCodeAt(0) < 32 || event.text.charCodeAt(0) === 127) return
            searchInput.focusInput()
            searchInput.text += event.text
            event.accepted = true
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: Metrics.panelPadding
            spacing: Metrics.spaceXl

            ColumnLayout {
                Layout.preferredWidth: Metrics.settingsSidebarWidth
                Layout.maximumWidth: Metrics.settingsSidebarWidth
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: Metrics.spaceSm

                // The panels' header at their size, so "Settings" is as large as
                // "Control center". The gear stays: this heads a list of pages,
                // each with its icon, rather than a page.
                PanelHeader {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Metrics.spaceXs
                    icon: Icons.settings
                    title: "Settings"
                }

                ShellTextField {
                    focusOnTab: false
                    id: searchInput
                    Layout.fillWidth: true
                    icon: Icons.search
                    placeholder: "Search settings …"
                    // The list filters on every keystroke; the page follows after
                    // a pause. Selecting on each character replaced the page each
                    // time, and a page is destroyed and built again when it is
                    // replaced - its radios flickered and its scans (Bluetooth,
                    // Wi-Fi) started over per letter typed.
                    onTextChanged: {
                        root.search = text
                        selectTimer.restart()
                    }
                    onAccepted: root.selectFirstMatch()
                    // Up/Down walk the visible pages; headings are skipped. A
                    // selection still waiting on the timer lands first, so the
                    // step starts from the match and not from the page before.
                    Keys.onUpPressed: event => root.stepPage(-1, event.isAutoRepeat)
                    Keys.onPressed: event => {
                        if (!(event.modifiers & Qt.AltModifier)) return
                        if (event.key === Qt.Key_Left) { root.goBack(); event.accepted = true }
                        else if (event.key === Qt.Key_Right) { root.goForward(); event.accepted = true }
                    }
                    Keys.onDownPressed: event => root.stepPage(1, event.isAutoRepeat)
                    Timer { id: selectTimer; interval: 200; onTriggered: root.selectFirstMatch() }
                }

                // The page list scrolls when it is taller than the panel (small or
                // scaled screens); title and search stay in place.
                //
                // Its rows fade out at an edge the list goes on past, instead of
                // ending in a straight cut: the groups' cards were cut square
                // right under the search field. Only while there
                // is more to scroll to; a list that fits draws as it always did,
                // without a layer. The layer stays on while the list overflows,
                // whichever edge has more: turning it on and off as the list
                // reached an end built a new effect in that frame (round 22,
                // the user: Settings still stuttered) - the mask's ramps follow
                // the edges instead.
                Flickable {
                    id: sidebarFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: sidebarColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onHeightChanged: root.revealPage()
                    ScrollFeel { view: sidebarFlick }
                    readonly property bool moreAbove: contentY > 0
                    readonly property bool moreBelow: contentY + height < contentHeight - 1
                    readonly property bool overflows: contentHeight > height + 1
                    layer.enabled: root.shown && height > 0 && overflows
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: sidebarFade
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    // Dense rows, so more of the 27 pages fit at the default size:
                    // at a control's height (44 px) and 8 px apart, about a third
                    // of them did, and Devices, Apps and System were always below
                    // the fold. A row is a small control's height now, its group's
                    // rows 2 px apart on the one card; a heading keeps its air.
                    ColumnLayout {
                        id: sidebarColumn
                        width: sidebarFlick.width
                        spacing: Metrics.spaceXxs

                        Repeater {
                            id: sidebarRepeater
                            // Keyed by strings (Nav.rowKey): a row stays while its
                            // key does, and a keystroke builds nothing.
                            model: ScriptModel { values: root.rowKeys }
                            Item {
                                id: sidebarRow
                                required property string modelData
                                required property int index
                                readonly property var row: root.rowByKey[modelData] || root.blankRow
                                readonly property bool heading: row.kind === "heading"
                                Layout.fillWidth: true
                                // Headings get space above them, less for the first,
                                // and a little below, over their group's card.
                                implicitHeight: heading ? headingLabel.implicitHeight + (index > 0 ? Metrics.spaceLg : Metrics.spaceXs) + Metrics.spaceXs
                                    : Metrics.controlHeightSm + Metrics.spaceXxs

                                SectionLabel {
                                    id: headingLabel
                                    visible: sidebarRow.heading
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: Metrics.spaceMd
                                    anchors.bottomMargin: Metrics.spaceXs
                                    text: sidebarRow.heading ? sidebarRow.row.title : ""
                                }
                                // A page: its icon in a circle and its name, the
                                // chosen one on a capsule (round 20, plainer).
                                Rectangle {
                                    id: pageRow
                                    visible: !sidebarRow.heading
                                    anchors.fill: parent
                                    readonly property bool chosen: !sidebarRow.heading && sidebarRow.row.id === root.selectedPage
                                    radius: height / 2
                                    color: chosen ? Colors.surface2 : pageMouse.containsMouse ? Colors.hover : "transparent"
                                    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: sidebarRow.row.title
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: Metrics.spaceXs
                                        anchors.rightMargin: Metrics.spaceMd
                                        spacing: Metrics.spaceMd
                                        Rectangle {
                                            implicitWidth: Metrics.settingsNavIcon
                                            implicitHeight: Metrics.settingsNavIcon
                                            radius: width / 2
                                            color: pageRow.chosen ? Colors.accentFill : Colors.surface2
                                            ShellIcon {
                                                anchors.centerIn: parent
                                                glyph: sidebarRow.heading ? "" : sidebarRow.row.icon
                                                size: Metrics.iconXs
                                                color: pageRow.chosen ? Colors.accentFillText : Colors.text
                                            }
                                        }
                                        ShellText {
                                            Layout.fillWidth: true
                                            text: sidebarRow.heading ? "" : sidebarRow.row.title
                                            elide: Text.ElideRight
                                        }
                                    }
                                    MouseArea {
                                        id: pageMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (sidebarRow.row.id.length) root.choosePage(sidebarRow.row.id)
                                    }
                                }
                            }
                        }

                        // Where the list would be: an empty sidebar under a search
                        // reads as the panel having broken, not as no match.
                        EmptyState {
                            Layout.fillWidth: true
                            Layout.topMargin: Metrics.spaceLg
                            visible: root.search.length > 0 && root.rows.length === 0
                            icon: Icons.search
                            title: "No settings match"
                        }
                    }
                }

                // The sidebar's mask: opaque, with a ramp to nothing along an edge
                // that has more beyond it. Never drawn itself (and so not laid out).
                Rectangle {
                    id: sidebarFade
                    visible: false
                    width: sidebarFlick.width
                    height: sidebarFlick.height
                    layer.enabled: sidebarFlick.layer.enabled
                    readonly property real ramp: height > 0 ? Math.min(0.5, Metrics.listEdgeFade / height) : 0
                    gradient: Gradient {
                        GradientStop { position: 0; color: sidebarFlick.moreAbove ? "transparent" : Colors.maskShown }
                        GradientStop { position: sidebarFade.ramp; color: Colors.maskShown }
                        GradientStop { position: 1 - sidebarFade.ramp; color: Colors.maskShown }
                        GradientStop { position: 1; color: sidebarFlick.moreBelow ? "transparent" : Colors.maskShown }
                    }
                }
            }

            Rectangle { Layout.fillHeight: true; implicitWidth: Metrics.borderWidth; color: Colors.border }

            // The page and, under it, whatever the page wants to keep in view.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Back and forward, fixed over the page (round 20). Their row is
                // also where the card is taken to move it: the page under it
                // scrolls and took the press, so a drag up there did nothing on
                // the right half; the row's empty part leaves it to the strip.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Metrics.spaceXs
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.back; compact: true; variant: "ghost"
                        enabledState: root.backPages.length > 0
                        toolTip: "Back"
                        onClicked: root.goBack()
                    }
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.forward; compact: true; variant: "ghost"
                        enabledState: root.forwardPages.length > 0
                        toolTip: "Forward"
                        onClicked: root.goForward()
                    }
                    Item { Layout.fillWidth: true }
                }

                Flickable {
                    id: contentFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: pageColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollFeel { view: contentFlick }

                    ColumnLayout {
                        id: pageColumn
                        width: contentFlick.width
                        spacing: Metrics.panelGap

                        // The page's head: its icon in a circle and its name,
                        // nothing more (round 20); it scrolls away with the page.
                        ShellCard {
                            Layout.fillWidth: true
                            implicitHeight: headColumn.implicitHeight + Metrics.spaceXl * 2
                            ColumnLayout {
                                id: headColumn
                                anchors.centerIn: parent
                                spacing: Metrics.spaceMd
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: Metrics.settingsHeadIcon
                                    implicitHeight: Metrics.settingsHeadIcon
                                    radius: width / 2
                                    color: Colors.surface2
                                    ShellIcon {
                                        anchors.centerIn: parent
                                        glyph: root.current.icon || ""
                                        size: Metrics.iconLg
                                        color: Colors.accentForeground
                                    }
                                }
                                ShellText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.current.title
                                    role: "headline"
                                    font.weight: Typography.semibold
                                }
                            }
                        }

                        // Panels hide instead of closing, and the page stays with the
                        // panel: unloaded on every close, each open paid the first
                        // layout and first render of a 400-600 item page again (a
                        // 101 ms worst frame in the real session, against 17 ms for
                        // the dashboard, which keeps its content). What a page
                        // starts - scans, discovery, trackers, previews - it stops
                        // through PageActivity, which follows the window rather
                        // than the page's lifetime.
                        Loader {
                            id: pageLoader
                            Layout.fillWidth: true
                            active: root.pageKept
                            // The page that is shown, never a raw name: `current`
                            // is always one of Nav.PAGES.
                            source: "pages/" + root.current.id.charAt(0).toUpperCase() + root.current.id.slice(1) + "Page.qml"
                            onLoaded: { root.applyFilter(); root.openFirstSection(item) }
                            // A page chosen while Settings is open fades in
                            // instead of swapping in one frame (Full motion only).
                            PageFade { target: pageLoader; key: root.page; live: root.visible }
                        }
                    }
                }

                // A page may keep an action bar in view by declaring
                // `property Component footer`. Everything on a settings page
                // scrolls, down to the page title - which is right for a title and
                // wrong for an Apply button: on Displays you changed a resolution
                // near the top and then had to scroll to the very end to apply it.
                //
                // It sits outside the Flickable, so it never covers the content;
                // the scroll area is simply shorter while a footer is there.
                //
                // Hidden while it holds nothing: a Loader keeps the height of the
                // item it last held, so after Displays (the one page with a
                // footer) every other page ended 64 px short of the panel, over an
                // empty band.
                Loader {
                    Layout.fillWidth: true
                    Layout.topMargin: sourceComponent ? Metrics.panelGap : 0
                    visible: item !== null
                    readonly property var page: pageLoader.item
                    sourceComponent: page && page.footer ? page.footer : null
                }
            }
        }
    }

    // The mouse's side buttons walk the pages' history; every other click
    // passes through.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => mouse.button === Qt.BackButton ? root.goBack() : root.goForward()
    }
}
