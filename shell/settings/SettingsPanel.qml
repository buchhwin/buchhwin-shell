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
// right the chosen category's pages, one under the other, as calm cards.
// A window of its own: Hyprland moves it with Super + left button and sizes
// it with Super + right, as any window. It opens floating and centred (the
// "buchhwin-settings" window rule), sized as it was last closed; Escape or
// the window's close shuts it (PanelService.settingsOpen).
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
    // size only: closed fullscreen or tiled, that size came back as the next
    // floating window.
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
    // Whether the window is seen: its workspace is the one a screen shows.
    // A window left open on another workspace stays "visible", and the
    // pages' scans and polls would run on for it (PageActivity reads this).
    // Let go ten seconds after it went out of sight, so a glance at another
    // workspace does not restart a scan; back at once when it is seen again.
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
    // The panels' colour, opaque: Hyprland rounds and borders the window,
    // and a translucent one this large was blurred on every frame.
    Rectangle {
        anchors.fill: parent
        color: Colors.panelHex
    }
    // The category shown. Page ids stay the public names - `settings open
    // PAGE` opens the page's category scrolled to it (openPage).
    property string category: Nav.CATEGORIES[0].id
    property string search: ""
    // Once a page has been shown it stays while the window comes and goes
    // (see the page blocks below). A minute after it closed for good the
    // pages are let go, unless one still holds something the user typed and
    // did not hand on (a field with a draft, a display change waiting for its
    // answer) - for half an hour at most (SettingsFieldLogic).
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
    // The kept pages go first when the window does: a window hides without
    // destroying what it holds, and rows re-running their bindings in
    // contexts already let go at the shell's exit logged "Unable to assign".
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
    // The content column's width: the pages, their title and the footer.
    readonly property real contentWidth: Math.max(0, Math.min(width - Metrics.settingsSidebarWidth - Metrics.spaceXxl * 2,
                                                              Metrics.settingsContentMax))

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

    // Up and Down in the search field walk the categories. While a key
    // repeats, only the sidebar's selection walks, and the pages follow once
    // the key has rested: every step built the category it landed on, only
    // for the next to throw it away. A single press shows its category at once.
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

    // The search starts empty on every open, as in the other searchable
    // panels; the category stays.
    onWantedChanged: if (wanted) {
        if (searchInput.text.length) {
            searchInput.text = ""
            selectTimer.stop()
        }
        openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section)
        Qt.callLater(revealRow)
        // The window takes the keys, not the search field: a field with the
        // focus blinks its cursor and redrew the whole window twice a second.
        // Typing still searches: the first character hands over (keyScope).
        Qt.callLater(() => keyScope.forceActiveFocus())
    }
    // A page asked for by name (`buchhwin settings open PAGE`, a link from
    // another panel): its category, scrolled to the page's block (and to the
    // section, if one is named); a category's own id opens it at its top.
    // A name Settings does not have changes nothing.
    function openPage(asked, section) {
        const target = Nav.resolve(asked)
        if (target) chooseCategory(target.category)
        revealTarget(target ? target.page : "", typeof section === "string" ? section : "", [])
    }
    // A page, and a section of it by title or by the words a search asked
    // for: the page's block is loaded at once, whatever its place in the
    // category, and scrolled to the top of the view once it is laid out -
    // and the section once the page has laid that out. Tried for a moment
    // while the page loads; a section the page does not have is let go,
    // with the page itself in view.
    property string askedPage: ""
    property string askedSection: ""
    property var askedWords: []
    property int revealTries: 0
    function revealTarget(pageId, section, words) {
        askedPage = pageId
        askedSection = section
        askedWords = words || []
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
                root.askedWords = []
            }
        }
    }
    // A section is a SettingsSection: a title and its search words.
    function isSection(item) {
        return typeof item.title === "string" && item.keywords !== undefined && item.lazyBody !== undefined
    }
    function findSection(item, title) {
        if (!item || item.visible === false) return null
        if (isSection(item) && item.title === title) return item
        for (const child of item.children) {
            const found = findSection(child, title)
            if (found) return found
        }
        return null
    }
    // The first shown section, in page order, that names every word.
    function firstNamed(item, words) {
        if (!item || item.visible === false) return null
        if (isSection(item) && item.title.length && sectionNames(item, words)) return item
        for (const child of item.children) {
            const found = firstNamed(child, words)
            if (found) return found
        }
        return null
    }
    // Every search word is in the section's own words or in a row it has
    // built. A lazy one not built yet names its rows in `keywords`.
    function sectionNames(section, words) {
        const parts = [section.title, section.description, section.hint, section.keywords || ""]
        const walk = item => {
            for (const child of item.children) {
                for (const key of ["label", "title", "text", "hint", "description"])
                    if (typeof child[key] === "string" && child[key].length) parts.push(child[key])
                walk(child)
            }
        }
        walk(section)
        const text = parts.join(" ").toLowerCase()
        return words.every(word => text.indexOf(word) >= 0)
    }
    // Brings `item` (a page block or a section) to the top of the view, with
    // `air` above it. False while the content below is too short to bring it
    // there: what is under it is built only once the view has moved, and the
    // next try scrolls on.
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
        let section = null
        if (askedSection.length) {
            for (const item of block ? [block.page] : pageItems()) {
                section = findSection(item, askedSection)
                if (section) break
            }
        } else if (askedWords.length && block) {
            section = firstNamed(block.page, askedWords)
        }
        if (!section) {
            if (!askedSection.length) return scrollTo(block, 0)
            // Not there (yet): the page at least is in view meanwhile.
            if (block) scrollTo(block, 0)
            return false
        }
        if (section.height <= 0) return false
        return scrollTo(section, Metrics.spaceLg)
    }
    onCategoryChanged: {
        contentFlick.contentY = 0
        buildSoon()
        Qt.callLater(revealRow)
    }

    // The first category the search leaves becomes the category, scrolled to
    // the first section of its first matching page that names the words.
    function selectFirstMatch() {
        selectTimer.stop()
        if (!rowIds.length) return
        const first = rowIds[0]
        chooseCategory(first)
        const words = root.search.toLowerCase().split(/\s+/).filter(word => word.length > 0)
        if (words.length) revealTarget(Nav.matchingPages(Nav.categoryById(first), root.search)[0] || "", "", words)
    }
    // A selection the timer has not made yet, made now.
    function settleSearch() {
        if (selectTimer.running) selectFirstMatch()
    }

    // A section's rows (SettingsSection.lazyBody) are built once it comes
    // within a view's height of the view, and kept. What is in sight is built
    // at once, before the frame; the rest a moment later, so opening a page
    // costs no more than its first view. One built above the view moves the
    // view by its growth.
    function lazySections(item, found) {
        if (!item) return found
        if (isSection(item) && item.lazyBody !== null && item.built === false) found.push(item)
        for (const child of item.children) lazySections(child, found)
        return found
    }
    function settleLayout() {
        pageColumn.ensurePolished()
        for (const block of blocks()) if (block.page) block.page.ensurePolished()
    }
    function buildNear(reach) {
        if (!root.pageKept || contentFlick.height <= 0) return
        const content = contentFlick.contentItem
        for (const block of blocks()) {
            if (!block.page || !block.lazyLeft.length) continue
            const left = []
            for (const section of block.lazyLeft) {
                if (section.built) continue
                settleLayout()
                const viewTop = contentFlick.contentY
                const viewHeight = contentFlick.height
                const top = section.mapToItem(content, 0, 0).y
                if (!section.visible || top > viewTop + viewHeight * (1 + reach) || top + section.height < viewTop - viewHeight * reach) {
                    left.push(section)
                    continue
                }
                const above = top + section.height <= viewTop && block.y < viewTop
                const before = section.height
                section.built = true
                if (above) {
                    settleLayout()
                    contentFlick.contentY = Math.max(0, viewTop + section.height - before)
                }
            }
            block.lazyLeft = left
        }
    }
    function buildSoon() {
        buildNear(0)
        nearTimer.restart()
    }
    // Throttled, not debounced: a long fling still builds ahead while it runs.
    Timer { id: nearTimer; interval: 50; onTriggered: root.buildNear(1) }

    // Scroll the sidebar so the selected category's row is visible (the one
    // the arrow keys are on while they repeat).
    function revealRow() {
        const index = rowIds.indexOf(root.selectedCategory)
        const row = index >= 0 ? sidebarRepeater.itemAt(index) : null
        // Before the window is laid out the list has no height yet.
        if (!row || sidebarFlick.height <= 0) return
        const maxY = Math.max(0, sidebarFlick.contentHeight - sidebarFlick.height)
        const bottom = row.y + row.height
        if (row.y < sidebarFlick.contentY) sidebarFlick.contentY = row.y
        else if (bottom > sidebarFlick.contentY + sidebarFlick.height)
            sidebarFlick.contentY = Math.min(maxY, bottom - sidebarFlick.height)
    }
    // Whatever takes the focus inside a page is scrolled into view, with a
    // little air around it: Tab walked to controls below the fold.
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
        function onSettingsSerialChanged() { if (root.wanted) root.openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section) }
    }

    // A page may keep an action bar in view by declaring `property Component
    // footer` (Displays' Apply bar): the first one a loaded page of the
    // category has, whichever page is in view, since it holds the answer a
    // display change waits for. Counted up as blocks come and go: the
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

    // The window's own tooltip layer, and Escape taken here, after it has
    // passed the focused control (a select's open list, a field's draft).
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
            spacing: 0

            // The sidebar: the search, then one row per category.
            Rectangle {
                Layout.preferredWidth: Metrics.settingsSidebarWidth
                Layout.fillHeight: true
                color: Colors.sunken

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Metrics.spaceLg
                    anchors.topMargin: Metrics.panelPadding
                    spacing: Metrics.spaceLg

                    ShellTextField {
                        focusOnTab: false
                        id: searchInput
                        Layout.fillWidth: true
                        icon: Icons.search
                        placeholder: "Search"
                        // The list filters on every keystroke; the pages follow
                        // after a pause, or a page was built again per letter.
                        onTextChanged: {
                            root.search = text
                            selectTimer.restart()
                        }
                        onAccepted: root.selectFirstMatch()
                        // Up/Down walk the listed categories, from a selection
                        // still waiting on the timer.
                        Keys.onUpPressed: event => root.stepCategory(-1, event.isAutoRepeat)
                        Keys.onPressed: event => {
                            if (!(event.modifiers & Qt.AltModifier)) return
                            if (event.key === Qt.Key_Left) { root.goBack(); event.accepted = true }
                            else if (event.key === Qt.Key_Right) { root.goForward(); event.accepted = true }
                        }
                        Keys.onDownPressed: event => root.stepCategory(1, event.isAutoRepeat)
                        Timer { id: selectTimer; interval: 200; onTriggered: root.selectFirstMatch() }
                    }

                    // The list scrolls when it is taller than the sidebar; its
                    // rows fade out at an edge it goes on past. The fade's layer
                    // stays on while the list overflows: switching it as the list
                    // reached an end built a new effect in that frame.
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
                                // the chosen one on the accent's tint with its
                                // circle in the accent.
                                Rectangle {
                                    id: categoryRow
                                    required property string modelData
                                    readonly property var row: root.rowById[modelData] || root.blankRow
                                    readonly property bool chosen: row.id === root.selectedCategory
                                    Layout.fillWidth: true
                                    implicitHeight: Metrics.settingsNavRow
                                    radius: Metrics.radiusMd
                                    color: chosen ? Colors.accentSoft : rowMouse.containsMouse ? Colors.hover : "transparent"
                                    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: row.title
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: Metrics.spaceSm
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
                                                size: Metrics.iconSm
                                                color: categoryRow.chosen ? Colors.accentFillText : Colors.text
                                            }
                                        }
                                        ShellText {
                                            Layout.fillWidth: true
                                            text: categoryRow.row.title
                                            font.weight: categoryRow.chosen ? Typography.medium : Typography.regular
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

                            // Where the list would be: an empty sidebar under a
                            // search reads as broken, not as no match.
                            EmptyState {
                                Layout.fillWidth: true
                                Layout.topMargin: Metrics.spaceLg
                                visible: root.search.length > 0 && root.rows.length === 0
                                icon: Icons.search
                                title: "No settings match"
                            }
                        }
                    }

                    // The sidebar's mask: opaque, with a ramp to nothing along an
                    // edge that has more beyond it. Never drawn itself.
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
            }

            // The pages and, under them, whatever a page wants to keep in view.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: Metrics.panelPadding
                Layout.bottomMargin: Metrics.panelPadding
                spacing: Metrics.spaceSm

                // The category's name, with back and forward after it.
                RowLayout {
                    id: titleRow
                    Layout.fillWidth: false
                    Layout.preferredWidth: root.contentWidth
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Metrics.spaceXs
                    ShellText {
                        Layout.fillWidth: true
                        Layout.leftMargin: Metrics.settingsCardPadX
                        text: root.current.title
                        role: "pageTitle"
                        font.weight: Typography.semibold
                        elide: Text.ElideRight
                    }
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.back; compact: true; variant: "ghost"
                        visible: root.backCategories.length > 0 || root.forwardCategories.length > 0
                        enabledState: root.backCategories.length > 0
                        toolTip: "Back"
                        onClicked: root.goBack()
                    }
                    ShellButton {
                        focusOnTab: false
                        icon: Icons.forward; compact: true; variant: "ghost"
                        visible: root.backCategories.length > 0 || root.forwardCategories.length > 0
                        enabledState: root.forwardCategories.length > 0
                        toolTip: "Forward"
                        onClicked: root.goForward()
                    }
                }

                Flickable {
                    id: contentFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: pageColumn.implicitHeight + Metrics.spaceXxl
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollFeel { view: contentFlick }
                    onContentYChanged: if (!nearTimer.running) nearTimer.start()
                    onHeightChanged: root.buildSoon()

                    ColumnLayout {
                        id: pageColumn
                        width: root.contentWidth
                        x: (contentFlick.width - width) / 2
                        y: Metrics.spaceMd
                        spacing: Metrics.settingsPageGap
                        // A category chosen while Settings is open fades in
                        // instead of swapping in one frame (Full motion only).
                        PageFade { target: pageColumn; key: root.category; live: root.visible }

                        // The category's pages, one under the other.
                        //
                        // The pages stay with the window while it hides: built
                        // again on every open, each paid its first layout and
                        // render again. What a page starts - scans, discovery,
                        // trackers - it stops through PageActivity, which follows
                        // the window and the page's place in the scroll.
                        //
                        // Built lazily: a category's first page at once, each
                        // other one when it scrolls within a view's height of the
                        // view (or is asked for by a link or a search), then kept
                        // for as long as Settings keeps its pages.
                        Repeater {
                            id: pageRepeater
                            model: root.current.pages
                            onItemAdded: root.blockSerial += 1
                            onItemRemoved: root.blockSerial += 1

                            ColumnLayout {
                                id: block
                                required property string modelData
                                required property int index
                                // What PageActivity and SettingsSection look for among their parents.
                                readonly property bool settingsPageBlock: true
                                readonly property string pageId: modelData
                                readonly property var info: Nav.pageById(pageId) || ({ title: "" })
                                readonly property Item page: pageLoader.item
                                // The page's lazy sections not built yet (buildNear).
                                property var lazyLeft: []
                                Layout.fillWidth: true
                                spacing: Metrics.spaceMd

                                // Where the block stands against the view. Before
                                // the column has placed it every block is at 0,
                                // which is no place yet for any but the first.
                                readonly property bool placed: index === 0 || y > 0
                                readonly property real viewTop: contentFlick.contentY
                                readonly property real viewHeight: contentFlick.height
                                // Ahead of the scroll only once the category has
                                // been scrolled: at the open only what is in sight
                                // is built.
                                readonly property bool near: placed && viewHeight > 0 && (viewTop > 0
                                    ? y + height >= viewTop - viewHeight && y <= viewTop + viewHeight * 2
                                    : y < viewHeight)
                                readonly property bool inView: placed && viewHeight > 0
                                    && y + height > viewTop && y < viewTop + viewHeight
                                // Loaded once wanted, and kept from then on: the
                                // category's first page and one asked for at once,
                                // any other once it has stayed near for a moment -
                                // the pages above settle over a few frames as they
                                // first lay out. Timers of the block's own, which
                                // go with it.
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
                                // does not restart its scans at every pass.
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
                                // loading there) moves what is read by as much:
                                // the view follows it.
                                property real laidHeight: 0
                                onHeightChanged: {
                                    const grown = height - laidHeight
                                    const above = contentFlick.contentY > 0 && y + laidHeight <= contentFlick.contentY
                                    laidHeight = height
                                    if (above && grown !== 0) contentFlick.contentY = Math.max(0, contentFlick.contentY + grown)
                                }

                                // The page's name, where the category holds more than one.
                                ShellText {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Metrics.settingsCardPadX
                                    visible: root.current.pages.length > 1
                                    text: block.info.title
                                    role: "title"
                                    font.weight: Typography.semibold
                                    elide: Text.ElideRight
                                }
                                Loader {
                                    id: pageLoader
                                    Layout.fillWidth: true
                                    active: root.pageKept && block.wanted
                                    // A page of the category, never a raw name:
                                    // `current` is always one of Nav.CATEGORIES.
                                    source: "pages/" + block.pageId.charAt(0).toUpperCase() + block.pageId.slice(1) + "Page.qml"
                                    onLoaded: {
                                        block.lazyLeft = root.lazySections(item, [])
                                        if (block.lazyLeft.length) root.buildSoon()
                                    }
                                }
                            }
                        }
                    }
                }

                // A page's action bar (root.footer), outside the Flickable so
                // it never covers the content and never scrolls away. Hidden
                // while it holds nothing: a Loader keeps the height of the
                // item it last held.
                Loader {
                    Layout.preferredWidth: root.contentWidth
                    Layout.alignment: Qt.AlignHCenter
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
