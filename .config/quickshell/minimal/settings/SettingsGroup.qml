import QtQuick
import qs

// Carte de réglages : un titre, une aide facultative, des lignes.
Column {
    id: root

    property string title: ""
    property string hint: ""
    default property alias rows: body.data

    width: parent?.width ?? 0
    spacing: 8

    StyledText {
        visible: text !== ""
        leftPadding: 4
        text: root.title
        font.bold: true
        color: Theme.accent
    }

    Rectangle {
        width: parent.width
        height: body.height
        radius: 12
        color: Theme.fgSurface

        Column {
            id: body
            width: parent.width
        }
    }

    StyledText {
        visible: text !== ""
        width: parent.width
        leftPadding: 4
        text: root.hint
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSize - 2
        color: Theme.fgSecondary
    }
}
