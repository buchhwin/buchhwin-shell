import Quickshell.Io

// The standard error of a helper process, in the shell log rather than nowhere: the log is
// where a session is debugged, and `console.warn` reaches it (`console.log` does not). A line
// at a time rather than a collector: a monitor process runs all session, and a collector
// holds everything until the stream ends.
SplitParser {
    id: log
    // Which process this is, so a log line says where it came from. Never a title, a typed
    // path or anything else private: the name of a helper the shell ships.
    property string label: ""
    splitMarker: "\n"
    onRead: data => {
        const line = String(data).trim()
        if (line.length) console.warn("buchhwin-shell:", log.label, "stderr:", line)
    }
}
