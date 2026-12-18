import Quickshell
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../services/notch/NotchLogic.js" as N
import "../../services/LayoutLogic.js" as L

ShellRoot {
    Component.onCompleted: {
        const at = (h, m) => new Date(2026, 8, 17, h, m || 0)
        const now = at(14, 30)

        // Time text: the clock widget's, 24 or 12 hours as the setting says.
        T.eq(N.timeText(at(9, 5)), "09:05", "time is zero padded")
        T.eq(N.timeText(at(23, 59)), "23:59", "24-hour time")
        T.eq(N.timeText(at(18, 52), false), "18:52", "24 hours when the clock is set to them")
        T.eq([N.timeText(at(18, 52), true), N.timeText(at(9, 5), true), N.timeText(at(0, 30), true)],
             ["6:52 PM", "9:05 AM", "12:30 AM"], "and the 12-hour form the bar's clock writes")

        // Collapsed width: the content, never below the minimum, and the surface is
        // the ceiling.
        T.eq(N.collapsedWidth(40, 160, 400, 14), 160, "minimum width")
        T.eq(N.collapsedWidth(140, 160, 400, 14), 168, "a wide strip grows the notch")
        T.eq(N.collapsedWidth(500, 160, 400, 14), 400, "a strip never outgrows the surface")
        T.eq(N.collapsedWidth(500, 460, 400, 14), 460, "the minimum wins over a smaller maximum")

        // What the strip draws: the stored list, led by the timer chip.
        const strip = (items, timer) => N.stripItems(items, timer).map(i => i.type)
        const one = (type, id) => ({ id: id || type, type: type })
        T.eq(strip([one("clock")], false), ["clock"], "the list as it stands")
        T.eq(strip([one("clock")], true), ["timer", "clock"], "the chip leads while a timer runs")
        T.eq(strip([one("timer"), one("clock")], true), ["timer", "clock"], "never twice")
        T.eq(strip([one("clock"), one("timer")], true), ["clock", "timer"], "the placed one keeps its place")
        T.eq(strip(null, true), ["timer"], "a missing list is still a strip")
        T.eq(N.stripItems([one("clock", "notch-clock-1")], true).map(i => i.id), ["", "notch-clock-1"],
             "the automatic chip carries no id: it is not in the list")
        T.eq(N.stripItems([one("clock", "notch-clock-1")], false)[0].id, "notch-clock-1", "stored ids are kept")

        // The strip around its clock: as wide on the lighter side as on the
        // heavier one, so the time sits in the middle of the screen. The pad
        // the lighter side gets is split, half outside the group (the row's
        // offset, for a left pad) and half between the group and the clock.
        T.eq(N.stripSymmetry(227, 130, 40), { width: 300, offset: 0, leftPad: 0, rightPad: 73 },
             "a heavier left side widens the right")
        T.eq(N.stripSymmetry(200, 20, 40), { width: 320, offset: 60, leftPad: 120, rightPad: 0 },
             "a heavier right side pads the left, and the row shifts by half of it")
        T.eq(N.stripSymmetry(120, 40, 40), { width: 120, offset: 0, leftPad: 0, rightPad: 0 }, "already symmetric: nothing changes")
        T.eq(N.stripSymmetry(40, 0, 40), { width: 40, offset: 0, leftPad: 0, rightPad: 0 }, "a clock alone")
        T.eq(N.stripSymmetry(200, -1, 0), { width: 200, offset: 0, leftPad: 0, rightPad: 0 }, "no clock: the row as measured")
        T.eq(N.stripSymmetry(200, 180, 40), { width: 200, offset: 0, leftPad: 0, rightPad: 0 }, "a clock that is not inside the row yet is ignored")
        // The lighter group in the middle of its half: a group of 60 left of
        // the clock, 200 right of it. The half is 200 wide, the group starts
        // at the offset and ends a pad's half before the clock, whose left
        // edge is the strip's centre less half the clock - the same gap on
        // both sides of the group.
        const centred = N.stripSymmetry(300, 60, 40)
        T.eq(centred, { width: 440, offset: 70, leftPad: 140, rightPad: 0 }, "a left pad is split in two")
        T.eq([centred.offset, (centred.width - 40) / 2 - (centred.offset + 60)], [70, 70],
             "half of it outside the group and half between the group and the clock: the group is centred in its half")
        // And the right-hand counterpart: the row does not shift, the gap
        // the strip puts after the clock is half the right pad.
        T.eq(N.stripSymmetry(300, 200, 40).rightPad / 2, 70, "a right pad's inner half sits between the clock and its group")

        // A pill is a notch that let go of the top edge.
        T.eq(N.pillTop("pill", 10), 10, "a pill sits below the edge")
        T.eq(N.pillTop("notch", 10), 0, "a notch hangs from it")
        T.eq(N.pillTop("pill", -5), 0, "never above it")
        // The notch leaves its margin to the window below it. What the window
        // really starts at is the reserve plus the compositor's own gap, so this
        // lands on the notch's bottom edge plus 6.
        T.eq(N.reserveHeight(32, 6, 12), 26, "a notch reserves its height and margin, less the compositor's gap")
        T.eq(N.reserveHeight(32, 6, 12) + 12 - 32, 6, "a notch leaves six to the window")
        T.eq(N.reserveHeight(32, 12, 6), 38, "a wider margin than the window gap does cost room")
        // The gap is the mode's own (Settings > Appearance, gaps_out), not a
        // fixed 12: the window still starts six below the notch.
        for (const gap of [0, 8])
            T.eq(N.reserveHeight(32, 6, gap) + gap - 32, 6, "a notch leaves six at gap " + gap)
        T.eq(N.reserveHeight(32, 6, 60), 0, "a gap wider than the notch and its margin: nothing reserved")
        T.eq(N.pillRadius(32, 11, 34, false), 16, "a collapsed pill is round at its ends")
        T.eq(N.pillRadius(200, 11, 34, true), 34, "an expanded one takes the panel radius")
        T.eq(N.pillRadius(20, 11, 34, true), 10, "and never more than half its height")

        // Corners and outline
        T.eq(N.fitCorners(100, 30, 8, 12), { ear: 8, radius: 12 }, "corners fit")
        T.eq(N.fitCorners(100, 10, 8, 12), { ear: 5, radius: 5 }, "corners clamped to a low body")
        T.eq(N.fitCorners(10, 100, 8, 40), { ear: 8, radius: 5 }, "radius clamped to a narrow body")
        T.eq(N.geometry(100, 60, 30, 8, 12), { ear: 8, radius: 12, left: 70, right: 130, bottom: 30 },
             "outline with ears and bottom corners")
        T.eq(N.geometry(50, -4, 0, 8, 12), { ear: 0, radius: 0, left: 50, right: 50, bottom: 0 },
             "empty body collapses to a point")
        // The collapsed corners against a slider-sized body: clamped at half the
        // height, not scaled with it.
        T.eq(N.collapsedRadius(14, 34), 14, "Island's corners fit its body as they are")
        T.eq([N.collapsedRadius(14, 48), N.collapsedRadius(14, 28)], [14, 14],
             "a taller or lower body keeps the corners' number while they fit")
        T.eq(N.collapsedRadius(22, 34), 17, "large shell corners round off at half the height")
        T.eq(N.collapsedRadius(32, 28), 14, "the roundest corners on a low body: a pill's ends")
        T.eq([N.collapsedRadius(-3, 34), N.collapsedRadius("x", 34), N.collapsedRadius(14, undefined)], [0, 0, 0],
             "nonsense is square")

        // ---- the strip's stored list --------------------------------------
        // One list: a stored `expanded` list is left out as the file is read.
        const types = notch => L.notchItems(notch, "collapsed").map(item => item.type)
        const fresh = L.defaultNotch()
        T.eq(types(fresh), ["clock"], "the strip starts with the time")
        T.eq(L.notchItems(fresh, "collapsed").map(item => item.id), ["notch-clock-1"], "with its stored id")
        T.eq(L.notchItems(null, "collapsed"), [], "no notch, no items")

        // Reading a file back.
        T.eq(types(L.sanitizeNotch(null)), types(fresh), "no notch at all falls back")
        const kept = L.sanitizeNotch({ collapsed: [{ id: "a", items: [{ type: "date" }] }],
                                       expanded: [{ id: "b", items: [{ type: "media" }] }] })
        T.eq(types(kept), ["date"], "a stored strip is kept")
        T.ok(kept.expanded === undefined, "and the open notch's arranged list is left out")
        const smuggled = L.sanitizeNotch({ collapsed: [{ id: "a", items: [{ type: "clock" }, { type: "date" }] }] })
        T.eq(types(smuggled), ["clock"], "a pill with two items keeps the first")
        T.eq(types(L.sanitizeNotch({ collapsed: [] })), ["clock"],
             "an empty strip comes back with the time - a notch with nothing in it is not a notch")
        // The strip refuses the blocks it cannot draw.
        const strayStrip = L.sanitizeNotch({ collapsed: [{ id: "c", items: [{ type: "clock" }] }, { id: "s", items: [{ type: "events" }] }] })
        T.eq(types(strayStrip), ["clock"], "an events block stored in the strip is left out")
        T.ok(N.STRIP_REFUSES.every(type => !N.stripTakes(type)) && N.stripTakes("battery"),
             "no media, events or status block in the strip; a widget is")
        T.eq(types(L.sanitizeNotch({ collapsed: [{ id: "c", items: [{ type: "media" }] }] })), ["clock"],
             "and a strip of nothing else gets its time back")

        // The whole layout carries it.
        const config = L.sanitize({ configVersion: 5 })
        T.eq(types(config.notch), ["clock"], "a file without a notch gets the default")
        const stored = L.sanitize({ configVersion: 5,
                                    notch: { collapsed: [{ id: "x", items: [{ type: "date" }] }] } })
        T.eq(types(stored.notch), ["date"], "a file with one keeps it")

        // ---- the open notch's pages ----------------------------
        T.eq(N.PAGES, ["start", "media", "weather", "calendar", "timer", "notes", "system"], "seven pages, Start first")
        T.eq(N.shownPages({}), N.PAGES, "every page")
        T.eq(N.shownPages({ media: false, weather: true }), ["start", "weather", "calendar", "timer", "notes", "system"],
             "a page with nothing to show is left out")
        T.eq(N.shownPages(undefined), N.PAGES, "nothing known: every page")
        const list = ["start", "media", "timer"]
        T.eq([N.pageAfter(list, "start", 1), N.pageAfter(list, "timer", 1), N.pageAfter(list, "start", -1),
              N.pageAfter(list, "media", -1), N.pageAfter(list, "weather", 1), N.pageAfter([], "x", 1)],
             ["media", "timer", "start", "start", "start", "start"], "one on, held at both ends, Start for a page that left")
        // A wheel notch is a page; a touchpad gesture is one page however long.
        const wheel = N.pageScroll(N.pageScrollRest(), -15, -120)
        T.eq([wheel.step, N.pageScroll(N.pageScrollRest(), 15, 120).step], [1, -1], "a notch down is the next page, up the one before")
        T.eq(N.pageScroll(wheel, -15, -120).step, 0, "a second notch before the settle is the same movement")
        T.eq(N.pageScroll(N.pageScrollRest(), 0, -120).step, 1, "a wheel with no pixels counts its angle")
        let fine = N.pageScrollRest()
        const fineSteps = []
        for (let i = 0; i < 8; ++i) { fine = N.pageScroll(fine, 0, -15); fineSteps.push(fine.step) }
        T.eq(fineSteps, [0, 0, 0, 0, 0, 0, 1, 0], "a fine wheel's eighths add up to a notch")
        let finger = N.pageScrollRest()
        const fingerSteps = []
        for (let i = 0; i < 10; ++i) { finger = N.pageScroll(finger, -4, -32); fingerSteps.push(finger.step) }
        T.eq(fingerSteps, [0, 0, 1, 0, 0, 0, 0, 0, 0, 0], "fingers turn one page past the threshold, and no more in that movement")
        T.eq(N.pageScroll(finger, -4, -32, true).step, 0, "a new one starts from nothing")
        T.eq(N.pageScroll(N.pageScrollRest(), 2, 16).step, 0, "a brush of the fingers turns nothing")
        T.eq(N.pageScroll(N.pageScroll(N.pageScrollRest(), 8, 64), 8, 64).step, -1, "fingers the other way go back")
        T.eq(N.pageScroll(N.pageScrollRest(), 0, 0).step, 0, "an event without a vertical part does nothing")
        // A mouse wheel's notches (no scroll phase, whole 120s): a page per notch
        // however fast, as in the wallpaper strip.
        T.eq([N.isWheelNotch(-120, true), N.isWheelNotch(-240, true), N.isWheelNotch(-32, true),
              N.isWheelNotch(-120, false), N.isWheelNotch(0, true)], [true, true, false, false, false],
             "whole notches without a phase are a wheel; a touchpad's stream and its phases are not")
        let notches = N.wheelPages(N.pageScrollRest(), -120)
        T.eq(notches.step, 1, "a notch down is the next page")
        notches = N.wheelPages(notches, -120)
        T.eq(notches.step, 1, "and the next notch at once the one after, no settle between")
        T.eq(N.wheelPages(N.pageScrollRest(), -360).step, 3, "three notches in one event are three pages")
        T.eq(N.wheelPages(N.pageScrollRest(), 120).step, -1, "up goes back")
        // Start's line under the day: a meeting to join, else the next timed event.
        const holiday = { title: "Holiday", allDay: true }, talk = { title: "Talk", allDay: false }, call = { title: "Call" }
        T.eq([N.dayEvent([holiday, talk], null), N.dayEvent([holiday, talk], call), N.dayEvent([holiday], null), N.dayEvent(undefined, null)],
             [{ event: talk, join: false }, { event: call, join: true }, null, null], "the meeting first, all-day events never")
        // A layout's per-item mode and style are dropped as it is read (the Settings
        // rows are the one source); other options stay.
        const healed = L.sanitizeBarItem({ type: "workspace", options: { style: "bars", mode: "fixed", plain: true } })
        T.eq(healed.options, { plain: true }, "a stored workspace style/mode is dropped, plain kept")
        T.eq(L.sanitizeBarItem({ type: "clock", options: { style: "x" } }).options, { style: "x" }, "other widgets keep their options")

        // ---- what the strip draws ------------------------------------------
        // A widget with nothing to say is left out, as the band leaves it out, and a
        // placed timer item only while one runs.
        const shows = (type, hasData, timer) => N.stripShows(type, hasData, timer)
        T.eq([shows("privacy", false, false), shows("nowPlaying", false, false)], [false, false],
             "\"Microphone active\" while nothing listens, a pause glyph without a player: gone")
        T.eq([shows("battery", true, false), shows("workspace", undefined, false)], [true, true],
             "a widget with something to show, or one that never says, is drawn")
        T.eq([shows("clock", true, false), shows("clock", true, true)], [true, true], "the time always")
        T.eq([shows("timer", true, false), shows("timer", true, true)], [false, true],
             "a timer item only while it runs")
        T.ok(N.STRIP_REFUSES.every(type => WidgetRegistry.source(type) === ""),
             "the blocks the strip refuses have no widget file to draw")
        T.ok(WidgetRegistry.type("workspace").icon !== Icons.controlCenter,
             "the workspaces have a glyph of their own, not the control center's squares")

        // A collapse lets go of the screen it names, or of all; and every screen has a notch.
        NotchService.expand("A")
        NotchService.expand("B")
        NotchService.collapse("A")
        T.eq(NotchService.forcedScreens, ["B"], "collapse(A): A goes, B stays")
        NotchService.collapse("C")
        T.eq(NotchService.forcedScreens, ["B"], "collapse(C), not open: nothing changes")
        NotchService.collapse()
        T.eq(NotchService.forcedScreens, [], "collapse(): every screen")
        // The timer chip opens its screen's notch on the Timer page, once:
        // the next open of that screen starts on Start again.
        NotchService.expand("A", "timer")
        T.eq(NotchService.forcedScreens, ["A"], "expand(A, timer) opens A")
        T.eq(NotchService.takeOpenPage("A"), "timer", "and asks for the Timer page")
        T.eq(NotchService.takeOpenPage("A"), "", "taken once")
        NotchService.collapse()
        NotchService.expand("A", "timer")
        NotchService.collapse()
        NotchService.expand("A")
        T.eq(NotchService.takeOpenPage("A"), "", "a plain open after it asks for no page")
        NotchService.collapse()
        const names = Quickshell.screens.map(screen => screen.name)
        T.ok(names.every(name => NotchService.onScreen(name)) && !NotchService.onScreen("NO-SUCH-OUTPUT"),
             "onScreen knows them, and nothing else")

        // ---- where it stands (the movable notch) ----------------
        // Monitors here are invented: no real model or serial.
        const desk = { name: "DP-3", description: "Sample Vendor Wide 27" }
        const laptop = { name: "eDP-1", description: "Sample Panel 14" }
        const both = [desk, laptop]
        T.eq(N.parsePlaces(""), {}, "nothing stored: every notch at home")
        T.eq(N.parsePlaces("{broken"), {}, "an unreadable value is no place")
        T.eq(N.parsePlaces('[1,2]'), {}, "a list is no place")
        T.eq(N.parsePlaces('{"DP-3":{"edge":"bottom","offset":7}}'),
             { "DP-3": { description: "", edge: "top", offset: 1 } }, "an unknown edge is the top, the offset clamped")
        T.eq(N.placeFor({}, desk, both), N.HOME, "a monitor without an entry is at home")
        const text = N.withPlace({}, desk, { edge: "top", offset: 0.25 }, both)
        T.eq(JSON.parse(text), { "DP-3": { description: "Sample Vendor Wide 27", edge: "top", offset: 0.25 } },
             "a place is kept by connector with the description")
        const placed = N.parsePlaces(text)
        T.eq(N.placeFor(placed, desk, both), { edge: "top", offset: 0.25 }, "and found again")
        T.eq(N.placeFor(placed, laptop, both), N.HOME, "the other monitor stays at home")
        T.eq(N.placeFor(placed, { name: "DP-5", description: "Sample Vendor Wide 27" }, [{ name: "DP-5", description: "Sample Vendor Wide 27" }]),
             { edge: "top", offset: 0.25 }, "the same monitor on another connector, by its description")
        T.eq(N.placeFor(placed, { name: "DP-3", description: "Another Screen" }, [{ name: "DP-3", description: "Another Screen" }]),
             N.HOME, "another monitor on that connector is not it")
        T.eq(N.withPlace(placed, desk, N.HOME, both), "", "dragged back home: nothing stored at all")
        T.eq(JSON.parse(N.withPlace(placed, laptop, { edge: "top", offset: 0.123456 }, both))["eDP-1"].offset, 0.1235,
             "the offset rounded to four places")
        T.ok(Object.keys(JSON.parse(N.withPlace(placed, { name: "DP-5", description: "Sample Vendor Wide 27" }, { edge: "top", offset: 0.7 },
             [{ name: "DP-5", description: "Sample Vendor Wide 27" }]))).join() === "DP-5", "a moved connector replaces its old entry")
        T.eq([N.isHome(N.HOME), N.isHome({ edge: "top", offset: 0.5000001 }), N.isHome({ edge: "top", offset: 0.6 })],
             [true, true, false], "home is the top centre")
        T.eq(N.snapHome({ edge: "top", offset: 0.51 }, 2000, 32), N.HOME, "20 px off the centre snaps home")
        T.eq(N.snapHome({ edge: "top", offset: 0.52 }, 2000, 32), { edge: "top", offset: 0.52 }, "40 px off does not")
        // The drag follows Hyprland's cursorpos, in the screen's own pixels.
        T.eq(N.cursorPoint('\n{\n    "x": 5280,\n    "y": 12\n', 4000, 0), { x: 1280, y: 12 },
             "the pointer on the dragged screen, read up to the closing brace")
        T.eq(N.cursorPoint('{"x": -20, "y": 700}', -1920, 0), { x: 1900, y: 700 }, "a screen left of the origin")
        T.eq(N.cursorPoint('{"x": 12.5, "y": 3}', 0, 0), { x: 12.5, y: 3 }, "fractions are kept")
        T.eq([N.cursorPoint("", 0, 0), N.cursorPoint("unknown request", 0, 0), N.cursorPoint(undefined, 0, 0),
              N.cursorPoint("5280, 12", 0, 0)], [null, null, null, null], "no point from anything else")
        T.eq(N.dropPlace(1000, 10, 2000, 1200, 32), N.HOME, "a drop at the top middle is home")
        T.eq(N.dropPlace(-50, 10, 2000, 1200, 32), { edge: "left", offset: 10 / 1200 }, "past the left edge, at the top: the left side")
        T.eq(N.dropPlace(1500, 30, 2000, 1200, 32), { edge: "top", offset: 0.75 }, "anywhere along the top")
        T.eq(N.placedShape(N.HOME), "notch", "home: attached")
        T.eq(N.placedShape({ edge: "top", offset: 0.2 }), "pill", "off home a pill")
        T.eq(N.bodyCentre(1000, 200, 6, 2000), 1000, "a body in the middle stays")
        T.eq(N.bodyCentre(20, 200, 6, 2000), 106, "a body at the left edge keeps the margin")
        T.eq(N.bodyCentre(1990, 200, 6, 2000), 1894, "and at the right edge")
        T.eq(N.bodyCentre(30, 3000, 6, 2000), 1000, "wider than the screen: centred")
        T.eq(N.surfaceStart(1000, 800, 2000), 600, "the surface centred on the notch")
        T.eq([N.surfaceStart(100, 800, 2000), N.surfaceStart(1950, 800, 2000)], [0, 1200], "and kept inside the screen")
        T.eq(N.surfaceStart(1000, 800, 0), 0, "no screen width yet: at the edge")
        // On a side (stage 2): dropped near one, at the pointer's height.
        T.eq(N.parsePlaces('{"DP-3":{"edge":"left","offset":0.3}}')["DP-3"].edge, "left", "a side is a place")
        T.eq(N.dropPlace(900, 600, 2000, 1200, 32), { edge: "left", offset: 0.5 },
             "the middle of the screen, a little left: the left side (the user)")
        T.eq(N.dropPlace(1100, 600, 2000, 1200, 32), { edge: "right", offset: 0.5 }, "a little right: the right side")
        T.eq(N.dropPlace(1950, 300, 2000, 1200, 32), { edge: "right", offset: 0.25 }, "at the right side: there")
        T.eq(N.dropPlace(1000, 200, 2000, 1200, 32), N.HOME, "high up in the middle: home")
        T.eq(N.dropPlace(300, 1150, 2000, 1200, 32), { edge: "left", offset: 1150 / 1200 }, "down in a corner: that side, never the bottom")
        T.eq(N.placedShape({ edge: "left", offset: 0.4 }), "edge", "on a side: the tab")
        T.eq([N.sideEdge("left"), N.sideEdge("right"), N.sideEdge("top")], [true, true, false], "the sides")
        T.eq(N.sideTab(32), { depth: 19, length: 48 }, "the tab: as deep as the notch is tall, two and a half times that long")
        T.eq(N.sideTab(46).depth > N.sideTab(28).depth, true, "and grows with the size step")

        // ---- grown into a bar (SUPER+R) --------------------------
        T.eq([N.parseBars(""), N.parseBars("{broken"), N.parseBars("[1]")], [{}, {}, {}], "nothing stored or unreadable: no band anywhere")
        T.eq(N.barFor({}, desk, both), false, "a monitor without an entry shows the notch alone")
        const barText = N.withBar({}, desk, true, both)
        T.eq(JSON.parse(barText), { "DP-3": { description: "Sample Vendor Wide 27" } }, "open: kept by connector with the description")
        const barred = N.parseBars(barText)
        T.eq([N.barFor(barred, desk, both), N.barFor(barred, laptop, both)], [true, false], "found again, the other monitor not")
        T.eq(N.barFor(barred, { name: "DP-5", description: "Sample Vendor Wide 27" }, [{ name: "DP-5", description: "Sample Vendor Wide 27" }]),
             true, "the same monitor on another connector")
        T.eq(N.withBar(barred, desk, false, both), "", "closed again: nothing stored at all")
        T.eq(Object.keys(JSON.parse(N.withBar(barred, laptop, true, both))).sort(), ["DP-3", "eDP-1"], "two monitors, two entries")
        T.eq(N.barTypes("left", []), ["workspace", "nowPlaying"], "left: the workspaces and the player")
        T.eq(N.barTypes("right", ["clock", "network", "battery"]),
             ["tray", "vpn", "bluetooth", "volume", "notificationIndicator"], "right: the status the strip does not show already, Windows' order")
        T.eq([N.barDisplay("network"), N.barDisplay("battery"), N.barDisplay("nowPlaying")], ["icon", "small", "full"],
             "glyphs, the battery's figure, the player's title")
        T.eq(NotchService.barShownOn("NO-SUCH-OUTPUT"), false, "no band on a screen that is not there")
        T.eq(NotchService.shownPlace("NO-SUCH-OUTPUT"), N.HOME, "and its place is the stored one")

        // Two desks with a monitor each on the same connector: one desk's band or place
        // never erases the other's. matchKey finds the one moved aside by its description.
        const home4k = { name: "DP-1", description: "Sample Home 4K" }
        const uni = { name: "DP-1", description: "Sample Desk 24" }
        const homePlaces = N.parsePlaces(N.withPlace({}, home4k, { edge: "left", offset: 0.3 }, [home4k]))
        const bothPlaces = N.parsePlaces(N.withPlace(homePlaces, uni, { edge: "top", offset: 0.2 }, [uni]))
        T.eq(N.placeFor(bothPlaces, uni, [uni]), { edge: "top", offset: 0.2 }, "the other desk's place under the connector")
        T.eq(N.placeFor(bothPlaces, home4k, [home4k]), { edge: "left", offset: 0.3 }, "the first desk's place is kept beside it")
        T.eq(Object.keys(bothPlaces).sort(), ["DP-1", "DP-1@Sample Home 4K"], "moved aside as name@description")
        const backHome = N.parsePlaces(N.withPlace(bothPlaces, home4k, { edge: "right", offset: 0.6 }, [home4k]))
        T.eq([N.placeFor(backHome, home4k, [home4k]), N.placeFor(backHome, uni, [uni])],
             [{ edge: "right", offset: 0.6 }, { edge: "top", offset: 0.2 }], "and back home both are there, each moved again by its own")
        T.eq(N.placeFor(N.parsePlaces(N.withPlace(bothPlaces, uni, N.HOME, [uni])), home4k, [home4k]),
             { edge: "left", offset: 0.3 }, "the other desk's notch dragged home keeps the first desk's place")
        const homeBars = N.parseBars(N.withBar({}, home4k, true, [home4k]))
        const uniBars = N.parseBars(N.withBar(homeBars, uni, true, [uni]))
        T.eq([N.barFor(uniBars, home4k, [home4k]), N.barFor(uniBars, uni, [uni])], [true, true], "a band at each desk")
        T.eq(N.barFor(N.parseBars(N.withBar(uniBars, uni, false, [uni])), home4k, [home4k]), true,
             "closed at the other desk, the first desk's band stays")
        T.eq(N.barFor(N.parseBars(N.withBar(homeBars, uni, false, [uni])), home4k, [home4k]), true,
             "and closing one that was never open there erases nothing")

        // ---- the drag's files, shared with hyprland.lua ----------
        // The rects line must match the Lua pattern `^(%S+) (%-?%d+) (%-?%d+) (%d+) (%d+)$`
        // (N.RECT_LINE is it as a JavaScript expression): whole numbers, width and height never negative.
        const line = N.rectLine("DP-3", { x: -1920, y: 0 }, { x: 400.4, y: 0, width: 200.6, height: 32 }, 6)
        T.eq(line, "DP-3 -1526 -6 213 44", "the shape in the layout, widened by the reach on every side, rounded")
        T.ok(N.RECT_LINE.test(line), "and as hyprland.lua reads it")
        T.ok(N.RECT_LINE.test(N.rectLine("eDP-1", { x: 0, y: 0 }, { x: 0, y: 0, width: -5, height: 0 }, 6)),
             "a shape without a size still reads as one")
        T.eq([N.rectLine("eDP-1", { x: 0, y: 0 }, null, 6), N.rectLine("", { x: 0, y: 0 }, { x: 0, y: 0, width: 1, height: 1 }, 6)],
             ["", ""], "no shape or no name: no line")
        const screens = [{ name: "DP-3", x: -1920, y: 0 }, { name: "eDP-1", x: 0, y: 0 }]
        T.eq(N.dragSignal("start DP-3 -1500 12 4\n", screens), { kind: "start", screen: "DP-3", x: 420, y: 12 },
             "a press: the point on that screen")
        T.eq(N.dragSignal("end 5", screens), { kind: "end" }, "the release")
        T.eq([N.dragSignal("idle\n", screens), N.dragSignal("start HDMI-A-1 10 10 2", screens), N.dragSignal("start DP-3 x 1 2", screens),
              N.dragSignal("start DP-3", screens), N.dragSignal("", screens), N.dragSignal(undefined, screens)],
             [null, null, null, null, null, null], "nothing from the shell's own idle, a screen not there or a broken line")

        // ---- the calendar page's cards ---------------------------
        // Late in the day the cards show what is still to come: what is over goes to the figure first.
        const clockAt = (h, m) => new Date(2026, 11, 18, h, m)
        const ev = (h, end, allDay) => ({ title: "e" + h, start: clockAt(h, 0), end: clockAt(end, 0), allDay: allDay === true })
        const day = [ev(9, 10), ev(11, 12), ev(13, 14), ev(15, 16)]
        T.eq(N.pageEvents(day, clockAt(15, 0), 3).map(e => e.title), ["e13", "e15"], "at 15:00: the last of the past and the next")
        T.eq(N.pageEvents(day, clockAt(8, 0), 3).map(e => e.title), ["e9", "e11"], "in the morning: the first two")
        T.eq(N.pageEvents(day.slice(0, 3), clockAt(15, 0), 3).map(e => e.title), ["e9", "e11", "e13"], "all of them fit: all, the past ones too")
        T.eq(N.pageEvents([ev(0, 23, true)].concat(day), clockAt(16, 30), 3).map(e => e.title), ["e0", "e15"],
             "an all-day event is never over")
        T.eq([N.pageEvents([], clockAt(9, 0), 3), N.pageEvents(null, clockAt(9, 0), 3)], [[], []], "no events, no cards")

        // ---- the band and the drag in the service ----------------
        // The offscreen screen of this run has no name, which the service refuses, so an
        // invented output stands in: its band is held (as while it shrinks back), which
        // needs no screen. A band holds the notch at home and keeps the drag from picking
        // it up.
        const here = "NOTCHTEST-1"
        NotchService.commitPlace(here, { edge: "top", offset: 0.2 })
        T.eq(NotchService.shownPlace(here), { edge: "top", offset: 0.2 }, "a stored place is where the notch shows")
        NotchService.holdBar(here, true)
        T.eq([NotchService.barShownOn(here), NotchService.shownPlace(here), NotchService.storedPlace(here)],
             [true, N.HOME, { edge: "top", offset: 0.2 }], "a band out: the notch at home for it, the stored place left alone")
        T.eq([NotchService.pickUp(here, 10, 10), NotchService.dragArmed], [false, false], "a notch with its band out is not picked up")
        NotchService.holdBar(here, false)
        T.eq([NotchService.barShownOn(here), NotchService.shownPlace(here)], [false, { edge: "top", offset: 0.2 }],
             "let go: back where it was put")
        T.eq(NotchService.pickUp(here, 10, 10), true, "picked up")
        T.eq([NotchService.dragArmed, NotchService.dragHeld, NotchService.dragScreen], [true, true, here], "the drag is armed on its screen")
        T.eq(NotchService.pickUp(here, 20, 20), false, "never twice")
        NotchService.letGo()
        T.eq([NotchService.dragArmed, NotchService.dragHeld], [true, false], "let go: dropped, still armed until the copy hands back")
        NotchService.endDrag()
        T.eq([NotchService.dragArmed, NotchService.dragHeld, NotchService.dragScreen], [false, false, ""], "ended")
        T.eq(NotchService.setBar("NO-SUCH-OUTPUT", true), false, "no band for a screen that is not there")
        NotchService.commitPlace(here, N.HOME)
        T.eq([NotchService.shownPlace(here), NotchService.placesText], [N.HOME, ""], "put back home: nothing stored")

        T.finish("NotchTest")
    }
}
