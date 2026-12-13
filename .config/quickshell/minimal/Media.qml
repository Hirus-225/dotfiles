pragma Singleton

import Quickshell
import Quickshell.Services.Mpris
import QtQuick

// Le lecteur multimédia affiché par l'îlot (Island.qml). Un singleton, comme
// Osd : le choix du lecteur, l'aperçu au changement de morceau et le suivi de
// la position n'existent qu'une fois pour tous les écrans.
Singleton {
    id: root

    // --- Quel lecteur ---------------------------------------------------------
    // Seulement ceux qui ont un titre : un navigateur ouvert sans média expose
    // souvent un lecteur MPRIS vide.
    //
    // playerctld est écarté : c'est un mandataire qui REPUBLIE le lecteur
    // actif sous son propre nom. Le garder ferait apparaître chaque morceau
    // deux fois, et le choix ci-dessous pourrait tomber sur le reflet.
    readonly property var candidates: Mpris.players.values.filter(
        p => p.dbusName.indexOf("playerctld") === -1 && p.trackTitle !== "")

    // Le lecteur en cours de lecture d'abord ; sinon le dernier qui a été
    // affiché, pour qu'une pause ne fasse pas sauter l'îlot sur un autre
    // lecteur ; sinon le premier.
    property var lastPlayer: null

    readonly property var player: {
        const playing = root.candidates.find(p => p.isPlaying);
        if (playing) return playing;
        if (root.lastPlayer && root.candidates.indexOf(root.lastPlayer) !== -1) return root.lastPlayer;
        return root.candidates.length > 0 ? root.candidates[0] : null;
    }

    // Différé d'un tour : écrire lastPlayer pendant le changement de `player`,
    // qui le lit, est une boucle de liaison (signalée par Qt dans le journal).
    // Après coup, `player` se réévalue sur la même valeur et s'arrête là.
    onPlayerChanged: {
        const p = root.player;
        if (p) Qt.callLater(() => { root.lastPlayer = p; });
    }

    readonly property bool active: root.player !== null
    readonly property bool playing: root.player?.isPlaying ?? false

    readonly property string title: root.player?.trackTitle ?? ""
    readonly property string artist: root.player?.trackArtist ?? ""
    readonly property string artUrl: root.player?.trackArtUrl ?? ""

    // Avancement dans [0, 1], ou -1 quand le lecteur ne donne pas de durée
    // (flux radio, certains navigateurs) : l'îlot masque alors la barre.
    readonly property real progress:
        root.player && root.player.lengthSupported && root.player.length > 0
            ? Math.max(0, Math.min(1, root.player.position / root.player.length))
            : -1

    // --- Commandes ------------------------------------------------------------
    // Gardées par les capacités annoncées : un lecteur qui ne sait pas passer
    // au suivant reçoit un appel refusé, et le bouton est grisé de toute façon.
    function togglePlaying(): void {
        if (root.player?.canTogglePlaying) root.player.togglePlaying();
    }
    function next(): void {
        if (root.player?.canGoNext) root.player.next();
    }
    function previous(): void {
        if (root.player?.canGoPrevious) root.player.previous();
    }
    function raise(): void {
        if (root.player?.canRaise) root.player.raise();
    }

    // --- Aperçu au changement de morceau --------------------------------------
    // L'îlot montre le lecteur 3 s quand le morceau change pendant la lecture,
    // puis redevient horloge. Armé après 2 s : au démarrage, les lecteurs
    // arrivent par D-Bus et chacun « change » de titre une fois.
    property bool armed: false
    property bool peeking: false

    Timer {
        running: true
        interval: 2000
        onTriggered: root.armed = true
    }

    onTitleChanged: {
        if (!root.armed || root.title === "" || !root.playing) return;
        root.peeking = true;
        peekTimer.restart();
    }

    Timer {
        id: peekTimer
        interval: 3000
        onTriggered: root.peeking = false
    }

    // --- Position -------------------------------------------------------------
    // MPRIS ne pousse pas la position pendant la lecture : Quickshell ne la
    // relit que sur demande (positionChanged()). On la redemande chaque
    // seconde, et SEULEMENT pendant qu'un îlot affiche le lecteur — le reste
    // du temps, rien ne tourne.
    //
    // `viewers` compte les îlots en mode lecteur (un par écran), même logique
    // que les compteurs de Services.
    property int viewers: 0

    Timer {
        running: root.playing && root.viewers > 0
        repeat: true
        interval: 1000
        triggeredOnStart: true
        onTriggered: root.player?.positionChanged()
    }
}
