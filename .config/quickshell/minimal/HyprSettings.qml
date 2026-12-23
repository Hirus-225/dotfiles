pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Options de Hyprland réglées depuis la fenêtre Paramètres (fenêtres, clavier,
// souris). Seules les options MODIFIÉES ici sont écrites, dans
//   ~/.config/hypr/generated/settings.lua — lu par modules/reglages.lua,
// chargé en dernier : il l'emporte sur apparence.lua et input.lua, qui restent
// les valeurs par défaut. « Rétablir » retire donc simplement la clé.
//
// Le fichier est réécrit EN ENTIER ; sa ligne « -- qs: {…} » est ce que
// Quickshell relit.
Singleton {
    id: root

    readonly property string path: Quickshell.env("HOME") + "/.config/hypr/generated/settings.lua"

    // Liste blanche : rien d'autre n'est lu ni écrit.
    readonly property var keys: [
        "general.gaps_in", "general.gaps_out", "general.border_size",
        "decoration.rounding", "decoration.inactive_opacity", "decoration.dim_inactive",
        "decoration.blur.enabled", "decoration.shadow.enabled", "animations.enabled",
        "input.kb_layout", "input.kb_variant", "input.repeat_rate", "input.repeat_delay",
        "input.numlock_by_default",
        "input.follow_mouse", "input.sensitivity", "input.accel_profile",
        "input.left_handed", "input.natural_scroll",
        "input.touchpad.natural_scroll", "input.touchpad.tap_to_click",
        "input.touchpad.disable_while_typing", "input.touchpad.scroll_factor",
        "input.touchpad.clickfinger_behavior"
    ]

    // Valeurs en vigueur, lues de Hyprland : { "general.gaps_in": 6, … }.
    property var values: ({})
    property var overrides: root.parse(file.text())

    function parse(text: string): var {
        const m = /^-- qs: (\{.*\})$/m.exec(text || "");
        if (!m) return {};
        try {
            const raw = JSON.parse(m[1]), out = {};
            for (const k of root.keys) if (k in raw) out[k] = raw[k];
            return out;
        } catch (e) {
            return {};
        }
    }

    function num(key: string): real { return Number(root.values[key] ?? 0); }
    function on(key: string): bool { return root.values[key] === true; }
    function str(key: string): string { return String(root.values[key] ?? ""); }
    function changed(list): bool { return list.some(k => k in root.overrides); }

    function set(key: string, value): void { root.setAll({ [key]: value }); }

    function setAll(map): void {
        const o = Object.assign({}, root.overrides), v = Object.assign({}, root.values);
        for (const k in map) {
            if (root.keys.indexOf(k) === -1) continue;
            o[k] = map[k];
            v[k] = map[k];
        }
        root.overrides = o;
        root.values = v;
        write.restart();   // un seul rechargement par glissement de curseur
    }

    function reset(list): void {
        const o = Object.assign({}, root.overrides);
        for (const k of list) delete o[k];
        root.overrides = o;
        write.reread = true;
        write.restart();
    }

    function literal(v): string {
        if (typeof v === "boolean") return v ? "true" : "false";
        if (typeof v === "number" && isFinite(v)) return String(Math.round(v * 1000) / 1000);
        return '"' + String(v).replace(/[^A-Za-z0-9_, -]/g, "") + '"';
    }

    function lua(): string {
        const tree = {};
        for (const k in root.overrides) {
            const parts = k.split(".");
            let t = tree;
            for (const p of parts.slice(0, -1)) t = t[p] = t[p] ?? {};
            t[parts[parts.length - 1]] = root.literal(root.overrides[k]);
        }
        const dump = (t, pad) => Object.keys(t).map(k => typeof t[k] === "string"
            ? pad + k + " = " + t[k] + ",\n"
            : pad + k + " = {\n" + dump(t[k], pad + "    ") + pad + "},\n").join("");
        return "-- Écrit par la fenêtre Paramètres de Quickshell (minimal/HyprSettings.qml).\n"
             + "-- Ne pas éditer à la main : il est réécrit en entier à chaque réglage.\n"
             + "-- qs: " + JSON.stringify(root.overrides) + "\n"
             + "return {\n" + dump(tree, "    ") + "}\n";
    }

    FileView {
        id: file
        path: root.path
        blockLoading: true
        blockWrites: true    // écrit AVANT le rechargement, qui le relit
        atomicWrites: true
        printErrors: false
    }

    Timer {
        id: write
        property bool reread: false
        interval: 250
        onTriggered: {
            file.setText(root.lua());
            reload.running = true;
        }
    }

    Process {
        id: reload
        command: ["hyprctl", "reload"]
        onExited: if (write.reread) { write.reread = false; settle.restart(); }
    }

    // `hyprctl reload` rend la main avant que la config soit relue.
    Timer { id: settle; interval: 400; onTriggered: root.refresh() }

    // --- Lecture ------------------------------------------------------------------
    function refresh(): void { if (!read.running) read.running = true; }

    Process {
        id: read
        command: ["hyprctl", "-j", "--batch",
                  root.keys.map(k => "getoption " + k.replace(/\./g, ":")).join(" ; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                // Un objet JSON par ligne, séparés par des lignes vides.
                for (const line of text.split("\n")) {
                    if (!line.startsWith("{")) continue;
                    let o;
                    try { o = JSON.parse(line); } catch (e) { continue; }
                    const key = o.option.replace(/:/g, ".");
                    v[key] = "css" in o ? parseInt(o.css)      // « 6 6 6 6 »
                           : o.int ?? o.float ?? o.bool ?? (o.str === "[[EMPTY]]" ? "" : o.str);
                }
                // Un réglage encore en attente d'écriture prime sur la lecture.
                root.values = write.running ? Object.assign(v, root.overrides) : v;
            }
        }
    }
}
