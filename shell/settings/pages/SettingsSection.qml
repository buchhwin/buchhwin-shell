import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.shell.components

// A settings group: a small muted title with its actions at the right, a flat card of rows with hairlines between them, an optional note under it. Nothing folds.
ColumnLayout {
    id: section
    property string title: ""
    // A state beside the title (a battery's time left, "Searching …").
    property string description: ""
    // One short note under the card.
    property string hint: ""
    // The lazy rows' words, found by a search before they are built (settings_keywords_test.py).
    property string keywords: ""
    // Built once near Settings' view (SettingsPanel.buildNear) and kept; outside Settings at once.
    property Component lazyBody: null
    readonly property Item block: {
        for (let item = parent; item; item = item.parent)
            if (item.settingsPageBlock === true) return item
        return null
    }
    property bool built: lazyBody === null || block === null
    // A title the page or its category already shows just above is left out (Lock screen / Lock screen);
    // `title` stays what a search or `settings open PAGE SECTION` finds it by.
    readonly property string shownTitle: block !== null && (block.titlesAbove || []).indexOf(title) >= 0 ? "" : title
    // So the page below does not jump much when the body is built.
    property int estimatedRows: 3
    default property alias content: body.data
    property alias actions: actionRow.data
    spacing: Metrics.spaceSm

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.settingsCardPadX
        Layout.rightMargin: Metrics.settingsCardPadX
        visible: section.shownTitle.length > 0 || section.description.length > 0 || actionRow.children.length > 0
        spacing: Metrics.spaceSm
        ShellText {
            visible: text.length > 0
            text: section.shownTitle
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

        // One hairline above every shown row but the first, in the middle of the gap.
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
