import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

// La bande de cartes d'un écran (état partagé dans Stage.qml) : un bord
// sensible, toujours là mais large de 2 px, et la bande elle-même, qui n'existe
// que sortie (LazyLoader).
Scope {
    id: root

    required property var screen

    readonly property var monitor: Hyprland.monitorFor(root.screen)

    // Les autres espaces de cet écran, dans l'ordre des points de la barre.
    // Vides ou spéciaux (Super+S) : rien à montrer.
    readonly property var spaces: Hyprland.workspaces.values.filter(w =>
        w.id > 0 && !w.active && w.monitor === root.monitor && w.toplevels.values.length > 0)

    readonly property bool opened: Stage.openScreen === root.screen?.name
    onOpenedChanged: if (root.opened) strip.active = true

    // --- Le bord sensible --------------------------------------------------------
    // Couche « top » et pas « overlay » : une fenêtre en plein écran passe
    // devant, donc un jeu ou une vidéo ne sort jamais la bande par accident.
    PanelWindow {
        id: edge

        screen: root.screen
        anchors { left: true; top: true; bottom: true }
        margins.top: Theme.barHeight
        implicitWidth: 2

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-stage-edge"
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        // La bande vient de se retirer de sous un pointeur resté au bord :
        // Hyprland annonce une entrée, mais personne n'a rien demandé. On attend
        // que la souris parte et revienne.
        property double goneAt: 0
        property bool stale: false

        HoverHandler {
            id: edgeHover
            onHoveredChanged: {
                edge.stale = hovered && Date.now() - edge.goneAt < 300;
                Stage.edgeHovered = hovered;
            }
        }

        // Il faut s'y arrêter un instant : le frôler ne suffit pas.
        Timer {
            running: edgeHover.hovered && !edge.stale && !root.opened && root.spaces.length > 0
            interval: 120
            onTriggered: Stage.openOn(root.screen.name, false)
        }
    }

    // --- La bande ----------------------------------------------------------------
    LazyLoader {
        id: strip

        active: false

        PanelWindow {
            id: win

            readonly property int openDuration: 260
            readonly property int closeDuration: 160

            // L'envol d'une carte. Hyprland ne change d'espace qu'une fois la
            // carte presque à sa taille : plus tôt, on verrait la même fenêtre
            // deux fois. La carte attend ensuite que son glissement à lui soit
            // fini (« workspaces » dans animations.lua) avant de s'effacer.
            readonly property int flightDuration: 300
            readonly property int switchDelay: 150
            readonly property int settleDelay: 400
            readonly property int fadeDuration: 120

            property bool born: false
            property var cards: []            // figées pendant l'envol
            property var launching: null      // l'espace choisi
            property int selected: -1

            // Sortie, et rien encore de choisi.
            readonly property bool choosing: win.born && root.opened && win.launching === null

            screen: root.screen
            anchors { top: true; bottom: true; left: true; right: true }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-stage"
            WlrLayershell.keyboardFocus: Stage.keyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            // La fenêtre couvre l'écran pour l'envol des cartes, mais ne prend
            // la souris que sur sa colonne. Au clavier, partout : un clic à côté
            // referme. En partant, nulle part.
            mask: !win.choosing ? nowhere : Stage.keyboard ? null : columnZone
            Region { id: nowhere }
            Region {
                id: columnZone
                y: Theme.barHeight
                width: column.x + win.cardWidth + 22
                height: win.height - Theme.barHeight
            }

            // --- Vie -----------------------------------------------------------
            Component.onCompleted: {
                win.cards = root.spaces;
                win.born = true;
                if (Stage.keyboard) win.selectFirst();
            }

            Connections {
                target: root

                // Pas pendant l'envol : l'espace choisi devient l'espace actif,
                // sa carte serait détruite au moment de s'envoler. (Un Binding
                // avec `when` ne suffit pas : la liaison reste posée.)
                function onSpacesChanged() {
                    if (win.launching) return;
                    win.cards = root.spaces;
                    Hyprland.refreshToplevels();
                }

                // Ressortie pendant qu'elle se rangeait : on repart de zéro.
                function onOpenedChanged() {
                    if (!root.opened) return;
                    switchTimer.stop();
                    win.launching = null;
                    win.cards = root.spaces;
                    if (Stage.keyboard) win.selectFirst();
                }
            }

            Timer {
                running: win.born && !root.opened
                interval: win.launching ? win.settleDelay + win.fadeDuration - win.switchDelay : win.closeDuration
                onTriggered: {
                    edge.goneAt = Date.now();
                    strip.active = false;
                }
            }

            function launch(space): void {
                if (!win.choosing || !space) return;
                win.launching = space;
                switchTimer.start();
            }

            // Le clavier est rendu ici, pas avant : ce qu'on tape aussitôt
            // après irait dans l'ancienne fenêtre.
            Timer {
                id: switchTimer
                interval: win.switchDelay
                onTriggered: {
                    win.launching?.activate();
                    Stage.close();
                }
            }

            // --- Clavier -------------------------------------------------------
            // Un appui bref sur Super+Tab sort la bande et la laisse sortie. En
            // gardant Super, chaque Tab passe à la carte suivante, et relâcher
            // Super y va : le geste de Cmd+Tab.
            property bool superHeld: false
            property bool moved: false
            property double openedAt: 0

            function selectFirst(): void {
                win.superHeld = true;
                win.moved = false;
                win.openedAt = Date.now();
                const last = root.spaces.findIndex(w => w.id === Stage.previousId);
                win.selected = root.spaces.length === 0 ? -1 : Math.max(0, last);
            }

            function step(dir: int): void {
                const n = win.cards.length;
                if (n === 0) return;
                win.moved = true;
                win.selected = (win.selected + dir + n) % n;
            }

            Connections {
                target: Stage
                function onNextRequested() { if (win.choosing) win.step(1); }
                function onKeyboardChanged() { if (Stage.keyboard && root.opened) win.selectFirst(); }
            }

            // Restée sortie, elle tient le clavier : elle s'efface devant tout
            // ce qu'on ouvre d'autre (fenêtre, lanceur, bulle) et devant un
            // changement d'espace fait autrement.
            Connections {
                target: Hyprland
                enabled: Stage.keyboard && win.choosing
                function onRawEvent(event) {
                    const ours = ["quickshell-stage", "quickshell-notifications"];
                    if (event.name === "openwindow" || event.name === "workspacev2"
                        || event.name === "openlayer" && !ours.includes(event.data)) Stage.close();
                }
            }

            // Tant que Super est tenu, les touches viennent ici : sans cela,
            // Super+Échap ouvrirait le menu d'alimentation au lieu d'annuler.
            ShortcutInhibitor {
                window: win
                enabled: Stage.keyboard && win.superHeld
            }

            MouseArea {
                anchors.fill: parent
                focus: true
                onClicked: Stage.close()

                Keys.onPressed: event => {
                    event.accepted = true;
                    switch (event.key) {
                    case Qt.Key_Super_L:
                    case Qt.Key_Super_R:
                    case Qt.Key_Meta:
                        // Rappuyé : il avait donc été relâché avant que la
                        // bande n'ait le clavier.
                        win.superHeld = false;
                        break;
                    case Qt.Key_Tab:
                    case Qt.Key_Down:
                    case Qt.Key_Right:
                        win.step(1);
                        break;
                    case Qt.Key_Backtab:
                    case Qt.Key_Up:
                    case Qt.Key_Left:
                        win.step(-1);
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                    case Qt.Key_Space:
                        win.launch(win.cards[win.selected]);
                        break;
                    case Qt.Key_Escape:
                        Stage.close();
                        break;
                    default: {
                        // Le numéro affiché sur la carte. Par la position de la
                        // touche et non son caractère : en AZERTY, la rangée des
                        // chiffres donne « & é " ».
                        const n = event.nativeScanCode - 9;
                        const space = n >= 1 && n <= 10 ? win.cards.find(w => w.id === n) : null;
                        if (space) win.launch(space);
                        else event.accepted = false;
                    }
                    }
                }

                Keys.onReleased: event => {
                    if (![Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Meta].includes(event.key) || !win.superHeld) return;
                    win.superHeld = false;
                    if (win.moved || Date.now() - win.openedAt > 350) win.launch(win.cards[win.selected]);
                }
            }

            // --- Les cartes ----------------------------------------------------
            // À l'aplomb du bord gauche des fenêtres (gaps_out + bordure). Elles
            // rapetissent s'il y en a trop pour la hauteur de l'écran.
            readonly property int cardWidth: 180
            readonly property int cardGap: 30
            readonly property real cardHeight: Math.min(112,
                (win.height - Theme.barHeight - 40) / Math.max(1, win.cards.length) - win.cardGap)

            // Un voile qui part du bord : sans lui, le texte de la fenêtre
            // dessous se lit entre les cartes et se mêle aux vignettes.
            Rectangle {
                y: Theme.barHeight
                width: 300
                height: win.height - Theme.barHeight
                opacity: win.choosing ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: win.choosing ? win.openDuration : win.closeDuration } }

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(Theme.bg, 0.88) }
                    GradientStop { position: 0.65; color: Qt.alpha(Theme.bg, 0.66) }
                    GradientStop { position: 1; color: Qt.alpha(Theme.bg, 0) }
                }
            }

            // Les cartes sont DANS la zone survolée : à côté, elles lui
            // cacheraient la souris, et la bande se rangerait sous le pointeur.
            Item {
                y: Theme.barHeight
                width: columnZone.width
                height: win.height - Theme.barHeight

                HoverHandler { onHoveredChanged: Stage.stripHovered = hovered }

                Column {
                    id: column

                    x: 14
                    y: (parent.height - column.height) / 2
                    spacing: win.cardGap

                    Repeater {
                        model: ScriptModel { values: win.cards }

                        StageCard {
                            id: card

                            shown: win.choosing || card.launched
                            selected: Stage.keyboard && win.selected === card.index
                            launched: win.launching === card.modelData
                            z: card.launched ? 1 : 0

                            maxWidth: win.cardWidth
                            maxHeight: win.cardHeight
                            reach: column.x
                            gap: win.cardGap
                            screenX: root.monitor?.x ?? 0
                            screenY: root.monitor?.y ?? 0
                            openDuration: win.openDuration
                            closeDuration: win.closeDuration
                            flightDuration: win.flightDuration
                            settleDelay: win.settleDelay
                            fadeDuration: win.fadeDuration

                            onChosen: win.launch(card.modelData)
                        }
                    }
                }
            }

            // Super+Tab sans autre espace : le dire, plutôt que ne rien faire.
            Rectangle {
                visible: Stage.keyboard && win.cards.length === 0
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: nothing.implicitWidth + 28
                height: 40
                radius: Theme.popupRadius
                color: Theme.surfaceRaised
                border.width: 1
                border.color: Theme.border

                StyledText {
                    id: nothing
                    anchors.centerIn: parent
                    text: "Aucun autre espace ouvert"
                    color: Theme.fgSecondary
                }
            }
        }
    }
}
