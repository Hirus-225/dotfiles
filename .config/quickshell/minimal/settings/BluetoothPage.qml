import Quickshell
import QtQuick
import qs

SettingsPage {
    SettingsGroup {
        SettingRow {
            label: "Bluetooth"
            icon: "\u{F00AF}"
            available: Services.btAvailable
            detail: !Services.btAvailable ? "Aucun adaptateur utilisable"
                  : Services.btBusy       ? "Patientez…"
                  : Services.btEnabled    ? "Activé" : "Désactivé"
            SettingSwitch {
                enabled: !Services.btBusy
                checked: Services.btEnabled
                onToggled: Services.setBluetooth(!Services.btEnabled)
            }
        }
    }

    Column {
        visible: Services.btEnabled
        width: parent.width
        spacing: 8
        StyledText { leftPadding: 4; text: "Appareils connus"; font.bold: true; color: Theme.accent }
        BluetoothMenu { width: parent.width; rows: 8 }
    }

    SettingsGroup {
        SettingRow {
            label: "Associer un appareil"
            detail: "Recherche, code PIN et suppression, dans Blueman"
            SettingButton {
                text: "Ouvrir"
                onClicked: Quickshell.execDetached(["blueman-manager"])
            }
        }
    }
}
