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

// Settings (Super+I): categories with search on the left, the chosen category's pages as cards on the right; a floating window of its own.
FloatingWindow {
    id: root
    title: "Settings"
    // PanelService's name for it (its loader, `settings open PAGE`).
    readonly property string panelId: "settings"
    visible: PanelService.settingsOpen
    color: "transparent"
    // The size it was last closed at, no larger than the screen it opens on (Hyprland maps it on
    // the focused one, and does not shrink it): one kept from a larger monitor reached off a smaller one.
    // The screen is held while it shows, so a focus moving to another monitor resizes nothing.
    property var heldScreen: null
    Component.onCompleted: if (visible) heldScreen = PanelService.focusedScreen()
    readonly property var fitScreen: visible && heldScreen ? heldScreen : PanelService.focusedScreen()
    implicitWidth: fitted(SettingsService.value("desktop.settingsWidth") > 0 ? SettingsService.value("desktop.settingsWidth") : Metrics.settingsWidth,
                          fitScreen ? fitScreen.width : 0)
    implicitHeight: fitted(SettingsService.value("desktop.settingsHeight") > 0 ? SettingsService.value("desktop.settingsHeight") : Metrics.settingsHeight,
                           fitScreen ? fitScreen.height : 0)
    function fitted(size, screenSize) {
        return screenSize > 0 ? Math.min(size, screenSize - Metrics.windowGap * 2) : size
    }
    minimumSize: Qt.size(Metrics.settingsMinWidth, Metrics.settingsMinHeight)
    // What the page code reads from the panel.
    readonly property bool wanted: PanelService.settingsOpen
    readonly property bool shown: visible
    // Only the floating size is kept: a fullscreen or tiled one would come back as the next floating size.
    onVisibleChanged: {
        heldScreen = visible ? PanelService.focusedScreen() : null
        if (!visible && width > 0 && height > 0 && freeSized(toplevel()))
            SettingsService.setAll({ "desktop.settingsWidth": Math.round(width), "desktop.settingsHeight": Math.round(height) })
    }
    // Hyprland's floating flag (lastIpcObject) is only as fresh as the last refreshToplevels(), which
    // other surfaces ask for at their own times: asked once the window has taken a new size (tiled,
    // floated again, resized), so the flag read at the close is this window's own.
    onWidthChanged: if (visible) floatingRead.restart()
    onHeightChanged: if (visible) floatingRead.restart()
    Timer { id: floatingRead; interval: 500; onTriggered: if (root.visible) Hyprland.refreshToplevels() }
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
    // Seen = its workspace is shown; let go ten seconds after it went out of sight, so the pages' scans stop (PageActivity).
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
    // Opaque: a translucent window this large was blurred on every frame.
    Rectangle {
        anchors.fill: parent
        color: Colors.panelHex
    }
    // Page ids stay the public names: `settings open PAGE` opens the page's category scrolled to it.
    property string category: Nav.CATEGORIES[0].id
    property string search: ""
    // Shown pages are kept; a minute after closing they go, unless one holds an unsent edit (at most half an hour, SettingsFieldLogic).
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
    // The kept pages go first: rows re-binding in contexts already let go logged "Unable to assign".
    Component.onDestruction: pageKept = false
    function pendingEdits(item) {
        if (!item) return false
        if (item.objectName === "shellTextField" && Fields.holdsDraft(item)) return true
        for (const child of item.children) if (pendingEdits(child)) return true
        return false
    }
    // The rows the search leaves, keyed by id (Nav.rowsById).
    readonly property var rows: Nav.rows(search)
    readonly property var rowIds: rows.map(row => row.id)
    readonly property var rowById: Nav.rowsById(rows)
    // Read between an id leaving the list and its delegate going.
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

    // While a key repeats only the sidebar walks; the pages follow once it rests.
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
    // The categories visited, for back and forward (Alt+Left/Right, the mouse's side buttons).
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

    // The search starts empty on every open; the category stays.
    onWantedChanged: if (wanted) {
        if (searchInput.text.length) {
            searchInput.text = ""
            selectTimer.stop()
        }
        openPage(PanelService.settingsArgs.page, PanelService.settingsArgs.section)
        Qt.callLater(revealRow)
        // The window takes the keys: a focused field's blinking cursor redrew the window twice a second.
        Qt.callLater(() => keyScope.forceActiveFocus())
    }
    // `settings open PAGE [section]`: its category, scrolled to the page (and section); an unknown name changes nothing.
    function openPage(asked, section) {
        const target = Nav.resolve(asked)
        if (target) chooseCategory(target.category)
        revealTarget(target ? target.page : "", typeof section === "string" ? section : "", [])
    }
    // Retried while the page loads and lays out; a missing section leaves the page in view.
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
    // A lazy section not built yet names its rows in `keywords`.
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
    // False while the content is too short to bring `item` to the top: the next try scrolls on.
    function scrollTo(item, air) {
        const top = item.mapToItem(contentFlick.contentItem, 0, 0).y - air
        const maxY = Math.max(0, contentFlick.contentHeight - contentFlick.height)
        const above = top > maxY + 1 ? headingAbove(top, maxY) : -1
        contentFlick.contentY = above >= 0 ? above : Math.max(0, Math.min(maxY, top))
        return top <= maxY + 1
    }
    // An item too near the end to reach the top stops at the nearest heading above it that
    // can, so no heading is cut under the page title; -1 when that would push the item out of view.
    function headingAbove(top, maxY) {
        let best = -1
        const consider = y => { if (y <= maxY && y > best && y > top - contentFlick.height + Metrics.rowHeight) best = y }
        const walk = item => {
            if (!item || item.visible === false) return
            if (isSection(item) && item.title.length) {
                // Only a heading it draws: one named as its page shows none (SettingsSection.shownTitle).
                if (item.shownTitle.length) consider(item.mapToItem(contentFlick.contentItem, 0, 0).y - Metrics.spaceLg)
                return
            }
            for (const child of item.children) walk(child)
        }
        for (const block of blocks()) {
            if (block.titled) consider(block.mapToItem(contentFlick.contentItem, 0, 0).y)
            walk(block.page)
        }
        return best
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

    // The first listed category becomes the category, scrolled to the first section naming the words.
    // An emptied search lists every category and keeps the one chosen.
    function selectFirstMatch() {
        selectTimer.stop()
        if (!root.search.trim().length || !rowIds.length) return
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

    // Keeps the selected row in view while the arrow keys repeat.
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
    // Tab walked to controls below the fold.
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

    // A page's `footer` (Displays' Apply bar) stays in view; counted by serial, as itemAt is no property a binding can follow.
    property int blockSerial: 0
    readonly property Component footer: {
        blockSerial
        for (let index = 0; index < pageRepeater.count; ++index) {
            const block = pageRepeater.itemAt(index)
            if (block && block.page && block.page.footer) return block.page.footer
        }
        return null
    }

    // Escape reaches here after the focused control (an open list, a field's draft).
    ToolTipLayer { id: tips; z: 100 }
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        readonly property Item toolTipLayer: tips
        Keys.onEscapePressed: PanelService.close("settings")
        // Alt+Left/Right walk the history from anywhere; Up/Down the categories while nothing
        // holds the keyboard (the search field does both itself). A character nothing focused
        // took starts the search.
        Keys.onPressed: event => {
            if (event.modifiers & Qt.AltModifier) {
                if (event.key === Qt.Key_Left) { root.goBack(); event.accepted = true }
                else if (event.key === Qt.Key_Right) { root.goForward(); event.accepted = true }
                return
            }
            if ((event.key === Qt.Key_Up || event.key === Qt.Key_Down) && keyScope.Window.activeFocusItem === keyScope) {
                root.stepCategory(event.key === Qt.Key_Up ? -1 : 1, event.isAutoRepeat)
                event.accepted = true
                return
            }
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
                        // The pages follow after a pause, or a page was built per letter.
                        onTextChanged: {
                            root.search = text
                            selectTimer.restart()
                        }
                        onAccepted: root.selectFirstMatch()
                        // From a selection still waiting on the timer.
                        Keys.onUpPressed: event => root.stepCategory(-1, event.isAutoRepeat)
                        Keys.onPressed: event => {
                            if (!(event.modifiers & Qt.AltModifier)) return
                            if (event.key === Qt.Key_Left) { root.goBack(); event.accepted = true }
                            else if (event.key === Qt.Key_Right) { root.goForward(); event.accepted = true }
                        }
                        Keys.onDownPressed: event => root.stepCategory(1, event.isAutoRepeat)
                        Timer { id: selectTimer; interval: 200; onTriggered: root.selectFirstMatch() }
                    }

                    // The fade's layer stays on while the list overflows: toggling it built a new effect.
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
                                // Keyed by id: a keystroke builds no row.
                                model: ScriptModel { values: root.rowIds }
                                Rectangle {
                                    id: categoryRow
                                    required property string modelData
                                    readonly property var row: root.rowById[modelData] || root.blankRow
                                    readonly property bool chosen: row.id === root.selectedCategory
                                    Layout.fillWidth: true
                                    implicitHeight: Metrics.settingsNavRow
                                    // As a ListRow on the panel: its corners, hover and press.
                                    radius: Metrics.radiusCard
                                    color: chosen ? Colors.accentSoft : rowMouse.pressed && rowMouse.containsMouse ? Colors.pressed
                                        : rowMouse.containsMouse ? Colors.hover : "transparent"
                                    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: row.title
                                    Accessible.onPressAction: if (row.id.length) root.chooseCategory(row.id)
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

                            // An empty sidebar under a search reads as broken.
                            EmptyState {
                                Layout.fillWidth: true
                                Layout.topMargin: Metrics.spaceLg
                                visible: root.search.length > 0 && root.rows.length === 0
                                icon: Icons.search
                                title: "No settings match"
                            }
                        }
                    }

                    // Never drawn itself.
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
                    // Changes that cannot be saved: a warning sign, the reason in its bubble.
                    // Shown only then; every change still applies until the shell restarts.
                    InfoTip {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: Metrics.spaceXs
                        glyph: Icons.warning
                        ink: Colors.warning
                        size: Metrics.iconSm
                        text: SettingsService.readOnly ? "Not saved: settings.json cannot be read (" + SettingsService.readOnlyReason + ")"
                            : SettingsService.saveFailedReason.length ? "Not saved: settings.json cannot be written (" + SettingsService.saveFailedReason + ")"
                            : LayoutService.readOnly ? "Not saved: " + (LayoutService.readOnlyReason || "layout.json cannot be written")
                            : LayoutService.saveFailedReason.length ? "Not saved: layout.json cannot be written (" + LayoutService.saveFailedReason + ")"
                            : ""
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
                        // Fades in instead of swapping in one frame (Full motion only).
                        PageFade { target: pageColumn; key: root.category; live: root.visible }

                        // Pages stay with the hiding window; what they start they stop through PageActivity. A category's first page loads at once, the rest when they near the view.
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
                                // The page's name over it, where the category holds more than one and
                                // the category's own title above does not already say it (Desktop / Desktop).
                                readonly property bool titled: root.current.pages.length > 1 && info.title !== root.current.title
                                // What stands over the block's sections: one of them named the same leaves its name out (SettingsSection).
                                readonly property var titlesAbove: [info.title, root.current.title]
                                readonly property Item page: pageLoader.item
                                // The page's lazy sections not built yet (buildNear).
                                property var lazyLeft: []
                                Layout.fillWidth: true
                                spacing: Metrics.spaceMd

                                // Before the column places it every block is at 0.
                                readonly property bool placed: index === 0 || y > 0
                                readonly property real viewTop: contentFlick.contentY
                                readonly property real viewHeight: contentFlick.height
                                // At the open only what is in sight is built.
                                readonly property bool near: placed && viewHeight > 0 && (viewTop > 0
                                    ? y + height >= viewTop - viewHeight && y <= viewTop + viewHeight * 2
                                    : y < viewHeight)
                                readonly property bool inView: placed && viewHeight > 0
                                    && y + height > viewTop && y < viewTop + viewHeight
                                // Loaded once wanted and kept; timers of the block's own go with it.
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
                                // Seen after a moment in view, until a view's height away (PageActivity).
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
                                // A block above the view that grows moves the view by as much.
                                property real laidHeight: 0
                                onHeightChanged: {
                                    const grown = height - laidHeight
                                    const above = contentFlick.contentY > 0 && y + laidHeight <= contentFlick.contentY
                                    laidHeight = height
                                    if (above && grown !== 0) contentFlick.contentY = Math.max(0, contentFlick.contentY + grown)
                                }

                                ShellText {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Metrics.settingsCardPadX
                                    visible: block.titled
                                    text: block.info.title
                                    role: "title"
                                    font.weight: Typography.semibold
                                    elide: Text.ElideRight
                                }
                                Loader {
                                    id: pageLoader
                                    Layout.fillWidth: true
                                    active: root.pageKept && block.wanted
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

                // Outside the Flickable, so it never covers the content; hidden while empty, as a Loader keeps the last height.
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

    // The mouse's side buttons walk the history; every other click passes through.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => mouse.button === Qt.BackButton ? root.goBack() : root.goForward()
    }
}
