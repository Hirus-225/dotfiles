import Quickshell
import Quickshell.Hyprland
import QtQuick

// Config Hyprland en Lua : dispatch("workspace N") échoue au parsing.
// activate() passe par l'API typée et ignore le format de config — y compris
// pour la molette, qui choisit la cible dans la liste au lieu d'envoyer un
// « workspace e+1 ».
// Ne pas se fier a Hyprland.usingLua, qui renvoie false a tort.

// Un Item de la hauteur de la barre autour de la rangée : la molette doit
// prendre sur toute la hauteur, pas sur les 10 px des pastilles.
Item {
    id: root

    // L'écran de la barre qui porte ce module. Chaque barre ne montre que les
    // espaces de SON moniteur, et `active` (actif sur ce moniteur) plutôt que
    // `focused` (actif sur le moniteur qui a le focus) : sinon, sur deux
    // écrans, une seule barre aurait une pastille allumée.
    required property var screen
    readonly property var monitor: Hyprland.monitorFor(root.screen)

    // id > 0 : écarte les espaces spéciaux (scratchpad de Super+S, id
    // négatifs), qui ne se visitent pas par cette rangée.
    readonly property var shown: Hyprland.workspaces.values.filter(
        w => w.id > 0 && w.monitor === root.monitor)

    implicitWidth: row.implicitWidth
    implicitHeight: Theme.barHeight

    // Accumulateur de molette, même logique que la bulle de connectivité : le
    // pavé tactile envoie des deltas fins, on n'avance que par cran de 120.
    property int wheelAcc: 0

    function step(dir: int): void {
        const list = root.shown;
        if (list.length < 2) return;
        let i = list.findIndex(w => w.active);
        if (i < 0) i = 0;
        // Bornée, pas circulaire : arrivé au bout, la molette s'arrête.
        const next = Math.max(0, Math.min(list.length - 1, i + dir));
        if (next !== i) list[next].activate();
    }

    // --- L'indicateur qui glisse ----------------------------------------------
    // Les pastilles ne portent plus la couleur d'accent : un seul rectangle,
    // dessiné par-dessus, se DÉPLACE d'un espace à l'autre. Ses deux bords
    // s'animent séparément — le bord de tête part vite, le bord de queue suit
    // plus lentement — d'où l'étirement pendant le trajet, puis le resserrement
    // à l'arrivée.
    //
    // Les positions cibles sont CALCULÉES, pas lues sur les pastilles : leur
    // largeur s'anime elle aussi (10 ↔ 26), et lire leur x en cours
    // d'animation donnerait une cible qui bouge sous l'indicateur.
    readonly property int dotSize: 10
    readonly property int dotWide: 26
    readonly property int dotGap: 6

    readonly property int activeIndex: root.shown.findIndex(w => w.active)

    property real hlLeft: 0
    property real hlRight: root.dotWide
    property bool forward: true

    // Pas d'animation au premier placement : l'indicateur naît à sa place au
    // lieu de glisser depuis le premier espace.
    property bool animate: false

    function place(): void {
        if (root.activeIndex < 0) return;
        const l = root.activeIndex * (root.dotSize + root.dotGap);
        // Posé AVANT les cibles : les durées ci-dessous en dépendent, et une
        // Behavior lit sa durée au moment où l'animation démarre.
        root.forward = l >= root.hlLeft;
        root.hlLeft = l;
        root.hlRight = l + root.dotWide;
        // Armé après le PREMIER placement valide, pas à la construction : la
        // liste des espaces arrive de Hyprland en différé.
        if (!root.animate) Qt.callLater(() => { root.animate = true; });
    }

    onActiveIndexChanged: root.place()
    Component.onCompleted: root.place()

    Behavior on hlLeft {
        enabled: root.animate
        NumberAnimation { duration: root.forward ? 320 : 160; easing.type: Easing.OutCubic }
    }
    Behavior on hlRight {
        enabled: root.animate
        NumberAnimation { duration: root.forward ? 160 : 320; easing.type: Easing.OutCubic }
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        spacing: root.dotGap

        Repeater {
            model: root.shown

            Rectangle {
                required property var modelData

                // La pastille active garde sa largeur : c'est elle qui réserve
                // la place que l'indicateur vient recouvrir.
                width: modelData.active ? root.dotWide : root.dotSize
                height: root.dotSize
                radius: root.dotSize / 2
                color: modelData.urgent && !modelData.active ? Theme.alert : Theme.muted

                Behavior on width {
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                Behavior on color {
                    ColorAnimation { duration: 150 }
                }

                MouseArea {
                    anchors.fill: parent
                    // Cible plus haute que la pastille de 10 px : toute la barre.
                    anchors.topMargin: -(Theme.barHeight - parent.height) / 2
                    anchors.bottomMargin: -(Theme.barHeight - parent.height) / 2
                    cursorShape: Qt.PointingHandCursor
                    onClicked: modelData.activate()
                }
            }
        }
    }

    // Déclaré après la rangée, donc dessiné par-dessus. Un Rectangle ne prend
    // aucun événement : les clics traversent jusqu'aux pastilles.
    Rectangle {
        visible: root.activeIndex >= 0

        x: row.x + root.hlLeft
        width: root.hlRight - root.hlLeft
        height: root.dotSize
        anchors.verticalCenter: row.verticalCenter
        radius: root.dotSize / 2

        color: Theme.accent
    }

    // Molette sur toute la rangée, sans prendre les clics (ils restent aux
    // pastilles). Défilement vers le bas = espace suivant.
    WheelHandler {
        target: null
        onWheel: event => {
            root.wheelAcc += event.angleDelta.y;
            const notches = Math.trunc(root.wheelAcc / 120);
            if (notches === 0) return;
            root.wheelAcc -= notches * 120;
            root.step(notches > 0 ? -1 : 1);
        }
    }
}
