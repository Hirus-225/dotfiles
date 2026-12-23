import QtQuick
import qs

Rectangle {
    id: root

    property string text: ""
    property bool primary: false
    signal clicked()

    width: label.implicitWidth + 28
    height: 32
    radius: 9
    color: primary ? Theme.accent : hover.hovered ? Theme.fgLine : Theme.fgHover
    opacity: !enabled ? 0.45 : primary && hover.hovered ? 0.88 : 1
    border.width: activeFocus ? 2 : 0
    border.color: Theme.fg
    activeFocusOnTab: true

    StyledText {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.primary ? Theme.accentFg : Theme.fg
    }

    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.clicked() }
}
