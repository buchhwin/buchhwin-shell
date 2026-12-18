pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import qs.theme
import "model/WatcherLogic.js" as Watcher
import "network/WireguardLogic.js" as WireguardLogic
import "network/ScanLogic.js" as ScanLogic
import "network/SignalLogic.js" as Signal
import "network/VpnLogic.js" as VpnLogic

// Wi-Fi through Quickshell.Networking (NetworkManager). VPN connections and addresses come
// from nmcli, refreshed only when `nmcli monitor` reports a change.
Singleton {
    id: root
    readonly property var wifiDevice: Networking.devices.values.find(device => device.type === DeviceType.Wifi) || null
    readonly property bool wifiAvailable: wifiDevice !== null && Networking.wifiHardwareEnabled
    // NetworkManager's radio flag. It stays on where there is no adapter at all, so on its
    // own it is not "Wi-Fi works".
    readonly property bool wifiEnabled: Networking.wifiEnabled
    // Wi-Fi that can find networks: the flag on and an adapter to search with. Lists,
    // "Searching …" and "Hidden network …" go by this.
    readonly property bool wifiUsable: wifiEnabled && wifiAvailable
    readonly property bool searching: wifiUsable && networks.length === 0
    readonly property var networks: {
        if (!wifiDevice) return []
        const seen = {}
        return wifiDevice.networks.values
            .filter(network => network.name && network.name.length && !seen[network.name] && (seen[network.name] = true))
            .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
    }
    readonly property var current: networks.find(network => network.connected) || null
    readonly property bool connected: current !== null || wiredConnected
    property bool wiredConnected: false
    property var connections: []       // [{ name, uuid, type, active, activating, device }]
    // Whether nmcli's list has been read once: before, an empty list is not "no VPN".
    property bool connectionsRead: false
    readonly property var vpns: connections.filter(item => item.type === "vpn" || item.type === "wireguard")
    readonly property var activeVpns: vpns.filter(item => item.active)
    property string address: ""

    // NetworkManager's connectivity check: whether the connection reaches the internet.
    // "unknown" where no check is configured - never shown. Quickshell 0.2.1 (Fedora) has
    // neither the property nor NetworkConnectivity, hence the typeof guard.
    readonly property string connectivity: {
        if (typeof NetworkConnectivity === "undefined") return "unknown"
        switch (Networking.connectivity) {
        case NetworkConnectivity.Full: return "full"
        case NetworkConnectivity.Limited: return "limited"
        case NetworkConnectivity.Portal: return "portal"
        case NetworkConnectivity.None: return "none"
        default: return "unknown"
        }
    }
    // Connected, but not to the internet: the glyph takes a "!" and the line says why
    // (SignalLogic.note), once it has held a few seconds (right after a reconnect the check
    // has not reached the internet yet).
    readonly property bool limitedNow: connected && Signal.limited(connectivity)
    property real limitedSince: -1
    property bool limited: false
    readonly property string note: limited ? Signal.note(connectivity) : ""
    function settleLimited() {
        const now = Date.now()
        // A clock set back counts from now.
        if (limitedSince > now) limitedSince = now
        limited = Signal.limitedShown(limitedNow, limitedSince, now)
        // Until it shows, asked again for what is left (Signal.limitedWait).
        const wait = Signal.limitedWait(limitedNow, limitedSince, now)
        if (wait > 0) {
            limitedTimer.interval = wait
            limitedTimer.restart()
        } else {
            limitedTimer.stop()
        }
    }
    function updateLimited() {
        limitedSince = limitedNow ? Date.now() : -1
        settleLimited()
    }
    onLimitedNowChanged: updateLimited()
    Timer { id: limitedTimer; interval: Signal.LIMITED_SETTLE_MS; onTriggered: root.settleLimited() }

    // An adapter switched off (or blocked) is off; with no adapter at all nothing was
    // switched off, and a machine with the cable out is not connected.
    readonly property bool wifiOff: wifiDevice !== null && !wifiUsable
    readonly property string summary: (wifiOff && !wiredConnected ? "Off"
        : current ? current.name : wiredConnected ? "Wired" : "Not connected")
        + (note.length ? " \u00b7 " + note : "")

    // A network of the list by its strength in NetworkManager's four steps (SignalLogic); the
    // one in use goes through `wifiIcon`, which knows about the internet as well.
    function signalIcon(strength) {
        return Signal.glyph(strength, false, false)
    }

    // The bars glyph: of `total`, how many are lit. All when wired, none when off or not
    // connected, never none while connected.
    function signalBars(total) {
        if (!wifiUsable && !wiredConnected) return 0
        if (current) return Math.max(1, Signal.lit(current.signalStrength, total, true))
        return wiredConnected ? total : 0
    }

    // Wi-Fi as shown: off, the connected network's strength (with a "!" while it does not
    // reach the internet), or not connected.
    readonly property string wifiIcon: !wifiUsable ? wifiOffIcon
        : current ? Signal.glyph(current.signalStrength, limited, true) : wifiNoneIcon
    // Wi-Fi off, and on without a strength yet (the whole fan): what a switch tile holds
    // while the radio gets there.
    readonly property string wifiOffIcon: "󰤮"
    readonly property string wifiOnIcon: Signal.glyph(null, false, true)
    // On, and connected to nothing.
    readonly property string wifiNoneIcon: "󰤯"
    readonly property string icon: !wifiUsable && !wiredConnected ? (wifiOff ? wifiOffIcon : wifiNoneIcon)
        : wiredConnected && !current ? Icons.monitor
        : wifiIcon

    // ---- secured networks (scripts/network-helper.py) -------------------------
    // Secrets go to the helper on stdin, never as process arguments.
    property string helperState: ""        // "", "connecting"
    property string helperError: ""
    // The network the helper is joining, and whether through the hidden network's dialog:
    // its answer is for that dialog only, not one opened for another network meanwhile.
    property string pendingSsid: ""
    property bool pendingHidden: false
    property string pendingSecret: ""

    function isOpen(network) { return network !== null && network.security === WifiSecurityType.Open }
    function isEnterprise(network) {
        return network !== null && [WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.Wpa3SuiteB192,
                                    WifiSecurityType.Leap, WifiSecurityType.DynamicWep].indexOf(network.security) >= 0
    }
    function securityLabel(network) {
        if (!network) return ""
        if (isOpen(network) || network.security === WifiSecurityType.Owe) return "Open"
        if (network.security === WifiSecurityType.Sae) return "WPA3"
        if (network.security === WifiSecurityType.StaticWep) return "WEP"
        if (isEnterprise(network)) return "Enterprise (802.1X)"
        return "WPA2"
    }

    // Click on a network row: disconnect, reconnect, or ask for a password.
    // `returnArgs` reopens the calling panel page after the dialog.
    function activate(network, returnArgs) {
        if (!network) return
        if (network.connected) disconnectNetwork(network)
        else if (network.known || isOpen(network) || network.security === WifiSecurityType.Owe) connectNetwork(network)
        // WEP keys (5 or 13 characters, 10 or 26 hex digits) are not what the password
        // dialog and the helper take: KDE's editor joins those.
        else if (isEnterprise(network) || network.security === WifiSecurityType.StaticWep) openSystemDialog()
        else {
            helperError = ""
            PanelService.openOver("wifiPassword", { ssid: network.name, security: securityLabel(network) }, returnArgs)
        }
    }

    // `security` the label the dialog was opened for (securityLabel): the helper joins only
    // an access point secured that way, never an open twin with the same name, which it
    // would save as an open profile that connects by itself.
    function connectWithPassword(ssid, secret, hidden, security) {
        if (helperProc.running || !ssid.length) return false
        helperError = ""
        helperState = "connecting"
        pendingSsid = ssid
        pendingHidden = hidden === true
        pendingSecret = secret
        const asked = hidden ? "" : security === "WPA3" ? "sae" : security === "WPA2" ? "wpa-psk" : ""
        helperProc.command = [Paths.script("network-helper.py"), "connect", "--ssid=" + ssid]
            .concat(hidden ? ["--hidden"] : [], asked.length ? ["--security=" + asked] : [])
        helperProc.running = true
        return true
    }

    Process {
        id: helperProc
        stderr: ErrorLog { label: "NetworkService.helperProc" }
        stdinEnabled: true
        onStarted: {
            write(root.pendingSecret + "\n")
            root.pendingSecret = ""
            stdinEnabled = false
        }
        stdout: StdioCollector { onStreamFinished: root.helperFinished(text) }
        onExited: stdinEnabled = true
        // A helper that cannot start ends with neither `started`, an answer nor `exited`,
        // only `running` turning false (after the answer otherwise): the dialog must not
        // say "Connecting …" for good, nor the password stay in memory.
        onRunningChanged: if (!running && root.helperState.length) root.helperFinished("")
    }
    function helperFinished(text) {
        let answer = null
        try { answer = JSON.parse(text.trim().split("\n").pop() || "{}") } catch (error) { answer = null }
        helperState = ""
        pendingSecret = ""
        // The dialog still open for this network, not one for another opened meanwhile.
        const args = PanelService.args || {}
        const mine = PanelService.isOpen("wifiPassword")
            && (pendingHidden ? args.hidden === true : args.hidden !== true && args.ssid === pendingSsid)
        if (answer && answer.ok) {
            if (mine) {
                helperError = ""
                PanelService.close("wifiPassword")
            }
        } else if (mine) {
            helperError = answer && answer.error === "enterprise" ? answer.message
                : answer && answer.error ? answer.error : "Action failed"
        }
        refresh()
    }

    function setWifiEnabled(enabled) { Networking.wifiEnabled = enabled }
    // Every network view turns scanning on when it comes into view and off when it goes, so
    // this is also where the service learns someone is looking. Those views are the only
    // readers of `address` (an nmcli run of its own), so with nobody looking it waits for the
    // next open.
    property bool viewOpen: false
    // How many views are open (ScanLogic.scanViewers): the scan and `viewOpen` stay on until
    // the last one has gone.
    property int scanViewers: 0
    function setScanning(enabled) {
        const before = scanViewers
        scanViewers = ScanLogic.scanViewers(scanViewers, enabled)
        const on = scanViewers > 0
        viewOpen = on
        if (wifiDevice) wifiDevice.scannerEnabled = on
        if (enabled && before === 0) readAddress(addressDevice)
    }
    // An adapter that appears (or comes back) while a view is open scans too.
    onWifiDeviceChanged: if (wifiDevice && scanViewers > 0) wifiDevice.scannerEnabled = true
    function connectNetwork(network) { if (network) network.connect() }
    function disconnectNetwork(network) { if (network) network.disconnect() }
    function forget(network) { if (network) network.forget() }

    // KDE's editor for enterprise networks and VPN profiles.
    function openSystemDialog() {
        // Through launch-app.sh: the session's environment and a unit of its own.
        Quickshell.execDetached([Paths.script("launch-app.sh"), "kcm_networkmanagement", "kcmshell6", "kcm_networkmanagement"])
        PanelService.stepAside()
    }

    // ---- VPN switches (VpnLogic) ---------------------------------------------
    // One nmcli per switch, watched: the row shows where it is going while nmcli works, and a
    // tunnel that does not come up says why in a notification.
    property var vpnPending: ({})        // { uuid: { up, seq } }
    property int vpnSeq: 0
    property string lastVpnUuid: ""
    readonly property string vpnPendingText: VpnLogic.pendingText(vpnPending, vpns)
    // The tunnel the quick tile brings up: the one used last, else the first.
    readonly property string preferredVpnUuid: VpnLogic.preferred(vpns, lastVpnUuid)

    function connectionByUuid(uuid) { return connections.find(item => item.uuid === uuid) || null }
    function vpnChecked(item) { return VpnLogic.checked(item, vpnPending) }
    function vpnStatus(item) { return VpnLogic.status(item, vpnPending) }

    function setVpn(uuid, up) {
        if (!uuid || !uuid.length) return
        const entry = vpnPending[uuid]
        if (entry && entry.up === (up === true)) return
        vpnSeq += 1
        vpnPending = VpnLogic.begin(vpnPending, uuid, up === true, vpnSeq)
        if (up) lastVpnUuid = uuid
        const item = connectionByUuid(uuid)
        const run = vpnSwitch.createObject(root, {
            uuid: uuid, up: up === true, seq: vpnSeq, name: item ? item.name : "",
            // The exit status on the first line, then nmcli's output: one stream, so the
            // answer and its status never arrive apart.
            command: ["sh", "-c", 'out=$(nmcli connection "$1" uuid "$2" 2>&1); code=$?; printf "%s\n%s\n" "$code" "$out"',
                      "sh", up ? "up" : "down", uuid]
        })
        run.running = true
    }

    function vpnFinished(run, text) {
        const step = VpnLogic.finish(vpnPending, run.uuid, run.seq)
        const answer = step.current ? VpnLogic.result(text) : null
        // Done: the list says so before the refresh below has read it again.
        if (answer && answer.ok) connections = VpnLogic.settled(connections, run.uuid, run.up)
        vpnPending = step.pending
        if (answer) {
            if (!answer.ok) {
                const title = "VPN “" + (run.name || "tunnel") + "” did not " + (run.up ? "connect" : "disconnect")
                if (AppearanceService.realSession)
                    Quickshell.execDetached(["notify-send", "--app-name=Network", "--icon=network-vpn", "--", title, answer.message])
                else
                    console.info("buchhwin-shell: network: notification (nested, not sent):", title, "—", answer.message)
            }
        }
        refresh()
    }

    Component {
        id: vpnSwitch
        Process {
            id: switchRun
            property string uuid: ""
            property bool up: false
            property int seq: 0
            property string name: ""
            property bool answered: false
            stderr: ErrorLog { label: "NetworkService.vpnSwitch" }
            stdout: StdioCollector {
                onStreamFinished: {
                    root.vpnFinished(switchRun, text)
                    switchRun.answered = true
                    switchRun.release()
                }
            }
            // Gone once it has both answered and exited, in either order.
            function release() { if (answered && !running) destroy() }
            onRunningChanged: release()
        }
    }

    // ---- WireGuard tunnels (scripts/wireguard-helper.py) --------------------
    // Added as the user's own NetworkManager connections: no administrator password, and
    // Plasma lists them too. Keys go to the helper on stdin, never as arguments. A generated
    // private key is held here in memory only, until the tunnel is added or the form canceled,
    // so a form built again (Settings let go meanwhile) fills itself from here.
    property string wgState: ""          // "", "generating", "pubkey", "adding", "importing", "reading", "saving", "deleting"
    property string wgError: ""
    property string wgNotice: ""
    property string wgPrivate: ""
    property string wgPublic: ""
    // Which private key wgPublic was made from (a tag, not the key): the form shows and copies
    // the public key only while its field holds that key.
    property string wgPublicFrom: ""
    property string wgRequested: ""
    property string wgPending: ""
    // The tunnel the form edits (the pencil on its row), "" while adding. Held like wgPrivate.
    property string wgEditUuid: ""
    // A tunnel added or saved: the form closes.
    signal wgSaved()
    // The tunnel wgEditUuid names, as the form's fields (wgRead).
    signal wgShown(var tunnel)

    function wgTag(privateKey) { return Qt.md5(String(privateKey || "").trim()) }
    // The public key belonging to a form's private-key field, or "" (WireguardLogic.publicFor).
    function wgPublicFor(privateText) { return WireguardLogic.publicFor(privateText, wgPublic, wgPublicFrom, wgTag) }
    // Cancel: the generated key goes, and the public key with it.
    function wgForget() {
        wgPrivate = ""
        wgPublic = ""
        wgPublicFrom = ""
        wgEditUuid = ""
    }

    function wgGenerate() {
        if (wgProc.running) return
        wgError = ""
        wgState = "generating"
        wgProc.command = [Paths.script("wireguard-helper.py"), "genkey"]
        wgProc.running = true
    }
    // The public half of a key typed or pasted into the form.
    function wgPublicOf(privateKey) {
        if (wgProc.running) return
        wgError = ""
        wgState = "pubkey"
        wgRequested = wgTag(privateKey)
        wgPending = privateKey + "\n"
        wgProc.command = [Paths.script("wireguard-helper.py"), "pubkey"]
        wgProc.running = true
    }
    function wgAdd(name, ifname, configText) {
        if (wgProc.running) return false
        wgError = ""
        wgNotice = ""
        wgState = "adding"
        wgPending = configText
        wgProc.command = [Paths.script("wireguard-helper.py"), "add", "--name=" + name, "--ifname=" + ifname]
        wgProc.running = true
        return true
    }
    // Editing a tunnel: the helper's show reads it (keys on its stdout, never in arguments),
    // its update saves the form and keeps what the form does not show.
    function wgEdit(uuid) {
        wgError = ""
        wgNotice = ""
        wgEditUuid = uuid
    }
    function wgRead() {
        if (wgProc.running || !wgEditUuid.length) return false
        wgState = "reading"
        wgPending = ""
        wgProc.command = [Paths.script("wireguard-helper.py"), "show", "--uuid=" + wgEditUuid]
        wgProc.running = true
        return true
    }
    function wgSave(name, configText) {
        if (wgProc.running || !wgEditUuid.length) return false
        wgError = ""
        wgNotice = ""
        wgState = "saving"
        wgPending = configText
        wgProc.command = [Paths.script("wireguard-helper.py"), "update", "--uuid=" + wgEditUuid, "--name=" + name]
        wgProc.running = true
        return true
    }
    // A wg-quick file picked with kdialog. Settings steps aside first (a dialog under it is
    // unusable) and opens again on its network page with the answer.
    function wgImport() {
        if (wgProc.running || wgPick.running) return
        wgError = ""
        wgNotice = ""
        PanelService.stepAside()
        wgPick.answered = false
        wgPick.running = true
    }
    function wgDelete(uuid) {
        if (wgProc.running) return
        wgError = ""
        wgNotice = ""
        wgState = "deleting"
        wgPending = ""
        wgProc.command = [Paths.script("wireguard-helper.py"), "delete", "--uuid=" + uuid]
        wgProc.running = true
    }

    // kdialog through launch-app.sh, for the session's environment; a scope keeps its stdout,
    // which is the answer.
    Process {
        id: wgPick
        command: [Paths.script("launch-app.sh"), "org.kde.kdialog", "kdialog", "--title", "Import a WireGuard tunnel", "--getopenfilename",
                  Quickshell.env("HOME") || "/", "*.conf *.config|WireGuard tunnel\n*|All files"]
        // Whether this run answered: launch-app.sh that cannot start answers nothing, and
        // Settings must come back all the same.
        property bool answered: false
        onRunningChanged: if (!running && !answered) PanelService.open("settings", { page: "network" })
        stdout: StdioCollector {
            onStreamFinished: {
                wgPick.answered = true
                const path = text.trim()
                // Cancel (or no kdialog): back to where the import started.
                if (!path.length) {
                    PanelService.open("settings", { page: "network" })
                    return
                }
                const name = WireguardLogic.nameFromPath(path)
                root.wgState = "importing"
                root.wgPending = ""
                wgProc.command = [Paths.script("wireguard-helper.py"), "add", "--name=" + name,
                                  "--ifname=" + WireguardLogic.interfaceName(name), "--file=" + path]
                wgProc.running = true
            }
        }
    }

    Process {
        id: wgProc
        stderr: ErrorLog { label: "NetworkService.wgProc" }
        stdinEnabled: true
        onStarted: {
            if (root.wgPending.length) write(root.wgPending)
            root.wgPending = ""
            stdinEnabled = false
        }
        stdout: StdioCollector { onStreamFinished: root.wgFinished(text) }
        onExited: stdinEnabled = true
        // A helper that cannot start answers nothing (helperProc): every WireGuard button
        // would stay grey, and an import would leave Settings stepped aside.
        onRunningChanged: if (!running && root.wgState.length) root.wgFinished("")
    }
    function wgFinished(text) {
        let answer = null
        try { answer = JSON.parse(text.trim().split("\n").pop() || "{}") } catch (error) { answer = null }
        const state = wgState
        wgState = ""
        wgPending = ""
        if (!answer || !answer.ok) {
            wgError = answer && answer.error ? answer.error : "The helper did not answer"
            // A tunnel that cannot be read closes the form again.
            if (state === "reading") wgEditUuid = ""
        } else if (state === "generating") {
            wgPrivate = answer["private"]
            wgPublic = answer["public"]
            wgPublicFrom = wgTag(answer["private"])
        } else if (state === "pubkey") {
            wgPublic = answer["public"]
            wgPublicFrom = wgRequested
        } else if (state === "adding" || state === "importing") {
            wgNotice = answer.warning || "Added. It is in Plasma's network list too."
            wgForget()
            wgSaved()
        } else if (state === "reading") {
            // The stored key's public half, unless a generated key waits to replace it.
            if (!wgPrivate.length && answer["public"]) {
                wgPublic = answer["public"]
                wgPublicFrom = wgTag(answer.tunnel.privateKey)
            }
            wgShown(answer.tunnel)
        } else if (state === "saving") {
            // NetworkManager does not apply a change to a tunnel that is up.
            const item = vpns.find(vpn => vpn.uuid === wgEditUuid)
            wgNotice = answer.warning
                || (item && item.active ? "Saved. Switch the tunnel off and on to use the changes." : "Saved.")
            wgForget()
            wgSaved()
        }
        wgRequested = ""
        if (state === "importing") PanelService.open("settings", { page: "network" })
        refresh()
    }

    // A change reported while nmcli runs gets one more run after it.
    property bool refreshQueued: false
    // Whether nmcli monitor has reported anything since the last read (or is down): an opening
    // view can skip its own read when not (`refreshIfStale`).
    property bool changedSinceRead: true
    function refresh() {
        changedSinceRead = false
        if (connectionsProc.running) refreshQueued = true
        else connectionsProc.running = true
    }
    function refreshIfStale() {
        if (changedSinceRead || !monitorProc.running) refresh()
    }

    Process {
        id: connectionsProc
        stderr: ErrorLog { label: "NetworkService.connectionsProc" }
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,DEVICE,ACTIVE,STATE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = ScanLogic.parseConnections(text)
                // Only a list that changed is handed on, so the VPN bindings do not rebuild.
                if (JSON.stringify(parsed.connections) !== JSON.stringify(root.connections))
                    root.connections = parsed.connections
                root.wiredConnected = parsed.wired
                root.connectionsRead = true
                // The address only for a view that shows it; the device is kept for the next
                // one (setScanning).
                if (root.viewOpen) root.readAddress(parsed.device)
                else root.addressDevice = parsed.device
            }
        }
        onExited: {
            if (!root.refreshQueued) return
            root.refreshQueued = false
            Qt.callLater(root.refresh)
        }
    }

    // A running Process keeps its command, so a device asked for meanwhile is read once that
    // run has exited.
    property string addressDevice: ""
    property bool addressQueued: false
    function readAddress(device) {
        addressDevice = device
        if (!device.length) {
            address = ""
            return
        }
        if (addressProc.running) { addressQueued = true; return }
        addressProc.device = device
        addressProc.command = ["nmcli", "-t", "-g", "IP4.ADDRESS", "device", "show", device]
        addressProc.running = true
    }

    Process {
        id: addressProc
        stderr: ErrorLog { label: "NetworkService.addressProc" }
        // The device this run was started for.
        property string device: ""
        stdout: StdioCollector {
            onStreamFinished: if (addressProc.device === root.addressDevice) root.address = text.split("\n")[0].split(" | ")[0].trim()
        }
        onExited: {
            if (!root.addressQueued) return
            root.addressQueued = false
            Qt.callLater(() => root.readAddress(root.addressDevice))
        }
    }

    Process {
        id: monitorProc
        stderr: ErrorLog { label: "NetworkService.monitorProc" }
        running: true
        command: Paths.bound(["nmcli", "monitor"])
        // Its first line is the state at its start (ScanLogic.monitorNews).
        property bool first: true
        stdout: SplitParser {
            onRead: data => {
                const news = ScanLogic.monitorNews(data, monitorProc.first)
                monitorProc.first = false
                if (!news) return
                root.changedSinceRead = true
                debounce.restart()
            }
        }
        // Started again after a growing pause, five times in a row at most, a minute's run
        // counting anew (Watcher.restartDelay), so a missing NetworkManager costs nothing.
        property int failures: 0
        onRunningChanged: {
            if (running) { first = true; monitorHealthy.restart(); return }
            monitorHealthy.stop()
            root.changedSinceRead = true
            failures += 1
            const delay = Watcher.restartDelay(failures)
            if (delay < 0) {
                console.warn("buchhwin-shell: NetworkService: nmcli monitor ended five times in a row; network state is read only as a panel opens")
                return
            }
            restartTimer.interval = delay
            restartTimer.start()
        }
    }
    Timer {
        id: restartTimer
        onTriggered: {
            root.refresh()
            monitorProc.running = true
        }
    }
    Timer { id: monitorHealthy; interval: 60000; onTriggered: monitorProc.failures = 0 }
    // `nmcli monitor` reports one change as several lines a few hundred ms apart; 1.5 s gathers
    // a whole reconnect into one nmcli run.
    Timer { id: debounce; interval: 1500; onTriggered: root.refresh() }
    Component.onCompleted: {
        refresh()
        updateLimited()
    }
}
