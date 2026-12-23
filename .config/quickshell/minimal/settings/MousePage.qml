import QtQuick
import qs

SettingsPage {
    id: root

    readonly property var accels: [{ label: "Par défaut", value: "" },
                                   { label: "Adaptative", value: "adaptive" },
                                   { label: "Aucune", value: "flat" }]

    SettingsGroup {
        title: "Pointeur"
        HyprSlider {
            label: "Vitesse"
            key: "input.sensitivity"
            from: -1; to: 1; step: 0.05
            format: v => (v > 0.001 ? "+" : "") + Math.round(v * 100) + " %"
        }
        SettingRow {
            label: "Accélération"
            SettingSelect {
                options: root.accels.map(a => a.label)
                current: root.accels.findIndex(a => a.value === HyprSettings.str("input.accel_profile"))
                fallback: "Personnalisée"
                onPicked: i => HyprSettings.set("input.accel_profile", root.accels[i].value)
            }
        }
        HyprSwitch { label: "Gaucher"; detail: "Inverse les boutons gauche et droit"; key: "input.left_handed" }
        SettingRow {
            label: "Le focus suit la souris"
            detail: "Survoler une fenêtre l'active, sans clic"
            SettingSwitch {
                checked: HyprSettings.num("input.follow_mouse") === 1
                onToggled: HyprSettings.set("input.follow_mouse", checked ? 0 : 1)
            }
        }
    }
    SettingsGroup {
        title: "Souris"
        HyprSwitch { label: "Défilement naturel"; detail: "Le contenu suit la molette"; key: "input.natural_scroll" }
    }
    SettingsGroup {
        title: "Pavé tactile"
        HyprSwitch { label: "Défilement naturel"; detail: "Le contenu suit les doigts"; key: "input.touchpad.natural_scroll" }
        HyprSwitch { label: "Toucher pour cliquer"; key: "input.touchpad.tap_to_click" }
        HyprSwitch { label: "Clic selon le nombre de doigts"; detail: "Deux doigts : clic droit ; trois : clic du milieu"; key: "input.touchpad.clickfinger_behavior" }
        HyprSwitch { label: "Désactiver pendant la frappe"; key: "input.touchpad.disable_while_typing" }
        HyprSlider {
            label: "Vitesse de défilement"
            key: "input.touchpad.scroll_factor"
            from: 0.1; to: 3; step: 0.1
            format: v => v.toFixed(1).replace(".", ",") + "×"
        }
    }
    HyprReset {
        keys: ["input.sensitivity", "input.accel_profile", "input.left_handed", "input.follow_mouse",
               "input.natural_scroll", "input.touchpad.natural_scroll", "input.touchpad.tap_to_click",
               "input.touchpad.clickfinger_behavior", "input.touchpad.disable_while_typing",
               "input.touchpad.scroll_factor"]
    }
}
