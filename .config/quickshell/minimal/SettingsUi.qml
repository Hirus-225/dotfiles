pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// État de la fenêtre « Paramètres » (settings/SettingsWindow.qml) : ouverte ou
// non, et sur quelle page. La fenêtre est créée par shell.qml, UNE fois et non
// par écran : c'est une fenêtre ordinaire, que Hyprland place.
//
//   qs ipc -c minimal call settings toggle          (Super+,)
//   qs ipc -c minimal call settings open sound      (une page précise)
Singleton {
    id: root

    property bool open: false
    property string page: "network"

    // Déjà ouverte, peut-être sur un autre espace de travail : on y va.
    signal focusRequested()

    function show(p: string): void {
        if (p !== "") root.page = p;
        if (root.open) root.focusRequested();
        else root.open = true;
    }

    IpcHandler {
        target: "settings"

        function open(page: string): void { root.show(page); }
        function toggle(): void { if (root.open) root.open = false; else root.show(""); }
        function close(): void { root.open = false; }
    }
}
