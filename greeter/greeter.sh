#!/bin/bash
# Écran de connexion, lancé par greetd (/etc/greetd/config.toml).
#
#   greeter.sh       démarre un Hyprland minimal (hyprland.lua), qui lance…
#   greeter.sh ui    …Quickshell, puis referme ce Hyprland quand il a fini.
#
# greetd n'ouvre la session de l'utilisateur qu'une fois ce script terminé.
# Si Hyprland ou Quickshell ne marche pas, on retombe sur agreety, une invite en
# mode texte : une mise à jour ratée ne doit pas empêcher de se connecter.

GREETER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export GREETER_DIR
[ -r "$GREETER_DIR/greeter.env" ] && . "$GREETER_DIR/greeter.env"
export GREETER_USER
theme_home="${GREETER_THEME_HOME:-/var/lib/greeter-theme}"
state="${XDG_RUNTIME_DIR:-/tmp}/greeter-$UID"
done_flag="$state/done"

if [ "$1" = ui ]; then
    for _ in 1 2 3; do
        # HOME : là où Theme.qml et LockSurface.qml cherchent fond et palettes.
        if HOME="$theme_home" qs -p "$GREETER_DIR/quickshell"; then
            touch "$done_flag"
            break
        fi
        sleep 1
    done
    # Uniquement le Hyprland lancé plus bas, par son PID.
    [ -n "$GREETER_COMPOSITOR_PID" ] && kill -TERM "$GREETER_COMPOSITOR_PID"
    exit 0
fi

# Console vide et sans curseur : c'est elle qu'on voit entre deux affichages.
printf '\033[2J\033[H\033[?25l'

mkdir -p -m 700 "$state"
rm -f "$done_flag"
# « greeter » n'a pas forcément de dossier personnel où écrire.
export XDG_CACHE_HOME="$state/cache" XDG_STATE_HOME="$state/state" XDG_DATA_HOME="$state/data"
[ -r /etc/locale.conf ] && . /etc/locale.conf && export LANG

(
    export GREETER_COMPOSITOR_PID=$BASHPID   # inchangé par exec
    exec Hyprland --config "$GREETER_DIR/hyprland.lua"
) >"$state/hyprland.log" 2>&1

[ -e "$done_flag" ] && exit 0
printf '\033[?25h'
echo "Écran de connexion graphique en échec (journal : $state/hyprland.log)."
exec agreety --cmd /usr/bin/start-hyprland
