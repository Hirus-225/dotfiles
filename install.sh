#!/usr/bin/env bash
# Installe mon environnement Hyprland + Quickshell sur Arch / EndeavourOS.
#
#   git clone https://github.com/Hirus-225/dotfiles.git ~/Projets/dotfiles
#   ~/Projets/dotfiles/install.sh --dry-run    # montre ce qui serait fait
#   ~/Projets/dotfiles/install.sh              # le fait
#
# Relançable sans risque : chaque étape saute ce qui est déjà en place. C'est
# aussi la commande à lancer après un « git pull » sur une machine installée :
# elle ajoute les nouveaux paquets et redémarre la barre si besoin.
#
# Rien n'est jamais écrasé : un fichier ou dossier existant est renommé en
# <nom>.bak-<date> avant d'être remplacé par un lien vers ce dépôt.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y-%m-%d_%H%M%S)"
ALL_STEPS=(packages links defaults services theme bar)
# À demander explicitement (--only greeter) : touche à la connexion au système.
EXTRA_STEPS=(greeter)

DRY=0
APPS=1
MACBOOK=0
YES=0
STEPS=("${ALL_STEPS[@]}")

usage() {
    cat <<EOF
Usage : $(basename "$0") [options]

  -n, --dry-run     Affiche ce qui serait fait, ne change rien.
      --no-apps     Saute les applications (packages/apps.txt, partie @apps de aur.txt).
      --macbook     Ajoute les pilotes du MacBook (packages/macbook.txt).
      --only LISTE  N'exécute que ces étapes, séparées par des virgules :
                    ${ALL_STEPS[*]}
                    et, jamais exécutée par défaut : ${EXTRA_STEPS[*]} (écran de connexion)
  -y, --yes         Ne demande pas de confirmation à pacman / yay.
  -h, --help        Cette aide.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -n|--dry-run) DRY=1 ;;
        --no-apps)    APPS=0 ;;
        --macbook)    MACBOOK=1 ;;
        --only)       shift; IFS=, read -r -a STEPS <<<"${1:-}" ;;
        -y|--yes)     YES=1 ;;
        -h|--help)    usage; exit 0 ;;
        *) echo "Option inconnue : $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

# --- Affichage --------------------------------------------------------------
c_step=$'\e[1;34m'; c_ok=$'\e[32m'; c_warn=$'\e[33m'; c_dry=$'\e[2m'; c_off=$'\e[0m'
step() { printf '\n%s==> %s%s\n' "$c_step" "$*" "$c_off"; }
ok()   { printf '  %s✓%s %s\n' "$c_ok" "$c_off" "$*"; }
warn() { printf '  %s!%s %s\n' "$c_warn" "$c_off" "$*" >&2; }
die()  { printf '%sErreur :%s %s\n' "$c_warn" "$c_off" "$*" >&2; exit 1; }

# Exécute une commande, ou l'affiche seulement en --dry-run.
run() {
    if [ "$DRY" = 1 ]; then
        printf '  %s[dry-run]%s %s\n' "$c_dry" "$c_off" "$*"
    else
        printf '  %s$%s %s\n' "$c_dry" "$c_off" "$*"
        "$@"
    fi
}

# Lit une liste : retire commentaires, espaces de fin et lignes vides.
read_list() { sed 's/#.*//; s/[[:space:]]*$//; /^[[:space:]]*$/d' "$1"; }

has() { command -v "$1" >/dev/null 2>&1; }

