//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import qs.shell.desktop
import "Harness.js" as T
import "../../services/LayoutLogic.js" as Layout
import "../../shell/desktop/DesktopLogic.js" as Logic

// Desktop widgets in the wallpaper's surface (round 22): which placements go
// there and which keep a window of their own (WidgetRegistry `live`), and a
// real DesktopWidgets over the sandboxed LayoutService - where a slot sits,
// the input region it gives the wallpaper surface, hidden under a fullscreen
// window and while the editor arranges the widgets, and the blur a card draws
// itself there. The wallpaper surface and WidgetPlacement are layer windows,
// which cannot be made offscreen (testing.md pitfall 87): their lines are
// read from the files.
//
// Under the lock screen's shell id, as EditorCardTest (pitfall 82, 86).
ShellRoot {
    id: root
    property int waits: 0
    property int step: 0
    property var fullscreen: ({})
    property string clockId: ""
    property string cpuId: ""
    property string dateId: ""
    readonly property var screen: ({ name: "TEST-1", width: 1920, height: 1200 })

    FileView { id: wallpaperFile; path: Quickshell.shellPath("shell/desktop/WallpaperLayer.qml"); blockLoading: true }
    FileView { id: placementFile; path: Quickshell.shellPath("shell/desktop/WidgetPlacement.qml"); blockLoading: true }
    FileView { id: hostFile; path: Quickshell.shellPath("shell/desktop/WidgetHost.qml"); blockLoading: true }

    FloatingWindow {
        implicitWidth: 1920
        implicitHeight: 1200
        visible: true
        Rectangle { id: backdrop; anchors.fill: parent; color: "#336699" }
        DesktopWidgets {
            id: widgets
            anchors.fill: parent
            screenModel: root.screen
            backdrop: backdrop
            coveredOn: screen => root.fullscreen[screen.name] === true
        }
    }

    function slotFor(id) {
        const list = widgets.children.filter(child => child.placementId === id)
        return list.length ? list[0] : null
    }

    Component.onCompleted: {
        const widget = { id: "w", type: "clock" }
        const group = { id: "g", members: ["a", "b"] }
        T.eq(Logic.placementTypes(widget, []), ["clock"], "a widget: its own type")
        T.eq(Logic.placementTypes(group, [{ type: "date" }, { type: "cpu" }]), ["date", "cpu"], "a group: its members' types")
        T.eq([Logic.placementTypes(null, []), Logic.placementTypes(group, undefined)], [[], []], "nothing: no types")
        const types = { c: ["clock"], t: ["timer"], g: ["date", "cpu"], e: [] }
        const own = list => WidgetRegistry.ownSurface(list)
        T.eq(Logic.placementsFor(["c", "t", "g", "e"], true, id => types[id], own), ["t", "g"],
             "a live widget, or a group with one in it, keeps its own window")
        T.eq(Logic.placementsFor(["c", "t", "g", "e"], false, id => types[id], own), ["c", "e"],
             "the rest go into the wallpaper's surface")
        T.eq(["timer", "cpu", "ram", "disk", "temperature", "activeWindow", "tray"].map(name => own([name])),
             [true, true, true, true, true, true, true], "what changes every few seconds is live")
        T.eq(["clock", "date", "dayProgress", "weather", "battery", "nowPlaying", "workspace", "volumeLevel", "nope"]
             .map(name => own([name])), [false, false, false, false, false, false, false, false, false],
             "a minute or an event at a time is not; an unknown type is not")

        const wallpaper = wallpaperFile.text()
        T.ok(wallpaper.indexOf("mask: Region { regions: widgets.regions }") >= 0,
             "the wallpaper surface takes the pointer only on its widgets")
        T.ok(wallpaper.indexOf("DesktopWidgets {") >= 0 && wallpaper.indexOf("backdrop: images") >= 0,
             "and draws them, over its two images")
        T.ok(wallpaper.indexOf("WlrLayer.Background") >= 0, "still the Background layer")
        T.ok(placementFile.text().indexOf("visible: slot.shown") >= 0 && placementFile.text().indexOf("WlrLayer.Bottom") >= 0,
             "a live widget's own window shows by the same slot")
        // A reading that changes width does not resize the drawn surface
        // (pitfall 213): sized as the dock is, shrinking only while hidden,
        // and only the slot takes the pointer.
        T.ok(placementFile.text().indexOf("DockLogic.surfaceLength(needWidth, surfaceWidth, roomWidth, surfaceStep, shrink, 0)") >= 0
             && placementFile.text().indexOf("const shrink = !drawn") >= 0
             && placementFile.text().indexOf("implicitWidth: slot.implicitWidth") < 0,
             "a live widget's surface grows in steps and shrinks only while hidden")
        T.ok(placementFile.text().indexOf("mask: Region { item: slot }") >= 0, "and only its slot takes the pointer")
        T.ok(hostFile.text().indexOf("LayoutService.placementIds(screenScope.modelData.name, false), true,") >= 0,
             "the host makes windows for the live ones only")
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            root.waits += 1
            const there = LayoutService.loaded && LayoutService.stateSettled && !LayoutService.builtinApplying.length
            if (!there && root.waits < 250) return
            stop()
            T.ok(LayoutService.loaded && !LayoutService.readOnly, "the layout loads in the sandbox, writable")
            LayoutService.beginChange()
            root.clockId = LayoutService.addWidget("TEST-1", "clock")
            root.cpuId = LayoutService.addWidget("TEST-1", "cpu")
            LayoutService.save()
            T.ok(root.clockId.length > 0 && root.cpuId.length > 0, "a clock and a CPU widget on the test screen")
            steps.start()
        }
    }

    Timer {
        id: steps
        interval: 100
        repeat: true
        onTriggered: root.next()
    }

    function next() {
        const clock = slotFor(root.clockId)
        switch (root.step++) {
        case 0:
            T.eq(widgets.placements.indexOf(root.clockId) >= 0 && widgets.placements.indexOf(root.cpuId) < 0, true,
                 "the clock is drawn here, the CPU widget is not")
            T.ok(clock !== null, "the clock has a slot")
            if (!clock) { finish(); return }
            T.eq(clock.shown, true, "it shows")
            {
                const pos = Layout.pixelPosition(LayoutService.item(root.clockId), clock.implicitWidth, clock.implicitHeight, 1920, 1200)
                T.eq([clock.x, clock.y], [pos.x, pos.y], "where the layout puts it on the screen")
                const rect = LayoutService.placementRects["TEST-1/" + root.clockId]
                T.eq(rect ? [rect.x, rect.y, rect.width, rect.height] : null, [pos.x, pos.y, clock.implicitWidth, clock.implicitHeight],
                     "and it reports that rectangle, as its window did")
            }
            T.eq(widgets.regions.length, widgets.placements.length, "one input region per placement")
            T.ok(widgets.regions.some(region => region.item === clock), "the clock's covers its slot")
            T.eq(clock.frame.blursBehind, false, "a minimal clock blurs nothing")
            root.fullscreen = { "TEST-1": true }
            break
        case 1:
            T.eq([widgets.covered, widgets.visible], [true, false], "a fullscreen window: hidden")
            T.ok(widgets.regions.every(region => region.item === null), "and no input region")
            root.fullscreen = { "another screen": true }
            break
        case 2:
            T.eq([widgets.covered, widgets.visible], [false, true], "on another screen: shown again")
            T.ok(widgets.regions.some(region => region.item === clock), "with its region")
            LayoutService.editTarget = "widgets"
            LayoutService.editMode = true
            break
        case 3:
            T.eq(clock.shown, false, "the editor draws the widgets itself")
            T.ok(widgets.regions.every(region => region.item === null), "so no region here meanwhile")
            LayoutService.editMode = false
            LayoutService.beginChange()
            root.dateId = LayoutService.addWidget("TEST-1", "date")
            LayoutService.updateItem(root.dateId, { style: "card" })
            LayoutService.save()
            break
        case 4: {
            T.eq(clock.shown, true, "back after the editor")
            const date = slotFor(root.dateId)
            T.ok(date !== null && date === slotFor(root.dateId), "a date card joins")
            T.eq(slotFor(root.clockId), clock, "and the clock's slot is kept, not made again")
            T.eq(date ? date.frame.blursBehind : null, SettingsService.blurStrength > 0 && SettingsService.lightEffects !== true,
                 "a card blurs the wallpaper behind it itself while the blur is on")
            finish()
            break
        }
        }
    }

    function finish() {
        steps.stop()
        LayoutService.beginChange()
        LayoutService.removeItems([root.clockId, root.cpuId, root.dateId].filter(id => id.length))
        LayoutService.save()
        T.finish("DesktopWidgetsTest")
    }
}
