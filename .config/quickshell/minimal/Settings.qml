pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Réglages persistants des écrans et des délais d'inactivité, pour la fenêtre
// Paramètres (settings/DisplaysPage.qml, PowerPage.qml). L'audio et le profil d'énergie
// passent par Services : leurs démons (WirePlumber, power-profiles-daemon)
// enregistrent eux-mêmes le dernier choix.
//
// Ici, rien n'est appliqué « à chaud » seulement : chaque réglage est écrit
// dans un fichier que la config relit au démarrage.
//   ~/.config/hypr/generated/monitors.lua   — lu par modules/monitors.lua
//   ~/.config/hypr/generated/hypridle.conf  — inclus par hypridle.conf
// Les deux fichiers sont réécrits EN ENTIER, jamais modifiés ligne à ligne.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string monitorsPath: home + "/.config/hypr/generated/monitors.lua"
    readonly property string idlePath: home + "/.config/hypr/generated/hypridle.conf"
    readonly property string pendingPath:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-monitors.pending"

    // Délai avant le retour automatique aux anciens réglages d'écran.
    readonly property int confirmSeconds: 15

    // --- Écrans -----------------------------------------------------------------
    // [{ name, description, modes: ["1440x900@60.00", …], mode, scale, transform,
    //    position, mirror }]
    // position : "auto", "auto-right"… tel qu'écrit dans le fichier généré
    // (Hyprland ne rend que des coordonnées) ; mirror : nom de la sortie
    // recopiée, "" sinon.
    // relu de `hyprctl monitors -j` à chaque affichage de la page et après
    // chaque application.
    property var monitors: []

    // Brouillon par sortie : { "eDP-1": { mode, scale, transform } }. Les
    // flèches ne changent que lui ; « Appliquer » l'écrit. Changer de
    // définition à chaque appui de flèche ferait clignoter l'écran.
    property var draft: ({})

    function refreshMonitors(): void {
        if (!monList.running) monList.running = true;
    }

    Process {
        id: monList

        command: ["hyprctl", "monitors", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                let raw = [];
                try { raw = JSON.parse(text); } catch (e) { return; }

                const saved = root.savedRules();
                // mirrorOf : "none", ou l'identifiant de la sortie recopiée.
                const nameOf = id => (raw.find(o => String(o.id) === String(id)) || {}).name
                                  || (raw.find(o => o.name === id) || {}).name || "";

                root.monitors = raw.filter(m => !m.disabled).map(m => {
                    const current = m.width + "x" + m.height + "@" + m.refreshRate.toFixed(2);
                    const modes = (m.availableModes || []).map(s => s.replace(/Hz$/, ""));
                    if (modes.indexOf(current) === -1) modes.unshift(current);
                    return {
                        name: m.name,
                        description: m.description || "",
                        modes: modes,
                        mode: current,
                        scale: m.scale,
                        transform: m.transform,
                        position: saved[m.name]?.position ?? "auto",
                        mirror: m.mirrorOf && m.mirrorOf !== "none" ? nameOf(m.mirrorOf) : ""
                    };
                });
                root.resetDraft();
            }
        }
    }

    function resetDraft(): void {
        const d = {};
        for (const m of root.monitors)
            d[m.name] = { mode: m.mode, scale: m.scale, transform: m.transform,
                          position: m.position, mirror: m.mirror };
        root.draft = d;
    }

    function setDraft(name: string, key: string, value): void {
        if (!root.draft[name]) return;
        const d = Object.assign({}, root.draft);
        d[name] = Object.assign({}, d[name]);
        d[name][key] = value;

        // Une nouvelle définition peut rendre l'échelle invalide (taille
        // logique non entière) : on revient alors à 1.
        if (key === "mode" && root.scalesFor(value).indexOf(d[name].scale) === -1)
            d[name].scale = 1;

        root.draft = d;
    }

    readonly property bool dirty: root.monitors.some(m => {
        const d = root.draft[m.name];
        return d && root.keys.some(k => d[k] !== m[k]);
    })

    readonly property var keys: ["mode", "scale", "transform", "position", "mirror"]

    // Placement d'un écran par rapport aux autres : les positions automatiques
    // de Hyprland, qui suivent les écrans branchés sans coordonnées à tenir.
    readonly property var positions: [
        { value: "auto",       label: "Automatique" },
        { value: "auto-right", label: "À droite" },
        { value: "auto-left",  label: "À gauche" },
        { value: "auto-up",    label: "Au-dessus" },
        { value: "auto-down",  label: "En dessous" }
    ]

    // Les règles déjà écrites, par sortie : { "eDP-1": { position, mirror } }.
    function savedRules(): var {
        const out = {};
        for (const l of (monFile.text() || "").split("\n")) {
            const o = /^\s*\{ output = "([^"]+)"/.exec(l);
            if (!o) continue;
            const p = /position = "([^"]*)"/.exec(l);
            out[o[1]] = { position: p ? p[1] : "auto" };
        }
        return out;
    }

    // Hyprland refuse une échelle qui donne une taille logique non entière
    // (1440×900 à 1,6 → 900×562,5) et en choisit une autre lui-même. On ne
    // propose donc que celles qui tombent juste.
    function scalesFor(mode: string): var {
        const m = /^(\d+)x(\d+)/.exec(mode || "");
        const w = m ? parseInt(m[1]) : 0, h = m ? parseInt(m[2]) : 0;
        return [1, 1.25, 1.5, 1.6, 1.75, 2, 2.5, 3]
            .filter(s => s === 1 || (Number.isInteger(w / s) && Number.isInteger(h / s)));
    }

    // Règles déjà écrites pour des sorties absentes aujourd'hui (un écran
    // externe débranché) : gardées telles quelles.
    FileView {
        id: monFile
        path: root.monitorsPath
        blockLoading: true
        printErrors: false
    }

    function monitorsLua(): string {
        const present = root.monitors.map(m => m.name);
        const kept = (monFile.text() || "").split("\n").filter(l => {
            const m = /^\s*\{ output = "([^"]+)"/.exec(l);
            return m && present.indexOf(m[1]) === -1;
        });
        const lines = root.monitors
            .filter(m => /^[A-Za-z0-9._:-]+$/.test(m.name))
            .map(m => {
                const d = root.draft[m.name];
                const mirror = /^[A-Za-z0-9._:-]+$/.test(d.mirror)
                    ? ', mirror = "' + d.mirror + '"' : "";
                return '    { output = "' + m.name + '", mode = "' + d.mode
                    + '", position = "' + d.position + '", scale = ' + d.scale
                    + ', transform = ' + d.transform + mirror + ' },';
            });
        return "-- Écrit par le volet Paramètres de Quickshell (minimal/Settings.qml).\n"
             + "-- Ne pas éditer à la main : il est réécrit en entier à chaque réglage.\n"
             + "return {\n" + kept.concat(lines).join("\n") + "\n}\n";
    }

    // --- Application avec filet ---------------------------------------------------
    // Un mauvais réglage d'écran peut rendre l'écran illisible, et il est écrit
    // pour durer. D'où le filet : l'ancien fichier est sauvegardé, et si
    // personne ne confirme sous 15 s il est remis en place.
    //
    // Le compte à rebours vit dans un shell DÉTACHÉ et non dans un Timer : si
    // la barre plante ou se recharge pendant l'attente, le retour arrière a
    // quand même lieu. Le jeton distingue deux applications successives.
    property bool confirming: false
    property int remaining: 0
    property string token: ""

    function applyMonitors(): void {
        if (root.confirming || !root.dirty) return;
        root.token = Date.now().toString();
        Quickshell.execDetached(["sh", "-c", `
            f=$1; p=$2; tok=$3; delay=$4
            mkdir -p "$(dirname "$f")"
            if [ -e "$f" ]; then cp "$f" "$f.bak"; else printf 'return {}\\n' > "$f.bak"; fi
            printf '%s' "$5" > "$f.tmp" && mv "$f.tmp" "$f"
            printf '%s' "$tok" > "$p"
            hyprctl reload >/dev/null
            sleep "$delay"
            [ "$(cat "$p" 2>/dev/null)" = "$tok" ] || exit 0
            mv "$f.bak" "$f"; rm -f "$p"
            hyprctl reload >/dev/null`,
            "sh", root.monitorsPath, root.pendingPath, root.token,
            root.confirmSeconds.toString(), root.monitorsLua()]);
        root.remaining = root.confirmSeconds;
        root.confirming = true;
        countdown.start();
        reread.restart();
    }

    function keepMonitors(): void {
        if (!root.confirming) return;
        Quickshell.execDetached(["sh", "-c",
            '[ "$(cat "$1" 2>/dev/null)" = "$2" ] && rm -f "$1" "$3.bak"',
            "sh", root.pendingPath, root.token, root.monitorsPath]);
        root.endConfirm();
        monFile.reload();
    }

    function revertMonitors(): void {
        if (!root.confirming) return;
        Quickshell.execDetached(["sh", "-c", `
            [ "$(cat "$1" 2>/dev/null)" = "$2" ] || exit 0
            mv "$3.bak" "$3"; rm -f "$1"
            hyprctl reload >/dev/null`,
            "sh", root.pendingPath, root.token, root.monitorsPath]);
        root.endConfirm();
        reread.restart();
    }

    function endConfirm(): void {
        countdown.stop();
        root.confirming = false;
        root.remaining = 0;
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            root.remaining--;
            // Le shell détaché a remis l'ancien fichier : on relit l'état.
            if (root.remaining <= 0) {
                root.endConfirm();
                reread.restart();
            }
        }
    }

    // `hyprctl reload` rend la main avant que les écrans aient changé de mode.
    Timer {
        id: reread
        interval: 1500
        onTriggered: {
            monFile.reload();
            root.refreshMonitors();
        }
    }

    // --- Délais d'inactivité --------------------------------------------------------
    // En secondes, 0 = jamais. Lus de la ligne « # qs: » que ce fichier écrit
    // lui-même en tête du fichier généré.
    readonly property var idleDefaults: ({ dpms: 1200, lock: 1800, suspend: 2700 })

    readonly property var idleOptions: [0, 60, 120, 300, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200]

    property var idle: root.parseIdle(idleFile.text())

    function parseIdle(text: string): var {
        const out = Object.assign({}, root.idleDefaults);
        const m = /# qs:dpms=(\d+) lock=(\d+) suspend=(\d+)/.exec(text || "");
        if (m) { out.dpms = parseInt(m[1]); out.lock = parseInt(m[2]); out.suspend = parseInt(m[3]); }
        return out;
    }

    function idleLabel(s: int): string {
        if (s === 0) return "Jamais";
        if (s < 3600) return (s / 60) + " min";
        const h = Math.floor(s / 3600), min = (s % 3600) / 60;
        return h + " h" + (min ? " " + min : "");
    }

    function setIdle(key: string, seconds: int): void {
        const v = Object.assign({}, root.idle);
        v[key] = seconds;
        root.idle = v;
        idleWrite.restart();   // un seul redémarrage d'hypridle par rafale de flèches
    }

    function idleConf(): string {
        const v = root.idle;
        let s = "# Écrit par le volet Paramètres de Quickshell (minimal/Settings.qml).\n"
              + "# Ne pas éditer à la main : il est réécrit en entier à chaque réglage.\n"
              + "# qs:dpms=" + v.dpms + " lock=" + v.lock + " suspend=" + v.suspend + "\n";
        if (v.dpms > 0)
            s += "\nlistener {\n    timeout = " + v.dpms + "\n"
               + "    on-timeout = ~/.config/hypr/scripts/dpms.sh off\n"
               + "    on-resume = ~/.config/hypr/scripts/dpms.sh on\n}\n";
        if (v.lock > 0)
            s += "\nlistener {\n    timeout = " + v.lock + "\n"
               + "    on-timeout = loginctl lock-session\n}\n";
        if (v.suspend > 0)
            s += "\nlistener {\n    timeout = " + v.suspend + "\n"
               + "    on-timeout = systemctl suspend\n}\n";
        return s;
    }

    FileView {
        id: idleFile
        path: root.idlePath
        blockLoading: true
        blockWrites: true    // écrit AVANT de relancer hypridle, qui le relit
        atomicWrites: true
        printErrors: false
    }

    Timer {
        id: idleWrite
        interval: 800
        onTriggered: {
            idleFile.setText(root.idleConf());
            // hypridle ne relit pas sa config : on le relance. Détaché, pour
            // qu'il survive à la barre.
            Quickshell.execDetached(["sh", "-c", "pkill -x hypridle; exec hypridle"]);
        }
    }
}
