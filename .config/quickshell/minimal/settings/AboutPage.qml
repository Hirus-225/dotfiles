import Quickshell
import Quickshell.Io
import QtQuick
import qs

SettingsPage {
    id: root

    property var info: ({})
    property string updates: ""

    component Line: SettingRow {
        property string value: ""
        visible: value !== ""
        StyledText {
            width: Math.min(implicitWidth, 400)
            elide: Text.ElideRight
            text: value
            color: Theme.fgSecondary
        }
    }

    SettingsGroup {
        title: "Appareil"
        Line { label: "Nom"; value: root.info.host ?? "" }
        Line { label: "Modèle"; value: root.info.model ?? "" }
        Line { label: "Processeur"; value: root.info.cpu ?? "" }
        Line { label: "Carte graphique"; value: root.info.gpu ?? "" }
        Line { label: "Mémoire"; value: root.info.mem ?? "" }
        SettingRow {
            label: "Stockage"
            detail: root.info.disk ?? ""
            Gauge { width: 200; height: 8; radius: 4; value: (parseInt(root.info.diskpct) || 0) / 100 }
        }
    }
    SettingsGroup {
        title: "Système"
        Line { label: "Distribution"; value: root.info.os ?? "" }
        Line { label: "Noyau"; value: root.info.kernel ?? "" }
        Line { label: "Hyprland"; value: root.info.hyprland ?? "" }
        Line { label: "Quickshell"; value: root.info.qs ?? "" }
        Line { label: "Paquets installés"; value: root.info.packages ?? "" }
        Line { label: "Allumé depuis"; value: root.info.uptime ?? "" }
    }
    SettingsGroup {
        title: "Mises à jour"
        SettingRow {
            label: check.running ? "Recherche…" : root.updates || "Pas encore vérifiées"
            detail: "Paquets des dépôts Arch, sans l'AUR"
            SettingButton { text: "Rechercher"; enabled: !check.running; onClicked: check.running = true }
            SettingButton {
                text: "Installer"
                onClicked: Quickshell.execDetached(["kitty", "--hold", "-e", "sudo", "pacman", "-Syu"])
            }
        }
    }

    // checkupdates : 0 = liste, 2 = rien à mettre à jour, 1 = échec.
    Process {
        id: check
        command: ["checkupdates", "--nocolor"]
        stdout: StdioCollector { id: found }
        onExited: code => {
            const n = found.text.trim() === "" ? 0 : found.text.trim().split("\n").length;
            root.updates = code === 2 ? "Le système est à jour"
                         : code !== 0 ? "Vérification impossible"
                         : n === 1    ? "1 mise à jour disponible" : n + " mises à jour disponibles";
        }
    }

    Process {
        running: true
        command: ["sh", "-c", `export LC_ALL=C.UTF-8
            . /etc/os-release; echo "os=$PRETTY_NAME"
            echo "host=$(cat /etc/hostname)"
            echo "model=$(cat /sys/class/dmi/id/product_name 2>/dev/null)"
            echo "cpu=$(sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | head -1)"
            echo "gpu=$(lspci 2>/dev/null | sed -n 's/.*\\(VGA\\|3D\\)[^:]*: //p' | head -1)"
            echo "mem=$(awk '/^MemTotal/ {printf "%.1f Go", $2 / 1048576}' /proc/meminfo | tr . ,)"
            echo "kernel=$(uname -r)"
            echo "hyprland=$(hyprctl version -j | sed -n 's/.*"version": "\\(.*\\)".*/\\1/p')"
            echo "qs=$(qs --version | sed 's/^[Qq]uickshell //; s/[ ,].*//')"
            echo "packages=$(pacman -Qq | wc -l)"
            echo "uptime=$(awk '{d=int($1/86400); h=int($1%86400/3600); m=int($1%3600/60); if (d) printf "%d j ", d; if (d||h) printf "%d h ", h; printf "%d min", m}' /proc/uptime)"
            df -h --output=used,size,pcent / | awk 'NR==2 {print "disk=" $1 " utilisés sur " $2; print "diskpct=" $3}'`]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const l of text.split("\n")) {
                    const i = l.indexOf("=");
                    if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim();
                }
                root.info = o;
            }
        }
    }
}
