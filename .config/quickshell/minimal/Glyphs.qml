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
    readonly property string capsLock:     "\u{F0632}"   // md-apple_keyboard_caps (verrou, OSD)
    readonly property string caffeine:     "\u{F0176}"   // md-coffee
    readonly property string nightLight:   "\u{F0594}"   // md-weather_night
    readonly property string mic:          "\u{F036C}"   // md-microphone
    readonly property string screenShare:  "\u{F1483}"   // md-monitor_share
    readonly property string cpu:          "\u{F0EE0}"   // md-cpu_64_bit
    readonly property string memory:       "\u{F035B}"   // md-memory
    readonly property string temperature:  "\u{F050F}"   // md-thermometer

    readonly property string shelf:        "\u{F0687}"   // md-inbox

    // Genre d'un fichier du tiroir (Shelf.qml).
    function file(kind: string): string {
        switch (kind) {
        case "image":  return "\u{F02E9}";   // md-image
        case "video":  return "\u{F022B}";   // md-file_video
        case "pdf":    return "\u{F0226}";   // md-file_pdf_box
        case "folder": return "\u{F024B}";   // md-folder
        default:       return "\u{F0219}";   // md-file_document
        }
    }

    // Profil d'énergie, dans l'ordre de PowerProfile : PowerSaver = 0,
    // Balanced = 1, Performance = 2.
    readonly property var powerProfiles: ["\u{F032A}", "\u{F05D1}", "\u{F04C5}"]  // md-leaf, md-scale_balance, md-speedometer

    // Muet, sans sortie, ou à zéro s'entendent pareil : même glyphe barré.
    function volume(available: bool, muted: bool, pct: int): string {
        if (!available || muted || pct === 0) return volumeOff;
        if (pct <= 33) return volumeLow;
        if (pct <= 66) return volumeMedium;
        return volumeHigh;
    }
}
