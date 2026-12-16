#!/bin/bash
# Rétroéclairage du clavier (MacBook, LED smc::kbd_backlight) + retour visuel.
# brightnessctl pilote la classe "leds". L'OSD est la pastille de l'horloge de
# la barre Quickshell, prévenue par IPC (la LED n'émet aucun signal qu'elle
# pourrait suivre seule). Si la barre ne tourne pas, repli sur SwayOSD.
#
# Usage : kbd_backlight.sh up | down

DEV="smc::kbd_backlight"
STEP=15   # pas en pourcentage

case "$1" in
    up)   brightnessctl -q -d "$DEV" set "+${STEP}%" ;;
    down) brightnessctl -q -d "$DEV" set "${STEP}%-" ;;
    *)    echo "Usage: $0 up|down" >&2; exit 1 ;;
esac

cur=$(brightnessctl -d "$DEV" get)
max=$(brightnessctl -d "$DEV" max)
progress=$(awk "BEGIN{printf \"%.2f\", $cur/$max}")

qs ipc -c minimal call osd keyboard "$progress" >/dev/null 2>&1 \
    || swayosd-client --custom-icon keyboard-brightness-symbolic --custom-progress "$progress"
