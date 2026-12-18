import Quickshell
import QtQuick
import qs.theme
import qs.services
import qs.shell.dashboard
import "Harness.js" as T

// The dashboard's weather card on an invented forecast kept from yesterday (offline): how
// many of the seven days fit a cell three, four and five rows tall, the days that are over
// left out and today named as today, and the sign that the forecast is old. Nothing is
// fetched: nothing tracks the weather here.
ShellRoot {
    id: root
    property int waits: 0
    property int step: 0
    property var cards: []

    function at(days, hours) {
        const now = new Date()
        return new Date(now.getFullYear(), now.getMonth(), now.getDate() + days, hours || 0)
    }
    function forecast() {
        const days = []
        for (let i = -1; i < 6; ++i)
            days.push({ date: at(i), max: 8 + i, min: 2 + i, precipitation: 10 * (i + 1), uv: 1, sunrise: null,
                        sunset: null, code: 3, label: "Overcast", icon: "󰖐" })
        const hours = []
        for (let i = 0; i < 48; ++i)
            hours.push({ time: at(-1, i), at: at(-1, i).getTime(), temperature: 5, precipitation: 20, code: 3,
                         label: "Overcast", icon: "󰖐" })
        return { current: { temperature: 5, feelsLike: 3, humidity: 80, wind: 10, code: 3, isDay: true,
                            label: "Overcast", icon: "󰖐", precipitation: 20, uv: 1, max: 7, min: 1 },
                 hourly: hours, daily: days, utcOffset: null }
    }

    Component {
        id: cardComponent
        WeatherCard {
            width: 320
            fillsCell: true
            showLocation: false
        }
    }
    FloatingWindow {
        visible: true
        implicitWidth: 1100
        implicitHeight: 500
        Item { id: holder; anchors.fill: parent }
    }

    function findDaily(item) {
        if (item.dayLabel !== undefined && item.days !== undefined) return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findDaily(item.children[i])
            if (found) return found
        }
        return null
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            if (!SettingsService.loaded && root.waits < 100) return
            root.next()
        }
    }

    function next() {
        switch (root.step++) {
        case 0:
            SettingsService.setAll({ "weather.enabled": true, "weather.lat": 12.34, "weather.lon": 56.78, // private-data: invented
                                     "weather.locationName": "Sample Town" })
            break
        case 1:
            WeatherService.model = root.forecast()
            WeatherService.cacheKey = WeatherService.locationKey
            WeatherService.updated = root.at(-1, 14)
            WeatherService.failed = true
            T.eq(WeatherService.status, "stale", "a forecast from yesterday, offline")
            for (const rows of [3, 4, 5]) {
                const card = cardComponent.createObject(holder, { x: (rows - 3) * 340, rows: rows,
                    cellHeight: rows * Metrics.dashboardGridUnit + (rows - 1) * Metrics.cardGridGap })
                card.height = card.cellHeight
                root.cards.push(card)
            }
            break
        case 2: {
            const fit = root.cards.map(card => card.dailyRows)
            T.ok(fit[0] >= 0 && fit[0] <= fit[1] && fit[1] <= fit[2], "a taller cell fits as many days or more: " + fit)
            T.ok(fit[2] > 0, "five rows fit some of the days: " + fit[2])
            T.ok(root.cards.every(card => card.dailyRows < 0 || card.dailyRows <= 6), "never more than there are")
            const daily = root.findDaily(root.cards[2])
            T.eq(daily.days.length, 6, "yesterday is left out")
            T.eq(daily.dayLabel(daily.days[0]), "Today", "and the first day shown is today, named so")
            T.ok(daily.dayLabel(daily.days[1]) !== "Today", "the next one by its weekday")
            T.ok(root.cards[0].stale, "the old forecast is marked at the smallest size too")
            T.ok(root.cards[0].updatedText.length > WeatherService.updatedText.length,
                 "and its update says the day it was: " + root.cards[0].updatedText)
            WeatherService.updated = new Date()
            T.eq(root.cards[0].updatedText, WeatherService.updatedText, "today's update says only its time")
            for (const card of root.cards) card.destroy()
            WeatherService.model = null
            T.finish("WeatherCardTest")
            break
        }
        }
    }
}
