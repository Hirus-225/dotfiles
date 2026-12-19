#!/usr/bin/env bash
# Bouton d'alimentation : empêche logind d'éteindre la machine à l'appui
# (HandlePowerKey=poweroff par défaut). C'est Hyprland qui traite la touche
# (XF86PowerOff, raccourcis-clavier.lua) et ouvre le menu d'alimentation.
#
# Un verrou logind plutôt que logind.conf : ni root ni fichier système, et il
# ne vit que le temps de la session. `tail --pid` s'arrête avec Hyprland : sur
# l'écran de connexion ou en console, le bouton éteint de nouveau la machine.

runtime="${XDG_RUNTIME_DIR:-/run/user/$UID}"
# Première ligne du fichier : le PID de cette instance de Hyprland.
pid=$(head -n1 "$runtime/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.lock" 2>/dev/null)
[[ $pid =~ ^[0-9]+$ ]] || { echo "power_button.sh : Hyprland introuvable" >&2; exit 1; }

# flock : jamais deux verrous, même si le script est relancé à la main.
exec flock -n "$runtime/power_button.lock" \
    systemd-inhibit --what=handle-power-key --mode=block \
    --who="Hyprland" --why="Le bouton ouvre le menu d'alimentation" \
    tail --pid="$pid" -f /dev/null
