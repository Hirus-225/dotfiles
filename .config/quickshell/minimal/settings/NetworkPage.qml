import Quickshell
import Quickshell.Io
import QtQuick
import qs

SettingsPage {
    id: root

    property bool wifiPasswordVisible: false
    property bool wifiPasswordLoading: false
    property string wifiPassword: ""

    function clearWifiPassword(): void {
        activeWifi.running = false;
        savedSecret.running = false;
        wifiPasswordVisible = false;
        wifiPasswordLoading = false;
        wifiPassword = "";
    }

    function revealWifiPassword(): void {
        if (wifiPasswordVisible || wifiPasswordLoading || !Services.wifiConnected) {
            clearWifiPassword();
            return;
        }
        wifiPassword = "";
        wifiPasswordLoading = true;
        activeWifi.running = true;
    }

    // Bail de Services : le scan du menu Wi-Fi n'a lieu que panneau ouvert.
    Component.onCompleted: {
        Services.acquire();
        DnsFix.clearResult();
        DnsFix.refresh();
    }
    Component.onDestruction: {
        clearWifiPassword();
        Services.release();
    }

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

        SettingRow {
            visible: Services.wifiConnected !== null
            label: "Mot de passe"
            detail: root.wifiPasswordLoading ? "Lecture du secret enregistré…"
                  : root.wifiPasswordVisible ? root.wifiPassword
                  : "Masqué"
            detailColor: root.wifiPasswordVisible ? Theme.fg : Theme.fgSecondary

            SettingButton {
                enabled: !root.wifiPasswordLoading
                text: root.wifiPasswordLoading ? "…"
                    : root.wifiPasswordVisible ? "Masquer" : "Afficher"
                onClicked: root.revealWifiPassword()
            }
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

    // Le secret est lu à la demande depuis le profil Wi-Fi actif. On garde
    // UUID et PSK dans des arguments distincts, sans shell ni journalisation.
    Process {
        id: activeWifi
        command: ["nmcli", "--terse", "--fields", "UUID,TYPE", "connection", "show", "--active"]
        stdout: StdioCollector { id: activeWifiOutput }
        onExited: code => {
            const profile = code === 0
                ? activeWifiOutput.text.trim().split("\n")
                    .map(line => line.split(":"))
                    .find(parts => parts.length >= 2 && parts[1] === "802-11-wireless")
                : null;
            if (!profile || !profile[0]) {
                root.wifiPasswordLoading = false;
                root.wifiPassword = "Mot de passe indisponible";
                root.wifiPasswordVisible = true;
                return;
            }
            savedSecret.command = ["nmcli", "--show-secrets", "--get-values",
                "802-11-wireless-security.psk", "connection", "show", "uuid", profile[0]];
            savedSecret.running = true;
        }
    }

    Process {
        id: savedSecret
        stdout: StdioCollector { id: savedSecretOutput }
        stderr: StdioCollector {}
        onExited: code => {
            const secret = savedSecretOutput.text.trim();
            root.wifiPassword = code === 0 && secret !== ""
                ? secret : "Mot de passe indisponible";
            root.wifiPasswordLoading = false;
            root.wifiPasswordVisible = true;
        }
    }

    // L'adresse arrive un peu après la connexion.
    Connections {
        target: Services
        function onWifiConnectedChanged(): void {
            root.clearWifiPassword();
            later.restart();
        }
    }
    Timer { id: later; interval: 2000; onTriggered: { links.running = true; DnsFix.refresh(); } }
}
