import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/emoji/EmojiLogic.js" as E

// Searching the emoji list and remembering what was picked. The list itself is
// config/emoji.json, which is read here as the shell reads it.
ShellRoot {
    FileView {
        id: listFile
        path: Qt.resolvedUrl("../../config/emoji.json").toString().replace("file://", "")
        blockLoading: true
    }

    Component.onCompleted: {
        const data = JSON.parse(listFile.text())
        const list = data.emoji

        // ---- the file ------------------------------------------------------
        T.ok(list.length > 1000, "the list has more than a thousand emoji: " + list.length)
        T.ok(list.every(entry => entry.e.length > 0 && entry.n.length > 0), "every emoji has a name")
        T.ok(list.every(entry => Array.isArray(entry.k)), "every emoji has its search words")
        const groups = data.groups.map(entry => entry.key)
        T.ok(groups.indexOf("recent") === 0, "the recent group comes first")
        T.ok(list.every(entry => groups.indexOf(entry.g) > 0), "every emoji is in a group that exists")
        T.ok(list.some(entry => entry.m === 1), "some emoji take a skin tone")
        T.ok(!list.some(entry => entry.e.indexOf("\u{1F3FB}") >= 0), "no skin-tone copies are in the list")
        // Airplane, heart and white flag are text characters unless asked to be
        // emoji: without U+FE0F they draw from the text font beside coloured ones.
        const textByDefault = [0x2708, 0x2764, 0x1F3F3]
        T.ok(data.groups.every(entry => textByDefault.indexOf(entry.icon.codePointAt(0)) < 0
                                        || entry.icon.endsWith("\uFE0F")),
             "a group icon that is text by default asks for its emoji form")
        // The same for a joined sequence that starts with one (heart on fire,
        // mending heart, broken chain), qualified by scripts/build-emoji-data.py.
        const joined = list.filter(entry => entry.e.indexOf("\u200D") > 0
                                            && [0x2764, 0x26D3].indexOf(entry.e.codePointAt(0)) >= 0)
        T.ok(joined.length >= 3 && joined.every(entry => entry.e.charAt(1) === "\uFE0F"),
             "a joined sequence that starts as text asks for its emoji form (" + joined.length + ")")

        // ---- searching -----------------------------------------------------
        const smile = E.search(list, "grinning face", "", 10)
        T.eq(smile[0].n, "grinning face", "an exact name wins")
        T.ok(E.search(list, "smi", "", 5).length > 0, "a prefix finds something")
        T.ok(E.search(list, "cat", "", 50).some(entry => entry.n.indexOf("cat") >= 0), "a word in the middle")
        T.eq(E.search(list, "zzzznothing", "", 10).length, 0, "nothing matches nonsense")
        T.ok(E.search(list, "", "food", 500).every(entry => entry.g === "food"), "a group keeps its own emoji")
        T.ok(E.search(list, "", "food", 500).length > 20, "the food group is not empty")
        T.eq(E.search(list, "grinning", "food", 20).length, 0, "a search stays inside its group")
        T.eq(E.search(list, "grinning face", "", 3).length <= 3, true, "the limit is kept")

        // ---- skin tones ------------------------------------------------------
        const tonable = list.find(entry => entry.m === 1)
        const plain = list.find(entry => entry.m !== 1)
        T.eq(E.withTone(tonable, 0), tonable.e, "tone 0 is the emoji itself")
        T.eq(E.withTone(tonable, 3), tonable.e + "\u{1F3FD}", "a tone is written after the emoji")
        T.eq(E.withTone(plain, 3), plain.e, "an emoji without tones is untouched")
        T.eq(E.withTone(tonable, 99), tonable.e + "\u{1F3FF}", "a tone out of range is the last one")
        T.eq(E.withTone(null, 2), "", "nothing to tone")
        T.eq(E.toneSample(0), "\u{1F44B}", "the tone sample: a waving hand as it comes")
        T.eq(E.toneSample(5), "\u{1F44B}\u{1F3FF}", "and in the chosen tone")
        T.eq(E.withoutTone(tonable.e + "\u{1F3FD}"), tonable.e, "the tone comes back off")
        T.eq(E.withoutTone(plain.e), plain.e, "an emoji without one is unchanged")

        // ---- what was used before --------------------------------------------
        T.eq(E.parseRecent(""), [], "no file yet")
        T.eq(E.parseRecent("not json"), [], "a broken file is no file")
        T.eq(E.parseRecent('{"version": 2, "recent": ["x"]}'), [], "another version is ignored")
        T.eq(E.parseRecent('{"version": 1, "recent": ["\u{1F600}", 5, ""]}'), ["\u{1F600}"], "only usable entries")
        T.eq(E.remember([], "\u{1F600}"), ["\u{1F600}"], "the first one")
        T.eq(E.remember(["\u{1F600}", "\u{1F601}"], "\u{1F601}"), ["\u{1F601}", "\u{1F600}"],
             "picking one again moves it to the front instead of repeating it")
        T.eq(E.remember(["\u{1F600}"], ""), ["\u{1F600}"], "nothing to remember")
        let many = []
        for (let index = 0; index < 60; ++index) many = E.remember(many, "e" + index)
        T.eq(many.length, E.MAX_RECENT, "the list stops growing")
        T.eq(many[0], "e59", "the newest is first")
        T.eq(E.parseRecent(E.serializeRecent(["\u{1F600}"])), ["\u{1F600}"], "written and read back")

        const entries = E.recentEntries([tonable.e + "\u{1F3FD}", "\u{1F600}", "not-an-emoji"], list)
        T.eq(entries[0].e, tonable.e + "\u{1F3FD}", "a remembered emoji keeps its tone")
        T.eq(entries[0].n, tonable.n, "and it is named after the one it came from")
        T.ok(entries.every(entry => entry.g === "recent"), "they are all in the recent group")
        T.eq(entries.length, 2, "one that is no longer in the list is dropped")
        T.eq([E.withTone(entries[0], 3), E.withTone(entries[0], 1)], [tonable.e + "\u{1F3FD}", tonable.e + "\u{1F3FD}"],
             "and takes no second tone, whichever is chosen now")
        const untoned = E.recentEntries([tonable.e], list)[0]
        T.eq(E.withTone(untoned, 1), tonable.e + "\u{1F3FB}", "one picked without a tone takes the chosen one")
        T.eq(E.recentEntries(["\u2764"], list).map(entry => entry.e), ["\u2764\uFE0F"],
             "one remembered without its emoji form is the list's")

        // ---- text by default ---------------------------------------------------
        // Red heart, sun, airplane, warning, white flag: emoji that are text unless
        // asked, in the list in their emoji form (scripts/build-emoji-data.py).
        const spelled = list.map(entry => entry.e)
        T.ok(["\u2764\uFE0F", "\u2600\uFE0F", "\u2708\uFE0F", "\u26A0\uFE0F", "\u{1F3F3}\uFE0F", "\u{1F3F4}\u200D\u2620\uFE0F"]
             .every(text => spelled.indexOf(text) >= 0), "the red heart, sun, airplane, warning and the flags are there")
        T.ok(data.groups.filter(group => ["travel", "symbols", "flags"].indexOf(group.key) >= 0)
                 .every(group => list.some(entry => entry.e === group.icon && entry.g === group.key)),
             "the airplane, heart and flag of the tabs are in their own groups")
        T.eq(spelled.filter(text => /^[0-9#*]/.test(text)), [], "a digit, # or * is typed, not picked")
        const victory = list.find(entry => entry.e === "\u270C\uFE0F")
        T.eq([victory.m, E.withTone(victory, 3)], [1, "\u270C\u{1F3FD}"], "a tone takes the place of the emoji form")

        T.finish("EmojiTest")
    }
}
