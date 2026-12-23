import QtQuick
import qs

// Ligne à curseur branchée sur une option de Hyprland.
SettingRow {
    id: root

    property string key
    property real from: 0
    property real to: 1
    property real step: 1
    property var format: v => Math.round(v) + " px"

    SettingSlider {
        from: root.from
        to: root.to
        step: root.step
        value: HyprSettings.num(root.key)
        label: root.format(value)
        onMoved: v => HyprSettings.set(root.key, v)
    }
}
