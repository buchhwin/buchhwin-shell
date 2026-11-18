import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/profile/ProfileLogic.js" as Profile

// `Super+P`: the profiles, small enough to be a key rather than a page - the
// same list as the Profiles settings page, which is where anything that needs
// typing (adding, renaming, resetting) lives.
PopupPanel {
    id: root
    panelId: "profilePopup"
    heading: "Profile"
    detail: LayoutService.activeProfileLabel
    glyph: Profile.profileIcon()
    glyphActive: true
    footerText: "Profile settings"
    onFooterClicked: PanelService.open("settings", { page: "profiles" })

    body: ColumnLayout {
        spacing: Metrics.pageGap

        ScrollList {
            Layout.fillWidth: true
            // "Switch to", not "Profile" a second time right under the
            // heading that says it (round 22).
            title: "Switch to"
            Repeater {
                model: LayoutService.profileNames
                ListRow {
                    required property string modelData
                    // A ScrollList is a plain Column, not a layout, so a row
                    // that only fills a layout is a row with no width at all.
                    width: parent.width
                    level: 1
                    icon: Profile.profileIcon()
                    title: LayoutService.profileLabelOf(modelData)
                    subtitle: LayoutService.desktopSummary(modelData)
                    selected: LayoutService.activeProfile === modelData
                    onClicked: LayoutService.setActiveProfile(modelData)
                }
            }
        }
    }
}
