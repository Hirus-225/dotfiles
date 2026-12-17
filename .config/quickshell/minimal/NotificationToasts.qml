import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

// Les bulles de notification, en haut à droite, sous la barre. Une fenêtre
// par écran (shell.qml), mais seule celle de l'écran qui a le focus Hyprland
// s'affiche : une notification n'apparaît qu'une fois.
//
// La fenêtre épouse la pile de bulles (pas de surface plein écran) : en
// dehors, les clics atteignent les applications dessous.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    readonly property bool focused:
        Hyprland.focusedMonitor === null
        || Hyprland.focusedMonitor === Hyprland.monitorFor(root.screen)

    visible: root.focused && Notifs.popups.length > 0 && Notifs.centerOpen === 0

    WlrLayershell.namespace: "quickshell-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore

    anchors { top: true; right: true }
    margins {
        top: Theme.barHeight + Theme.popupGap
        right: 8
    }

    implicitWidth: 380
    implicitHeight: Math.max(1, list.contentHeight)
    color: "transparent"

    ListView {
        id: list

        anchors.fill: parent
        interactive: false
        spacing: Theme.popupGap

        // ScriptModel compare les tableaux successifs : une bulle ajoutée ou
        // retirée anime seulement elle, les autres restent en place.
        model: ScriptModel { values: Notifs.popups.map(p => p.n) }

        delegate: NotificationCard {
            required property var modelData

            width: ListView.view.width
            notification: modelData
            compact: true
            floating: true
        }

        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { property: "x"; from: 40; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: 140 }
            NumberAnimation { property: "x"; to: 60; duration: 140; easing.type: Easing.InCubic }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic }
        }
    }
}
