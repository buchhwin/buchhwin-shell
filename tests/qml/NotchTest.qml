import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../services/notch/NotchLogic.js" as N
import "../../services/LayoutLogic.js" as L
import "../../services/dock/RevealLogic.js" as R

ShellRoot {
    FileView { id: taskbarFile; path: Qt.resolvedUrl("../../config/dock-presets/taskbar.json").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const at = (h, m) => new Date(2026, 8, 17, h, m || 0)
        const now = at(14, 30)

        // Time text: the clock widget's, 24 or 12 hours as the setting says.
        T.eq(N.timeText(at(9, 5)), "09:05", "time is zero padded")
        T.eq(N.timeText(at(23, 59)), "23:59", "24-hour time")
        T.eq(N.timeText(at(18, 52), false), "18:52", "24 hours when the clock is set to them")
        T.eq([N.timeText(at(18, 52), true), N.timeText(at(9, 5), true), N.timeText(at(0, 30), true)],
             ["6:52 PM", "9:05 AM", "12:30 AM"], "and the 12-hour form the bar's clock writes")

        // Next event
        const events = [
            { title: "Holiday", start: at(0), end: new Date(2026, 8, 18), allDay: true },
            { title: "Done", start: at(9), end: at(10), allDay: false },
            { title: "Later", start: at(17), end: at(18), allDay: false },
            { title: "Soon", start: at(14, 45), end: at(15, 15), allDay: false }
        ]
        T.eq(N.nextEvent(events, now).title, "Soon", "earliest upcoming timed event")
        T.eq(N.nextEvent(events.concat([{ title: "Running", start: at(14), end: at(15), allDay: false }]), now).title, "Running", "running event first")
        T.eq(N.nextEvent([events[0], events[1]], now).title, "Holiday", "all-day event when nothing timed is left")
        T.eq(N.nextEvent([events[1]], now), null, "only finished events")
        T.eq(N.nextEvent([], now), null, "no events")
        T.eq(N.nextEvent(null, now), null, "missing events")
        T.eq(N.nextEvent([{ title: "Reminder", start: at(16), end: at(16), allDay: false }], now).title, "Reminder", "zero-length future event")

        // Event time line
        T.eq(N.eventWhen(events[0], now), "All day", "all day")
        T.eq(N.eventWhen({ start: at(14), end: at(15), allDay: false }, now), "Now · until 15:00", "running")
        T.eq(N.eventWhen(events[3], now), "In 15 min", "starting within an hour")
        T.eq(N.eventWhen({ start: new Date(now.getTime() + 20000), end: at(15), allDay: false }, now), "In 1 min", "starting in seconds")
        T.eq(N.eventWhen(events[2], now), "17:00 – 18:00", "later today")
        T.eq(N.eventWhen({ start: at(18), end: at(18), allDay: false }, now), "18:00", "point in time")
        T.eq(N.eventWhen(null, now), "", "no event")
        T.eq(N.eventWhen({ start: at(14), end: at(15), allDay: false }, now, true), "Now · until 3:00 PM",
             "running, on a 12-hour clock")
        T.eq(N.eventWhen(events[2], now, true), "5:00 PM – 6:00 PM", "later today, on a 12-hour clock")
        T.eq(N.eventWhen({ start: at(18), end: at(18), allDay: false }, now, true), "6:00 PM", "a point in time too")
        T.eq(N.eventWhen(events[3], now, true), "In 15 min", "a countdown has no clock to follow")

        // Collapsed width: the content, never below the minimum, and the
        // surface is the ceiling. (A width dragged in the layout editor was a
        // floor too, until round 26.)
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
        // Both shapes leave the same margin to the window below them. What the
        // window really starts at is the reserve plus the compositor's own gap,
        // so both of these land on the shape's bottom edge plus 6.
        T.eq(N.reserveHeight("notch", 32, 6, 12), 26, "a notch reserves its height and margin, less the compositor's gap")
        T.eq(N.reserveHeight("pill", 32, 6, 12), 32, "a pill reserves the margin above it as well")
        T.eq(N.reserveHeight("notch", 32, 6, 12) + 12 - 32, 6, "a notch leaves six to the window")
        T.eq(N.reserveHeight("pill", 32, 6, 12) + 12 - (6 + 32), 6, "and so does a pill")
        T.eq(N.reserveHeight("pill", 32, 12, 12), 44, "a wider margin than the window gap does cost room")
        T.eq(N.reserveHeight("pill", 32, 2, 40), 0,
             "a gap wider than the shape clears it on its own, so nothing is reserved")
        // The gap is the mode's own (Settings > Appearance, gaps_out), not a
        // fixed 12: the window still starts six below the shape.
        for (const gap of [0, 8]) {
            T.eq(N.reserveHeight("notch", 32, 6, gap) + gap - 32, 6, "a notch leaves six at gap " + gap)
            T.eq(N.reserveHeight("pill", 32, 6, gap) + gap - (6 + 32), 6, "and a pill at gap " + gap)
        }
        T.eq(N.reserveHeight("notch", 32, 6, 60), 0, "a gap wider than the notch and its margin: nothing reserved")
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
        // The collapsed corners against a body that is a slider now: clamped
        // at half the height, not scaled with it.
        T.eq(N.collapsedRadius(14, 34), 14, "Island's corners fit its body as they are")
        T.eq([N.collapsedRadius(14, 48), N.collapsedRadius(14, 28)], [14, 14],
             "a taller or lower body keeps the corners' number while they fit")
        T.eq(N.collapsedRadius(22, 34), 17, "large shell corners round off at half the height")
        T.eq(N.collapsedRadius(N.BODY_RADIUS.max, N.SIZES.small), N.SIZES.small / 2,
             "the roundest corners on the lowest body: a pill's ends")
        T.eq([N.collapsedRadius(-3, 34), N.collapsedRadius("x", 34), N.collapsedRadius(14, undefined)], [0, 0, 0],
             "nonsense is square")

        // ---- the strip's stored list --------------------------------------
        // One list since round 26: the open notch is no longer arranged, and
        // a stored `expanded` list is left out as the file is read.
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
        const config = L.sanitize({ configVersion: 5, profiles: {} })
        T.eq(types(config.notch), ["clock"], "a file without a notch gets the default")
        const stored = L.sanitize({ configVersion: 5, profiles: {},
                                    notch: { collapsed: [{ id: "x", items: [{ type: "date" }] }] } })
        T.eq(types(stored.notch), ["date"], "a file with one keeps it")

        // How the notch opens.
        T.eq([N.hoverMode("click"), N.hoverMode("off"), N.hoverMode("sideways"), N.hoverMode(undefined)],
             ["click", "off", "hover", "hover"], "hover mode validated")
        T.eq([N.hoverOpens("hover"), N.hoverOpens("click"), N.hoverOpens("off")], [true, false, false], "only hover opens on hover")
        // ---- the open notch's pages (round 26) ----------------------------
        T.eq(N.PAGES, ["start", "media", "weather", "calendar", "timer", "notes", "system"], "seven pages, Start first")
        T.eq([N.hiddenPages(""), N.hiddenPages(undefined), N.hiddenPages(" system ,start,evil,media")],
             [[], [], ["media", "system"]], "the pages switched off: known names, never Start, in their order")
        T.eq([N.withPage("", "weather", false), N.withPage("system", "media", false), N.withPage("media,system", "media", true)],
             ["weather", "media,system", "system"], "a page switched off and on again")
        T.eq([N.withPage("media", "start", false), N.withPage("media", "evil", false), N.withPage("media", "media", false)],
             ["media", "media", "media"], "Start and an unknown page change nothing, nor does switching off twice")
        T.eq(N.shownPages("", {}), N.PAGES, "all on by default")
        T.eq(N.shownPages("timer", { media: false, weather: true }), ["start", "weather", "calendar", "notes", "system"],
             "a page switched off or with nothing to show is left out")
        T.eq(N.shownPages("media,weather,calendar,timer,notes,system", { media: true }), ["start"], "Start stays")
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
        // A mouse wheel's notches (no scroll phase, whole 120s): a page a
        // notch however fast, as the wallpaper strip (the user, 16.12.).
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
        T.eq([N.buttonAction("clipboard"), N.buttonAction("playPause"), N.buttonAction("evil"), N.buttonAction(undefined)],
             ["clipboard", "playPause", "none", "none"], "the middle and right buttons do nothing unless set")
        // ---- hidden until the pointer reaches the edge ----------------------
        T.eq([N.visibility("autohide"), N.visibility("always"), N.visibility("hidden"), N.visibility(undefined)],
             ["autohide", "always", "always", "always"], "always on the screen unless the setting says autohide")
        // The dock's rule, as the notch asks it: "hidden" is the edge alone;
        // what must keep the notch comes in as menuOpen.
        const notch = (state) => R.wantRevealed(Object.assign({ enabled: true, fullscreen: false, mode: "hidden" }, state))
        T.eq([notch({}), notch({ pointer: true }), notch({ menuOpen: true }), notch({ pointer: true, fullscreen: true })],
             [false, true, true, false], "hidden until the pointer holds it or something keeps it, never under fullscreen")
        T.eq([notch({ mode: "always" }), R.maskKind({ active: true, revealed: false }), R.maskKind({ active: true, revealed: true }),
              R.maskKind({ active: false })], [true, "strip", "body", "none"], "always shows; input is the strip while hidden")
        // The hover waits for a display: a notification widened the notch
        // under a resting pointer, the overview opened and the notification
        // jumped out into a popup over it.
        T.eq(N.hoverMayOpen(true, false, false), true, "the pointer stayed: the overview opens")
        T.eq(N.hoverMayOpen(true, false, true), false, "not while the notch shows a notification or a level")
        T.eq([N.hoverMayOpen(false, false, false), N.hoverMayOpen(true, true, false)],
             [false, false], "nor once the pointer left, or with a panel up")
        T.eq([N.clickResult("hover"), N.clickResult("click"), N.clickResult("off"), N.clickResult("evil")],
             ["expand", "expand", "dashboard", "expand"], "a click opens the overview; the dashboard only where the overview never opens")
        T.eq([N.delay(120, N.OPEN_DELAY), N.delay(-5, N.OPEN_DELAY), N.delay(99999, N.CLOSE_DELAY), N.delay("x", N.CLOSE_DELAY)],
             [120, 0, 2000, 400], "delays clamped, nonsense falls back")

        // Status glyphs in the accent: nowhere, the open notch's pages, or the strip too.
        T.eq(N.ACCENT_GLYPHS, ["off", "overview", "all"], "the three accent-glyph settings")
        T.eq([N.accentGlyphs("all"), N.accentGlyphs("overview"), N.accentGlyphs("evil"), N.accentGlyphs(undefined)],
             ["all", "overview", "off", "off"], "an unknown accent-glyph setting is off")
        T.eq([N.glyphsInAccent("off", "overview"), N.glyphsInAccent("off", "strip")], [false, false], "off: white everywhere")
        T.eq([N.glyphsInAccent("overview", "overview"), N.glyphsInAccent("overview", "strip")], [true, false],
             "overview: the open notch only, the strip stays white")
        T.eq([N.glyphsInAccent("all", "overview"), N.glyphsInAccent("all", "strip")], [true, true], "all: both places")
        T.eq([N.glyphsInAccent("evil", "overview"), N.glyphsInAccent(undefined, "strip"), N.glyphsInAccent("all", "bar")],
             [false, false, false], "nonsense is off, and no other place takes the accent")

        // The collapsed body: clamped to its ranges, rounded, and the theme's
        // token (the caller's fallback) for anything that is not a number.
        T.eq([N.bodySize(999, N.BODY_RADIUS, 16),
              N.bodySize(11.4, N.BODY_RADIUS, 16), N.bodySize("x", N.BODY_PADDING, 22), N.bodySize(undefined, N.BODY_PADDING, 22)],
             [32, 11, 22, 22], "body sizes clamped and rounded, nonsense falls back to the token")
        T.eq(Object.keys(N.BODY_RANGES), ["bodyRadius", "bodyPadding"], "one range per body setting, under its key")
        // Round 24: the steps are heights, the same four in every profile,
        // and the strip scales with the height over the Default's 32.
        T.eq(N.SIZE_NAMES.map(name => N.sizeHeight(name)), [28, 32, 38, 46], "four heights, growing")
        T.eq(N.SIZE_NAMES.map(name => N.sizeScale(name) * 32), [28, 32, 38, 46], "the strip scales with them over the Default's 32")
        T.eq([N.sizeName("huge"), N.sizeName(undefined), N.sizeHeight("x"), N.sizeScale("x")], ["default", "default", 32, 1],
             "an unknown step is Default")
        T.eq([24, 30, 32, 34, 35, 38, 41, 42, 45.6, 60].map(height => N.nearestSize(height)),
             ["small", "small", "default", "default", "default", "large", "large", "large", "xlarge", "xlarge"],
             "a height takes the nearest step, the lower one between two")
        T.eq(SettingsService.defaultOf("notch.bodyHeight"), undefined, "no height of its own any more")
        // A notch without stored values draws the theme's body (Island's, a
        // preset until round 26): the settings' defaults are its tokens.
        T.eq(["bodyRadius", "bodyPadding"].map(key => SettingsService.defaultOf("notch." + key)),
             [Metrics.notchRadius, Metrics.notchPadding], "the settings' defaults are the theme's body")
        T.ok(Object.keys(N.BODY_RANGES).every(key => N.bodySize(SettingsService.defaultOf("notch." + key), N.BODY_RANGES[key], -1)
                                                    === SettingsService.defaultOf("notch." + key)),
             "and inside their ranges")
        T.eq(N.collapsedRadius(Metrics.notchRadius, N.SIZES["default"]), Metrics.notchRadius,
             "its corners are drawn as they are, at the designed corner scale")

        // A stored height becomes the step nearest to what it drew; radius and
        // air are taken to the Default's 32 so they draw as before.
        T.eq(N.migrate({ notch: { bodyHeight: 38, bodyRadius: 14, bodyPadding: 22, size: "default" } }).notch,
             { bodyRadius: 12, bodyPadding: 19, size: "large" }, "38 is large, its corners and air as drawn")
        T.eq(N.migrate({ notch: { bodyHeight: 38, bodyRadius: 19, bodyPadding: 18, size: "default" } }).notch,
             { bodyRadius: 16, bodyPadding: 15, size: "large" }, "a round 38 stays round")
        T.eq(N.migrate({ notch: { bodyHeight: 32, bodyRadius: 11, bodyPadding: 16, size: "default", shape: "pill" } }).notch,
             { bodyRadius: 11, bodyPadding: 16, size: "default", shape: "pill" }, "32 is the Default step, nothing else moves")
        T.eq(N.migrate({ notch: { bodyHeight: 34, size: "default" } }).notch, { size: "default" }, "34 is default")
        T.eq(N.migrate({ notch: { bodyHeight: 34, bodyRadius: 14, bodyPadding: 22, size: "small" } }).notch,
             { bodyRadius: 14, bodyPadding: 21, size: "small" }, "a stored step drew its factor: 34 small was 29, now small")
        T.eq([N.migrate({ notch: { bodyHeight: 32, size: "small" } }).notch.size, N.migrate({ notch: { bodyHeight: 32, size: "large" } }).notch.size,
              N.migrate({ notch: { bodyHeight: 32, size: "xlarge" } }).notch.size, N.migrate({ notch: { size: "large" } }).notch.size],
             ["small", "large", "xlarge", "large"], "a stored step keeps its name")
        T.eq(N.migrate({ notch: { bodyHeight: "x", size: "large" } }).notch, { size: "large" }, "a height that is no number just goes")
        const migrated = { notch: { bodyHeight: 38 } }
        N.migrate(migrated)
        T.eq(migrated.notch.bodyHeight, 38, "the document read is left as it was")

        T.eq(N.migrate({ notch: { expandOnHover: false, reserve: true } }).notch, { reserve: true, hoverMode: "click" },
             "expandOnHover off becomes click")
        T.eq(N.migrate({ notch: { expandOnHover: true, hoverMode: "off" } }).notch, { hoverMode: "off" },
             "an existing hover mode wins, the old key goes")
        const untouched = { notch: { reserve: true } }
        T.ok(N.migrate(untouched) === untouched, "nothing to migrate, nothing copied")

        // Round 20: an old layout's per-item mode and style are dropped as it is
        // read - the Settings rows are the one source - and other options stay.
        const healed = L.sanitizeBarItem({ type: "workspace", options: { style: "bars", mode: "fixed", plain: true } })
        T.eq(healed.options, { plain: true }, "a stored workspace style/mode is dropped, plain kept")
        T.eq(L.sanitizeBarItem({ type: "clock", options: { style: "x" } }).options, { style: "x" }, "other widgets keep their options")

        // ---- numbers the IPC sets: one rule, the notch's own ranges --------
        T.eq(N.optionRange("openDelay"), N.OPEN_DELAY, "the open delay's range is the one the notch clamps to")
        T.eq(N.optionRange("closeDelay"), N.CLOSE_DELAY, "and the close delay's")
        T.eq([N.optionRange("bodyRadius"), N.optionRange("bodyHeight")], [N.BODY_RADIUS, null],
             "the body keys by their setting; the height is a step, no number")
        T.eq([N.optionRange("reserve"), N.optionRange("toString"), N.optionRange("")], [null, null, null], "no range for anything else")
        T.eq(N.optionNumber("openDelay", "1500"), null, "1500 ms is refused for opening, not stored and clamped to 1000")
        T.eq(N.optionNumber("openDelay", "1000"), 1000, "the open delay's top")
        T.eq(N.optionNumber("closeDelay", "1500"), 1500, "1500 ms is a close delay")
        T.eq(N.optionNumber("closeDelay", "2001"), null, "above the close delay's top")
        T.eq(N.optionNumber("openDelay", "149.6"), 150, "rounded to whole ms")
        T.eq([N.optionNumber("openDelay", "-1"), N.optionNumber("openDelay", "soon"), N.optionNumber("openDelay", ""),
              N.optionNumber("openDelay", " ")], [null, null, null, null], "negative, not a number or nothing")
        T.eq(N.optionNumber("bodyPadding", "48"), 48, "a body size inside its range")
        T.eq(N.optionNumber("bodyPadding", "49"), null, "and one outside it")
        T.eq(N.optionNumber("reserve", "1"), null, "a key that takes no number")
        T.eq(N.delay(N.optionNumber("openDelay", "1000"), N.OPEN_DELAY), 1000, "what is stored is what the notch uses")

        // ---- beside a taskbar (notch.dockDuplicates) -----------------------
        T.eq([N.dockDuplicates("hide"), N.dockDuplicates("keep"), N.dockDuplicates(undefined), N.dockDuplicates("x")],
             ["hide", "keep", "keep", "keep"], "keep unless told to hide")
        // The real Taskbar preset's layout and a strip as Island had it.
        const taskbar = JSON.parse(taskbarFile.text())
        const held = N.DOCK_READOUTS.filter(type => L.dockHasType(taskbar.layout, type))
        T.eq(held, ["clock", "date", "network", "volume", "battery", "notificationIndicator"],
             "the Taskbar holds the clock, the date, the status glyphs and the bell")
        const bar = { enabled: true, span: taskbar.options.span, visibility: taskbar.options.visibility, screens: ["eDP-1"] }
        const islandStrip = L.notchItems(L.sanitizeNotch({ collapsed: ["workspace", "clock", "network", "battery"]
            .map(type => ({ id: type, items: [{ type: type }] })) }), "collapsed")
        const stripLeft = types => N.withoutTypes(islandStrip, types).map(item => item.type)
        T.eq(stripLeft(N.dockDuplicateTypes("hide", bar, held, "eDP-1")), ["workspace"],
             "hidden: Island's strip keeps its workspaces, the time, Wi-Fi and the battery go")
        T.eq(stripLeft(N.dockDuplicateTypes("keep", bar, held, "eDP-1")), ["workspace", "clock", "network", "battery"],
             "kept by default")
        T.eq(N.dockDuplicateTypes("hide", bar, held, "DP-8"), [], "a screen without the taskbar keeps its strip")
        T.eq(N.dockDuplicateTypes("hide", bar, held, ""), [], "a strip that names no screen keeps everything")
        T.eq(N.dockDuplicateTypes("hide", Object.assign({}, bar, { enabled: false }), held, "eDP-1"), [],
             "a dock that is off shows nothing twice")
        T.eq(N.dockDuplicateTypes("hide", Object.assign({}, bar, { span: "fit" }), held, "eDP-1"), [],
             "nor does a dock that only fits its apps")
        T.eq(N.dockDuplicateTypes("hide", Object.assign({}, bar, { visibility: "intellihide" }), held, "eDP-1"), [],
             "nor one that hides: the strip would be the only readout most of the time")
        T.eq(N.dockDuplicateTypes("hide", bar, ["apps", "start", "clock"], "eDP-1"), ["clock"],
             "only readouts count")
        T.eq(N.dockDuplicateTypes("hide", null, held, "eDP-1"), [], "no dock at all")
        T.ok(N.withoutTypes(islandStrip, []) === islandStrip, "nothing to leave out: the very list")
        T.eq(N.withoutTypes(null, ["clock"]), [], "no list")

        // ---- what the strip draws ------------------------------------------
        // A widget with nothing to say is left out, as the band leaves it
        // out, and a placed timer item only while one runs. (While the notch
        // was arranged, everything was drawn, until round 26.)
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
        T.ok(WidgetRegistry.type("workspace").icon !== WidgetRegistry.type("quickPanel").icon,
             "the workspaces have a glyph of their own, not the control center's squares")

        // Round 22: a collapse tells the notches (an overview the hover
        // opened is theirs alone), and the screens a notch stands on are one
        // answer for the windows and the panels.
        const listener = collapseListener.createObject(null)
        NotchService.expand("A")
        NotchService.expand("B")
        NotchService.collapse("A")
        T.eq([NotchService.forcedScreens, listener.log], [["B"], ["A"]], "collapse(A): A goes, and the notches hear A")
        NotchService.collapse()
        T.eq([NotchService.forcedScreens, listener.log], [[], ["A", ""]], "collapse(): every screen, every notch")
        listener.destroy()
        const names = Quickshell.screens.map(screen => screen.name)
        T.eq(NotchService.notchScreens, names, "no notch.screens: every screen")
        T.ok(names.every(name => NotchService.onScreen(name)) && !NotchService.onScreen("NO-SUCH-OUTPUT"),
             "onScreen knows them, and nothing else")

        // ---- where it stands (round 25: the movable notch) ----------------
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
        T.eq([N.placedShape("notch", N.HOME), N.placedShape("pill", N.HOME)], ["notch", "pill"], "home: the user's own shape")
        T.eq([N.placedShape("notch", { edge: "top", offset: 0.2 }), N.placedShape("pill", { edge: "top", offset: 0.2 })],
             ["pill", "pill"], "off home a pill, attached or not")
        T.eq(N.bodyCentre(1000, 200, 6, 2000), 1000, "a body in the middle stays")
        T.eq(N.bodyCentre(20, 200, 6, 2000), 106, "a body at the left edge keeps the margin")
        T.eq(N.bodyCentre(1990, 200, 6, 2000), 1894, "and at the right edge")
        T.eq(N.bodyCentre(30, 3000, 6, 2000), 1000, "wider than the screen: centred")
        T.eq(N.surfaceStart(1000, 800, 2000), 600, "the surface centred on the notch")
        T.eq([N.surfaceStart(100, 800, 2000), N.surfaceStart(1950, 800, 2000)], [0, 1200], "and kept inside the screen")
        T.eq(N.surfaceStart(1000, 800, 0), 0, "no screen width yet: at the edge")
        // On a side (stage 2): dropped near one, at the pointer's height.
        T.eq(N.parsePlaces('{"DP-3":{"edge":"left","offset":0.3}}')["DP-3"].edge, "left", "a side is a place")
        T.eq(N.dropPlace(900, 600, 2000, 1200, 32, []), { edge: "left", offset: 0.5 },
             "the middle of the screen, a little left: the left side (the user)")
        T.eq(N.dropPlace(1100, 600, 2000, 1200, 32, []), { edge: "right", offset: 0.5 }, "a little right: the right side")
        T.eq(N.dropPlace(1950, 300, 2000, 1200, 32, []), { edge: "right", offset: 0.25 }, "at the right side: there")
        T.eq(N.dropPlace(900, 600, 2000, 1200, 32, ["left"]), { edge: "top", offset: 0.45 }, "not on a side a dock stands at")
        T.eq(N.dropPlace(1000, 200, 2000, 1200, 32, []), N.HOME, "high up in the middle: home")
        T.eq(N.dropPlace(300, 1150, 2000, 1200, 32, []), { edge: "left", offset: 1150 / 1200 }, "down in a corner: that side, never the bottom")
        T.eq(N.dropPlace(1000, 1190, 2000, 1200, 32, ["left", "right"]), N.HOME, "and with both sides taken, the top")
        T.eq(N.placedShape("notch", { edge: "left", offset: 0.4 }), "edge", "on a side: the tab")
        T.eq([N.sideEdge("left"), N.sideEdge("right"), N.sideEdge("top")], [true, true, false], "the sides")
        T.eq(N.sideTab(32), { depth: 19, length: 48 }, "the tab: as deep as the notch is tall, two and a half times that long")
        T.eq(N.sideTab(46).depth > N.sideTab(28).depth, true, "and grows with the size step")

        // ---- grown into a bar (round 26, SUPER+R) --------------------------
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

        T.finish("NotchTest")
    }
    Component {
        id: collapseListener
        Connections {
            property var log: []
            target: NotchService
            function onCollapseRequested(name) { log = log.concat([name]) }
        }
    }
}
