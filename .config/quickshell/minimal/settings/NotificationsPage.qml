import QtQuick
import qs

SettingsPage {
    SettingsGroup {
        SettingRow {
            label: "Ne pas déranger"
            icon: "\u{F009B}"
            detail: "Aucune bulle, sauf les alertes critiques comme la batterie faible"
            SettingSwitch {
                checked: Notifs.dnd
                onToggled: Notifs.setDnd(!Notifs.dnd)
            }
        }
    }
    SettingsGroup {
        title: "Historique"
        SettingRow {
            label: Notifs.list.length === 0 ? "Aucune notification"
                 : Notifs.list.length === 1 ? "1 notification"
                                            : Notifs.list.length + " notifications"
            SettingButton { text: "Afficher"; onClicked: Panels.notificationsRequested() }
            SettingButton {
                text: "Tout effacer"
                enabled: Notifs.list.length > 0
                onClicked: Notifs.clearAll()
            }
        }
    }
}
