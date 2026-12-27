#!/bin/bash

WAL_COLORS="$HOME/.cache/wal/colors"
HYPR_COLORS="$HOME/.cache/wal/colors-hyprland.conf"

# Attendre que Pywal ait fini d'écrire le fichier de couleurs (max ~2s)
for _ in $(seq 1 20); do
    [ -s "$WAL_COLORS" ] && break
    sleep 0.1
done

if [ ! -s "$WAL_COLORS" ]; then
    notify-send "Erreur" "Pywal n'a pas encore généré les couleurs."
    exit 1
fi

# --- Palette pywal pour hyprlock ---
# colors-hyprland.conf ($color0..$colorN) : hyprlang, sourcé par hyprlock.conf
# (hyprlock n'a pas migré vers Lua). Hyprland lui-même suit matugen, plus bas.
#
# Écriture ATOMIQUE : on remplit d'abord un fichier temporaire, puis on le
# renomme d'un coup (mv). Ainsi hyprlock ne lit jamais un fichier vide ou
# partiel — sinon $color1 est indéfini (« failed to parse $color1 as a color »).
TMP=$(mktemp "${HYPR_COLORS}.XXXXXX")

i=0
while IFS= read -r line; do
    hex=$(printf '%s' "$line" | tr -d '#')
    if [ -n "$hex" ]; then
        printf '$color%d = rgb(%s)\n' "$i" "$hex" >>"$TMP"
    fi
    i=$((i + 1))
done <"$WAL_COLORS"

# foreground / background (utilisés par hyprlock) depuis colors.sh
WAL_SH="$HOME/.cache/wal/colors.sh"
if [ -s "$WAL_SH" ]; then
    FG=$(sed -n "s/^foreground='#\(.*\)'.*/\1/p" "$WAL_SH")
    BG=$(sed -n "s/^background='#\(.*\)'.*/\1/p" "$WAL_SH")
    if [ -n "$FG" ]; then
        printf '$foreground = rgb(%s)\n' "$FG" >>"$TMP"
    fi
    if [ -n "$BG" ]; then
        printf '$background = rgb(%s)\n' "$BG" >>"$TMP"
    fi
fi

# Renommage atomique (même système de fichiers → instantané et sûr).
mv -f "$TMP" "$HYPR_COLORS"

# --- Palette Material pour la barre Quickshell (matugen) ---
# Pywal reste la source de hyprlock. La barre Quickshell lit cette
# palette (~/.config/quickshell/minimal/Theme.qml), et Hyprland, kitty, Neovim,
# Yazi et GTK en dérivent (matugen_apps.py). Elle donne des rôles
# nommés (surface, primary, texte sur primary…) au lieu de 16 couleurs brutes.
# Quickshell surveille le fichier : pas de rechargement à déclencher.
#
# --source-color-index 0 : la couleur dominante de l'image. Sans lui, matugen
# demande de choisir dans un terminal dès que l'image en propose plusieurs, et
# échoue hors terminal (ce script tourne depuis Hyprland).
#
# Même écriture atomique que ci-dessus. En cas d'échec, l'ancien fichier reste
# en place ; s'il n'y en a jamais eu, la barre utilise la palette pywal.
MATUGEN_OUT="$HOME/.cache/matugen/quickshell.json"
WALLPAPER=$(cat "$HOME/.cache/wal/wal" 2>/dev/null)
if command -v matugen >/dev/null && [ -f "$WALLPAPER" ]; then
    mkdir -p "$(dirname "$MATUGEN_OUT")"
    TMP_MAT=$(mktemp "${MATUGEN_OUT}.XXXXXX")
    if matugen image "$WALLPAPER" --source-color-index 0 --json hex --dry-run -q >"$TMP_MAT" 2>/dev/null \
        && [ -s "$TMP_MAT" ]; then
        mv -f "$TMP_MAT" "$MATUGEN_OUT"
    else
        rm -f "$TMP_MAT"
    fi
fi

