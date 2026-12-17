pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Ouverture des bulles au clavier, par IPC :
//
//   qs ipc -c minimal call panels controlCenter
//   qs ipc -c minimal call panels calendar
//   qs ipc -c minimal call panels notifications
//   qs ipc -c minimal call panels dnd                 (bascule, sans bulle)
//   qs ipc -c minimal call panels clearNotifications
//   qs ipc -c minimal call panels caffeine     (bascule, sans bulle)
//   qs ipc -c minimal call panels nightLight
//
// Une seule cible pour toutes les barres : c'est la barre de l'écran qui a le
// focus Hyprland qui répond (Bar.qml). Un second appel referme la bulle.
Singleton {
    id: root

    signal controlCenterRequested()
    signal calendarRequested()
    signal notificationsRequested()

    IpcHandler {
        target: "panels"

        function controlCenter(): void { root.controlCenterRequested(); }
        function calendar(): void { root.calendarRequested(); }
        function notifications(): void { root.notificationsRequested(); }
        function dnd(): void { Notifs.setDnd(!Notifs.dnd); }
        function clearNotifications(): void { Notifs.clearAll(); }
        // Bascules sans bulle.
        function caffeine(): void { Services.caffeine = !Services.caffeine; }
        function nightLight(): void { Services.nightLight = !Services.nightLight; }
    }
}
