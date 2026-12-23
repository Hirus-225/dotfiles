import QtQuick
import qs

SettingsPage {
    SettingsGroup {
        visible: Services.batteryReady
        title: "Batterie"
        SettingRow {
            label: Services.batteryPct + " %"
            detail: Services.batteryTimeText || (Services.usingBattery ? "Sur batterie" : "Sur secteur")
            Gauge {
                width: 200
                height: 8
                radius: 4
                value: Services.batteryPct / 100
                tint: Services.batteryLow ? Theme.alert : Theme.accent
            }
        }
    }

    SettingsGroup {
        title: "Performances"
        SettingRow {
            label: "Profil d'énergie"
            SettingSelect {
                options: ["Économie", "Équilibré", "Performance"].slice(0, Services.hasPerformanceProfile ? 3 : 2)
                current: Services.powerProfile
                onPicked: i => Services.setPowerProfile(i)
            }
        }
    }

    SettingsGroup {
        title: "Inactivité"
        Repeater {
            model: [{ key: "dpms", label: "Éteindre l'écran après" },
                    { key: "lock", label: "Verrouiller après" },
                    { key: "suspend", label: "Mettre en veille après" }]
            SettingRow {
                id: delay
                required property var modelData
                label: modelData.label
                SettingSelect {
                    options: Settings.idleOptions.map(s => Settings.idleLabel(s))
                    current: Settings.idleOptions.indexOf(Settings.idle[delay.modelData.key])
                    fallback: Settings.idleLabel(Settings.idle[delay.modelData.key])
                    onPicked: i => Settings.setIdle(delay.modelData.key, Settings.idleOptions[i])
                }
            }
        }
        SettingRow {
            label: "Anti-veille"
            detail: "Suspend ces délais jusqu'au prochain démarrage"
            SettingSwitch {
                checked: Services.caffeine
                onToggled: Services.caffeine = !Services.caffeine
            }
        }
    }
}
