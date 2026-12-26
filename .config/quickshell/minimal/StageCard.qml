import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Une carte : les fenêtres d'un espace de travail, en miniature et à leur vraie
// place les unes par rapport aux autres. Leur image est prise UNE fois, à la
// sortie de la bande : en direct, deux fenêtres coûtaient 30 % d'un cœur.
//
// Choisie, la carte grandit jusqu'à recouvrir exactement les vraies fenêtres
// (`grow` de 0 à 1), puis s'efface : c'est elle qui fait la transition.
Item {
    id: card

    required property var modelData       // HyprlandWorkspace
    required property int index

    property bool shown: false            // sortie, ou rangée derrière le bord
    property bool selected: false         // visée au clavier
    property bool launched: false         // choisie
    property real maxWidth: 180
    property real maxHeight: 112
    property real reach: 0                // distance au bord de l'écran
    property real gap: 0                  // écart avec la carte suivante
    property real screenX: 0              // coin de l'écran, en coordonnées Hyprland
    property real screenY: 0
    property int openDuration: 260
    property int closeDuration: 160
    property int flightDuration: 300
    property int settleDelay: 400
    property int fadeDuration: 120

    readonly property bool hovered: zone.containsMouse
    readonly property bool lit: card.hovered || card.selected

    signal chosen()

    // --- Géométrie -----------------------------------------------------------
    // De l'arrière vers l'avant : mosaïque, flottantes, plein écran, et à rang
    // égal la plus récente devant.
    readonly property var windows: card.modelData.toplevels.values
        .filter(t => t.lastIpcObject?.size && !t.lastIpcObject.hidden)
        .sort((a, b) => card.rank(a) - card.rank(b)
            || b.lastIpcObject.focusHistoryID - a.lastIpcObject.focusHistoryID)

    function rank(t): int {
        return t.lastIpcObject.fullscreen > 0 ? 2 : t.lastIpcObject.floating ? 1 : 0;
    }

    // Le rectangle qui contient toutes les fenêtres : une calculatrice seule
    // remplit sa carte au lieu de flotter dans un écran vide.
    readonly property rect box: {
        if (card.windows.length === 0) return Qt.rect(0, 0, 1600, 1000);
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const t of card.windows) {
            const at = t.lastIpcObject.at, size = t.lastIpcObject.size;
            x0 = Math.min(x0, at[0]);
            y0 = Math.min(y0, at[1]);
            x1 = Math.max(x1, at[0] + size[0]);
            y1 = Math.max(y1, at[1] + size[1]);
        }
        return Qt.rect(x0, y0, x1 - x0, y1 - y0);
    }

    readonly property real restZoom: Math.min(card.maxWidth / card.box.width, card.maxHeight / card.box.height)
    readonly property real zoom: card.restZoom + (1 - card.restZoom) * card.grow

    width: card.box.width * card.restZoom
    height: card.box.height * card.restZoom

    // --- Envol ---------------------------------------------------------------
    property real grow: 0
    property point flight: Qt.point(0, 0)     // de la place de la carte à la vraie

    onLaunchedChanged: {
        if (!card.launched) { flightAnimation.stop(); card.grow = 0; body.opacity = 1; return; }
        const here = card.mapToItem(null, 0, 0);
        card.flight = Qt.point(card.box.x - card.screenX - here.x, card.box.y - card.screenY - here.y);
        flightAnimation.start();
    }

    SequentialAnimation {
        id: flightAnimation
        NumberAnimation { target: card; property: "grow"; to: 1; duration: card.flightDuration; easing.type: Easing.OutCubic }
        PauseAnimation { duration: card.settleDelay - card.flightDuration }
        NumberAnimation { target: body; property: "opacity"; to: 0; duration: card.fadeDuration }
    }

    // --- Entrée et sortie ----------------------------------------------------
    // En cascade à l'entrée, d'un seul bloc à la sortie.
    transform: Translate {
        x: card.shown ? 0 : -(card.width + 60)

        Behavior on x {
            SequentialAnimation {
                PauseAnimation { duration: card.shown ? Math.max(0, card.index) * 28 : 0 }
                NumberAnimation {
                    duration: card.shown ? card.openDuration : card.closeDuration
                    easing.type: card.shown ? Easing.OutCubic : Easing.InCubic
                }
            }
        }
    }

    Item {
        id: body

        x: card.grow * card.flight.x
        y: card.grow * card.flight.y
        width: card.box.width * card.zoom
        height: card.box.height * card.zoom

        transformOrigin: Item.Left
        scale: card.lit && !card.launched ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Repeater {
            // ScriptModel : la géométrie est relue à l'ouverture, une fenêtre
            // déjà affichée ne doit pas être recapturée pour autant.
            model: ScriptModel { values: card.windows }

            Item {
                id: thumb

                required property var modelData
                readonly property var geo: thumb.modelData.lastIpcObject

                x: (thumb.geo.at[0] - card.box.x) * card.zoom
                y: (thumb.geo.at[1] - card.box.y) * card.zoom
                width: thumb.geo.size[0] * card.zoom
                height: thumb.geo.size[1] * card.zoom

                RectangularShadow {
                    anchors.fill: parent
                    radius: face.radius
                    offset.y: Theme.shadowOffsetY / 2
                    blur: Theme.shadowBlur * 0.7
                    color: Theme.shadowColor
                }

                ClippingRectangle {
                    id: face

                    anchors.fill: parent
                    radius: 8 + (Theme.screenCornerRadius - 8) * card.grow
                    color: Theme.surfaceRaised
                    contentUnderBorder: true
                    border.width: card.lit && !card.launched ? 2 : 1
                    border.color: card.lit && !card.launched ? Theme.accent : Theme.border

                    ScreencopyView {
                        anchors.fill: parent
                        captureSource: thumb.modelData.wayland

                        // Réduite huit fois, l'image scintillerait : un
                        // passage par une texture à niveaux (mipmap) la lisse.
                        // En vol, l'image d'origine, nette à taille réelle.
                        layer.enabled: card.grow === 0
                        layer.smooth: true
                        layer.mipmap: true
                        layer.textureSize: Qt.size(Math.ceil(thumb.geo.size[0] / 2), Math.ceil(thumb.geo.size[1] / 2))
                    }
                }
            }
        }

        // --- Étiquettes ----------------------------------------------------------
        // À cheval sur le bas de la carte : les applications à gauche, le
        // numéro de l'espace à droite (celui de Super+chiffre).
        Row {
            id: apps

            x: 8
            y: card.height - 15
            spacing: -6
            opacity: card.launched ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 80 } }

            Repeater {
                model: [...new Set(card.windows.map(t => t.wayland?.appId || t.lastIpcObject.class || "?"))].slice(0, 3)

                Item {
                    id: app

                    required property string modelData
                    readonly property string icon: AppIcons.forApp(app.modelData)

                    width: 28
                    height: 28

                    IconImage {
                        anchors.fill: parent
                        visible: app.icon !== ""
                        source: app.icon
                        asynchronous: true
                    }

                    // Pas d'icône : l'initiale, comme au survol des points de la barre.
                    Rectangle {
                        anchors.centerIn: parent
                        visible: app.icon === ""
                        width: 24
                        height: 24
                        radius: 7
                        color: Theme.surfaceRaised
                        border.width: 1
                        border.color: Theme.border

                        StyledText {
                            anchors.centerIn: parent
                            text: app.modelData.split(".").pop().charAt(0).toUpperCase()
                            color: Theme.accent
                        }
                    }
                }
            }
        }

        Rectangle {
            // Carte étroite : après les icônes, jamais dessus.
            x: Math.max(card.width - width - 8, apps.x + apps.width + 2)
            y: card.height - 10
            width: 20
            height: 20
            radius: 10
            color: card.modelData.urgent ? Theme.alert : card.lit ? Theme.accent : Theme.surfaceRaised
            border.width: 1
            border.color: card.lit ? Theme.accent : Theme.border
            opacity: card.launched ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 80 } }

            StyledText {
                anchors.centerIn: parent
                text: card.modelData.id
                font.pixelSize: Theme.fontSize - 2
                color: card.lit || card.modelData.urgent ? Theme.accentFg : Theme.fg
            }
        }
    }

    // Plus large que la carte : jusqu'au bord de l'écran, où l'on pousse la
    // souris sans viser, et sans trou avec les voisines, où un clic à peine à
    // côté refermerait la bande.
    MouseArea {
        id: zone

        x: -card.reach
        y: -card.gap / 2 + 7
        width: card.reach + card.maxWidth
        height: card.height + card.gap

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.chosen()
    }
}
