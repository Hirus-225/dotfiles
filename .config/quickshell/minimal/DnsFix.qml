pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Correctif DNS du Wi-Fi actif : l'interrupteur de la page Réseau pilote le
// script ~/Projets/scripts/reparer_dns_wifi.py, qui garde les réglages
// d'origine de chaque réseau et revient en arrière en cas d'échec.
// Singleton, et pas un Process de la page : changer de page le tuerait entre
// la modification du profil et la reconnexion.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/Projets/scripts/reparer_dns_wifi.py"

    property bool available: false   // script présent et Wi-Fi connecté
    property bool applied: false
    property string problem: ""      // pourquoi `available` est faux
    property string result: ""       // issue de la dernière action
    property bool failed: false
    readonly property bool busy: write.running

    property string uuid: ""
    property string iface: ""
    property bool saved: false

    // stderr rejoint stdout : une seule sortie à lire, erreurs comprises.
    function command(args): var {
        return ["sh", "-c", 'exec python3 "$0" "$@" 2>&1', script].concat(args);
    }
    function refresh(): void {
        if (!busy) read.running = true;
    }
    function clearResult(): void {
        if (!busy) result = "";
    }

    function toggle(): void {
        if (busy || !available) return;
        result = "";
        failed = false;
        if (!applied) {
            write.command = command(["--interface", iface]);
        } else if (saved) {
            write.command = command(["--restore", "--interface", iface]);
        } else {
            // Correctif posé à la main, donc sans sauvegarde : le script refuse
            // de restaurer. On revient aux DNS donnés par la box.
            write.command = ["sh", "-c",
                'export LC_ALL=C; { nmcli connection modify uuid "$1" ipv4.dns "" ipv4.ignore-auto-dns no ipv6.ignore-auto-dns no'
                + ' && nmcli --wait 45 connection up uuid "$1" ifname "$2"; } 2>&1 || echo "❌ Retour aux DNS de la box impossible."',
                "sh", uuid, iface];
        }
        write.running = true;
    }

    Process {
        id: read
        command: root.command(["--status"])
        stdout: StdioCollector {
            onStreamFinished: {
                const wifi = /Wi-Fi actif sur (\S+) · UUID (\S+)/.exec(text);
                root.available = wifi !== null && !text.includes("❌");
                root.iface = wifi?.[1] ?? "";
                root.uuid = wifi?.[2] ?? "";
                root.saved = text.includes("Sauvegarde disponible");
                root.applied = /ipv4\.dns = 1\.1\.1\.1, ?8\.8\.8\.8$/m.test(text)
                    && /ipv4\.ignore-auto-dns = yes/.test(text)
                    && /ipv6\.ignore-auto-dns = yes/.test(text);
                root.problem = root.available ? ""
                    : /❌ (.*)/.exec(text)?.[1] ?? "Script introuvable : ~/Projets/scripts/reparer_dns_wifi.py";
            }
        }
    }
    Process {
        id: write
        stdout: StdioCollector {
            onStreamFinished: {
                const error = /❌ (.*)/.exec(text)?.[1];
                const warning = /⚠️ +(Google.*|Vérification.*)/.exec(text)?.[1];
                root.failed = error !== undefined || warning !== undefined;
                root.result = error ?? warning
                    ?? (text.includes("Google répond") ? "Google répond." : "");
            }
        }
        onExited: read.running = true
    }
}
