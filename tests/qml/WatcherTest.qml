import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/model/WatcherLogic.js" as W

ShellRoot {
    Component.onCompleted: {
        T.eq([0, 1, 2, 4, 5, 6].map(W.restartDelay), [0, 5000, 10000, 40000, -1, -1], "watcher restarts double, five ends at most")
        T.finish("WatcherTest")
    }
}
