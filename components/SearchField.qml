import QtQuick
import qs

// The big search row at the top of search, clipboard and emoji: icon + text, arrow keys and Enter
// passed up, Esc closes.
Item {
    id: sf
    property alias text: input.text
    property string placeholder: "Search"
    property string icon: "search"
    signal goUp()
    signal goDown()
    signal goLeft()                 // Left at the start / Right at the end of the text: move in a grid
    signal goRight()
    signal submit()
    signal cancel()
    implicitHeight: 62
    function focusNow() { input.forceActiveFocus(); }
    Sym { id: ic; icon: sf.icon; size: 24; color: Theme.sub; anchors.left: parent.left; anchors.leftMargin: 20; anchors.verticalCenter: parent.verticalCenter }
    TextInput {
        id: input
        anchors { left: ic.right; leftMargin: 14; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: 21
        clip: true
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) { sf.cancel(); e.accepted = true; }
            else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) { sf.goDown(); e.accepted = true; }
            else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) { sf.goUp(); e.accepted = true; }
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { sf.submit(); e.accepted = true; }
            else if (e.key === Qt.Key_Left && input.cursorPosition === 0 && input.selectedText === "") { sf.goLeft(); e.accepted = true; }
            else if (e.key === Qt.Key_Right && input.cursorPosition === input.text.length) { sf.goRight(); e.accepted = true; }
        }
        Txt { text: sf.placeholder; color: Theme.sub; font.pixelSize: 21; visible: !input.text; anchors.verticalCenter: parent.verticalCenter }
    }
}
