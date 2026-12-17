#!/usr/bin/env bash

# Thème Pywal pour Rofi
theme="~/.cache/wal/colors-rofi-dark.rasi"

# Options du menu principal
lock="󰌾 Verrouiller"
logout="󰍃 Déconnexion"
suspend="󰤄 Veille"
reboot="󰜉 Redémarrer"
shutdown="󰐥 Éteindre"

# Fonction de confirmation via Rofi
confirm_exit() {
    echo -e "Oui\nNon" | rofi -dmenu -i -p "Confirmer ?"
}

# Choix de l'action principale
selected_option=$(echo -e "$lock\n$logout\n$suspend\n$reboot\n$shutdown" | rofi -dmenu -i -p "Système :")

# Logique d'exécution
case "$selected_option" in
"$lock")
    # Ici on lance l'outil de verrouillage (indispensable pour la sécurité)
    hyprlock
    ;;
"$logout")
    # Syntaxe Lua (Hyprland >= 0.55) : `hyprctl dispatch exit` est refusé.
    if [[ $(confirm_exit) == "Oui" ]]; then hyprctl dispatch 'hl.dsp.exit()'; fi
    ;;
"$suspend")
    if [[ $(confirm_exit) == "Oui" ]]; then systemctl suspend; fi
    ;;
"$reboot")
    if [[ $(confirm_exit) == "Oui" ]]; then systemctl reboot; fi
    ;;
"$shutdown")
    if [[ $(confirm_exit) == "Oui" ]]; then systemctl poweroff; fi
    ;;
esac
