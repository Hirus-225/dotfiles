import Quickshell
import QtQuick

// Les quatre coins arrondis d'un écran. Un par écran, instancié par
// shell.qml à côté de la barre.
Scope {
    id: root

    required property var screen

    ScreenCorner { screen: root.screen; corner: "topLeft" }
    ScreenCorner { screen: root.screen; corner: "topRight" }
    ScreenCorner { screen: root.screen; corner: "bottomLeft" }
    ScreenCorner { screen: root.screen; corner: "bottomRight" }
}
