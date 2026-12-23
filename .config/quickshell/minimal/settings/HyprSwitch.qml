import QtQuick
import qs

// Ligne à interrupteur branchée sur une option booléenne de Hyprland.
SettingRow {
    id: root

    property string key

    SettingSwitch {
        checked: HyprSettings.on(root.key)
        onToggled: HyprSettings.set(root.key, !checked)
    }
}
