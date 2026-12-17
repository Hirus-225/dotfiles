pragma Singleton

import Quickshell
import QtQuick

// Icône d'une application à partir de son appId Wayland (ou de sa classe
// Hyprland). Partagé par la pastille de fenêtre active et les espaces de
// travail : une même fenêtre doit avoir la même icône partout.
//
// heuristicLookup tolère les appId qui ne correspondent pas exactement au nom
// du .desktop (« org.gnome.Nautilus » / « nautilus », « Code » / « code »…).
Singleton {
    function forIcon(icon: string): string {
        if (!icon) return "";
        if (icon.startsWith("/")) return "file://" + icon;
        return Quickshell.iconPath(icon, true);   // "" si le thème ne l'a pas
    }

    function forApp(appId: string): string {
        if (!appId) return "";
        const entry = DesktopEntries.heuristicLookup(appId);
        return forIcon(entry?.icon ?? "") || Quickshell.iconPath(appId.toLowerCase(), true);
    }
}
