import QtQuick

// Les actions d'alimentation du lanceur, en une rangée de tuiles. Comme les
// autres vues, elle ne décide rien : elle montre `model`, tient la sélection
// (`currentIndex`, `count`) et demande. La règle de confirmation et les
// commandes restent dans LauncherPopup.qml et Launcher.qml.
ListView {
    id: root

    // Identifiant de l'action armée, en attente d'une seconde validation.
    property string confirming: ""

    signal picked(int index)        // la souris a changé la sélection
    signal activated(int index)

    readonly property real cell: (width - 4 * spacing) / 5

    implicitHeight: 136
    orientation: ListView.Horizontal
    spacing: 10
    interactive: false
    keyNavigationEnabled: false     // le champ de recherche s'en charge

    delegate: Rectangle {
        id: tile

        required property var modelData
        required property int index

        readonly property bool selected: ListView.isCurrentItem
        // `?.` : au changement d'onglet, la vue reçoit un instant les lignes
        // de l'onglet quitté, sans action.
        readonly property bool armed:
            root.confirming !== "" && root.confirming === tile.modelData.action?.id

        width: root.cell
        height: root.height
        radius: 14

        color: tile.armed    ? Theme.alert
             : tile.selected ? Theme.fgHover
                             : Theme.fgSurface
        border.width: tile.selected && !tile.armed ? 2 : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: 120 } }

        Column {
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56
                height: 56
                radius: width / 2
                color: tile.armed    ? "transparent"
                     : tile.selected ? Theme.accent
                                     : Theme.fgSurface
                Behavior on color { ColorAnimation { duration: 120 } }

                StyledText {
                    anchors.centerIn: parent
                    text: tile.modelData.glyph
                    font.pixelSize: 26
                    color: tile.armed    ? Theme.bg
                         : tile.selected ? Theme.accentFg
                                         : Theme.fg
                }
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.armed ? "Confirmer ?" : tile.modelData.title
                color: tile.armed ? Theme.bg : Theme.fg
                font.bold: tile.selected
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            // Sur mouvement et pas à l'entrée : une tuile qui apparaît sous un
            // curseur immobile ne doit pas voler la sélection au clavier.
            onPositionChanged: if (root.currentIndex !== tile.index) root.picked(tile.index)
            onClicked: root.activated(tile.index)
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.count === 0
        text: "Aucun résultat"
        color: Theme.fgDim
    }
}
