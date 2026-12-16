import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/notch/ChecklistLogic.js" as C

// The open notch's checklist (round 26, the Notes page): the file read and
// written, an item added, ticked and taken away.
ShellRoot {
    Component.onCompleted: {
        // ---- the file ---------------------------------------------------------
        T.eq(C.parse('[{"text":"Call back","done":false},{"text":"Milk","done":true}]'),
             [{ text: "Call back", done: false }, { text: "Milk", done: true }], "a list of items")
        T.eq([C.parse(""), C.parse(undefined), C.parse("{"), C.parse('"text"'), C.parse('{"text":"x"}')],
             [[], [], [], [], []], "no file, a broken one, or no list: nothing")
        T.eq(C.parse('[{"text":"  two \\n lines "},{"text":""},null,"loose",{"done":true},{"text":7,"done":"yes"}]'),
             [{ text: "two lines", done: false }, { text: "7", done: false }],
             "an item is one trimmed line; without text it is no item, and done is only ever true")
        T.eq(C.parse(JSON.stringify([1, 2, 3, 4, 5, 6, 7].map(n => ({ text: "item " + n })))).length, C.MAX_ITEMS,
             "as many as the page has rows for")
        T.eq(C.parse(JSON.stringify([{ text: "x".repeat(500) }]))[0].text.length, C.MAX_TEXT, "a line, not a note")
        T.eq(C.serialize([{ text: "Milk", done: true }]), '[{"text":"Milk","done":true}]\n', "written with a newline at its end")
        T.eq([C.serialize([]), C.serialize(null)], ["[]\n", "[]\n"], "an empty list is an empty list")
        const list = [{ text: "A", done: false }, { text: "B", done: true }]
        T.eq(C.parse(C.serialize(list)), list, "read back as written")

        // ---- the page's three moves -----------------------------------------------
        T.eq(C.added(list, "  C "), list.concat([{ text: "C", done: false }]), "added at the end, trimmed")
        T.eq([C.added(list, "   "), C.added(list, "")], [null, null], "nothing typed adds nothing")
        const full = C.parse(JSON.stringify([1, 2, 3, 4, 5].map(n => ({ text: String(n) }))))
        T.eq([C.hasRoom(list), C.hasRoom(full), C.added(full, "sixth")], [true, false, null], "no sixth")
        T.eq(C.added(null, "first"), [{ text: "first", done: false }], "the first item")
        T.eq(C.toggled(list, 0), [{ text: "A", done: true }, { text: "B", done: true }], "ticked off")
        T.eq(C.toggled(list, 1)[1].done, false, "and on again")
        T.eq([C.toggled(list, 5), C.toggled(list, -1)], [list, list], "an index it has not changes nothing")
        T.eq(list[0].done, false, "the list it was given stays as it was")
        T.eq(C.removed(list, 0), [{ text: "B", done: true }], "taken away")
        T.eq(C.removed(list, 9), list, "nothing to take away")

        T.finish("ChecklistTest")
    }
}
