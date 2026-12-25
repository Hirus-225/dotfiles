import Quickshell
import Quickshell.Io
import QtQuick
import qs

SettingsPage {
    id: root

    // Bail de Services : le scan du menu Wi-Fi n'a lieu que panneau ouvert.
    Component.onCompleted: {
        Services.acquire();
        DnsFix.clearResult();
        DnsFix.refresh();
    }
    Component.onDestruction: Services.release()

    SettingsGroup {
        SettingRow {
            label: "Wi-Fi"
            icon: "\u{F05A9}"
            available: Services.wifiAvailable
            detail: !Services.wifiAvailable ? "Aucune carte Wi-Fi utilisable"
                  : !Services.wifiEnabled   ? "Désactivé"
                  : Services.wifiConnected  ? "Connecté à " + (Services.wifiConnected.name || "un réseau masqué")
                                            : "Non connecté"
            SettingSwitch {
                checked: Services.wifiEnabled
                onToggled: Services.setWifi(!Services.wifiEnabled)
            }
        }
    }

    Column {
        visible: Services.wifiAvailable && Services.wifiEnabled
        width: parent.width
        spacing: 8

        StyledText { leftPadding: 4; text: "Réseaux disponibles"; font.bold: true; color: Theme.accent }
        Loader {
            width: parent.width
            active: Services.wifiAvailable && Services.wifiEnabled
            sourceComponent: WifiMenu { rows: 7 }
        }
        StyledText {
            leftPadding: 4
            text: "Cliquer sur le réseau connecté le déconnecte."
            font.pixelSize: Theme.fontSize - 2
            color: Theme.fgSecondary
        }
    }

    SettingsGroup {
        title: "DNS"
        hint: "Pour ce réseau Wi-Fi seulement. Le Wi-Fi se reconnecte à chaque changement."
        SettingRow {
            label: "Correctif DNS pour Google"
            available: DnsFix.available
            detail: DnsFix.busy       ? "Reconnexion du Wi-Fi…"
                  : !DnsFix.available ? DnsFix.problem
                  : (DnsFix.applied ? "Actif : Cloudflare (1.1.1.1) et Google (8.8.8.8)"
                                    : "Inactif : DNS du réseau")
                    + (DnsFix.result !== "" ? "\n" + DnsFix.result : "")
            detailColor: DnsFix.failed && !DnsFix.busy ? Theme.alert : Theme.fgSecondary
            SettingSwitch {
                enabled: !DnsFix.busy
                opacity: enabled ? 1 : 0.45
                checked: DnsFix.applied
                onToggled: DnsFix.toggle()
            }
        }
    }

    SettingsGroup {
        title: "Interfaces"
        visible: links.rows.length > 0

        Repeater {
            model: links.rows
            SettingRow {
                required property var modelData
                label: modelData.name
                StyledText { text: modelData.address; color: Theme.fgSecondary }
            }
        }
    }

    SettingsGroup {
        SettingRow {
            label: "Connexions avancées"
            detail: "Ethernet, VPN, adresses fixes, DNS"
            SettingButton {
                text: "Ouvrir"
                onClicked: Quickshell.execDetached(["nm-connection-editor"])
            }
        }
    }

    Process {
        id: links
        property var rows: []
        running: true
        command: ["ip", "-j", "-4", "addr", "show", "up"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    links.rows = JSON.parse(text)
                        .filter(i => i.ifname && i.ifname !== "lo" && i.addr_info.length > 0)
                        .map(i => ({ name: i.ifname, address: i.addr_info[0].local }));
                } catch (e) {}
            }
        }
    }
    // L'adresse arrive un peu après la connexion.
    Connections {
        target: Services
        function onWifiConnectedChanged(): void { later.restart(); }
    }
    Timer { id: later; interval: 2000; onTriggered: { links.running = true; DnsFix.refresh(); } }
}
