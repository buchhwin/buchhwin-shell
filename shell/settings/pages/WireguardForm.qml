import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/network/WireguardLogic.js" as Logic

// A wg-quick file's fields, checked as typed and sent to wireguard-helper.py.
// A generated key stays with NetworkService until the tunnel is added or the
// form canceled, so a rebuilt page has it back.
ColumnLayout {
    id: form
    spacing: Metrics.spaceSm
    signal done()

    // The tunnel this form edits, fixed when it opens; "" adds a new one.
    property string uuid: ""
    readonly property bool editing: uuid.length > 0
    property bool loaded: false
    // The fields as read, and the interface, which stays as it is.
    property var original: ({})
    property string ifname: ""

    readonly property var values: ({
        name: nameField.text, address: addressField.text, dns: dnsField.text,
        privateKey: privateField.text, peerKey: peerField.text, presharedKey: pskField.text,
        endpoint: endpointField.text, allowedIps: allowedField.text, keepalive: keepaliveField.text
    })
    readonly property var problems: Logic.errors(values)
    readonly property bool complete: Object.keys(problems).length === 0
    readonly property string publicKey: NetworkService.wgPublicFor(privateField.text)
    // Errors only once something was typed into the field, not on an empty form.
    function problem(key, field) { return field.text.length && problems[key] ? problems[key] : "" }

    Connections {
        target: NetworkService
        function onWgPrivateChanged() { if (NetworkService.wgPrivate.length) privateField.text = NetworkService.wgPrivate }
        function onWgSaved() { form.done() }
        function onWgShown(tunnel) { if (form.editing) form.fill(tunnel) }
        // The tunnel could not be read (the error is under the list).
        function onWgEditUuidChanged() { if (form.editing && !NetworkService.wgEditUuid.length) form.done() }
    }
    Component.onCompleted: {
        uuid = NetworkService.wgEditUuid
        if (editing) NetworkService.wgRead()
        else if (NetworkService.wgPrivate.length) privateField.text = NetworkService.wgPrivate
    }
    // A key generated before the page was let go wins over the stored one.
    function fill(tunnel) {
        nameField.text = tunnel.name
        addressField.text = tunnel.address
        dnsField.text = tunnel.dns
        privateField.text = NetworkService.wgPrivate.length ? NetworkService.wgPrivate : tunnel.privateKey
        peerField.text = tunnel.peerKey
        pskField.text = tunnel.presharedKey
        endpointField.text = tunnel.endpoint
        allowedField.text = tunnel.allowedIps
        keepaliveField.text = tunnel.keepalive
        ifname = tunnel.ifname
        original = tunnel
        loaded = true
    }

    SettingRow {
        wide: true
        label: "Name"
        description: form.problem("name", nameField)
            || ("Interface " + (form.editing ? form.ifname : Logic.interfaceName(nameField.text)))
        ShellTextField { id: nameField; Layout.fillWidth: true; placeholder: "Office" }
    }
    SettingRow {
        wide: true
        label: "Address"
        description: form.problem("address", addressField) || "This side of the tunnel, from the server's admin"
        ShellTextField { id: addressField; Layout.fillWidth: true; placeholder: "10.0.0.2/32" }
    }
    SettingRow {
        wide: true
        label: "DNS"
        description: form.problem("dns", dnsField) || "Optional"
        ShellTextField { id: dnsField; Layout.fillWidth: true; placeholder: "10.0.0.1" }
    }
    SettingRow {
        wide: true
        label: "Private key"
        description: form.problem("privateKey", privateField)
            || (form.publicKey.length ? "Public key: " + form.publicKey
                : Logic.isKey(privateField.text) ? "Press Enter for its public key" : "Stays on this computer")
        ShellTextField {
            id: privateField
            Layout.fillWidth: true
            echoMode: TextInput.Password
            placeholder: "Generate one, or paste yours"
            onAccepted: if (Logic.isKey(text)) NetworkService.wgPublicOf(text.trim())
        }
        // The server may know the key in the field already.
        ShellButton {
            compact: true
            text: "Generate"
            confirm: privateField.text.length > 0
            confirmText: "Replace key?"
            enabledState: NetworkService.wgState.length === 0
            onClicked: NetworkService.wgGenerate()
        }
        ShellButton {
            compact: true
            icon: Icons.copy
            toolTip: "Copy the public key for the server"
            enabledState: form.publicKey.length > 0
            onClicked: Quickshell.clipboardText = form.publicKey
        }
    }
    SettingRow {
        wide: true
        label: "Server key"
        description: form.problem("peerKey", peerField) || "The server's public key"
        ShellTextField { id: peerField; Layout.fillWidth: true }
    }
    SettingRow {
        wide: true
        label: "Preshared key"
        description: form.problem("presharedKey", pskField) || "Optional"
        ShellTextField { id: pskField; Layout.fillWidth: true; echoMode: TextInput.Password }
    }
    SettingRow {
        wide: true
        label: "Endpoint"
        description: form.problem("endpoint", endpointField) || "Where the server answers"
        ShellTextField { id: endpointField; Layout.fillWidth: true; placeholder: "vpn.example.org:51820" }
    }
    SettingRow {
        wide: true
        label: "Allowed IPs"
        description: form.problem("allowedIps", allowedField) || "0.0.0.0/0, ::/0 sends everything through the tunnel"
        ShellTextField { id: allowedField; Layout.fillWidth: true; text: "0.0.0.0/0, ::/0" }
    }
    SettingRow {
        wide: true
        label: "Keepalive"
        description: form.problem("keepalive", keepaliveField) || "Seconds; 25 keeps a tunnel behind NAT open"
        ShellTextField { id: keepaliveField; Layout.fillWidth: true; text: "25" }
    }
    // In words, so a disabled button is never the only answer.
    readonly property var labels: ({ name: "Name", address: "Address", dns: "DNS", privateKey: "Private key",
                                     peerKey: "Server key", presharedKey: "Preshared key", endpoint: "Endpoint",
                                     allowedIps: "Allowed IPs", keepalive: "Keepalive" })
    ShellText {
        Layout.fillWidth: true
        visible: !form.complete && (form.loaded || !form.editing)
        text: Object.keys(form.problems).map(key => form.labels[key] + ": " + form.problems[key]).join(" · ")
        role: "small"
        muted: true
        wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceSm
        Item { Layout.fillWidth: true }
        // Cancel lets a generated key go, which the server may know by now.
        ShellButton {
            compact: true
            text: "Cancel"
            variant: "ghost"
            confirm: NetworkService.wgPrivate.length > 0
            confirmText: "Discard key?"
            onClicked: { NetworkService.wgForget(); form.done() }
        }
        ShellButton {
            compact: true
            variant: "accent"
            text: form.editing
                ? (!form.loaded ? "Reading …" : NetworkService.wgState === "saving" ? "Saving …" : "Save")
                : (NetworkService.wgState === "adding" ? "Adding …" : "Add tunnel")
            enabledState: form.complete && NetworkService.wgState.length === 0
                && (!form.editing || (form.loaded && Logic.changed(form.values, form.original)))
            onClicked: form.editing
                ? NetworkService.wgSave(nameField.text.trim(), Logic.config(form.values))
                : NetworkService.wgAdd(nameField.text.trim(), Logic.interfaceName(nameField.text), Logic.config(form.values))
        }
    }
}
