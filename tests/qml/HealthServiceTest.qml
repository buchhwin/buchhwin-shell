import Quickshell
import QtQuick
import qs.services
import "Harness.js" as T

// Settings > About's Health as a run goes: the session check answers at once and the doctor later,
// and nothing is shown as checked until both have ended; a script cut short is an error, not a pass.
// Stand-ins for the two scripts, so nothing on this machine is asked.
ShellRoot {
    id: root
    readonly property string result: "printf '%s\\n' '{\"kind\":\"result\",\"status\":0}'"
    property int step: 0

    Component.onCompleted: {
        HealthService.sessionCommand = ["sh", "-c", root.result]
        HealthService.doctorCommand = ["sh", "-c", "sleep 0.6; printf '%s\\n' '{\"level\":\"note\",\"id\":\"sample\",\"section\":\"Memory\",\"text\":\"a sample note\",\"command\":\"\"}'; " + root.result]
        HealthService.check(true)
        T.ok(HealthService.running, "a run is under way")
        T.eq(HealthService.lastRun, 0, "and has not ended")
        tick.start()
    }

    Timer {
        id: tick
        interval: 300
        onTriggered: {
            root.step += 1
            if (root.step === 1 && !root.cutShort) {
                // The session check is done, the doctor is not.
                T.ok(HealthService.running && HealthService.lastRun === 0 && !HealthService.healthy,
                     "one script done is no run done")
                T.eq(HealthService.summary, "Checking the session …", "the first run says it is checking, not that all is set up")
                restart()
            } else if (!HealthService.running || root.step > 20) {
                if (HealthService.lastRun > 0 && !root.cutShort) {
                    T.ok(HealthService.items.some(item => item.id === "doctor:sample" && item.section === "Memory"),
                         "the doctor's note is there, under its section")
                    T.ok(!HealthService.items.some(item => /did not finish/.test(item.text)), "both ended with their result")
                    // A doctor that stops before its result line.
                    root.cutShort = true
                    HealthService.doctorCommand = ["sh", "-c", "exit 3"]
                    HealthService.check(true)
                    root.step = 0
                    restart()
                } else if (root.cutShort) {
                    T.ok(HealthService.items.some(item => item.id === "doctor:unfinished" && item.level === "error"
                                                  && item.text === "The package check did not finish (exit 3)"),
                         "a doctor without its result line is an error: " + JSON.stringify(HealthService.items.map(item => item.text)))
                    T.ok(!HealthService.healthy, "and the page is not healthy")
                    T.finish("HealthServiceTest")
                } else {
                    T.ok(false, "the run never ended")
                    T.finish("HealthServiceTest")
                }
            } else {
                restart()
            }
        }
    }
    property bool cutShort: false
}
