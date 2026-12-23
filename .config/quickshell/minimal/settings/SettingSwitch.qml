import QtQuick
import qs

// Interrupteur. Il montre `checked`, lié au service, et ne le change jamais
// lui-même : il émet une demande.
Rectangle {
    id: root

    property bool checked: false
    signal toggled()

    width: 44
    height: 24
    radius: 12
    color: checked ? Theme.accent : Theme.muted
    border.width: activeFocus ? 2 : 0
    border.color: Theme.fg
    activeFocusOnTab: true
    Behavior on color { ColorAnimation { duration: 120 } }

    Rectangle {
        x: root.checked ? parent.width - width - 3 : 3
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        radius: 9
        color: root.checked ? Theme.accentFg : Theme.fg
        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }

    Keys.onSpacePressed: root.toggled()
    Keys.onReturnPressed: root.toggled()

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
