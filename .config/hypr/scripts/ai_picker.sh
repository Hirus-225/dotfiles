#!/usr/bin/env bash
# Sélecteur d'IA (Super+I) : choisit Claude ou ChatGPT dans Rofi, puis ouvre
# l'application de bureau, ou ramène sa fenêtre au premier plan.
#
# Usage : ai_picker.sh [claude|chatgpt]   (sans argument : affiche le choix)

set -u

choose() {
    printf 'Claude\0icon\x1fclaude-desktop\nChatGPT\0icon\x1fchatgpt\n' |
        rofi -dmenu -i -no-custom -p "IA" \
            -theme-str 'window { width: 360px; } listview { lines: 2; } mainbox { children: [ "inputbar", "listview" ]; } entry { placeholder: "Claude ou ChatGPT…"; }'
}

choice=${1:-$(choose)}

case "${choice,,}" in
claude) class='com.anthropic.Claude' command=claude-desktop ;;
# Classe « chatgpt » en Wayland natif, « Chatgpt » sous XWayland.
chatgpt) class='[Cc]hatgpt' command=chatgpt ;;
*) exit 0 ;;
esac

if hyprctl clients | grep -qE "^[[:space:]]*class: $class\$"; then
    hyprctl dispatch "hl.dsp.focus({ window = \"class:^$class\$\" })" >/dev/null
else
    # Pas de fenêtre : lance l'application, ou réaffiche celle restée en fond.
    setsid -f "$command" &>/dev/null
fi
