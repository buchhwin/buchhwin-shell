import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// HyprCompat's dialect: commands wait in order until the compositor answers; a legacy guess after it
// never did is put right by its first answer, and the services apply everything again (as after a
// reload), since what went out in the wrong dialect went nowhere.
ShellRoot {
    id: root
    property int reloads: 0
    Connections {
        target: HyprlandService
        function onConfigReloaded() { root.reloads += 1 }
    }

    Component.onCompleted: {
        HyprCompat.probes = -100000
        T.ok(!HyprCompat.detected && HyprCompat.dialect === "unknown", "not asked yet")
        const before = HyprCompat.queue.length
        HyprCompat.setOptions({ "general:gaps_in": 4 })
        HyprCompat.dispatchInOrder([HyprCompat.commands.workspace(1), HyprCompat.commands.workspace(2)])
        T.eq(HyprCompat.queue.slice(before).map(item => item.kind), ["config", "batch"], "queued in order, a batch as one")
        T.ok(HyprCompat.commands.exit === undefined && HyprCompat.commands.env === undefined, "no exit or env builder")

        // Never answered: legacy, as a guess.
        HyprCompat.probes = HyprCompat.maxProbes
        HyprCompat.settle("unreachable")
        T.ok(HyprCompat.detected && !HyprCompat.lua && HyprCompat.guessed, "the fallback is a guess")
        T.eq(HyprCompat.queue, [], "and the queue went out")
        T.eq(root.reloads, 0, "nothing to apply again yet")
        HyprCompat.settle("unreachable")
        T.ok(HyprCompat.guessed && !HyprCompat.lua, "still unreachable: still the guess")
        HyprCompat.settle("ok")
        T.ok(HyprCompat.lua && !HyprCompat.guessed && HyprCompat.dialect === "lua", "a Lua answer puts it right")
        T.eq(root.reloads, 1, "and the services apply everything again")
        HyprCompat.settle("legacy")
        T.ok(HyprCompat.lua, "a settled dialect stays")
        T.finish("HyprCompatTest")
    }
}
