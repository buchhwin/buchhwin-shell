import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    spacing: Metrics.settingsGroupGap

    SettingsSection {
        Layout.fillWidth: true
        title: "Weather"
        hint: "Open-Meteo gets the location rounded to 1 km; Detect asks ipinfo.io once."
        actions: ShellButton {
            icon: Icons.location
            text: LocationService.detecting ? "Detecting …" : "Detect"
            compact: true
            variant: "ghost"
            enabledState: !LocationService.detecting
            onClicked: LocationService.detectByIp()
        }

        ListRow {
            focusOnTab: false
            interactive: false
            Layout.fillWidth: true
            Layout.leftMargin: -Metrics.settingsCardPadX
            Layout.rightMargin: -Metrics.settingsCardPadX
            icon: Icons.location
            active: WeatherService.hasLocation
            title: WeatherService.hasLocation ? WeatherService.locationName : "No location set"
            subtitle: !WeatherService.hasLocation ? (LocationService.detecting ? "Detecting …" : "Search for your city below")
                : WeatherService.status === "ok" ? "Updated " + WeatherService.updatedText
                : WeatherService.status === "stale" ? "Offline · updated " + WeatherService.updatedText
                : WeatherService.status === "error" ? "Weather service not reachable"
                : WeatherService.status === "disabled" ? "Weather is turned off" : "Loading …"
            ShellButton {
                visible: WeatherService.hasLocation
                icon: Icons.remove
                variant: "ghost"
                compact: true
                toolTip: "Clear"
                onClicked: WeatherService.clearLocation()
            }
        }

        ShellTextField {
            id: searchField
            // A search, not a value: left text does not hold the page (SettingsPanel.pendingEdits).
            property bool scratch: true
            Layout.fillWidth: true
            icon: Icons.search
            placeholder: "Search city …"
            busy: LocationService.busy
            onTextChanged: LocationService.search(text)
            // Waits for the search of what the field says now.
            onAccepted: LocationService.acceptFirst()
        }
        Connections {
            target: LocationService
            function onPlaceChosen() { searchField.text = "" }
        }

        ShellText {
            visible: LocationService.error.length > 0 && searchField.text.trim().length >= 2 && !LocationService.busy
            text: LocationService.error
            role: "small"
            color: Colors.warning
        }

        ShellText {
            Layout.fillWidth: true
            visible: LocationService.detectError.length > 0 && !LocationService.detecting
            text: LocationService.detectError
            role: "small"
            color: Colors.warning
            wrapMode: Text.Wrap
        }

        Repeater {
            model: searchField.text.trim().length >= 2 ? LocationService.results : []
            ListRow {
                // On the card: a hover that shows on it.
                level: 1
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: -Metrics.settingsCardPadX
                Layout.rightMargin: -Metrics.settingsCardPadX
                icon: Icons.location
                title: modelData.name
                subtitle: modelData.region
                chevron: true
                // Clearing the search removes this delegate, so keep the place first.
                onClicked: {
                    const place = modelData
                    searchField.text = ""
                    LocationService.select(place)
                }
            }
        }
    }

    SettingsSection {
        Layout.fillWidth: true
        title: "Weather display"
        actions: ShellButton {
            icon: Icons.refresh
            text: "Refresh"
            compact: true
            variant: "ghost"
            enabledState: WeatherService.hasLocation && WeatherService.enabled
            onClicked: WeatherService.refresh()
        }

        SettingToggle {
            path: "weather.enabled"
            label: "Show weather"
        }
        SettingRow {
            label: "Unit"
            SegmentedControl {
                current: SettingsService.value("weather.unit")
                options: [{ value: "celsius", label: "°C" }, { value: "fahrenheit", label: "°F" }]
                onSelected: value => SettingsService.set("weather.unit", value)
            }
        }
    }
}
