#!/bin/bash
# Change le fond d'écran ET tout ce qui en dépend, en une commande.
# Usage : set_wallpaper.sh <image>
#
# Appelé par le sélecteur de fonds d'écran de la barre Quickshell
# (~/.config/quickshell/minimal/Launcher.qml, onglet « Fonds d'écran »).
# Reprend exactement la chaîne de waypaper (~/.config/waypaper/config.ini) :
#   1. awww affiche l'image, avec la même transition (vague, 45°, 2 s) ;
#   2. pywal en tire la palette du système (-n : c'est awww qui affiche le
#      fond, pywal n'a pas à essayer de le poser lui-même ; -s : les terminaux
#      suivent matugen, pas pywal) ;
#   3. copie pour hyprlock, qui lit ~/.cache/wal/current_wallpaper.png ;
#   4. refresh_colors.sh : Hyprland, hyprlock, kitty, Yazi, GTK et la
#      palette matugen de la barre Quickshell ;
#   5. lock_wallpaper.sh : fond flouté de l'écran de verrouillage Quickshell.

img="$1"

if [ ! -f "$img" ]; then
    notify-send -a "Fond d'écran" "Fichier introuvable" "$img"
    exit 1
fi

awww img "$img" \
    --resize crop --filter Lanczos3 \
    --transition-type wave --transition-step 63 --transition-angle 45 \
    --transition-duration 2 --transition-fps 60

wal -i "$img" -n -s -q \
    && cp "$img" "$HOME/.cache/wal/current_wallpaper.png" \
    && "$HOME/.config/hypr/scripts/refresh_colors.sh"

"$HOME/.config/hypr/scripts/lock_wallpaper.sh" "$img"
