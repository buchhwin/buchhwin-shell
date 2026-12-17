import QtQuick
import QtQuick.Layouts
import qs.theme

// Settings > Apps: the default apps. The page keeps its id ("installed"), which
// links and `settings open` use.
ColumnLayout {
    spacing: Metrics.pageGap
    DefaultAppsPage { Layout.fillWidth: true }
}
