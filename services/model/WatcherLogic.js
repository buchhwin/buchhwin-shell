.pragma library

// The pause before a resident watcher that ended starts again: 5 s, doubling,
// and -1 (give up) at the fifth end in a row; a run of a minute counts anew
// (the callers reset their count). Unit tested (WatcherTest).
function restartDelay(failures) {
    if (failures < 1) return 0
    if (failures >= 5) return -1
    return 5000 * Math.pow(2, failures - 1)
}
