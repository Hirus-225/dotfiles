import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects

// Motif commun des trois bulles de la barre (ControlCenter, CalendarPopup,
// TrayMenu) : une surface PLEIN ÉCRAN transparente dont la bulle n'est qu'un
// enfant. C'est ce qui donne la fermeture au clic extérieur sans surveiller un
// « dehors » : tout l'écran appartient déjà à la fenêtre, et la zone hors de
// la bulle est une simple MouseArea de rejet.
//
// Conséquence assumée : une bulle ouverte capte tous les clics de l'écran, et
// celui qui la referme n'atteint pas l'application dessous (comme macOS). Elle
// comprend la barre : le second clic sur l'horloge, la bulle ou le tiroir
// tombe sur la zone de rejet et referme — d'où `active = true` et jamais une
// bascule dans Bar.qml.
//
// Ce que la bulle fixe : silhouette (fond, rayon, filet, ombre), position
// verticale sous la barre, animations d'ouverture, de fermeture et de
// hauteur. Ce que chaque fichier fixe : sa position horizontale (`bubbleX`),
// sa taille, son contenu.
PanelWindow {
    id: root

    // Émis quand la bulle a FINI de se refermer : Bar.qml détruit alors la
    // fenêtre (LazyLoader.active = false). Pour fermer, on appelle close(),
    // jamais dismissed() directement — la sortie ne serait pas animée.
    signal dismissed()

    // --- Ouverture et fermeture animées -------------------------------------
    // La bulle naît fermée et s'ouvre aussitôt : elle glisse depuis la barre
    // en grandissant légèrement et en apparaissant. La fermeture joue le
    // mouvement inverse, plus court, et la fenêtre n'est détruite qu'ensuite.
    //
    // `closing` est posé AVANT `opened` : les durées et courbes en dépendent,
    // et une Behavior les lit au moment où son animation démarre.
    property bool opened: false
    property bool closing: false

    readonly property int openDuration: 220
    readonly property int closeDuration: 140

    function close(): void {
        if (root.closing) return;
        root.closing = true;
        root.opened = false;
        closeTimer.start();
    }

    Component.onCompleted: root.opened = true

    Timer {
        id: closeTimer

        interval: root.closeDuration
        onTriggered: root.dismissed()
    }

    // Contenu de la bulle. Ajouté après l'absorbeur de clics, donc au-dessus.
    default property alias bubbleContent: bubble.data

    property real bubbleWidth: 0
    property real bubbleHeight: 0

    // Centrée par défaut ; chaque bulle la redéfinit si besoin. Lue ici en
    // coordonnées de la fenêtre, qui couvre l'écran.
    property real bubbleX: (root.width - bubble.width) / 2

    readonly property alias bubble: bubble

    WlrLayershell.layer: WlrLayer.Overlay

    // OnDemand : le clavier n'est donné qu'au clic dans la surface, jamais
    // pris à l'ouverture. Il sert à deux choses : Échap pour refermer, et le
    // champ de mot de passe du menu Wi-Fi.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    anchors { top: true; bottom: true; left: true; right: true }

    // La bulle flotte, elle ne décale rien : la zone réservée reste celle de
    // la barre.
    exclusionMode: ExclusionMode.Ignore

    color: "transparent"

    // Zone de rejet : tout l'écran, sous la bulle. Porte aussi Échap : un
    // TextInput qui gère déjà Échap (menu Wi-Fi) l'accepte, donc l'événement
    // n'arrive pas jusqu'ici et annule la saisie sans fermer le panneau.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        focus: true

        onClicked: root.close()
        Keys.onEscapePressed: root.close()
    }

    // --- Ombre portée -----------------------------------------------------------
    // RectangularShadow et pas MultiEffect : il calcule l'ombre d'un
    // rectangle arrondi directement, sans recopier la bulle et son contenu
    // dans une texture à chaque survol ou défilement.
    //
    // Sœur de la bulle et non enfant : la bulle coupe (clip) tout ce qui
    // dépasse de ses bords, l'ombre y serait invisible. Elle recopie donc la
    // géométrie de la bulle et ses trois animations — fondu, échelle,
    // glissement — pour bouger d'un seul bloc avec elle.
    RectangularShadow {
        x: bubble.x
        y: bubble.y
        width: bubble.width
        height: bubble.height

        transformOrigin: Item.Top
        opacity: bubble.opacity
        scale: bubble.scale
        transform: Translate { y: slide.y }

        radius: bubble.radius
        offset.y: Theme.shadowOffsetY
        blur: Theme.shadowBlur
        color: Theme.shadowColor
    }

    Rectangle {
        id: bubble

        y: Theme.barHeight + Theme.popupGap
        x: root.bubbleX

        implicitWidth: root.bubbleWidth
        implicitHeight: root.bubbleHeight

        // C'est la BOÎTE qui s'ouvre, le contenu apparaît d'un coup. Sans
        // clip, il déborderait sous le bord pendant l'animation.
        clip: true

        Behavior on implicitHeight {
            NumberAnimation { duration: 140; easing.type: Easing.OutQuad }
        }

        // Grandit depuis son bord HAUT, celui qui touche la barre.
        transformOrigin: Item.Top

        opacity: root.opened ? 1 : 0
        scale: root.opened ? 1 : 0.94

        transform: Translate {
            id: slide
            y: root.opened ? 0 : -10

            Behavior on y {
                NumberAnimation {
                    duration: root.closing ? root.closeDuration : root.openDuration
                    easing.type: root.closing ? Easing.InCubic : Easing.OutCubic
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: root.closing ? root.closeDuration : root.openDuration
                easing.type: root.closing ? Easing.InCubic : Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: root.closing ? root.closeDuration : root.openDuration
                easing.type: root.closing ? Easing.InCubic : Easing.OutCubic
            }
        }

        color: Theme.surfaceRaised
        radius: Theme.popupRadius
        border.width: 1
        border.color: Theme.border

        // Absorbe les clics tombés dans la bulle. Sans elle ils traverseraient
        // jusqu'à la zone de rejet et refermeraient la bulle avant que la
        // cible visée ait reçu quoi que ce soit.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
        }
    }
}
