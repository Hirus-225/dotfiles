import QtQuick
import qs

SettingsPage {
    SettingsGroup {
        title: "Disposition"
        HyprSlider { label: "Espace entre les fenêtres"; key: "general.gaps_in"; to: 30 }
        HyprSlider { label: "Marge au bord de l'écran"; key: "general.gaps_out"; to: 60 }
        HyprSlider { label: "Épaisseur des bordures"; key: "general.border_size"; to: 8 }
        HyprSlider { label: "Coins arrondis"; key: "decoration.rounding"; to: 30 }
    }
    SettingsGroup {
        title: "Effets"
        hint: "Couper le flou, les ombres et les animations allège la carte graphique et la batterie."
        HyprSwitch { label: "Animations"; key: "animations.enabled" }
        HyprSwitch { label: "Flou"; detail: "Derrière la barre et les fenêtres translucides"; key: "decoration.blur.enabled" }
        HyprSwitch { label: "Ombres"; key: "decoration.shadow.enabled" }
    }
    SettingsGroup {
        title: "Fenêtres inactives"
        HyprSlider {
            label: "Opacité"
            key: "decoration.inactive_opacity"
            from: 0.5
            step: 0.01
            format: v => Math.round(v * 100) + " %"
        }
        HyprSwitch { label: "Assombrir"; key: "decoration.dim_inactive" }
    }
    HyprReset {
        keys: ["general.gaps_in", "general.gaps_out", "general.border_size", "decoration.rounding",
               "decoration.inactive_opacity", "decoration.dim_inactive", "decoration.blur.enabled",
               "decoration.shadow.enabled", "animations.enabled"]
    }
}
