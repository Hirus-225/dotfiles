pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

// La bande de cartes, à la manière de Stage Manager : l'application active
// reste au centre, les AUTRES espaces de travail attendent en petites cartes au
// bord gauche (StageStrip.qml, StageCard.qml). Une carte par espace et non par
// fenêtre : la choisir, c'est changer d'espace. Aucune fenêtre n'est jamais
// déplacée ni redimensionnée, il n'y a donc rien à remettre en place si la
// barre s'arrête.
//
// Masquée par défaut. Deux façons de la sortir :
//   souris  — pousser le pointeur contre le bord gauche ; elle se range seule
//             quand il s'en va ;
//   clavier — Super+Tab (raccourcis-clavier.lua) :
//             qs ipc -c minimal call stage next
Singleton {
    id: root

    property string openScreen: ""    // nom de l'écran où elle est sortie, "" = rangée
    property bool keyboard: false     // sortie au clavier : elle attend un choix

    // Ce qui la retient, en mode souris. Les deux se recouvrent : en
    // apparaissant, la bande prend le pointeur au bord qui l'a appelée.
    property bool edgeHovered: false
    property bool stripHovered: false
    readonly property bool held: root.keyboard || root.edgeHovered || root.stripHovered

    onHeldChanged: root.held ? closeTimer.stop() : closeTimer.restart()

    Timer {
        id: closeTimer
        interval: 400
        onTriggered: root.close()
    }

    function openOn(screenName: string, keyboard: bool): void {
        // La géométrie des fenêtres n'est pas tenue à jour toute seule.
        Hyprland.refreshToplevels();
        root.keyboard = keyboard;
        root.openScreen = screenName;
        if (!root.held) closeTimer.restart();
    }

    function close(): void {
        root.openScreen = "";
        root.keyboard = false;
        root.stripHovered = false;
        closeTimer.stop();
    }

    // Son écran vient d'être débranché : sans cela, elle passerait pour sortie
    // à jamais, et Super+Tab ne répondrait plus.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.openScreen !== "" && !Quickshell.screens.some(s => s.name === root.openScreen)) root.close();
        }
    }

    // Déjà sortie au clavier : le même raccourci passe à la carte suivante.
    signal nextRequested()

    function next(): void {
        if (root.openScreen !== "" && root.keyboard) {
            root.nextRequested();
            return;
        }
        // Nul tant que Quickshell n'a pas appris quel écran a le focus.
        const name = Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name;
        if (name) root.openOn(name, true);
    }

    IpcHandler {
        target: "stage"
        function next(): void { root.next(); }
        function close(): void { root.close(); }
    }

    // L'espace quitté en dernier : Super+Tab le vise d'abord, comme Cmd+Tab
    // vise l'application d'avant.
    property int currentId: 0
    property int previousId: 0

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            const id = Hyprland.focusedWorkspace?.id ?? 0;
            if (id <= 0 || id === root.currentId) return;
            root.previousId = root.currentId;
            root.currentId = id;
        }
    }
}
