import Quickshell
import Quickshell.Wayland
import QtQuick

// Le centre de notifications : l'historique, ouvert par la cloche de la
// bulle de connectivité (ou par `qs ipc -c minimal call panels notifications`).
// Remplace le panneau de swaync. Même silhouette que les autres bulles
// (Popup.qml), alignée à droite comme le centre de contrôle.
Popup {
    id: root

    WlrLayershell.namespace: "quickshell-notification-center"

    bubbleWidth: 440
    bubbleHeight: content.implicitHeight + 2 * content.anchors.margins
    bubbleX: root.width - bubble.width - 8

    // Les bulles se cachent tant que le centre est ouvert : elles feraient
    // doublon avec la liste, juste dessous.
    Component.onCompleted: Notifs.centerOpen++
    Component.onDestruction: Notifs.centerOpen--

    readonly property int maxListHeight: 560

    Column {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16

        spacing: 12

        // --- En-tête : titre, Ne pas déranger, Tout effacer ---------------------
        Item {
            width: parent.width
            height: 30

            StyledText {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                font.pixelSize: Theme.fontSize + 2
                font.bold: true
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Ne pas déranger : pastille qui s'allume en accent.
                Rectangle {
                    width: dndRow.implicitWidth + 20
                    height: 28
                    radius: 14
                    color: Notifs.dnd ? Theme.accent
                         : dndHover.hovered ? Theme.fgHover : Theme.fgSurface
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        id: dndRow
                        anchors.centerIn: parent
                        spacing: 6

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"   // md-bell_off / md-bell
                            color: Notifs.dnd ? Theme.accentFg : Theme.fgSecondary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Ne pas déranger"
                            font.pixelSize: Theme.fontSize - 1
                            color: Notifs.dnd ? Theme.accentFg : Theme.fgSecondary
                        }
                    }

                    HoverHandler { id: dndHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Notifs.setDnd(!Notifs.dnd) }
                }

                // Tout effacer : seulement s'il y a quelque chose à effacer.
                Rectangle {
                    visible: Notifs.list.length > 0
                    width: clearLabel.implicitWidth + 20
                    height: 28
                    radius: 14
                    color: clearHover.hovered ? Theme.fgHover : Theme.fgSurface
                    Behavior on color { ColorAnimation { duration: 120 } }

                    StyledText {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Tout effacer"
                        font.pixelSize: Theme.fontSize - 1
                        color: clearHover.hovered ? Theme.fg : Theme.fgSecondary
                    }

                    HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Notifs.clearAll() }
                }
            }
        }

        // --- Liste ---------------------------------------------------------------
        ListView {
            id: list

            width: parent.width
            height: Math.min(contentHeight, root.maxListHeight)
            visible: count > 0
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel { values: Notifs.list }

            delegate: NotificationCard {
                required property var modelData

                width: ListView.view.width
                notification: modelData
            }

            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 120 }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 160; easing.type: Easing.OutCubic }
            }
        }

        // --- Rien à montrer ------------------------------------------------------
        Column {
            width: parent.width
            visible: list.count === 0
            topPadding: 16
            bottomPadding: 16
            spacing: 6

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"
                font.pixelSize: 28
                color: Theme.fgFaint
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Aucune notification"
                color: Theme.fgSecondary
            }
        }
    }
}
