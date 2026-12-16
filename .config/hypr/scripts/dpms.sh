#!/bin/bash
# Allume / éteint les écrans. Usage : dpms.sh on|off
#
# Avec la config Lua (Hyprland >= 0.55), `hyprctl dispatch dpms off` ne marche
# plus : hyprctl passe la ligne telle quelle à hl.dispatch(), qui lit
# « dpms off » comme du Lua et échoue (« ')' expected near 'off' »). Le
# dispatcher s'écrit hl.dsp.dpms({ action = ... }) — vérifié le 2026-12-13,
# dpmsStatus passe bien à false puis à true. Un script plutôt que la ligne
# entière dans hypridle.conf : accolades et guillemets dans une valeur
# hyprlang, c'est chercher les ennuis.
case "$1" in
    on|off|toggle) exec hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" ;;
    *) echo "usage: $0 on|off|toggle" >&2; exit 2 ;;
esac
