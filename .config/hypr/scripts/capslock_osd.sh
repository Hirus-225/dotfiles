#!/bin/bash
# OSD du verrouillage majuscule, dans l'îlot de la barre Quickshell
# (~/.config/quickshell/minimal/Osd.qml). Remplace SwayOSD et son backend
# libinput, qui ne servaient plus qu'à ça.
#
# Appelé au RELÂCHEMENT de Caps Lock (bind dans media-controls.lua) : à ce
# moment Hyprland a déjà basculé l'état. Même lecture que l'écran de
# verrouillage : verrouillé si AU MOINS un clavier l'est.
if hyprctl devices -j | grep -q '"capsLock": true'; then state=true; else state=false; fi
exec qs ipc -c minimal call osd capslock "$state" >/dev/null 2>&1
