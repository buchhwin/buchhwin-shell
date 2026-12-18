import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/bluetooth/BluetoothLogic.js" as Logic

// Bluetooth pairing requests from the shell's BlueZ agent: compare a code,
// enter a PIN or passkey, allow a connection or a service, or show a code to
// type on the other device. Closing the dialog declines the request.
ShellPanel {
    id: root
    keyForward: needsInput ? codeField : null
    panelId: "pairing"
    placement: "center"
    cardWidth: Metrics.notificationCenterWidth
    scrimColor: Colors.scrim

    // The request or code on screen. Kept once the service lets go of both (an answer, a
    // cancel), so the card does not go blank and relabel its buttons while it closes, as
    // ShellPanel keeps openArgs.
    property var request: null
    property var display: null
    function follow() {
        const request = BluetoothService.request
        const display = BluetoothService.displayCode
        if (!request && !display) return
        root.request = request
        root.display = display
    }
    Connections {
        target: BluetoothService
        function onRequestChanged() { root.follow() }
        function onDisplayCodeChanged() { root.follow() }
    }
    Component.onCompleted: follow()
    readonly property string kind: request ? request.kind : display ? "display" : ""
    readonly property string deviceName: request ? request.name : display ? display.name : ""
    readonly property bool needsInput: kind === "pin" || kind === "passkey"
    // What Confirm sends. A passkey is six digits, spaces left out (the dialog prints codes
    // as "482 913"), and nothing else: the agent turns anything that is not a number into a
    // silent rejection. A PIN is the device's own text and goes as typed.
    readonly property string answer: kind === "passkey" ? Logic.passkey(codeField.text) : codeField.text
    readonly property bool answerReady: !needsInput || answer.length > 0

    function accept() {
        if (kind === "display") { BluetoothService.displayCode = null; PanelService.close("pairing"); return }
        if (!answerReady) return
        BluetoothService.respond(true, answer)
    }

    onWantedChanged: {
        if (wanted) {
            codeField.text = ""
        } else {
            // Closed by Escape or a click outside: decline what is still open.
            if (BluetoothService.request) BluetoothService.respond(false, "")
            BluetoothService.displayCode = null
        }
    }
    onKindChanged: {
        codeField.text = ""
    }
    // The panel takes the focus when it opens; a request of another kind
    // that arrives while it is open changes keyForward (a code to type has a
    // field, a confirmation has none), so the focus is taken again then.
    onKeyForwardChanged: if (shown) Qt.callLater(focusEntry)

    ColumnLayout {
        width: parent.width
        spacing: Metrics.panelGap

        PanelHeader {
            Layout.fillWidth: true
            role: "title"
            icon: "󰂱"
            title: "Bluetooth pairing"
            subtitle: root.deviceName
        }

        CardSection {
            Layout.fillWidth: true
            spacing: Metrics.spaceMd

            ShellText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.kind === "confirm" ? "Does “" + root.deviceName + "” show the same code?"
                    : root.kind === "pin" ? "Enter the PIN for “" + root.deviceName + "” (often 0000 or 1234)."
                    : root.kind === "passkey" ? "Enter the six-digit code shown on “" + root.deviceName + "”."
                    : root.kind === "authorize" ? "“" + root.deviceName + "” wants to pair with this device."
                    : root.kind === "service" ? "“" + root.deviceName + "” wants to use a service on this device."
                    : root.kind === "display" ? "Enter this code on “" + root.deviceName + "” and confirm it there."
                    : ""
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                visible: (root.kind === "confirm" || root.kind === "display") && text.length > 0
                text: {
                    const code = root.kind === "display" ? (root.display ? root.display.passkey : "") : (root.request ? root.request.passkey || "" : "")
                    return code.length === 6 ? code.slice(0, 3) + " " + code.slice(3) : code
                }
                color: Colors.text
                textFormat: Text.PlainText
                font.family: Typography.monoFamily
                font.pixelSize: Typography.pairingCodeSize
                font.weight: Typography.light
                font.letterSpacing: Typography.captionTracking * 2
                renderType: Typography.renderType
            }

            ShellTextField {
                id: codeField
                Layout.fillWidth: true
                visible: root.needsInput
                icon: "󰌆"
                placeholder: root.kind === "passkey" ? "Six-digit code" : "PIN"
                // A letter, or a seventh digit, is marked as it is typed.
                error: root.kind === "passkey" && !Logic.passkeyPossible(text)
                onAccepted: root.accept()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            ShellText {
                visible: root.request !== null && root.request.preview === true
                text: "Preview"
                role: "caption"
            }
            Item { Layout.fillWidth: true }
            ShellButton {
                visible: root.kind !== "display"
                text: "Decline"; variant: "ghost"
                onClicked: BluetoothService.respond(false, "")
            }
            ShellButton {
                text: root.kind === "display" ? "Done" : root.kind === "confirm" ? "Pair" : root.kind === "authorize" || root.kind === "service" ? "Allow" : "Confirm"
                variant: "accent"
                enabledState: root.answerReady
                onClicked: root.accept()
            }
        }
    }
}
