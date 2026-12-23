import Quickshell.Io
import QtQuick
import qs

// Les raccourcis tels que Hyprland les connaît (hyprctl binds), avec la
// `description` donnée à chacun dans raccourcis-clavier.lua : la page ne peut
// pas mentir sur ce qui est vraiment actif. Sans description, pas de ligne.
SettingsPage {
    id: root

    property var binds: []

    readonly property var keyNames: ({ comma: ",", SPACE: "Espace", Space: "Espace", Return: "Entrée",
        Escape: "Échap", left: "←", right: "→", up: "↑", down: "↓",
        mouse_down: "Molette bas", mouse_up: "Molette haut",
        "mouse:272": "Clic gauche", "mouse:273": "Clic droit", XF86PowerOff: "Bouton d'alimentation" })

    function combo(b): var {
        const out = [];
        for (const [bit, name] of [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Maj"]])
            if (b.modmask & bit) out.push(name);
        out.push(root.keyNames[b.key] ?? b.key);
        return out;
    }

    SettingsGroup {
        hint: "À modifier dans ~/.config/hypr/modules/raccourcis-clavier.lua."
        SettingRow { visible: root.binds.length === 0; label: "Aucun raccourci décrit" }
        Repeater {
            model: root.binds
            SettingRow {
                id: line
                required property var modelData
                label: modelData.description
                Repeater {
                    model: root.combo(line.modelData)
                    Rectangle {
                        required property string modelData
                        width: Math.max(28, cap.implicitWidth + 16)
                        height: 26
                        radius: 6
                        color: Theme.fgHover
                        border.width: 1
                        border.color: Theme.fgLine
                        StyledText { id: cap; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: Theme.fontSize - 1 }
                    }
                }
            }
        }
    }

    Process {
        running: true
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.binds = JSON.parse(text).filter(b => b.description); } catch (e) {}
            }
        }
    }
}
