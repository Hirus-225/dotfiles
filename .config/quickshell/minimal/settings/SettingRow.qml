import QtQuick
import qs

// Une ligne : libellé (et détail) à gauche, commande à droite.
Item {
    id: root

    property string label: ""
    property string detail: ""
    property color detailColor: Theme.fgSecondary
    property string icon: ""
    property bool available: true
    default property alias control: slot.data

    width: parent?.width ?? 0
    height: Math.max(54, texts.height + 20, slot.height + 16)
    enabled: available
    opacity: available ? 1 : 0.45

    Rectangle {
        visible: root.y > 0
        x: 16
        width: parent.width - 32
        height: 1
        color: Theme.fgSurface
    }

    StyledText {
        id: glyph
        visible: text !== ""
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        font.pixelSize: Theme.fontSize + 5
    }

    Column {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: root.icon !== "" ? 48 : 16
        anchors.right: slot.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            elide: Text.ElideRight
            text: root.label
        }
        StyledText {
            visible: text !== ""
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.detail
            font.pixelSize: Theme.fontSize - 2
            color: root.detailColor
        }
    }

    Row {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
