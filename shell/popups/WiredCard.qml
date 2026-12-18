import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// A cable that is in: the network popup's card and the control center's Network page's, so
// both show the wire the same way. Not there without one.
CardSection {
    visible: NetworkService.wiredConnected
    padding: Metrics.spaceSm
    ListRow {
        focusOnTab: false
        Layout.fillWidth: true
        level: 1
        icon: Icons.monitor
        title: "Ethernet"
        subtitle: "Connected"
        active: true
        // A state, not a button: nothing to do on a click.
        interactive: false
    }
}
