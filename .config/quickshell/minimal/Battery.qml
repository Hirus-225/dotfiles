import QtQuick

// Batterie : glyphe de niveau + pourcentage. Ne lit que Services, comme les
// autres modules — la garde de démarrage (`batteryReady`) et la notification
// sous 10 % y vivent, une seule fois pour tous les écrans.
StyledText {
    id: root

    // Masqué tant qu'UPower n'a pas répondu (plus de « 0 % » rouge au
    // démarrage) et sur une machine sans batterie.
    visible: Services.batteryReady

    readonly property int pct: Services.batteryPct

    // Glyphes md-battery_*, noms vérifiés dans la police : F007A = battery_10
    // … F0082 = battery_90, F0079 = battery (pleine), F008E = battery_outline,
    // F0084 = battery_charging.
    readonly property string glyph: {
        if (Services.batteryCharging) return "\u{F0084}";
        const tenth = Math.round(root.pct / 10);
        if (tenth >= 10) return "\u{F0079}";
        if (tenth <= 0) return "\u{F008E}";
        return String.fromCodePoint(0xF007A + tenth - 1);
    }

    color: Services.batteryLow ? Theme.alert : Theme.fg

    text: root.glyph + " " + root.pct + "%"

    Behavior on color { ColorAnimation { duration: 150 } }
}
