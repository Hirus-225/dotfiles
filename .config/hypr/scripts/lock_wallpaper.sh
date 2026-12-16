#!/bin/bash
# Prépare le fond de l'écran de verrouillage Quickshell (~/.config/quickshell/lock).
# Usage : lock_wallpaper.sh <image>
#
# Recadré à la taille du plus grand écran et flouté UNE fois, ici, au
# changement de fond d'écran : le verrou n'a ni flou à calculer en direct
# (Intel HD 6000), ni JPEG 4K à décoder au moment de verrouiller.
# Flou fait à 1/4 de résolution puis ré-agrandi : même rendu qu'un gros flou,
# une fraction du temps.
# Écriture atomique (tmp + mv) : un verrou qui démarre pendant la génération
# lit l'ancien fichier entier, jamais un fichier à moitié écrit.

img="$1"
out="$HOME/.cache/wal/lock_wallpaper.jpg"

[ -f "$img" ] || { echo "lock_wallpaper.sh: image introuvable : $img" >&2; exit 1; }

size=$(hyprctl monitors -j 2>/dev/null | python3 -c '
import json, sys
try:
    m = max(json.load(sys.stdin), key=lambda m: m["width"] * m["height"])
    print("%dx%d" % (m["width"], m["height"]))
except Exception:
    pass')
[ -n "$size" ] || size=1440x900

tmp="$out.tmp.$$"
if magick "$img" -resize "${size}^" -gravity center -extent "$size" \
        -scale 25% -blur 0x2 -resize "${size}!" -quality 90 "jpg:$tmp"; then
    mv -f "$tmp" "$out"
else
    rm -f "$tmp"
    exit 1
fi
