import QtQuick
import qs

// Always plain: what comes from outside (a notification, a window's title, a Wi-Fi name, a song) must never
// be read as markup, which could load a picture from the internet or dress up as something else.
// Daimler's own formatted text sets textFormat: Text.StyledText itself.
Text {
    textFormat: Text.PlainText
    color: Theme.text
    font.family: Theme.font
    font.pixelSize: 14
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
