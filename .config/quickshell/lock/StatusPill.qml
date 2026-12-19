import Quickshell
import Quickshell.Networking
import Quickshell.Services.UPower
import QtQuick

// Wi-Fi et batterie, posés sur l'image (verrou et écran de connexion).
// Lit les services directement et pas par minimal/Services.qml, qui démarre
// aussi PipeWire, la veilleuse, les sondes… : rien de tout ça n'a sa place ici.
// Mêmes glyphes que la barre (Connectivity.qml, Battery.qml).
Rectangle {
    id: root

    property var ctx

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var network: root.wifi?.networks.values.find(n => n.connected) ?? null
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: root.battery?.ready && root.battery.isLaptopBattery
    readonly property int pct: root.hasBattery ? Math.round(root.battery.percentage * 100) : 0
    readonly property bool charging: root.hasBattery && root.battery.state === UPowerDeviceState.Charging
    readonly property bool low: root.hasBattery && UPower.onBattery && root.pct <= 20

    visible: root.wifi !== null || root.hasBattery
    implicitWidth: row.implicitWidth + 28
    implicitHeight: 34
    radius: 17
    color: Theme.bg

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14

        StyledText {
            visible: root.wifi !== null
            font.pixelSize: 15
            color: root.network ? Theme.fg : Theme.fgVariant
            text: {
                if (!Networking.wifiEnabled) return "\u{F092E}";
                if (!root.network) return "\u{F092F}";
                const s = root.network.signalStrength;
                const level = s >= 0.75 ? 3 : s >= 0.5 ? 2 : s >= 0.25 ? 1 : 0;
                return String.fromCodePoint(0xF091F + 3 * level);
            }
        }
        StyledText {
            visible: root.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            color: root.low ? Theme.alert : Theme.fg
            text: {
                const tenth = Math.round(root.pct / 10);
                const glyph = root.charging ? "\u{F0084}" : tenth >= 10 ? "\u{F0079}"
                            : tenth <= 0 ? "\u{F008E}" : String.fromCodePoint(0xF007A + tenth - 1);
                return glyph + " " + root.pct + " %";
            }
        }
    }
}
