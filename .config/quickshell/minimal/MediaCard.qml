import Quickshell.Widgets
import QtQuick

// Carte du lecteur dans le centre de contrôle : pochette, titre, artiste,
// commandes et avancement (cliquable pour se déplacer dans le morceau).
// Même source que l'îlot (Media.qml) : les deux montrent toujours le même
// lecteur.
//
// Elle compte comme un « spectateur » de Media tant qu'elle existe : la
// position n'est rafraîchie qu'à cette condition (voir Media.viewers).
Rectangle {
    id: root

    implicitHeight: 92
    radius: 12
    color: Theme.fgSurface

    Component.onCompleted: Media.viewers++
    Component.onDestruction: Media.viewers--

    function fmt(us: real): string {
        // MPRIS compte en secondes côté Quickshell.
        const s = Math.max(0, Math.floor(us));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // --- Pochette -----------------------------------------------------------
    ClippingRectangle {
        id: art

        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.top: parent.top
        anchors.topMargin: 12
        width: 52
        height: 52
        radius: 8
        color: Theme.fgLine

        Image {
            id: artImage
            anchors.fill: parent
            source: Media.artUrl
            sourceSize.width: 104
            sourceSize.height: 104
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
        }

        StyledText {
            anchors.centerIn: parent
            visible: artImage.status !== Image.Ready
            text: "\u{F075A}"   // md-music
            color: Theme.accent
            font.pixelSize: 22
        }

        HoverHandler { cursorShape: Media.player?.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { onTapped: Media.raise() }
    }

    // --- Titre et artiste ---------------------------------------------------
    Column {
        anchors.left: art.right
        anchors.leftMargin: 12
        anchors.right: controls.left
        anchors.rightMargin: 8
        anchors.verticalCenter: art.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: Media.title
            elide: Text.ElideRight
            font.bold: true
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            text: Media.artist
            elide: Text.ElideRight
            color: Theme.fgSecondary
        }
    }

    // --- Commandes ----------------------------------------------------------
    component Button: Item {
        id: button

        property string glyph
        property bool available: true
        property bool accent: false
        signal triggered()

        width: 28
        height: 28

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: button.accent && button.available ? Theme.accent
                 : zone.containsMouse && button.available ? Theme.fgHover
                 : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        StyledText {
            anchors.centerIn: parent
            text: button.glyph
            font.pixelSize: Theme.fontSize + 3
            color: !button.available ? Theme.fgFaint
                 : button.accent     ? Theme.accentFg
                                     : Theme.fg
        }

        MouseArea {
            id: zone
            anchors.fill: parent
            enabled: button.available
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.triggered()
        }
    }

    Row {
        id: controls

        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: art.verticalCenter
        spacing: 2

        Button {
            glyph: "\u{F04AE}"   // md-skip_previous
            available: Media.player?.canGoPrevious ?? false
            onTriggered: Media.previous()
        }
        Button {
            glyph: Media.playing ? "\u{F03E4}" : "\u{F040A}"   // md-pause / md-play
            available: Media.player?.canTogglePlaying ?? false
            accent: true
            onTriggered: Media.togglePlaying()
        }
        Button {
            glyph: "\u{F04AD}"   // md-skip_next
            available: Media.player?.canGoNext ?? false
            onTriggered: Media.next()
        }
    }

    // --- Avancement ---------------------------------------------------------
    // Masqué sans durée connue (flux radio). Cliquer place la lecture, si le
    // lecteur accepte qu'on se déplace.
    Item {
        id: progress

        visible: Media.progress >= 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 8
        height: 14

        readonly property bool canSeek: Media.player?.canSeek ?? false

        StyledText {
            id: elapsed
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.fmt(Media.player?.position ?? 0)
            color: Theme.fgSecondary
            font.pixelSize: Theme.fontSize - 2
        }

        StyledText {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.fmt(Media.player?.length ?? 0)
            color: Theme.fgSecondary
            font.pixelSize: Theme.fontSize - 2
        }

        Rectangle {
            id: track
            anchors.left: elapsed.right
            anchors.right: total.left
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: Theme.fgLine

            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.max(0, Media.progress)
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
            }

            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -6
                anchors.bottomMargin: -6
                enabled: progress.canSeek
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    const p = Media.player;
                    if (!p) return;
                    p.position = Math.max(0, Math.min(1, mouse.x / track.width)) * p.length;
                }
            }
        }
    }
}
