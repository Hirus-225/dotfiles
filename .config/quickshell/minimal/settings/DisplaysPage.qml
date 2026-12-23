import QtQuick
import qs

// Les changements d'écran vont dans un brouillon (Settings.draft) ;
// « Appliquer » l'écrit, avec retour automatique sans confirmation.
SettingsPage {
    id: root

    Component.onCompleted: if (!Settings.dirty) Settings.refreshMonitors()

    SettingsGroup {
        SettingRow {
            label: "Luminosité"
            icon: Glyphs.brightness
            available: Services.brightnessReady
            SettingSlider {
                value: Services.brightness
                from: 0.01
                label: Math.round(Services.brightness * 100) + " %"
                onMoved: v => Services.setBrightness(v)
            }
        }
        SettingRow {
            label: "Lumière nocturne"
            icon: Glyphs.nightLight
            available: Services.nightLightAvailable
            detail: Services.nightLightAvailable ? "Couleurs plus chaudes, jusqu'au prochain démarrage"
                                                 : "hyprsunset n'est pas installé"
            SettingSwitch {
                checked: Services.nightLight
                onToggled: Services.nightLight = !Services.nightLight
            }
        }
    }

    Repeater {
        model: Settings.monitors

        SettingsGroup {
            id: mon

            required property var modelData
            readonly property string name: modelData.name
            readonly property var draft: Settings.draft[name] ?? modelData
            readonly property var scales: Settings.scalesFor(draft.mode)
            readonly property var others: Settings.monitors.map(m => m.name).filter(n => n !== name)

            title: name + (modelData.description ? " · " + modelData.description : "")
            enabled: !Settings.confirming

            SettingRow {
                label: "Définition"
                SettingSelect {
                    options: mon.modelData.modes.map(s => s.replace("@", " · ") + " Hz")
                    current: mon.modelData.modes.indexOf(mon.draft.mode)
                    onPicked: i => Settings.setDraft(mon.name, "mode", mon.modelData.modes[i])
                }
            }
            SettingRow {
                label: "Échelle"
                SettingSelect {
                    options: mon.scales.map(s => Math.round(s * 100) + " %")
                    current: mon.scales.indexOf(mon.draft.scale)
                    fallback: Math.round(mon.draft.scale * 100) + " %"
                    onPicked: i => Settings.setDraft(mon.name, "scale", mon.scales[i])
                }
            }
            SettingRow {
                label: "Rotation"
                SettingSelect {
                    options: ["Normale", "90°", "180°", "270°"]
                    current: mon.draft.transform
                    onPicked: i => Settings.setDraft(mon.name, "transform", i)
                }
            }
            SettingRow {
                visible: mon.others.length > 0
                label: "Position"
                SettingSelect {
                    options: Settings.positions.map(p => p.label)
                    current: Settings.positions.findIndex(p => p.value === mon.draft.position)
                    onPicked: i => Settings.setDraft(mon.name, "position", Settings.positions[i].value)
                }
            }
            SettingRow {
                visible: mon.others.length > 0
                label: "Recopie de"
                SettingSelect {
                    options: ["Aucun écran"].concat(mon.others)
                    current: mon.draft.mirror === "" ? 0 : mon.others.indexOf(mon.draft.mirror) + 1
                    onPicked: i => Settings.setDraft(mon.name, "mirror", i === 0 ? "" : mon.others[i - 1])
                }
            }
        }
    }

    SettingsGroup {
        visible: Settings.dirty || Settings.confirming
        SettingRow {
            label: Settings.confirming ? "Conserver ces réglages ?" : "Modifications non appliquées"
            detail: Settings.confirming ? "Retour automatique dans " + Settings.remaining + " s"
                                        : "Sans confirmation sous " + Settings.confirmSeconds + " s, les anciens réglages reviennent"
            detailColor: Settings.confirming ? Theme.alert : Theme.fgSecondary
            SettingButton {
                text: Settings.confirming ? "Revenir" : "Annuler"
                onClicked: Settings.confirming ? Settings.revertMonitors() : Settings.resetDraft()
            }
            SettingButton {
                primary: true
                text: Settings.confirming ? "Conserver" : "Appliquer"
                onClicked: Settings.confirming ? Settings.keepMonitors() : Settings.applyMonitors()
            }
        }
    }
}
