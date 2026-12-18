import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../../services/fingerprint/FingerprintLogic.js" as FingerprintLogic

// Commands that need root are shown to copy; the user runs them.
ColumnLayout {
    id: root
    spacing: Metrics.settingsGroupGap

    // Arch without pam_fprintd for the lock: no reader, whatever the mode says.
    readonly property bool pamLineMissing: FingerprintLogic.pamLineMissing(DistroService.family, FingerprintService.lockEnabled)

    PageActivity {
        onOpened: { FingerprintService.track(); SecurityKeyService.track() }
        onClosed: { FingerprintService.untrack(); SecurityKeyService.untrack() }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Lock screen"
        hint: "When to lock by itself is set under Power."

        SettingRow {
            label: "Lock the screen"
            description: ShortcutService.keyHint("SUPER + L", true)
            ShellButton {
                text: "Lock now"
                icon: Icons.lock
                variant: "accent"
                compact: true
                onClicked: { PanelService.close("settings"); SessionService.run("lock") }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Fingerprint"
        hint: "The password always works too. Enroll a finger with fprintd-enroll in a terminal."
        estimatedRows: 3

        keywords: "use fingerprint automatic on off lid closed docking station reader fprintd fprintd-enroll terminal pam command copy command password dialogs polkit sudo the way back enroll finger fingerabdruck finger passwortdialog"
        lazyBody: ColumnLayout {
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                interactive: false
                icon: Icons.fingerprint
                active: FingerprintService.available && FingerprintService.fingers.length > 0
                title: !FingerprintService.known ? "Looking for a fingerprint reader …"
                    : FingerprintService.available ? (FingerprintService.reader.device || "Fingerprint reader")
                    : FingerprintService.reader.error || "No fingerprint reader found"
                subtitle: !FingerprintService.available ? ""
                    : (FingerprintService.fingers.length === 0 ? "No fingers enrolled"
                       : FingerprintService.fingers.length === 1 ? "1 finger enrolled"
                       : FingerprintService.fingers.length + " fingers enrolled")
                ShellButton {
                    icon: Icons.refresh
                    compact: true
                    variant: "ghost"
                    toolTip: "Refresh"
                    enabledState: !FingerprintService.loading
                    onClicked: FingerprintService.refresh()
                }
            }

            // On a dock the closed lid hides the sensor.
            SettingRow {
                label: "Use fingerprint"
                description: FingerprintLogic.modeState(FingerprintService.mode, FingerprintService.lidClosed, root.pamLineMissing)
                hint: "Automatic: off while the lid is closed. For this lock screen only."
                    + (FingerprintService.systemOnly ? " The login screen, sudo and password dialogs go through the system's PAM." : "")
                    + (root.pamLineMissing ? " On Arch the reader goes into the lock's own PAM file, not system-auth." : "")
                SegmentedControl {
                    current: FingerprintService.mode
                    options: [
                        { value: "auto", label: "Automatic", icon: "󰌢" },
                        { value: "on", label: "On", icon: Icons.fingerprint },
                        { value: "off", label: "Off", icon: Icons.lock }
                    ]
                    onSelected: value => FingerprintService.setMode(value)
                }
            }
            // Off here, the system-wide PAM stack may still ask for a finger.
            ShellCard {
                Layout.fillWidth: true
                visible: FingerprintService.systemOnly
                implicitHeight: systemNote.implicitHeight + Metrics.spaceMd * 2
                ColumnLayout {
                    id: systemNote
                    anchors.fill: parent
                    anchors.margins: Metrics.spaceMd
                    spacing: Metrics.spaceXs
                    ShellText {
                        Layout.fillWidth: true
                        text: "The reader is still on for the rest of the system"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        text: "To turn it off everywhere, run this once and log in again:"
                        role: "caption"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        text: DistroService.fingerprintOffCommand
                        font.family: Typography.monoFamily
                        wrapMode: Text.Wrap
                    }
                    ShellButton {
                        icon: Icons.copy
                        text: "Copy command"
                        onClicked: Quickshell.clipboardText = DistroService.fingerprintOffCommand
                    }
                }
            }
            // Not system-auth, which SDDM and sudo include as well.
            ShellCard {
                Layout.fillWidth: true
                visible: root.pamLineMissing
                implicitHeight: pamNote.implicitHeight + Metrics.spaceMd * 2
                ColumnLayout {
                    id: pamNote
                    anchors.fill: parent
                    anchors.margins: Metrics.spaceMd
                    spacing: Metrics.spaceXs
                    ShellText {
                        Layout.fillWidth: true
                        text: "The reader is not in the lock screen's PAM file yet"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        text: "Run this once, then the lock screen offers the finger:"
                        role: "caption"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        text: DistroService.fingerprintOnCommand
                        font.family: Typography.monoFamily
                        wrapMode: Text.Wrap
                    }
                    ShellButton {
                        icon: Icons.copy
                        text: "Copy command"
                        onClicked: Quickshell.clipboardText = DistroService.fingerprintOnCommand
                    }
                }
            }
            // Both commands show while it is off: the way back is known first.
            ShellCard {
                Layout.fillWidth: true
                visible: FingerprintService.available && ["on", "off", "system"].indexOf(FingerprintService.polkitState) >= 0
                implicitHeight: polkitNote.implicitHeight + Metrics.spaceMd * 2
                ColumnLayout {
                    id: polkitNote
                    anchors.fill: parent
                    anchors.margins: Metrics.spaceMd
                    spacing: Metrics.spaceXs
                    readonly property string answer: FingerprintService.polkitState
                    readonly property string onCommand: FingerprintLogic.polkitOnCommand(DistroService.family)
                    readonly property string offCommand: FingerprintLogic.polkitOffCommand(DistroService.family)
                    ShellText {
                        Layout.fillWidth: true
                        text: "Password dialogs"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        text: FingerprintLogic.polkitText(polkitNote.answer)
                            + (polkitNote.answer === "off" ? " Run this once to let them take the finger as well:"
                               : polkitNote.answer === "on" ? " This takes the line out of /etc/pam.d/polkit-1 again:" : "")
                        role: "caption"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        visible: polkitNote.answer === "off"
                        text: polkitNote.onCommand
                        font.family: Typography.monoFamily
                        wrapMode: Text.Wrap
                    }
                    ShellButton {
                        visible: polkitNote.answer === "off"
                        icon: Icons.copy
                        text: "Copy command"
                        onClicked: Quickshell.clipboardText = polkitNote.onCommand
                    }
                    ShellText {
                        Layout.fillWidth: true
                        visible: polkitNote.answer === "off"
                        text: "The way back, should you want it:"
                        role: "caption"
                        wrapMode: Text.Wrap
                    }
                    ShellText {
                        Layout.fillWidth: true
                        visible: polkitNote.answer !== "system"
                        text: polkitNote.offCommand
                        font.family: Typography.monoFamily
                        wrapMode: Text.Wrap
                    }
                    ShellButton {
                        visible: polkitNote.answer !== "system"
                        icon: Icons.copy
                        text: polkitNote.answer === "on" ? "Copy command" : "Copy the way back"
                        onClicked: Quickshell.clipboardText = polkitNote.offCommand
                    }
                }
            }
        }
    }

    // Set up, add and turn off run in a terminal: PIN, touch and sudo are the user's.
    SettingsSection {
        Layout.fillWidth: true
        title: "Security key"
        hint: "A FIDO2 key's PIN, then a touch. Each wrong PIN counts against the key's own tries; at 0 its FIDO part has to be reset, which removes its other sign-ins too."
        estimatedRows: 2
        actions: [
            ShellButton {
                visible: !SecurityKeyService.setUp || SecurityKeyService.outdated
                icon: Icons.securityKey
                text: SecurityKeyService.busy ? "In the terminal …" : SecurityKeyService.setUp ? "Update …" : "Set up …"
                compact: true
                variant: "accent"
                enabledState: SecurityKeyService.known && !SecurityKeyService.busy && SecurityKeyService.realSession
                onClicked: SecurityKeyService.run("setup")
            },
            ShellButton {
                visible: SecurityKeyService.setUp
                icon: Icons.add
                text: "Add key …"
                toolTip: "Add another key …"
                compact: true
                variant: "ghost"
                enabledState: !SecurityKeyService.busy && SecurityKeyService.realSession
                onClicked: SecurityKeyService.run("add")
            },
            ShellButton {
                visible: SecurityKeyService.state.service === true
                text: "Turn off …"
                compact: true
                variant: "ghost"
                enabledState: !SecurityKeyService.busy && SecurityKeyService.realSession
                onClicked: SecurityKeyService.run("off")
            }
        ]

        keywords: "use security key yubikey fido fido2 u2f pam_u2f pin touch token hardware key automatic off set up update add another key turn off tries sicherheitsschlüssel schlüssel"
        lazyBody: ColumnLayout {
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                interactive: false
                icon: Icons.securityKey
                active: SecurityKeyService.setUp
                title: !SecurityKeyService.known ? "Looking for a security key …"
                    : SecurityKeyService.devices.length ? SecurityKeyService.devices.join(", ")
                    : "No security key plugged in"
                subtitle: !SecurityKeyService.known ? ""
                    : !SecurityKeyService.installed ? "pam-u2f is not installed yet; Set up installs it"
                    : SecurityKeyService.keys === 0 ? "No key registered"
                    : (SecurityKeyService.keys === 1 ? "1 key registered" : SecurityKeyService.keys + " keys registered")
                      + (SecurityKeyService.setUp ? "" : " · not on the lock screen")
                      + (SecurityKeyService.pinRetries >= 0
                         ? " · PIN: " + SecurityKeyService.pinRetries + (SecurityKeyService.pinRetries === 1 ? " try left" : " tries left") : "")
                ShellButton {
                    icon: Icons.refresh
                    compact: true
                    variant: "ghost"
                    toolTip: "Refresh"
                    onClicked: SecurityKeyService.refresh()
                }
            }
            SettingRow {
                visible: SecurityKeyService.setUp
                label: "Use security key"
                description: "Automatic asks a plugged-in key first"
                SegmentedControl {
                    current: SecurityKeyService.mode
                    options: [
                        { value: "auto", label: "Automatic", icon: "󰌢" },
                        { value: "off", label: "Off", icon: Icons.lock }
                    ]
                    onSelected: value => SecurityKeyService.setMode(value)
                }
            }
            // Few tries left: what a wrong PIN now costs.
            ShellText {
                Layout.fillWidth: true
                visible: SecurityKeyService.pinRetries >= 0 && SecurityKeyService.pinRetries <= 3
                text: "Only " + SecurityKeyService.pinRetries + " PIN " + (SecurityKeyService.pinRetries === 1 ? "try" : "tries")
                    + " left on this key. The right PIN sets them back; at 0 the key's FIDO part has to be reset, which removes its other sign-ins too."
                role: "small"
                color: Colors.danger
                wrapMode: Text.Wrap
            }
            ShellText {
                Layout.fillWidth: true
                visible: SecurityKeyService.message.length > 0
                text: SecurityKeyService.message
                role: "caption"
                color: SecurityKeyService.messageError ? Colors.danger : Colors.mutedText
                wrapMode: Text.Wrap
            }
        }
    }
}
