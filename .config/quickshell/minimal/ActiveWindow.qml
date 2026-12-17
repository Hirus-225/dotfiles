import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick

// Icône de l'application + titre de la fenêtre active. Bar.qml fixe la
// largeur (le titre s'arrête avant l'horloge) : c'est le TITRE qui s'élide,
// l'icône garde toujours sa place.
Item {
    id: root

    readonly property var toplevel: ToplevelManager.activeToplevel
    readonly property string icon: AppIcons.forApp(root.toplevel?.appId ?? "")

    readonly property int iconSize: 16
    readonly property int spacing: 8
    readonly property real iconSpace: iconImage.visible ? root.iconSize + root.spacing : 0

    implicitWidth: root.iconSpace + title.implicitWidth
    implicitHeight: Math.max(root.iconSize, title.implicitHeight)

    IconImage {
        id: iconImage

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        implicitSize: root.iconSize
        visible: root.icon !== ""
        source: root.icon
        asynchronous: true
    }

    StyledText {
        id: title

        anchors.left: parent.left
        anchors.leftMargin: root.iconSpace
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.width - root.iconSpace)

        text: root.toplevel?.title || "Bureau"
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignLeft
    }
}
