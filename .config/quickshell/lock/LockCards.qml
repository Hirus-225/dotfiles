import Quickshell
import Quickshell.Io
import QtQuick

// Cartes du verrou : boutons d'alimentation (communs avec l'écran de connexion),
// lecteur (Media.qml et MediaCard.qml sont ceux de la barre,
// par lien) et nombre de notifications en attente.
//
// Le NOMBRE seulement, ni titre ni appli : ce qui est affiché ici est lisible
// par quiconque passe devant l'écran verrouillé.
Column {
    id: root

    property var ctx
    spacing: 12

    PowerRow {
        width: parent.width
        ctx: root.ctx
    }

    Loader {
        width: parent.width
        active: Media.active
        visible: active
        sourceComponent: MediaCard {}
    }

    // Écrit par la barre (minimal/Notifs.qml), qui est le serveur de
    // notifications. Fichier absent : la ligne ne s'affiche pas.
    property int count: 0
    property int atLock: -1   // nombre au moment du verrouillage
    readonly property int fresh: Math.max(0, root.count - Math.max(0, root.atLock))

    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/qs-notifs-count"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const n = parseInt(text());
            if (isNaN(n)) return;
            if (root.atLock < 0) root.atLock = n;
            // Une notification lue ou expirée baisse la référence.
            root.atLock = Math.min(root.atLock, n);
            root.count = n;
        }
    }

    Rectangle {
        visible: root.count > 0
        width: parent.width
        height: 44
        radius: 12
        color: Theme.fgSurface
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 12
            StyledText {
                text: "\u{F009A}"   // md-bell
                color: root.fresh > 0 ? Theme.accent : Theme.fgVariant
                font.pixelSize: 16
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.count + (root.count > 1 ? " notifications" : " notification")
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.fresh > 0
                text: root.fresh + (root.fresh > 1 ? " nouvelles" : " nouvelle")
                color: Theme.accent
            }
        }
    }
}
