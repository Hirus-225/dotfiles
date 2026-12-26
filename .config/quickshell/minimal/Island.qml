import Quickshell
import Quickshell.Widgets
import QtQuick

// L'îlot central : la pastille de l'horloge, qui se transforme. Trois modes,
// par ordre de priorité :
//
//   osd    — volume, luminosité ou clavier vient de changer (Osd.qml) ;
//   media  — le lecteur : pochette, titre, artiste, commandes, avancement
//            (Media.qml). Ouvert au survol de la petite pochette à gauche de
//            l'horloge, ou 3 s à chaque changement de morceau ;
//   clock  — l'horloge, précédée de la petite pochette si un lecteur existe.
//
// La transformation : la pastille change de largeur avec un léger dépassement
// (OutBack), pendant que les contenus se croisent en fondu et en échelle. Les
// trois existent en permanence, superposés : rien n'est construit ni détruit
// à chaque changement de mode.
Rectangle {
    id: root

    // Clic sur l'horloge. L'îlot ne connaît pas le calendrier : c'est Bar.qml
    // qui décide de ce que le clic ouvre.
    signal clicked()

    // Clic sur les mini-vignettes du tiroir (Shelf.qml). Même découpage.
    signal shelfClicked()

    // --- Le mode ----------------------------------------------------------------
    // `expanded` est l'INTENTION de voir le lecteur (survol de la pochette) ;
    // le mode n'y obéit que si un lecteur existe encore.
    property bool expanded: false

    readonly property string mode:
          Osd.shown                                        ? "osd"
        : Media.active && (root.expanded || Media.peeking) ? "media"
                                                           : "clock"

    // Le survol ouvre depuis la pochette seule, pas depuis toute la pastille :
    // sinon passer sur l'horloge pour ouvrir le calendrier la ferait
    // disparaître sous le curseur. Une fois ouvert, l'îlot reste ouvert tant
    // que le curseur est DESSUS, et se referme 400 ms après sa sortie — de quoi
    // traverser le bord sans que tout se replie.
    HoverHandler {
        id: islandHover
        onHoveredChanged: {
            if (hovered) {
                collapseTimer.stop();
                // Survoler l'aperçu d'un changement de morceau le retient
                // ouvert, au lieu de le laisser se refermer sous le curseur.
                if (root.mode === "media") root.expanded = true;
            } else if (root.expanded) {
                collapseTimer.restart();
            }
        }
    }

    Timer {
        id: collapseTimer
        interval: 400
        onTriggered: root.expanded = false
    }

    // Déclare cet îlot comme spectateur du lecteur : la position n'est
    // rafraîchie que tant qu'au moins un îlot l'affiche (Media.viewers).
    readonly property bool showingMedia: root.mode === "media"
    onShowingMediaChanged: Media.viewers += root.showingMedia ? 1 : -1
    Component.onDestruction: if (root.showingMedia) Media.viewers--

    function contentWidth(): real {
        switch (root.mode) {
        case "osd":   return osdRow.implicitWidth;
        case "media": return mediaRow.implicitWidth;
        default:      return clockRow.implicitWidth;
        }
    }

    implicitHeight: Theme.pillHeight
    implicitWidth: root.contentWidth() + 2 * Theme.pillPadding

    radius: height / 2
    color: Theme.pillColor

    // Le contenu sortant reste plus large que la pastille pendant qu'elle se
    // resserre : sans clip, il déborderait sur le fond d'écran.
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    }

    // Fondu + échelle communs aux trois contenus.
    component Face: Row {
        required property string name
        readonly property bool current: root.mode === name

        anchors.centerIn: parent
        spacing: 10

        opacity: current ? 1 : 0
        scale: current ? 1 : 0.85
        // Un contenu effacé ne doit pas intercepter les clics du contenu
        // visible qui est dessous.
        enabled: current

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    // Pochette ronde, avec le glyphe de note en repli (pas de pochette, ou
    // pas encore chargée). Image asynchrone : une URL https (Spotify) ne doit
    // pas bloquer la barre.
    component Art: ClippingRectangle {
        id: art

        property int size: 18

        width: size
        height: size
        radius: size / 2
        color: Theme.fgLine

        Image {
            id: artImage
            anchors.fill: parent
            source: Media.artUrl
            sourceSize.width: art.size * 2
            sourceSize.height: art.size * 2
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
        }

        StyledText {
            anchors.centerIn: parent
            visible: artImage.status !== Image.Ready
            text: "\u{F075A}"   // md-music
            color: Theme.accent
            font.pixelSize: art.size - 6
        }
    }

    // Bouton de commande. Cible de 24 px pour le pavé tactile, plus large que
    // le glyphe. Composant local : il n'a pas de sens hors de l'îlot.
    component MediaButton: Item {
        id: button

        property string glyph
        property bool available: true
        property bool accent: false
        signal triggered()

        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24

        StyledText {
            anchors.centerIn: parent
            text: button.glyph
            font.pixelSize: Theme.fontSize + 2
            color: !button.available ? Theme.fgFaint
                 : button.accent     ? Theme.accent
                                     : Theme.fg
            opacity: zone.containsMouse || !button.available ? 1 : 0.8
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

    // --- Horloge -----------------------------------------------------------------
    Face {
        id: clockRow
        name: "clock"

        // La petite pochette : signale qu'un lecteur existe, et c'est elle
        // qu'on survole pour ouvrir le lecteur. Atténuée en pause.
        Art {
            anchors.verticalCenter: parent.verticalCenter
            visible: Media.active
            opacity: Media.playing ? 1 : 0.5

            Behavior on opacity { NumberAnimation { duration: 150 } }

            HoverHandler {
                onHoveredChanged: if (hovered) root.expanded = true
            }
        }

        Clock {
            anchors.verticalCenter: parent.verticalCenter
            onClicked: root.clicked()
        }

        // Ce que contient le tiroir : les deux derniers fichiers et le compte.
        // Vide, rien : la Row ignore un enfant invisible.
        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: Shelf.items.length > 0
            width: shelfRow.implicitWidth
            height: 18

            Row {
                id: shelfRow
                spacing: 6

                Row {
                    spacing: -5

                    Repeater {
                        model: ScriptModel {
                            values: Shelf.items.slice(0, 2)
                            objectProp: "id"
                        }

                        ShelfThumb {
                            required property var modelData
                            item: modelData
                            width: 18
                            height: 18
                            radius: 5
                        }
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Shelf.items.length
                    color: Theme.fgVariant
                }
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shelfClicked()
            }
        }
    }

    // --- OSD ---------------------------------------------------------------------
    Face {
        id: osdRow
        name: "osd"

        // Largeur figée : les glyphes de volume n'ont pas tous la même chasse,
        // et la barre ne doit pas glisser de 2 px à chaque palier.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.fontSize + 6
            horizontalAlignment: Text.AlignHCenter

            text: Osd.icon
            color: Osd.muted || (Osd.isState && !Osd.capsLock) ? Theme.fgDim : Theme.accent
            font.pixelSize: Theme.fontSize + 2

            Behavior on color { ColorAnimation { duration: 150 } }
        }

        // Verrouillage majuscule : un libellé à la place de la jauge et du
        // pourcentage. Même largeur totale, donc la pastille ne bouge pas.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: Osd.isState
            width: 140 + osdRow.spacing + percentWidth.width
            text: Osd.capsLock ? "Majuscules" : "Minuscules"
            color: Osd.capsLock ? Theme.fg : Theme.fgSecondary
            elide: Text.ElideRight
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Osd.isState
            width: 140
            height: 6
            radius: height / 2
            color: Theme.fgLine

            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.max(0, Math.min(1, Osd.value))
                color: Osd.muted ? Theme.fgDim : Theme.accent

                Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }

        // Largeur réservée pour « 100 % » : le nombre ne fait pas bouger la
        // barre en passant de 9 à 10 ou de 99 à 100.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Osd.isState
            width: percentWidth.width
            horizontalAlignment: Text.AlignRight

            text: Osd.muted ? "muet" : Math.round(Osd.value * 100) + "%"
            color: Osd.muted ? Theme.fgDim : Theme.fg
        }

        TextMetrics {
            id: percentWidth
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            text: "100%"
        }
    }

    // --- Lecteur -----------------------------------------------------------------
    Face {
        id: mediaRow
        name: "media"

        // Pochette + titre + artiste : un clic ramène l'application du lecteur
        // au premier plan, quand elle le permet.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Art {
                anchors.verticalCenter: parent.verticalCenter
                size: 20
            }

            // Largeurs plafonnées : un titre ne décide pas de la taille de la
            // barre. Au-delà, élision.
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 200)
                elide: Text.ElideRight
                text: Media.title
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Media.artist !== ""
                width: Math.min(implicitWidth, 130)
                elide: Text.ElideRight
                text: Media.artist
                color: Theme.fgSecondary
            }

            HoverHandler { cursorShape: Media.player?.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor }
            TapHandler { onTapped: Media.raise() }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            MediaButton {
                glyph: "\u{F04AE}"   // md-skip_previous
                available: Media.player?.canGoPrevious ?? false
                onTriggered: Media.previous()
            }
            MediaButton {
                glyph: Media.playing ? "\u{F03E4}" : "\u{F040A}"   // md-pause / md-play
                available: Media.player?.canTogglePlaying ?? false
                accent: true
                onTriggered: Media.togglePlaying()
            }
            MediaButton {
                glyph: "\u{F04AD}"   // md-skip_next
                available: Media.player?.canGoNext ?? false
                onTriggered: Media.next()
            }
        }
    }

    // --- Avancement du morceau ----------------------------------------------------
    // Un filet le long du bas de la pastille, en retrait des bords arrondis.
    // Masqué si le lecteur ne donne pas de durée.
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        anchors.left: parent.left
        anchors.leftMargin: root.radius
        anchors.right: parent.right
        anchors.rightMargin: root.radius
        height: 2
        radius: 1
        color: Theme.fgLine

        visible: Media.progress >= 0
        opacity: root.mode === "media" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Rectangle {
            height: parent.height
            radius: parent.radius
            width: parent.width * Math.max(0, Media.progress)
            color: Theme.accent

            Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
        }
    }
}
