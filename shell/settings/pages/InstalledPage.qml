import QtQuick
import QtQuick.Layouts
import qs.theme

// Keeps the id "installed", which links and `settings open` use.
ColumnLayout {
    spacing: Metrics.settingsGroupGap
    DefaultAppsPage { Layout.fillWidth: true }
}
