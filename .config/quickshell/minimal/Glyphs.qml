pragma Singleton

import Quickshell
import QtQuick

// Glyphes partagés par plusieurs surfaces. La même situation doit avoir la
// même icône partout : la bulle de connectivité et l'OSD de l'îlot montrent
// le même volume, ils le dessinent donc avec la même fonction.
//
// Noms vérifiés dans JetBrainsMonoNerdFont-Regular.ttf.
Singleton {
    readonly property string volumeOff:    "\u{F0581}"   // md-volume_off
    readonly property string volumeLow:    "\u{F057F}"   // md-volume_low
    readonly property string volumeMedium: "\u{F0580}"   // md-volume_medium
    readonly property string volumeHigh:   "\u{F057E}"   // md-volume_high
    readonly property string brightness:   "\u{F00DF}"   // md-brightness_6
    readonly property string keyboard:     "\u{F030C}"   // md-keyboard
    readonly property string capsLock:     "\u{F0632}"   // md-apple_keyboard_caps (écran de verrouillage)

    // Muet, sans sortie, ou à zéro s'entendent pareil : même glyphe barré.
    function volume(available: bool, muted: bool, pct: int): string {
        if (!available || muted || pct === 0) return volumeOff;
        if (pct <= 33) return volumeLow;
        if (pct <= 66) return volumeMedium;
        return volumeHigh;
    }
}
