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

// Settings app (Super+I): a sidebar of categories with search, and on the
// right the chosen category's pages, one under the other (round 27).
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
    // the window rule says opaque and no blur (hyprland.lua).
    Rectangle {
        anchors.fill: parent
        color: Colors.panelHex
    }
    // The category shown (round 27): the sidebar lists eight categories, and
    // the right side shows all pages of the chosen one, one under the other
    // (Nav.CATEGORIES). Page ids stay the public names - `settings open PAGE`
    // opens the page's category scrolled to it (openPage).
    property string category: Nav.CATEGORIES[0].id
    property string search: ""
    // Once a page has been shown it stays while the panel comes and goes: see
    // the page blocks below. A minute after it closed for good the pages are
    // let go, which is the memory they hold - unless one still has something
    // the user typed and did not hand on (a field with a draft, a display
    // change waiting for its answer), which a reload would throw away. A draft
    // holds them for half an hour at most (SettingsFieldLogic): it used to
    // hold them for the session, and any text did - a search, a test line, a
    // field emptied.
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
            if (!Fields.releaseNow(Date.now() - root.closedAt, DisplayService.confirming,
                                   root.pageItems().some(item => root.pendingEdits(item)))) return
            root.pageKept = false
            stop()
        }
    }
    // The kept pages go first when the window does (round 21). A window
    // hides without destroying what it holds, so a page kept after Settings
    // closed was still there at the shell's exit, and the rows a Repeater made
    // re-ran their bindings in contexts already let go - "Unable to assign
    // [undefined]", once per row (About's nine, Apps' ten), which failed the
    // deploy's smoke. Let go here, the pages are destroyed while they are
    // whole. (Qt.application's aboutToQuit comes too late for it.)
    Component.onDestruction: pageKept = false
    function pendingEdits(item) {
        if (!item) return false
        if (item.objectName === "shellTextField" && Fields.holdsDraft(item)) return true
        for (const child of item.children) if (pendingEdits(child)) return true
        return false
    }
    // Sidebar rows (the categories the search leaves) and their ids, which is
    // what the sidebar's Repeater runs over (Nav.rowsById).
    readonly property var rows: Nav.rows(search)
    readonly property var rowIds: rows.map(row => row.id)
    readonly property var rowById: Nav.rowsById(rows)
    // What a delegate reads in the moment between its id leaving the list
    // and the delegate going with it.
    readonly property var blankRow: ({ id: "", title: "", icon: "" })
    readonly property var current: Nav.categoryById(category) || Nav.CATEGORIES[0]

    // The category's page blocks (the Repeater's delegates below), in order,
    // and the pages they have loaded.
    function blocks() {
        const found = []
        for (let index = 0; index < pageRepeater.count; ++index) {
            const block = pageRepeater.itemAt(index)
            if (block) found.push(block)
        }
        return found
    }
    function blockFor(pageId) {
        return blocks().find(block => block.pageId === pageId) || null
    }
    function pageItems() {
        return blocks().filter(block => block.page !== null).map(block => block.page)
    }

    // Up and Down in the search field walk the categories. A held key
    // repeats some thirty times a second, and every step built the category
    // it landed on (in one go, up to ~100 ms for a large page) only for the
    // next step to throw it away. While the key repeats, the sidebar's
    // selection walks on its own and the pages follow once the key has
    // rested; a single press still shows its category at once.
    property string steppedTo: ""
    readonly property string selectedCategory: steppedTo.length ? steppedTo : category
    function stepCategory(delta, repeating) {
        settleSearch()
        const next = Nav.step(rows, selectedCategory, delta) || selectedCategory
        if (repeating) {
            steppedTo = next
            stepRest.restart()
        } else {
            chooseCategory(next)
        }
    }
    // The categories visited, for the back and forward arrows over the pages
    // (and Alt+Left/Right, the mouse's side buttons), as a browser keeps them.
    property var backCategories: []
    property var forwardCategories: []
    function chooseCategory(id, fromHistory) {
        stepRest.stop()
        if (fromHistory !== true && id !== category) {
            backCategories = backCategories.concat([category]).slice(-Metrics.settingsHistory)
            forwardCategories = []
        }
        category = id
        steppedTo = ""
    }
    function goBack() {
        if (!backCategories.length) return
        const id = backCategories[backCategories.length - 1]
        backCategories = backCategories.slice(0, -1)
        forwardCategories = forwardCategories.concat([category])
        chooseCategory(id, true)
    }
    function goForward() {
        if (!forwardCategories.length) return
        const id = forwardCategories[forwardCategories.length - 1]
        forwardCategories = forwardCategories.slice(0, -1)
        backCategories = backCategories.concat([category])
        chooseCategory(id, true)
    }
    Timer { id: stepRest; interval: 150; onTriggered: if (root.steppedTo.length) root.chooseCategory(root.steppedTo) }
    onSteppedToChanged: Qt.callLater(revealRow)

    // The search starts empty on every open, as in the launcher, the overview
    // and the other searchable panels: a kept one reopened Settings on a
    // filtered sidebar, and Escape (ShellTextField: back to the text at
    // focus) then closed Settings instead of clearing it. The category stays -
    // the selection the cleared text would make is not wanted.
    onWantedChanged: if (wanted) {
        if (searchInput.text.length) {
            searchInput.text = ""
            selectTimer.stop()
        }
        openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section, PanelService.settingsArgs.filter)
        Qt.callLater(revealRow)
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
    // for every later open. Since round 27 the name opens the category that
    // holds the page, scrolled to the page's block (and to the section, if
    // one is named); a category's own id opens it at its top (Nav.resolve).
    function openPage(asked, section, filter) {
        // An old page's id opens the page that holds it now (Nav.ALIASES).
        const target = Nav.resolve(asked)
        if (target) chooseCategory(target.category)
        if ((typeof section !== "string" || !section.length) && typeof asked === "string") section = Nav.aliasSection(asked)
        askedFilter = typeof filter === "string" ? filter : ""
        Qt.callLater(applyFilter)
        revealTarget(target ? target.page : "", typeof section === "string" ? section : "")
    }
    // A filter asked for with the page (`{ page: "installed", filter: name }`
    // from the start menu's and the dock's Uninstall …): handed to a page
    // that has a filter (`filterBy`) once it is loaded, and then forgotten.
    property string askedFilter: ""
    function applyFilter() {
        if (!askedFilter.length) return
        const item = pageItems().find(page => typeof page.filterBy === "function")
        if (!item) return
        item.filterBy(askedFilter)
        askedFilter = ""
    }
    // A page and a section of it asked for (`{ page, section }`: a panel's
    // Settings button; a search's first match): the page's block is loaded
    // at once, whatever its place in the category, and scrolled to the top
    // of the view once it is laid out - and the section, by its title, once
    // the page has laid that out. Desktop extras has seven sections, and a
    // link to the last one landed at the first. Tried for a moment while the
    // page loads and lays out; a title the page does not have is let go, with
    // the page itself in view.
    property string askedPage: ""
    property string askedSection: ""
    property int revealTries: 0
    function revealTarget(pageId, section) {
        askedPage = pageId
        askedSection = section
        revealTries = 0
        if (askedPage.length || askedSection.length) sectionReveal.restart()
        else sectionReveal.stop()
    }
    Timer {
        id: sectionReveal
        interval: 60
        repeat: true
        onTriggered: {
            root.revealTries += 1
            if (root.revealAsked() || root.revealTries >= 20) {
                stop()
                root.askedPage = ""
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
    // (round 20). Each page of a category does, as it loads.
    //
    // A page found by a search opens the sections that name what was
    // searched for - in their title, description, hint, keywords or the
    // rows they have built - and the first where none does. It used to open them all,
    // which built every lazy body (Theme went back to its 1572 items). `keepOpen`: a page shown already, whose
    // sections the user may have opened, only opens more.
    function openFirstSection(item, keepOpen, pageId) {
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
        const open = Nav.openSections(pageId)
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
    // Brings `item` (a page block or a section) to the top of the view, with
    // `air` above it. False while the content below is too short to bring it
    // there: the pages under it are built only once the view has moved, and
    // the next try scrolls on.
    function scrollTo(item, air) {
        const top = item.mapToItem(contentFlick.contentItem, 0, 0).y - air
        const maxY = Math.max(0, contentFlick.contentHeight - contentFlick.height)
        contentFlick.contentY = Math.max(0, Math.min(maxY, top))
        return top <= maxY + 1
    }
    function revealAsked() {
        if (contentFlick.height <= 0) return false
        const block = askedPage.length ? blockFor(askedPage) : null
        if (askedPage.length && (!block || !block.page || block.page.height <= 0)) return false
        if (!askedSection.length) return scrollTo(block, 0)
        let section = null
        for (const item of block ? [block.page] : pageItems()) {
            section = findSection(item, askedSection)
            if (section) break
        }
        // Not there (yet): the page at least is in view meanwhile.
        if (!section || section.height <= 0) {
            if (block) scrollTo(block, 0)
            return false
        }
        // A link to a section opens it, and is scrolled to on the next try,
        // once its rows are laid out (a lazy one builds them as it opens):
        // scrolled at once, the page was still as short as with it folded,
        // and a section near the end was not brought to the top.
        if (section.collapsible && !section.expanded) {
            section.expanded = true
            return false
        }
        return scrollTo(section, Metrics.spaceLg)
    }
    onCategoryChanged: {
        contentFlick.contentY = 0
        Qt.callLater(revealRow)
    }

    // The first category the search leaves becomes the category, scrolled to
    // its first page the search finds.
    function selectFirstMatch() {
        selectTimer.stop()
        if (!rowIds.length) return
        const first = rowIds[0]
        // The pages shown already are not loaded again, and their sections
        // stayed folded over what was searched for (round 22: "night light"
        // on Theme): they open here as on a page that loads.
        if (first === category && root.search.length)
            for (const block of blocks()) if (block.page) openFirstSection(block.page, true, block.pageId)
        chooseCategory(first)
        if (root.search.length) revealTarget(Nav.matchingPages(Nav.categoryById(first), root.search)[0] || "", "")
    }
    // A selection the timer has not made yet, made now.
    function settleSearch() {
        if (selectTimer.running) selectFirstMatch()
    }

    // Scroll the sidebar so the selected category's row is visible (the one
    // the arrow keys are on while they repeat).
    function revealRow() {
        const index = rowIds.indexOf(root.selectedCategory)
        const row = index >= 0 ? sidebarRepeater.itemAt(index) : null
        // Before the panel is laid out the list has no height yet.
        if (!row || sidebarFlick.height <= 0) return
        const maxY = Math.max(0, sidebarFlick.contentHeight - sidebarFlick.height)
        const bottom = row.y + row.height
        if (row.y < sidebarFlick.contentY) sidebarFlick.contentY = row.y
        else if (bottom > sidebarFlick.contentY + sidebarFlick.height)
            sidebarFlick.contentY = Math.min(maxY, bottom - sidebarFlick.height)
    }
    // The same for the pages: Tab walked to a control below the fold and left
    // it there, focused and out of sight. Whatever takes the focus inside a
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

    // A page may keep an action bar in view by declaring `property Component
    // footer` (Displays' Apply bar, the one page with one). The footer shown
    // is the first one a loaded page of the category has - not the one of
    // the page most in view: it holds the answer a display change waits for
    // (Keep or Revert, with its countdown) and the unsaved changes, and
    // neither may scroll away while the user reads on to Audio or Input.
    // Displays is the Devices category's first page, so it is loaded
    // whenever the category is shown. Counted up as blocks come and go: the
    // Repeater's itemAt is no property a binding can follow.
    property int blockSerial: 0
    readonly property Component footer: {
        blockSerial
        for (let index = 0; index < pageRepeater.count; ++index) {
            const block = pageRepeater.itemAt(index)
            if (block && block.page && block.page.footer) return block.page.footer
        }
        return null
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
                // "Control center". The gear stays: this heads a list of
                // categories, each with its icon, rather than a page.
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
                    // The list filters on every keystroke; the pages follow
                    // after a pause. Selecting on each character replaced the
                    // pages each time, and a page is destroyed and built again
                    // when it is replaced - its radios flickered and its scans
                    // (Bluetooth, Wi-Fi) started over per letter typed.
                    onTextChanged: {
                        root.search = text
                        selectTimer.restart()
                    }
                    onAccepted: root.selectFirstMatch()
                    // Up/Down walk the listed categories. A selection still
                    // waiting on the timer lands first, so the step starts
                    // from the match and not from the category before.
                    Keys.onUpPressed: event => root.stepCategory(-1, event.isAutoRepeat)
                    Keys.onPressed: event => {
                        if (!(event.modifiers & Qt.AltModifier)) return
                        if (event.key === Qt.Key_Left) { root.goBack(); event.accepted = true }
                        else if (event.key === Qt.Key_Right) { root.goForward(); event.accepted = true }
                    }
                    Keys.onDownPressed: event => root.stepCategory(1, event.isAutoRepeat)
                    Timer { id: selectTimer; interval: 200; onTriggered: root.selectFirstMatch() }
                }

                // The list scrolls when it is taller than the panel (small or
                // scaled screens); title and search stay in place.
                //
                // Its rows fade out at an edge the list goes on past, instead of
                // ending in a straight cut under the search field. Only while
                // there is more to scroll to; a list that fits draws as it
                // always did, without a layer. The layer stays on while the
                // list overflows, whichever edge has more: turning it on and
                // off as the list reached an end built a new effect in that
                // frame (round 22, the user: Settings still stuttered) - the
                // mask's ramps follow the edges instead.
                Flickable {
                    id: sidebarFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: sidebarColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onHeightChanged: root.revealRow()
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

                    // One row per category, without headings (round 27, the
                    // user): eight rows where there were twenty pages under
                    // six headings. A small control's height each, 2 px apart.
                    ColumnLayout {
                        id: sidebarColumn
                        width: sidebarFlick.width
                        spacing: Metrics.spaceXxs

                        Repeater {
                            id: sidebarRepeater
                            // Keyed by strings (the category ids): a row stays
                            // while its id does, and a keystroke builds nothing.
                            model: ScriptModel { values: root.rowIds }
                            // A category: its icon in a circle and its name,
                            // the chosen one on a capsule with its circle in
                            // the accent (round 20, plainer).
                            Rectangle {
                                id: categoryRow
                                required property string modelData
                                readonly property var row: root.rowById[modelData] || root.blankRow
                                readonly property bool chosen: row.id === root.selectedCategory
                                Layout.fillWidth: true
                                implicitHeight: Metrics.controlHeightSm + Metrics.spaceXxs
                                radius: height / 2
                                color: chosen ? Colors.surface2 : rowMouse.containsMouse ? Colors.hover : "transparent"
                                Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                                Accessible.role: Accessible.Button
                                Accessible.name: row.title
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Metrics.spaceXs
                                    anchors.rightMargin: Metrics.spaceMd
                                    spacing: Metrics.spaceMd
                                    Rectangle {
                                        implicitWidth: Metrics.settingsNavIcon
                                        implicitHeight: Metrics.settingsNavIcon
                                        radius: width / 2
                                        color: categoryRow.chosen ? Colors.accentFill : Colors.surface2
                                        ShellIcon {
                                            anchors.centerIn: parent
                                            glyph: categoryRow.row.icon
                                            size: Metrics.iconXs
                                            color: categoryRow.chosen ? Colors.accentFillText : Colors.text
                                        }
                                    }
                                    ShellText {
                                        Layout.fillWidth: true
                                        text: categoryRow.row.title
                                        elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (categoryRow.row.id.length) root.chooseCategory(categoryRow.row.id)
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

            // The pages and, under them, whatever a page wants to keep in view.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Back and forward, fixed over the pages (round 20). Their row is
                // also where the card is taken to move it: the pages under it
                // scroll and took the press, so a drag up there did nothing on
                // the right half; the row's empty part leaves it to the strip.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Metrics.spaceXs
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.back; compact: true; variant: "ghost"
                        enabledState: root.backCategories.length > 0
                        toolTip: "Back"
                        onClicked: root.goBack()
                    }
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.forward; compact: true; variant: "ghost"
                        enabledState: root.forwardCategories.length > 0
                        toolTip: "Forward"
                        onClicked: root.goForward()
                    }
                    // The category's name in the row (round 24 for the page's,
                    // round 27 the category's), where a 140 px card with its
                    // icon in a circle said it under the row; the sidebar shows
                    // the icon.
                    ShellText {
                        Layout.fillWidth: true
                        Layout.leftMargin: Metrics.spaceSm
                        text: root.current.title
                        role: "headline"
                        font.weight: Typography.semibold
                        elide: Text.ElideRight
                    }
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
                        spacing: Metrics.spaceXl
                        // A category chosen while Settings is open fades in
                        // instead of swapping in one frame (Full motion only).
                        PageFade { target: pageColumn; key: root.category; live: root.visible }

                        // The category's pages, one under the other, each under
                        // its title (round 27).
                        //
                        // Panels hide instead of closing, and the pages stay with
                        // the panel: unloaded on every close, each open paid the
                        // first layout and first render of a 400-600 item page
                        // again (a 101 ms worst frame in the real session,
                        // against 17 ms for the dashboard, which keeps its
                        // content). What a page starts - scans, discovery,
                        // trackers, previews - it stops through PageActivity,
                        // which follows the window and the page's place in the
                        // scroll rather than the page's lifetime.
                        //
                        // Built lazily: a category's first page at once, each
                        // other one when it scrolls within a view's height of
                        // the view (or is asked for by a link or a search), and
                        // then kept for as long as Settings keeps its pages. A
                        // category's four pages built together were ~3000 items
                        // in one frame for a look at the first.
                        Repeater {
                            id: pageRepeater
                            model: root.current.pages
                            onItemAdded: root.blockSerial += 1
                            onItemRemoved: root.blockSerial += 1

                            ColumnLayout {
                                id: block
                                required property string modelData
                                required property int index
                                // What PageActivity looks for among its parents.
                                readonly property bool settingsPageBlock: true
                                readonly property string pageId: modelData
                                readonly property var info: Nav.pageById(pageId) || ({ title: "" })
                                readonly property Item page: pageLoader.item
                                Layout.fillWidth: true
                                spacing: Metrics.spaceSm

                                // Where the block stands against the view. Before
                                // the column has placed it every block is at 0,
                                // which is no place yet for any but the first.
                                readonly property bool placed: index === 0 || y > 0
                                readonly property real viewTop: contentFlick.contentY
                                readonly property real viewHeight: contentFlick.height
                                // Ahead of the scroll only once the category has
                                // been scrolled: at the open only what is in sight
                                // is built (measured nested, 16.12.: Appearance
                                // built Wallpaper's picker with Theme, +7 MB and
                                // twice the CPU to open Settings).
                                readonly property bool near: placed && viewHeight > 0 && (viewTop > 0
                                    ? y + height >= viewTop - viewHeight && y <= viewTop + viewHeight * 2
                                    : y < viewHeight)
                                readonly property bool inView: placed && viewHeight > 0
                                    && y + height > viewTop && y < viewTop + viewHeight
                                // Loaded once wanted, and kept from then on: the
                                // category's first page and one asked for at once,
                                // any other once it has stayed near for a moment.
                                // Near changes while the column lays the blocks
                                // out, and the pages above settle over a few
                                // frames as they first lay out (Theme's grid,
                                // wrapped texts) - built on the first frame,
                                // Wallpaper was built under a Theme page three
                                // views tall that had not laid out yet. A view's
                                // height ahead of the scroll, the moment is still
                                // before the page comes into sight. Timers of the
                                // block's own, which go with it: a callLater
                                // could outlive it.
                                property bool wanted: false
                                readonly property bool asked: root.askedPage === pageId
                                function want() {
                                    if (!root.pageKept) return
                                    if (index === 0 || asked) wanted = true
                                    else if (near) wantLater.restart()
                                }
                                onNearChanged: {
                                    if (near) wantLater.restart()
                                    else { wantLater.stop(); seenLater.stop(); seen = false }
                                }
                                Timer { id: wantLater; interval: 100; onTriggered: if (root.pageKept && block.near) block.wanted = true }
                                onAskedChanged: want()
                                // Seen once it has stayed in view for a moment,
                                // until it is a view's height away again
                                // (PageActivity): a page scrolled past and back
                                // does not restart its scans at every pass, and a
                                // page loaded beside the one read starts nothing -
                                // not even for the frame in which it grew into
                                // the view before the view moved with it (below).
                                property bool seen: false
                                onInViewChanged: if (inView) seenLater.restart(); else seenLater.stop()
                                Timer { id: seenLater; interval: 100; onTriggered: if (block.inView) block.seen = true }
                                Component.onCompleted: {
                                    want()
                                    if (inView) seenLater.restart()
                                }
                                Connections {
                                    target: root
                                    function onPageKeptChanged() {
                                        if (!root.pageKept) block.wanted = false
                                        else block.want()
                                    }
                                }
                                // A block above the view that grows (a page
                                // loading there, sections folding) moves what is
                                // read by as much: the view follows it, so a link
                                // to Input stays on Input while Audio above it
                                // loads, and scrolling up into a page that loads
                                // does not jump.
                                property real laidHeight: 0
                                onHeightChanged: {
                                    const grown = height - laidHeight
                                    const above = contentFlick.contentY > 0 && y + laidHeight <= contentFlick.contentY
                                    laidHeight = height
                                    if (above && grown !== 0) contentFlick.contentY = Math.max(0, contentFlick.contentY + grown)
                                }

                                // The page's title, small and muted over it, as
                                // the categories hold more than one page.
                                SectionLabel {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Metrics.spaceXs
                                    visible: root.current.pages.length > 1
                                    text: block.info.title
                                    elide: Text.ElideRight
                                }
                                Loader {
                                    id: pageLoader
                                    Layout.fillWidth: true
                                    active: root.pageKept && block.wanted
                                    // A page of the category, never a raw name:
                                    // `current` is always one of Nav.CATEGORIES.
                                    source: "pages/" + block.pageId.charAt(0).toUpperCase() + block.pageId.slice(1) + "Page.qml"
                                    onLoaded: { root.applyFilter(); root.openFirstSection(item, false, block.pageId) }
                                }
                            }
                        }
                    }
                }

                // A page may keep an action bar in view (root.footer).
                // Everything on a settings page scrolls, down to the page title
                // - which is right for a title and wrong for an Apply button: on
                // Displays you changed a resolution near the top and then had to
                // scroll to the very end to apply it.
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
                    sourceComponent: root.footer
                }
            }
        }
    }

    // The mouse's side buttons walk the categories' history; every other click
    // passes through.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => mouse.button === Qt.BackButton ? root.goBack() : root.goForward()
    }
}
