import QtQuick
import qs

// Retour aux valeurs des fichiers Lua (apparence.lua, input.lua).
SettingsGroup {
    id: root

    property var keys: []

    visible: HyprSettings.changed(keys)
    SettingRow {
        label: "Réglages d'origine"
        detail: "Reprendre les valeurs de la configuration Hyprland pour cette page"
        SettingButton { text: "Rétablir"; onClicked: HyprSettings.reset(root.keys) }
    }
}
