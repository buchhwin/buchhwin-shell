pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "emoji/EmojiLogic.js" as Logic

// The emoji list, the search over it, and the ones that were picked before.
//
// The list is config/emoji.json, built once from the Unicode and CLDR data by
// scripts/build-emoji-data.py and checked in. It is loaded the first time the picker or the
// launcher asks for it and stays loaded.
Singleton {
    id: root

    property var entries: []
    property var groups: []
    property var recent: []
    readonly property bool loaded: entries.length > 0
    // 0 = as the emoji comes, 1-5 = the Unicode skin tones.
    readonly property int tone: Math.max(0, Math.min(5, SettingsService.value("emoji.tone")))
    readonly property var toneLabels: Logic.TONE_LABELS

    // One read, on the first ask: turning `preload` on is what reads it (`reload()` does
    // nothing for a file never read). A failed read is not tried again. The ask comes from a
    // binding (the picker's `results` calls `search`), so `preload` is switched a turn later,
    // never in the evaluation that reads it.
    function load() {
        if (loaded || listFile.preload) return
        Qt.callLater(() => { listFile.preload = true })
    }

    function search(query, group) {
        load()
        if (group === "recent" && !String(query || "").trim().length)
            return Logic.recentEntries(recent, entries)
        return Logic.search(entries, query, group, 500)
    }

    // The emoji as it would be inserted, with the chosen skin tone.
    function text(entry) { return Logic.withTone(entry, tone) }

    function setTone(value) { SettingsService.set("emoji.tone", value) }

    // Picking one: it goes to the clipboard through wl-copy, as the clipboard panel's copies
    // do: one the shell owns (Quickshell.clipboardText) is gone when the shell restarts. The
    // shell never types into another window: the panel holds the keyboard until it closes,
    // and a keystroke sent afterwards would land wherever the focus went.
    function pick(entry) {
        const value = text(entry)
        if (!value.length) return ""
        Quickshell.execDetached(["wl-copy", "--", value])
        recent = Logic.remember(recent, value)
        recentFile.setText(Logic.serializeRecent(recent))
        return value
    }

    FileView {
        id: listFile
        path: Paths.shellFile("config/emoji.json")
        preload: false
        onLoaded: {
            let data = null
            try {
                data = JSON.parse(text())
            } catch (error) {
                console.warn("buchhwin-shell: emoji list unreadable")
                return
            }
            if (!data || !Array.isArray(data.emoji)) return
            root.entries = data.emoji
            root.groups = Array.isArray(data.groups) ? data.groups : []
        }
        onLoadFailed: console.warn("buchhwin-shell: emoji list missing")
    }

    FileView {
        id: recentFile
        path: Paths.stateDir + "/emoji.json"
        atomicWrites: true
        printErrors: false
        watchChanges: false
        // Read once by its preload (the default), when the service is first built.
        onLoaded: root.recent = Logic.parseRecent(text())
    }
}
