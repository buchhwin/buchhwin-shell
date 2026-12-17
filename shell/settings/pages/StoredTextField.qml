import QtQuick
import qs.shell.components
import "../../../services/settings/SettingsFieldLogic.js" as Fields

// A field for one stored value, handed on with Return or by leaving it, not per keystroke. Leaving it empty puts the stored value back; Return on empty stores "".
ShellTextField {
    focusOnTab: false
    id: field
    property string storedText: ""
    // The field then shows what was stored, which may be tidier than what was typed.
    signal commit(string value)

    Component.onCompleted: text = storedText
    onStoredTextChanged: if (!inputActiveFocus || !edited) text = storedText
    onAccepted: settle(text)
    onInputActiveFocusChanged: if (!inputActiveFocus) leave()

    function leave() {
        const action = Fields.leaveAction(field.text, field.storedText)
        if (action === "restore") {
            field.text = field.storedText
            field.edited = false
        } else if (action === "commit") {
            field.settle(field.text)
        } else {
            field.edited = false
        }
    }

    function settle(value) {
        field.commit(value)
        // Refused text stays as a draft until fixed or emptied; after Return it does not, as ShellTextField clears `edited` first.
        if (field.text === field.storedText) field.edited = false
    }
}
