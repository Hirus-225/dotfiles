#!/bin/sh
# Lance la session Hyprland depuis l'écran de connexion (quickshell/shell.qml).
# Sans ça, Hyprland écrit ses messages sur tty1, visibles entre l'écran de
# connexion et le bureau. Ils vont dans $XDG_RUNTIME_DIR/hyprland-session.log.
# Un script, car greetd recolle la commande en une ligne de shell.
printf '\033[2J\033[H\033[?25l'   # efface la console, cache son curseur
log="${XDG_RUNTIME_DIR:-/nonexistent}/hyprland-session.log"
( : >"$log" ) 2>/dev/null || log=/dev/null
exec /usr/bin/start-hyprland >"$log" 2>&1
