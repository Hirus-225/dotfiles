import QtQuick

// Barre de niveau fine, partagée par la batterie et les mesures.
Rectangle {
    id: gauge

    property real value: 0
    property color tint: Theme.accent

    height: 4
    radius: 2
    color: Theme.fgLine

    Rectangle {
        width: parent.width * Math.max(0, Math.min(1, gauge.value))
        height: parent.height
        radius: parent.radius
        color: gauge.tint

        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 150 } }
    }
}
