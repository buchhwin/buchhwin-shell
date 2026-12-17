import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.components

// A group on a settings page: its title small and muted above a flat card,
// the group's actions (Add, Pair, ...) at the title's right end, the card's
// rows one under the other with a hairline between them, and an optional
// short note under the card. Everything is shown; nothing folds.
ColumnLayout {
    id: section
    property string title: ""
    // A state beside the title (a battery's time left, "Searching …").
    property string description: ""
    // One short note under the card.
    property string hint: ""
    // The words of a lazy body's rows, which a search finds before the rows
    // are built (SettingsPanel.sectionNames; settings_keywords_test.py).
    property string keywords: ""
    // Rows built only once the section comes within a view's height of
    // Settings' view (SettingsPanel.buildNear) and kept from then on: one
    // item (`lazyBody: ColumnLayout { ... }`). Outside Settings at once.
    property Component lazyBody: null
    // The page block of Settings this section stands in, if any.
    readonly property Item block: {
        for (let item = parent; item; item = item.parent)
            if (item.settingsPageBlock === true) return item
        return null
    }
    property bool built: lazyBody === null || block === null
    // How tall an unbuilt body stands meanwhile, so the page below it does
    // not jump much when it is built.
    property int estimatedRows: 3
    default property alias content: body.data
    property alias actions: actionRow.data
    spacing: Metrics.spaceSm

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.settingsCardPadX
        Layout.rightMargin: Metrics.settingsCardPadX
        visible: section.title.length > 0 || section.description.length > 0 || actionRow.children.length > 0
        spacing: Metrics.spaceSm
        ShellText {
            visible: text.length > 0
            text: section.title
            role: "small"
            font.weight: Typography.semibold
            color: Colors.mutedText
        }
        ShellText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: section.description
            role: "small"
            color: Colors.mutedText
        }
        Item { Layout.fillWidth: section.description.length === 0; implicitHeight: 1 }
        RowLayout {
            id: actionRow
            spacing: Metrics.spaceXs
            visible: children.length > 0
        }
    }

    Rectangle {
        id: card
        Layout.fillWidth: true
        implicitHeight: column.implicitHeight + Metrics.settingsCardPadY * 2
        radius: Metrics.radiusCard
        color: Colors.surface1

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Metrics.settingsCardPadX
            anchors.rightMargin: Metrics.settingsCardPadX
            anchors.topMargin: Metrics.settingsCardPadY
            spacing: 0

            ColumnLayout {
                id: body
                Layout.fillWidth: true
                Layout.topMargin: Metrics.settingsRowGap / 2
                Layout.bottomMargin: Metrics.settingsRowGap / 2
                visible: section.lazyBody === null
                spacing: Metrics.settingsRowGap
            }
            Loader {
                id: lazyLoader
                Layout.fillWidth: true
                Layout.topMargin: Metrics.settingsRowGap / 2
                Layout.bottomMargin: Metrics.settingsRowGap / 2
                visible: section.lazyBody !== null
                active: section.lazyBody !== null && section.built
                sourceComponent: section.lazyBody
                onLoaded: if (item.spacing !== undefined) item.spacing = Metrics.settingsRowGap
            }
            Item {
                visible: section.lazyBody !== null && !section.built
                Layout.fillWidth: true
                implicitHeight: section.estimatedRows * (Metrics.controlHeight + Metrics.settingsRowGap)
            }
        }

        // The hairlines between the rows: one above every shown row but the
        // first, in the middle of the gap.
        readonly property var dividers: {
            const rows = lazyLoader.item && section.built ? lazyLoader.item : body
            const top = column.y + (rows === body ? body.y : lazyLoader.y + rows.y)
            const found = []
            let first = true
            for (const kid of rows.children) {
                if (!kid.visible || kid.height <= 0 || kid.divided === false) continue
                if (!first) found.push(Math.round(top + kid.y - Metrics.settingsRowGap / 2))
                first = false
            }
            return found
        }
        Repeater {
            model: card.dividers.length
            Rectangle {
                required property int index
                x: Metrics.settingsCardPadX
                y: card.dividers[index] || 0
                width: card.width - Metrics.settingsCardPadX * 2
                height: Metrics.borderWidth
                color: Colors.borderInner
            }
        }
    }

    ShellText {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.settingsCardPadX
        Layout.rightMargin: Metrics.settingsCardPadX
        visible: text.length > 0
        text: section.hint
        role: "small"
        muted: true
        wrapMode: Text.Wrap
    }
}
