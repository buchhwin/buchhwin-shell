import QtQuick
import qs.shell.components
import "../../../services/settings/WholeStepLogic.js" as Step

// A ShellSlider for a whole number: `picked` gives a drag's nearest whole, a key or wheel notch at least one step (WholeStepLogic.whole).
ShellSlider {
    slim: true
    focusOnTab: false
    id: root
    signal picked(int value)

    // The pointer moves the value while pressed; a key or the wheel in one go while not.
    property bool dragged: false
    onMoved: root.dragged = root.pressed
    onReleased: value => {
        const dragged = root.dragged
        root.dragged = false
        root.picked(Step.whole(root.value, value, dragged, root.from, root.to))
    }
}
