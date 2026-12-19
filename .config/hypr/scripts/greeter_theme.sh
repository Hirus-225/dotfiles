#!/bin/bash
# Copie le fond flouté et les palettes là où l'écran de connexion peut les lire
# (dossier personnel en 710 : le compte « greeter » n'y a pas accès).
# Appelé par refresh_colors.sh et lock_wallpaper.sh. Ne fait rien si l'écran de
# connexion n'est pas installé (dépôt dotfiles, dossier greeter/).
# Copie atomique (tmp + mv), comme le reste.
dest="${GREETER_THEME_HOME:-/var/lib/greeter-theme}"
[ -d "$dest" ] && [ -w "$dest" ] || exit 0

for rel in .cache/wal/lock_wallpaper_sharp.jpg .cache/wal/lock_wallpaper.jpg .cache/wal/colors.json .cache/matugen/quickshell.json; do
    [ -s "$HOME/$rel" ] || continue
    tmp="$dest/$rel.tmp.$$"
    if install -D -m 644 "$HOME/$rel" "$tmp"; then mv -f "$tmp" "$dest/$rel"; else rm -f "$tmp"; fi
done
# install -D suit l'umask pour les dossiers : on garantit la lecture.
chmod 755 "$dest/.cache" "$dest/.cache/wal" "$dest/.cache/matugen" 2>/dev/null
exit 0
