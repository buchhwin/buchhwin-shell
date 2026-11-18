import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The profiles, as one page: a card each. A profile is one desktop and its
// settings; it held five modes until round 20.
ColumnLayout {
    id: page
    spacing: Metrics.pageGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Profiles"
        // What a built-in profile does the first time, said once for all of
        // them in the section's "i" rather than on every built-in card, where
        // it pushed the card's own buttons down. The shipped setup is the
        // layouts, the notch, the settings, the default apps and fastfetch.
        hint: "A profile keeps everything - its desktop, the notch, panels, colors and all other settings - and switching brings them back. A built-in profile starts from its shipped setup the first time (after a backup) and keeps your changes; Restore settings brings the shipped one back."

        Repeater {
            model: LayoutService.profileNames
            ShellCard {
                id: card
                required property string modelData
                readonly property bool active: LayoutService.activeProfile === modelData
                // A profile the shell ships (LayoutService.builtinProfileNames):
                // always there, reset to what it shipped with, and its setup
                // applied the first time it is used.
                readonly property string builtin: LayoutService.builtinOf(modelData)
                readonly property bool applying: builtin.length > 0 && LayoutService.builtinApplying === builtin
                Layout.fillWidth: true
                // A card inside a settings section.
                level: 2
                implicitHeight: body.implicitHeight + Metrics.spaceMd * 2

                ColumnLayout {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Metrics.spaceMd
                    spacing: Metrics.spaceSm

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Metrics.spaceSm
                        // The label is edited where it is shown. A dialog for
                        // one word is a dialog too many. Escape never leaves
                        // it blank: an emptied field gets the label back
                        // (StoredTextField). The guard that was meant to do
                        // that here never ran - Keys.onEscapePressed in the
                        // field takes the key before Keys.onPressed sees it.
                        StoredTextField {
                            id: nameField
                            Layout.fillWidth: true
                            storedText: LayoutService.profileLabelOf(card.modelData)
                            onCommit: value => LayoutService.renameProfile(card.modelData, value)
                        }
                        // A label, not a chip: a chip is a button, and there is
                        // nothing here to press.
                        ShellText {
                            visible: card.builtin.length > 0
                            text: "Built in"
                            role: "small"
                            muted: true
                        }
                        ShellText {
                            visible: card.active
                            text: "Active"
                            role: "small"
                            color: Colors.accentForeground
                        }
                        ShellButton {
                            visible: !card.active
                            text: "Use"
                            variant: "accent"
                            compact: true
                            onClicked: LayoutService.setActiveProfile(card.modelData)
                        }
                    }

                    // Its own error only: one that failed says so on its own
                    // card, not on every built-in one.
                    ShellText {
                        readonly property string error: LayoutService.builtinErrorOf(card.builtin)
                        visible: card.builtin.length > 0 && (card.applying || error.length > 0)
                        Layout.fillWidth: true
                        text: card.applying ? "Applying the shipped setup …" : error
                        role: "small"; wrapMode: Text.Wrap
                        color: card.applying ? Colors.mutedText : Colors.warning
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Metrics.spaceSm
                        ShellText {
                            Layout.fillWidth: true
                            text: LayoutService.desktopSummary(card.modelData)
                            role: "small"; muted: true; wrapMode: Text.Wrap
                        }
                        ShellButton {
                            icon: Icons.copy; text: "Duplicate"; compact: true
                            toolTip: "A copy of this profile as it stands, settings included"
                            onClicked: LayoutService.duplicateProfile(card.modelData,
                                                                     LayoutService.profileLabelOf(card.modelData) + " copy")
                        }
                        // Named by what it takes back, so the two buttons of a
                        // built-in profile differ before the pointer rests on
                        // them: Reset all is the desktop and the settings,
                        // Restore settings the settings alone.
                        ShellButton {
                            icon: Icons.reset; text: card.builtin.length ? "Reset all" : "Reset desktop"; compact: true
                            confirm: true
                            confirmText: "Reset?"
                            toolTip: card.builtin.length ? "The desktop and every setting of this profile back to the shipped state"
                                                         : "The desktop of this profile back to the factory state; its settings stay"
                            onClicked: LayoutService.resetProfile(card.modelData)
                        }
                        // In Remove's place: a built-in profile cannot be
                        // removed, and what it can do instead is go back to
                        // its shipped state - at once when it is in use,
                        // otherwise the next time it is.
                        ShellButton {
                            visible: card.builtin.length > 0
                            icon: Icons.undo; text: "Restore settings"; compact: true
                            confirm: true
                            confirmText: card.active ? "Overwrite settings?" : "Back to shipped?"
                            enabledState: !LayoutService.readOnly && LayoutService.builtinApplying.length === 0
                            toolTip: card.active ? "The shipped settings, notch, lock screen, default apps and fastfetch, after a backup; the desktop stays as it is"
                                                 : "Forgets your changes to its settings; using it next brings the shipped setup again. The desktop stays as it is"
                            onClicked: LayoutService.applyBuiltin(card.builtin)
                        }
                        ShellButton {
                            visible: card.builtin.length === 0
                            icon: Icons.remove; text: "Remove"; compact: true
                            confirm: true
                            confirmText: "Remove?"
                            // There has to be a profile to be in.
                            enabledState: LayoutService.profileNames.length > 1
                            onClicked: LayoutService.removeProfile(card.modelData)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            ShellTextField {
                id: newField
                Layout.fillWidth: true
                icon: Icons.add
                placeholder: "New profile"
                onAccepted: if (text.trim().length) { LayoutService.addProfile(text); text = "" }
            }
            ShellButton {
                icon: Icons.add; text: "Add"; variant: "accent"
                enabledState: newField.text.trim().length > 0
                // A new profile starts from the factory desktop, not from the
                // profile you are in - "Duplicate" is the other case. Its
                // settings are the ones in use when it is first entered.
                toolTip: "The factory desktop; it starts with the settings you have when you first use it"
                onClicked: { LayoutService.addProfile(newField.text); newField.text = "" }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "This profile"
        // The machine's settings are pointed to rather than listed: every one
        // of them says so in its own "i", and the list grew into seven lines
        // with every feature (ScopeLogic.machineSettings keeps the words).
        hint: "The active profile. Everything belongs to it, except the settings that say \u201cThe same in every profile\u201d."

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            ShellText {
                Layout.fillWidth: true
                text: "Desktop mode: " + LayoutService.desktopModeLabel
                muted: true; wrapMode: Text.Wrap
            }
            ShellButton { icon: Icons.arrange; text: "Widgets"; compact: true; onClicked: PanelService.open("settings", { page: "widgets" }) }
            ShellButton { icon: "󰘔"; text: "Bar & notch"; compact: true; onClicked: PanelService.open("settings", { page: "bar" }) }
        }

        // A page of this panel: the forward chevron, after the word, where
        // it reads as going on.
        RowLayout {
            spacing: Metrics.spaceSm
            ShellButton {
                trailingIcon: Icons.forward; text: "Appearance"; compact: true
                onClicked: PanelService.open("settings", { page: "appearance" })
            }
            ShellButton {
                trailingIcon: Icons.forward; text: "Animations"; compact: true
                onClicked: PanelService.open("settings", { page: "theme", section: "Animations" })
            }
        }
        ShellText {
            visible: LayoutService.readOnly
            Layout.fillWidth: true
            text: "Layout is read-only: " + LayoutService.readOnlyReason
            color: Colors.warning
            wrapMode: Text.Wrap
        }
    }
}
