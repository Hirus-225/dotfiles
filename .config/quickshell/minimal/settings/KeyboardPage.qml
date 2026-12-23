import QtQuick
import qs

SettingsPage {
    id: root

    readonly property var layouts: [
        { label: "Anglais US (Mac)", layout: "us", variant: "mac" },
        { label: "Anglais US", layout: "us", variant: "" },
        { label: "Anglais US international", layout: "us", variant: "intl" },
        { label: "Français (AZERTY)", layout: "fr", variant: "azerty" },
        { label: "Français (Mac)", layout: "fr", variant: "mac" },
        { label: "Français (BÉPO)", layout: "fr", variant: "bepo" },
        { label: "Anglais UK", layout: "gb", variant: "" },
        { label: "Allemand", layout: "de", variant: "" },
        { label: "Espagnol", layout: "es", variant: "" }
    ]

    SettingsGroup {
        title: "Disposition"
        hint: "Un clavier qui a sa propre règle dans input.lua (hl.device) garde sa disposition."
        SettingRow {
            label: "Disposition du clavier"
            detail: Services.keymap !== "" ? "En cours : " + Services.keymap : ""
            SettingSelect {
                options: root.layouts.map(l => l.label)
                current: root.layouts.findIndex(l => l.layout === HyprSettings.str("input.kb_layout")
                                                  && l.variant === HyprSettings.str("input.kb_variant"))
                fallback: HyprSettings.str("input.kb_layout") + " " + HyprSettings.str("input.kb_variant")
                onPicked: i => HyprSettings.setAll({ "input.kb_layout": root.layouts[i].layout,
                                                     "input.kb_variant": root.layouts[i].variant })
            }
        }
        HyprSwitch { label: "Verrouillage numérique au démarrage"; key: "input.numlock_by_default" }
    }
    SettingsGroup {
        title: "Répétition des touches"
        HyprSlider {
            label: "Délai avant répétition"
            key: "input.repeat_delay"
            from: 150; to: 1000; step: 10
            format: v => Math.round(v) + " ms"
        }
        HyprSlider {
            label: "Vitesse de répétition"
            key: "input.repeat_rate"
            from: 5; to: 80
            format: v => Math.round(v) + " /s"
        }
        SettingRow {
            label: "Essayer"
            Rectangle {
                width: 260
                height: 32
                radius: 9
                color: Theme.fgSurface
                border.width: 1
                border.color: trial.activeFocus ? Theme.accent : Theme.fgLine
                TextInput {
                    id: trial
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    activeFocusOnTab: true
                    color: Theme.fg
                    selectionColor: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
            }
        }
    }
    HyprReset {
        keys: ["input.kb_layout", "input.kb_variant", "input.numlock_by_default",
               "input.repeat_delay", "input.repeat_rate"]
    }
}