# --- Étape 1 : paquets ------------------------------------------------------
step_packages() {
    step "Paquets"
    has pacman || die "pacman introuvable : ce script vise Arch / EndeavourOS."

    local -a repo=() aur=() missing=()
    mapfile -t repo < <(read_list "$REPO/packages/desktop.txt")
    [ "$APPS" = 1 ] && mapfile -t -O "${#repo[@]}" repo < <(read_list "$REPO/packages/apps.txt")

    # aur.txt : tout ce qui précède « @apps » est toujours installé.
    local in_apps=0 line
    while IFS= read -r line; do
        if [ "$line" = "@apps" ]; then in_apps=1; continue; fi
        if [ "$in_apps" = 0 ] || [ "$APPS" = 1 ]; then aur+=("$line"); fi
    done < <(read_list "$REPO/packages/aur.txt")

    if [ "$MACBOOK" = 1 ]; then
        while IFS= read -r line; do
            case "$line" in aur:*) aur+=("${line#aur:}") ;; *) repo+=("$line") ;; esac
        done < <(read_list "$REPO/packages/macbook.txt")
    fi

    local -a confirm=()
    [ "$YES" = 1 ] && confirm=(--noconfirm)

    # Seuls les paquets absents sont passés à pacman (base-devel est un groupe).
    local p
    for p in "${repo[@]}"; do
        pacman -Qq "$p" >/dev/null 2>&1 || pacman -Qqg "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    if [ ${#missing[@]} -eq 0 ]; then
        ok "Dépôts officiels : ${#repo[@]} paquets, tous déjà installés."
    else
        ok "Dépôts officiels : ${#missing[@]} à installer sur ${#repo[@]}."
        run sudo pacman -S --needed "${confirm[@]}" "${missing[@]}"
    fi

    if ! has yay; then
        ok "yay absent : installation depuis l'AUR (yay-bin)."
        local tmp
        tmp="$(mktemp -d)"
        run sudo pacman -S --needed "${confirm[@]}" git base-devel
        run git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
        if [ "$DRY" = 1 ]; then
            run makepkg -si --dir "$tmp/yay-bin"
        else
            (cd "$tmp/yay-bin" && makepkg -si "${confirm[@]}")
        fi
        rm -rf "$tmp"
    fi

    missing=()
    for p in "${aur[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p"); done
    if [ ${#missing[@]} -eq 0 ]; then
        ok "AUR : ${#aur[@]} paquets, tous déjà installés."
    else
        ok "AUR : ${#missing[@]} à installer sur ${#aur[@]}."
        run yay -S --needed "${confirm[@]}" "${missing[@]}"
    fi
}

# --- Étape 2 : liens vers le dépôt -----------------------------------------
# Après avoir mis l'ancien dossier de côté, on y récupère les fichiers que le
# dépôt ignore exprès (.gitignore) : réglages générés par la barre, signets GTK,
# préférences Thunar… Ils continuent de servir, sans être versionnés.
carry_ignored() {
    local backup="$1" rel="$2" f
    [ -d "$backup" ] || return 0
    while IFS= read -r -d '' f; do
        f="${f#./}"
        [ -e "$REPO/$rel/$f" ] && continue
        if git -C "$REPO" check-ignore -q "$rel/$f"; then
            mkdir -p "$(dirname "$REPO/$rel/$f")"
            cp -a "$backup/$f" "$REPO/$rel/$f"
            ok "  repris de l'ancien dossier : $rel/$f"
        fi
    done < <(cd "$backup" && find . \( -type f -o -type l \) -print0)
}

step_links() {
    step "Liens vers le dépôt ($REPO)"
    local rel src dst
    while IFS= read -r rel; do
        src="$REPO/$rel"
        dst="$HOME/$rel"
        if [ ! -e "$src" ]; then
            warn "$rel absent du dépôt, ignoré."
            continue
        fi
        if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
            ok "$rel déjà lié."
            continue
        fi
        if [ -e "$dst" ] || [ -L "$dst" ]; then
            run mv "$dst" "$dst.bak-$STAMP"
            if [ ! -d "$dst" ] && [ ! -d "$dst.bak-$STAMP" ]; then
                :   # un simple fichier : rien à reprendre
            elif [ "$DRY" = 1 ]; then
                printf '  %s[dry-run]%s reprise des fichiers ignorés par git depuis %s\n' \
                    "$c_dry" "$c_off" "$dst.bak-$STAMP"
            else
                carry_ignored "$dst.bak-$STAMP" "$rel"
            fi
        fi
        [ -d "$(dirname "$dst")" ] || run mkdir -p "$(dirname "$dst")"
        run ln -s "$src" "$dst"
    done < <(read_list "$REPO/links.txt")

    # Certaines configs contiennent des chemins absolus (/home/zogoue_charles).
    if [ "$HOME" != "/home/zogoue_charles" ]; then
        warn "HOME n'est pas /home/zogoue_charles : ces fichiers ont des chemins à adapter :"
        git -C "$REPO" grep -l "/home/zogoue_charles" -- .config .local 2>/dev/null \
            | sed 's|^|      |' >&2 || true
    fi
}

# --- Étape 3 : réglages par défaut d'une machine neuve ---------------------
step_defaults() {
    step "Réglages par défaut"
    local gen="$HOME/.config/hypr/generated"

    # hypridle.conf « source » ce fichier : sans lui, hypridle n'a aucun délai.
    # Même format que celui écrit par la fenêtre Paramètres (minimal/Settings.qml).
    if [ -f "$gen/hypridle.conf" ]; then
        ok "Délais de veille déjà réglés."
    else
        run mkdir -p "$gen"
        if [ "$DRY" = 1 ]; then
            run "écrire $gen/hypridle.conf (écran 20 min, verrou 30 min, veille 45 min)"
        else
            cat >"$gen/hypridle.conf" <<'EOF'
# Écrit par le volet Paramètres de Quickshell (minimal/Settings.qml).
# Ne pas éditer à la main : il est réécrit en entier à chaque réglage.
# qs:dpms=1200 lock=1800 suspend=2700

listener {
    timeout = 1200
    on-timeout = ~/.config/hypr/scripts/dpms.sh off
    on-resume = ~/.config/hypr/scripts/dpms.sh on
}

listener {
    timeout = 1800
    on-timeout = loginctl lock-session
}

listener {
    timeout = 2700
    on-timeout = systemctl suspend
}
EOF
            ok "Délais de veille par défaut écrits."
        fi
    fi
    # Écrans et options Hyprland n'ont pas besoin de défaut : sans
    # generated/monitors.lua ni generated/settings.lua, les modules gardent leurs
    # propres valeurs (« preferred, auto » pour les écrans).

    local d
    for d in "$HOME/Images/Wallpapers" "$HOME/.cache/wal" "$HOME/.cache/matugen"; do
        [ -d "$d" ] || run mkdir -p "$d"
    done
    ok "Dossiers des fonds d'écran et des palettes présents."
}

# --- Étape 4 : services -----------------------------------------------------
enable_unit() {
    local scope="$1" unit="$2"
    local -a ctl=(systemctl)
    [ "$scope" = user ] && ctl=(systemctl --user)
    if ! "${ctl[@]}" list-unit-files "$unit" >/dev/null 2>&1 \
        || ! "${ctl[@]}" list-unit-files "$unit" | grep -q "^$unit"; then
        warn "$unit introuvable (paquet absent ?), ignoré."
        return
    fi
    if "${ctl[@]}" is-enabled -q "$unit" 2>/dev/null; then
        ok "$unit déjà activé."
    elif [ "$scope" = user ]; then
        run systemctl --user enable --now "$unit"
    else
        run sudo systemctl enable --now "$unit"
    fi
}

step_services() {
    step "Services"
    local u
    for u in NetworkManager.service bluetooth.service power-profiles-daemon.service; do
        enable_unit system "$u"
    done
    for u in pipewire.socket pipewire-pulse.socket wireplumber.service; do
        enable_unit user "$u"
    done

    # Prise en compte des fichiers qui masquent swaync, sans redémarrer.
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        run busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus ReloadConfig
    fi
}

# --- Étape 5 : première palette de couleurs --------------------------------
step_theme() {
    step "Thème (pywal + matugen)"
    run fc-cache -f

    if [ -s "$HOME/.cache/wal/colors" ] && [ -s "$HOME/.cache/matugen/quickshell.json" ]; then
        ok "Palette déjà générée : rien à faire (change de fond avec Super+W)."
        return
    fi
    if ! has wal || ! has matugen; then
        warn "wal ou matugen manquant : lance d'abord l'étape packages."
        return
    fi

    local wp
    wp="$(find "$HOME/Images/Wallpapers" -maxdepth 1 -type f \
        \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) \
        2>/dev/null | sort | head -n 1)"
    if [ -z "$wp" ]; then
        # Aucun fond : on en fabrique un, juste pour amorcer la palette.
        wp="$HOME/Images/Wallpapers/degrade.png"
        run magick -size 1920x1080 "gradient:#1e1e2e-#5b6ee1" "$wp"
    fi
    ok "Fond de départ : $wp"
    run wal -i "$wp" -n -s -q
    run cp "$wp" "$HOME/.cache/wal/current_wallpaper.png"
    # refresh_colors.sh recharge aussi Hyprland : hors session, ce rechargement
    # échoue sans gravité, les fichiers de couleurs sont écrits quand même.
    run "$HOME/.config/hypr/scripts/refresh_colors.sh" || warn "refresh_colors.sh a signalé une erreur."
    run "$HOME/.config/hypr/scripts/lock_wallpaper.sh" "$wp" || warn "lock_wallpaper.sh a échoué."
}

# --- Étape 6 : barre déjà lancée --------------------------------------------
# Quickshell recharge à chaud un fichier modifié, mais ne voit pas un fichier
# AJOUTÉ (« X is not a type ») et garde alors l'ancienne barre. Après un git
# pull, il faut donc la redémarrer. Seulement si un fichier est plus récent
# qu'elle : redémarrer vide l'historique des notifications.
bar_pid() {
    qs list --all 2>/dev/null | awk '
        /Process ID:/ { pid = $NF }
        /Config path:.*quickshell\/minimal\/shell\.qml/ { if (!found++) print pid }' || true
}

step_bar() {
    step "Barre Quickshell"
    local pid started newer
    has qs || { warn "qs manquant : lance d'abord l'étape packages."; return; }
    pid="$(bar_pid)"
    if [ -z "$pid" ] || [ -z "${WAYLAND_DISPLAY:-}" ]; then
        ok "Pas de barre dans cette session : Hyprland la lancera à l'ouverture."
        return
    fi
    started="$(LC_ALL=C ps -o lstart= -p "$pid")"
    newer="$(find "$REPO/.config/quickshell/minimal" -type f \( -name '*.qml' -o -name '*.js' \) \
        -newermt "$started" -print -quit)"
    if [ -z "$newer" ]; then
        ok "Barre à jour."
        return
    fi
    ok "Des fichiers ont changé depuis son lancement : redémarrage."
    run qs kill -c minimal || true
    if [ "$DRY" = 1 ]; then
        run qs -c minimal -d
        return
    fi
    sleep 2
    # Quickshell se relance parfois tout seul en s'arrêtant : pas de seconde barre.
    [ -n "$(bar_pid)" ] || qs -c minimal -d >/dev/null 2>&1 || true
    sleep 1
    if [ -n "$(bar_pid)" ]; then ok "Barre redémarrée."
    else warn "la barre n'a pas redémarré, lance : qs -c minimal -d"; fi
}

# --- Étape à part : écran de connexion (greetd + Quickshell) ---------------
# Copie greeter/ dans /etc/greetd. N'active RIEN : le gestionnaire de connexion
# en place (GDM…) reste aux commandes jusqu'à la bascule à la main.
step_greeter() {
    step "Écran de connexion (greetd + Quickshell)"
    local src="$REPO/greeter" dst=/etc/greetd theme=/var/lib/greeter-theme p f
    local -a missing=() confirm=()
    [ "$YES" = 1 ] && confirm=(--noconfirm)
    for p in greetd greetd-agreety gnome-keyring quickshell hyprland; do
        pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    [ ${#missing[@]} -eq 0 ] || run sudo pacman -S --needed "${confirm[@]}" "${missing[@]}"

    if [ "$DRY" = 0 ]; then
        getent passwd greeter >/dev/null || die "utilisateur « greeter » absent : le paquet greetd devait le créer."
    fi

    # Fichiers fournis par le paquet (ou une version précédente) : gardés une fois.
    for f in "$dst/config.toml" /etc/pam.d/greetd; do
        if [ -e "$f" ] && [ ! -e "$f.orig" ]; then run sudo cp -a "$f" "$f.orig"; fi
    done

    # install suit les liens : de vraies copies root, pas des liens vers $HOME.
    run sudo install -d -m 755 "$dst" "$dst/quickshell"
    run sudo install -m 644 "$src/config.toml" "$src/hyprland.lua" "$dst/"
    run sudo install -m 755 "$src/greeter.sh" "$src/session.sh" "$dst/"
    run sudo install -m 644 "$src"/quickshell/*.qml "$dst/quickshell/"
    run sudo install -m 644 "$src/pam-greetd" /etc/pam.d/greetd
    run sudo sh -c "printf 'GREETER_USER=%s\n' '$USER' >'$dst/greeter.env' && chmod 644 '$dst/greeter.env'"

    # Fond et couleurs : écrits par l'utilisateur, lus par « greeter ».
    run sudo install -d -m 755 -o "$USER" -g "$(id -gn)" "$theme"
    run "$REPO/.config/hypr/scripts/greeter_theme.sh"

    ok "Installé, pas encore activé. Bascule et retour arrière : voir README.md."
}

# --- Exécution --------------------------------------------------------------
[ "$EUID" -eq 0 ] && die "lance ce script avec ton utilisateur, pas en root (il appelle sudo lui-même)."
[ "$DRY" = 1 ] && printf '%sMode --dry-run : rien ne sera modifié.%s\n' "$c_warn" "$c_off"

for s in "${STEPS[@]}"; do
    case "$s" in
        packages|links|defaults|services|theme|bar|greeter) "step_$s" ;;
        *) die "étape inconnue : $s (attendu : ${ALL_STEPS[*]} ${EXTRA_STEPS[*]})" ;;
    esac
done

step "Terminé"

# Seulement ce qui reste vraiment à faire sur cette machine.
todo=()
[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] \
    || todo+=("Ouvrir une session « Hyprland » depuis l'écran de connexion.")
[ -n "$(find "$HOME/Images/Wallpapers" -maxdepth 1 -type f ! -name degrade.png -print -quit 2>/dev/null)" ] \
    || todo+=("Mettre ses fonds d'écran dans ~/Images/Wallpapers, puis Super+W.")
[ -f "$HOME/Projets/scripts/reparer_dns_wifi.py" ] \
    || todo+=("Cloner son dépôt « scripts » dans ~/Projets/scripts : le correctif DNS de la page Réseau en dépend.")

if [ ${#todo[@]} -eq 0 ]; then
    ok "Rien d'autre à faire."
else
    echo "  Reste à faire à la main :"
    printf '  - %s\n' "${todo[@]}"
    echo "  Et, sur une machine neuve, se connecter à 1Password, aux navigateurs, etc."
fi
