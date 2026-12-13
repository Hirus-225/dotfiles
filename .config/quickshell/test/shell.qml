import Quickshell
import QtQuick

// Test minimal : `qs -c test`. Vérifie que Quickshell, Wayland et la police
// répondent, sans rien de la vraie config.
ShellRoot {
    PanelWindow {
        anchors { top: true; left: true; right: true }
        implicitHeight: 40
        color: "transparent"

        Text {
            anchors.centerIn: parent
            text: "Hello Quickshell"
            color: "white"
            font.pixelSize: 16
        }
    }
}
