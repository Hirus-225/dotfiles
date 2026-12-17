pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// État de l'OSD (volume, luminosité, rétroéclairage du clavier, verrouillage
// majuscule). Un singleton
// et pas un état par barre : la détection et le minuteur n'existent qu'une
// fois, chaque îlot (un par écran, Island.qml) ne fait qu'afficher.
//
// Il REMPLACE SwayOSD, qui n'est plus lancé (les touches passent par wpctl
// et brightnessctl, voir ~/.config/hypr/modules/media-controls.lua).
//
// Détection :
//   volume     — signaux de PwNodeAudio, quelle que soit la source du
//                changement (touches, molette sur la bulle, pavucontrol…) ;
//   luminosité — la FileView sysfs de Services, qui suit déjà les touches Fn ;
//   clavier    — pas de signal exploitable sur la LED : le script des touches
//                appelle `qs -c minimal ipc call osd keyboard <0..1>` ;
//   majuscules — Quickshell ne voit pas l'état du clavier : un bind sur Caps
//                Lock appelle `… call osd capslock true|false`
//                (~/.config/hypr/scripts/capslock_osd.sh).
Singleton {
    id: root

    // "" = pas d'OSD, sinon "volume", "brightness", "keyboard" ou "capslock".
    property string kind: ""
    readonly property bool shown: root.kind !== ""

    property real keyboardValue: 0
    property bool capsLock: false

    // Le verrouillage majuscule est un état, pas une valeur : l'îlot montre un
    // libellé au lieu de la jauge.
    readonly property bool isState: root.kind === "capslock"

    readonly property real value:
          root.kind === "volume"     ? (Services.audio?.volume ?? 0)
        : root.kind === "brightness" ? Services.brightness
        : root.kind === "keyboard"   ? root.keyboardValue
                                     : 0

    readonly property bool muted: root.kind === "volume" && (Services.audio?.muted ?? false)

    readonly property string icon:
          root.kind === "volume"
            ? Glyphs.volume(Services.audio !== null, root.muted, Math.round(root.value * 100))
        : root.kind === "brightness" ? Glyphs.brightness
        : root.kind === "keyboard"   ? Glyphs.keyboard
        : root.kind === "capslock"   ? Glyphs.capsLock
                                     : ""

    // Durée d'affichage après le DERNIER changement : une rafale de touches
    // garde l'OSD ouvert, il se referme 1,6 s après la dernière.
    readonly property int holdTime: 1600

    // Pas d'OSD pendant les 1,5 premières secondes. Au démarrage (et à chaque
    // rechargement à chaud), PipeWire peuple le volume ~100 ms après la
    // première référence et sysfs se lit une première fois : sans ce délai,
    // chaque lancement du shell afficherait un OSD que personne n'a demandé.
    property bool armed: false

    Timer {
        running: true
        interval: 1500
        onTriggered: root.armed = true
    }

    // Pas d'OSD non plus centre de contrôle ouvert : on y règle volume et
    // luminosité avec des sliders sous les yeux, un second affichage du même
    // réglage dans la barre serait du bruit.
    function show(k: string): void {
        if (!root.armed || Services.active) return;
        root.kind = k;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: root.holdTime
        onTriggered: root.kind = ""
    }

    Connections {
        target: Services.audio
        ignoreUnknownSignals: true

        function onVolumeChanged(): void { root.show("volume") }
        function onMutedChanged(): void { root.show("volume") }
    }

    Connections {
        target: Services

        function onBrightnessRawChanged(): void { root.show("brightness") }
    }

    IpcHandler {
        target: "osd"

        // value dans [0, 1]. Appelé par ~/.config/hypr/scripts/kbd_backlight.sh.
        function keyboard(value: real): void {
            root.keyboardValue = Math.max(0, Math.min(1, value));
            root.show("keyboard");
        }

        // Appelé par ~/.config/hypr/scripts/capslock_osd.sh.
        function capslock(on: bool): void {
            root.capsLock = on;
            root.show("capslock");
        }
    }
}
