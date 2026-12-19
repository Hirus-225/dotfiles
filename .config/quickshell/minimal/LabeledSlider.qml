import QtQuick

// Un curseur et sa valeur en clair. La valeur est à côté et non dedans :
// sur la piste, elle changerait de fond au passage du remplissage.
Item {
    id: root

    property alias slider: slider
    property string label

    implicitHeight: slider.implicitHeight

    Slider {
        id: slider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 52
    }
    StyledText {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.fgSecondary
    }
}