# --- Couleurs de swaync, alignées sur la barre Quickshell ---
# swaync lit ~/.cache/matugen/colors-swaync.css (@import en tête de
# ~/.config/swaync/style.css) : les mêmes rôles Material que la barre
# (surface, primary, texte sur primary…), sous forme de @define-color md_*.
#
# Repli sur pywal si la palette matugen manque : le fichier doit TOUJOURS
# exister, sinon l'@import échoue et swaync perd toutes ses couleurs.
# Écriture atomique (os.replace) comme le reste du script.
SWAYNC_COLORS="$HOME/.cache/matugen/colors-swaync.css"
mkdir -p "$(dirname "$SWAYNC_COLORS")"
python3 -I - "$MATUGEN_OUT" "$HOME/.cache/wal/colors.json" "$SWAYNC_COLORS" <<'PY'
import json, os, sys, tempfile

mat_path, wal_path, out_path = sys.argv[1:4]

MATERIAL = {
    "md_surface": "surface",
    "md_surface_container": "surface_container",
    "md_surface_container_high": "surface_container_high",
    "md_on_surface": "on_surface",
    "md_on_surface_variant": "on_surface_variant",
    "md_primary": "primary",
    "md_on_primary": "on_primary",
    "md_secondary": "secondary",
    "md_outline_variant": "outline_variant",
    "md_error": "error",
    "md_on_error": "on_error",
}

try:
    colors = json.load(open(mat_path))["colors"]
    roles = {name: colors[role]["dark"]["color"] for name, role in MATERIAL.items()}
    source = "matugen"
except Exception:
    wal = json.load(open(wal_path))
    c, sp = wal["colors"], wal["special"]
    roles = {
        "md_surface": sp["background"],
        "md_surface_container": sp["background"],
        "md_surface_container_high": c["color8"],
        "md_on_surface": sp["foreground"],
        "md_on_surface_variant": c["color7"],
        "md_primary": c["color4"],
        "md_on_primary": sp["background"],
        "md_secondary": c["color5"],
        "md_outline_variant": c["color8"],
        "md_error": c["color1"],
        "md_on_error": sp["background"],
    }
    source = "pywal (repli)"

lines = [f"/* Généré par ~/.config/hypr/scripts/refresh_colors.sh ({source}). Ne pas éditer. */"]
lines += [f"@define-color {name} {value};" for name, value in roles.items()]

fd, tmp = tempfile.mkstemp(dir=os.path.dirname(out_path), prefix=".colors-swaync.")
with os.fdopen(fd, "w") as f:
    f.write("\n".join(lines) + "\n")
os.replace(tmp, out_path)
PY

# --- Hyprland, kitty, Neovim, Yazi et GTK (Thunar), mêmes rôles que la barre ---
# Écrit colors-hyprland.lua (modules/colors.lua, relu par le reload final),
# colors-kitty.conf (include dans kitty.conf), colors-nvim.lua (surveillé par
# nvim, qui suit donc en direct), yazi-theme.toml (lien
# ~/.config/yazi/theme.toml) et colors-gtk{3,4}.css (@import dans
# ~/.config/gtk-{3,4}.0/gtk.css, lus par le thème adw-gtk3).
# Yazi et les applis GTK relisent leurs couleurs au prochain lancement.
python3 -I "$HOME/.config/hypr/scripts/matugen_apps.py" \
    "$MATUGEN_OUT" "$HOME/.cache/wal/colors.json" "$(dirname "$SWAYNC_COLORS")"

# Kitty relit sa config sur SIGUSR1 : les fenêtres ouvertes changent aussitôt.
pkill -USR1 -x kitty

# --- Écran de connexion (greetd) ---
# Copie la palette là où il peut la lire ; sans effet s'il n'est pas installé.
"$HOME/.config/hypr/scripts/greeter_theme.sh"

# --- Rechargement des composants UI ---

# Plus de waybar ni de SwayOSD à recharger : la barre et l'OSD sont Quickshell,
# qui suit lui-même ~/.cache/matugen/quickshell.json.

# 1. SwayNC : plus lancé, les notifications sont servies par Quickshell
# (~/.config/quickshell/minimal/Notifs.qml), qui suit lui-même sa palette.
# Retour arrière : supprimer les fichiers de ~/.local/share/dbus-1/services/
# qui masquent swaync, puis décommenter la ligne ci-dessous.
# swaync-client -rs

# 2. Hyprland
hyprctl reload

# Optionnel : Notification de succès
# notify-send "Système" "Couleurs mises à jour avec succès" -i "color-management"
