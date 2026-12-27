import QtQuick

// Rappel de touche cliquable, au pied d'une fenêtre centrée (Modal.qml).
StyledText {
    id: root

    property bool available: true
    signal triggered()

    font.pixelSize: Theme.fontSize - 2
    color: !available ? Theme.fgFaint : hover.hovered ? Theme.fg : Theme.fgSecondary

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: root.available; onTapped: root.triggered() }
}
