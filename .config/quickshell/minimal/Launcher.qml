pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "Emoji.js" as EmojiData

// Le lanceur : état, sources de données et actions. La fenêtre elle-même est
// LauncherPopup.qml, une bulle Popup ouverte par Bar.qml sur l'écran qui a le
// focus. Ce singleton n'affiche rien : il existe une fois, la bulle peut
// naître et mourir à chaque ouverture sans rien perdre (historique d'usage,
// onglet demandé).
//
// Quatre onglets, qui remplacent Rofi et waypaper :
//   apps       — applications installées (fichiers .desktop) ;
//   clipboard  — historique cliphist ;
//   power      — verrouiller, déconnexion, veille, redémarrer, éteindre ;
//   wallpapers — fonds d'écran de ~/Images/Wallpapers, en grille.
//
// Ouvert par IPC depuis les raccourcis Hyprland (raccourcis-clavier.lua) :
//   qs ipc -c minimal call launcher toggle|open apps|clipboard|power|wallpapers
// et par le bouton d'extinction de la barre (PowerMenu.qml).
Singleton {
    id: root

    readonly property var tabs: ["apps", "clipboard", "power", "wallpapers"]

    property bool open: false
    property string tab: "apps"

    // L'écran du lanceur, figé à l'OUVERTURE (le moniteur qui avait le focus).
    // Suivre le focus en continu le faisait fermer puis renaître sur l'autre
    // écran dès que la souris y passait. null = moniteur inconnu (démarrage de
    // Hyprland) : toutes les barres se portent alors candidates (Bar.qml).
    property var monitor: null

    // Écran débranché lanceur ouvert : plus aucune bulle pour recevoir
    // closeRequested, et `open` resterait vrai pour toujours.
    readonly property bool monitorGone:
        root.monitor !== null && Hyprland.monitors.values.indexOf(root.monitor) === -1
    onMonitorGoneChanged: if (root.monitorGone) root.open = false

    // La bulle écoute ce signal pour jouer son animation de sortie ; elle remet
    // `open` à false une fois refermée (Bar.qml, onDismissed).
    signal closeRequested()

    function show(t: string): void {
        root.tab = root.tabs.indexOf(t) !== -1 ? t : "apps";
        if (!root.open) root.monitor = Hyprland.focusedMonitor;
        root.open = true;
    }

    // Même raccourci = referme. Raccourci d'un autre onglet = change d'onglet
    // sans refermer : Super+H depuis le lanceur ouvert passe au presse-papiers.
    function toggle(t: string): void {
        if (root.open && root.tab === t) root.closeRequested();
        else root.show(t);
    }

    function hide(): void {
        if (root.open) root.closeRequested();
    }

    IpcHandler {
        target: "launcher"

        function toggle(tab: string): void { root.toggle(tab); }
        // `open` et pas `show` : le CLI lit `show` comme sa propre sous-commande
        // (`qs ipc show`) et refuse l'argument qui suit.
        function open(tab: string): void { root.show(tab); }
        function hide(): void { root.hide(); }
    }

    // --- Applications -------------------------------------------------------------
    // Terminal des applications « Terminal=true » : le même que Super+T
    // (my_programs.lua). DesktopEntry.execute() ne l'ouvre pas de lui-même.
    readonly property string terminal: "kitty"

    readonly property var apps: DesktopEntries.applications.values.filter(e => !e.noDisplay)

    function launchApp(e): void {
        if (!e) return;
        root.recordLaunch(e.id);
        if (e.runInTerminal) Quickshell.execDetached([root.terminal, "-e"].concat(e.command));
        else e.execute();
    }

    // Nombre de lancements par application, pour classer les plus utilisées en
    // tête. Conservé entre les sessions dans le dossier d'état de Quickshell.
    //
    // Lié au CONTENU du fichier (text()), et pas rempli par onLoaded : mesuré,
    // ni `loaded` ni `loadFailed` ne se déclenchaient avec la lecture
    // synchrone, et l'historique repartait de zéro à chaque démarrage. text()
    // suit la lecture comme l'écriture (setText), sans signal à attendre.
    readonly property var usage: {
        try {
            return JSON.parse(usageFile.text() || "{}") || {};
        } catch (e) {
            return {};
        }
    }

    function recordLaunch(id: string): void {
        const u = Object.assign({}, root.usage);
        u[id] = (u[id] || 0) + 1;
        usageFile.setText(JSON.stringify(u));
    }

    FileView {
        id: usageFile

        path: Quickshell.statePath("launcher-usage.json")
        printErrors: false   // absent au premier lancement : normal

        // Lecture synchrone : un lancement enregistré avant la fin d'une
        // lecture asynchrone réécrirait le fichier à partir d'un historique
        // vide. Le fichier fait quelques centaines d'octets.
        blockLoading: true
    }

    // --- Presse-papiers -----------------------------------------------------------
    // Relu à chaque affichage de l'onglet, pas en permanence : cliphist n'émet
    // rien quand l'historique change, et une liste figée à l'ouverture suffit.
    //
    // Chaque ligne est « id<TAB>aperçu ». On garde la ligne ENTIÈRE pour
    // `cliphist decode` / `delete`, qui la relisent telle quelle sur l'entrée
    // standard : c'est leur format documenté, et il évite d'interpréter l'id.
    property var clipboard: []
    property bool clipboardLoading: false

    function refreshClipboard(): void {
        if (clipList.running) return;
        root.clipboardLoading = true;
        clipList.running = true;
    }

    Process {
        id: clipList

        command: ["cliphist", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0) continue;
                    out.push({ line: line, preview: line.slice(tab + 1) });
                }
                root.clipboard = out;
                root.clipboardLoading = false;
            }
        }

        onExited: root.clipboardLoading = false
    }

    // Détaché, et pas un Process de la bulle : la bulle est détruite 140 ms
    // après la fermeture, et une image lourde peut mettre plus longtemps à
    // passer par wl-copy. La ligne est passée en argument positionnel ($1),
    // jamais collée dans la commande : un aperçu contient n'importe quoi.
    function copyClip(line: string): void {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", line]);
    }

    function deleteClip(line: string): void {
        if (clipDelete.running) return;
        clipDelete.command = ["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", line];
        clipDelete.running = true;
    }

    Process {
        id: clipDelete
        onExited: root.refreshClipboard()
    }

    // --- Alimentation -------------------------------------------------------------
    // Les cinq entrées de l'ancien powermenu.sh, mêmes commandes et même règle :
    // tout sauf le verrouillage demande confirmation.
    //
    // Déconnexion : `hyprctl dispatch exit` est la syntaxe d'avant Lua, refusée
    // par la config actuelle (vérifié : « ')' expected »). En Lua, dispatch
    // prend une expression hl.dsp.*.
    readonly property var powerActions: [
        { id: "lock",     label: "Verrouiller", glyph: "\u{F033E}", confirm: false, command: ["loginctl", "lock-session"] },
        { id: "logout",   label: "Déconnexion", glyph: "\u{F0343}", confirm: true,  command: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
        { id: "suspend",  label: "Veille",      glyph: "\u{F0904}", confirm: true,  command: ["systemctl", "suspend"] },
        { id: "reboot",   label: "Redémarrer",  glyph: "\u{F0709}", confirm: true,  command: ["systemctl", "reboot"] },
        { id: "poweroff", label: "Éteindre",    glyph: "\u{F0425}", confirm: true,  command: ["systemctl", "poweroff"] }
    ]

    function runPower(action): void {
        if (action) Quickshell.execDetached(action.command);
    }

    // --- Copie de texte -----------------------------------------------------------
    // Résultat de calcul, emoji : passés à wl-copy sur stdin par $1, détaché
    // pour qu'une bulle qui se referme ne tue pas la copie.
    function copyText(text: string): void {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy', "sh", text]);
    }

    // --- Calculatrice --------------------------------------------------------------
    // Évaluateur maison (descente récursive) : jamais d'eval() sur ce que
    // l'utilisateur tape. Accepte + - * / % ^, parenthèses, la virgule
    // décimale, pi, e, sqrt(), et les fonctions trigonométriques en radians.
    // Renvoie null si la saisie n'est pas un calcul (un nom d'application,
    // un nombre seul…).
    function calc(input: string): var {
        const src = input.trim().replace(/^=/, "").replace(/,/g, ".").replace(/×/g, "*").replace(/÷/g, "/");
        if (!/[\d)]\s*[-+*/%^]|[a-z]+\s*\(|^\s*(pi|e)\s*$/i.test(src)) return null;

        let i = 0;
        const peek = () => { while (src[i] === " ") i++; return src[i]; };
        const fns = { sqrt: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan,
                      ln: Math.log, log: Math.log10, abs: Math.abs, round: Math.round };

        function primary() {
            const c = peek();
            if (c === "(") { i++; const v = expr(); if (peek() !== ")") throw 0; i++; return v; }
            if (c === "-") { i++; return -factor(); }
            if (c === "+") { i++; return factor(); }
            const num = /^\d+(\.\d+)?|^\.\d+/.exec(src.slice(i));
            if (num) { i += num[0].length; return parseFloat(num[0]); }
            const id = /^[a-z]+/i.exec(src.slice(i));
            if (id) {
                const name = id[0].toLowerCase();
                i += id[0].length;
                if (name === "pi") return Math.PI;
                if (name === "e") return Math.E;
                if (fns[name] && peek() === "(") return fns[name](primary());
            }
            throw 0;
        }
        function factor() {
            const b = primary();
            if (peek() === "^") { i++; return Math.pow(b, factor()); }
            return b;
        }
        function term() {
            let v = factor();
            for (;;) {
                const c = peek();
                if (c === "*") { i++; v *= factor(); }
                else if (c === "/") { i++; v /= factor(); }
                else if (c === "%") { i++; v %= factor(); }
                else return v;
            }
        }
        function expr() {
            let v = term();
            for (;;) {
                const c = peek();
                if (c === "+") { i++; v += term(); }
                else if (c === "-") { i++; v -= term(); }
                else return v;
            }
        }

        try {
            const v = expr();
            if (peek() !== undefined || !isFinite(v)) return null;
            // 12 chiffres significatifs : 0.1 + 0.2 affiche 0,3.
            return String(parseFloat(v.toPrecision(12)));
        } catch (e) {
            return null;
        }
    }

    // --- Emoji ---------------------------------------------------------------------
    // [{ char, name, keys }], depuis Emoji.js.
    readonly property var emoji: EmojiData.list.map(e => ({ char: e[0], name: e[1], keys: e[2] }))

    // --- Outils (captures d'écran) -------------------------------------------------
    // Mêmes commandes que les raccourcis de raccourcis-clavier.lua. Le délai
    // laisse à la bulle le temps de disparaître avant la capture.
    readonly property var tools: [
        { id: "note", label: "Note rapide", subtitle: "Dans ~/Documents/01 - Perso/Quick-Notes",
          keys: "note rapide ecrire journal notion memo", glyph: "\u{F0EB5}",
          command: ["sh", "-c", "sleep 0.3; qs ipc -c minimal call note open"] },
        { id: "shot-area", label: "Capture d'une zone", subtitle: "Copiée dans le presse-papiers",
          keys: "capture ecran screenshot zone selection", glyph: "\u{F019E}",
          command: ["sh", "-c", 'sleep 0.4; grim -g "$(slurp)" - | wl-copy && notify-send -t 2000 "Capture d\'écran" "Zone copiée dans le presse-papiers"'] },
        { id: "shot-screen", label: "Capture de l'écran", subtitle: "Copiée dans le presse-papiers",
          keys: "capture ecran screenshot plein", glyph: "\u{F0E51}",
          command: ["sh", "-c", 'sleep 0.4; grim - | wl-copy && notify-send -t 2000 "Capture d\'écran" "Écran copié dans le presse-papiers"'] },
        { id: "shot-file", label: "Capture d'une zone vers un fichier", subtitle: "Enregistrée dans ~/Images",
          keys: "capture ecran screenshot zone fichier enregistrer", glyph: "\u{F0100}",
          command: ["sh", "-c", 'sleep 0.4; f="$HOME/Images/$(date +%Y-%m-%d_%Hh%Mm%Ss).png"; grim -g "$(slurp)" "$f" && notify-send -t 2500 "Capture d\'écran" "Enregistrée : $f"'] }
    ]

    function runTool(tool): void {
        if (tool) Quickshell.execDetached(tool.command);
    }

    // --- Fonds d'écran ------------------------------------------------------------
    // Le dossier de waypaper (config.ini, `folder`). Relu à chaque affichage de
    // l'onglet, comme le presse-papiers : rien à surveiller entre-temps.
    readonly property string wallpaperDir: Quickshell.env("HOME") + "/Images/Wallpapers"

    property var wallpapers: []   // [{ path, name }], triés par nom

    function refreshWallpapers(): void {
        if (!wallList.running) wallList.running = true;
    }

    Process {
        id: wallList

        command: ["find", root.wallpaperDir, "-maxdepth", "1", "-type", "f",
                  "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
                  "-o", "-iname", "*.webp", "-o", "-iname", "*.gif", ")"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.wallpapers = text.split("\n")
                    .filter(p => p !== "")
                    .map(p => ({ path: p, name: p.slice(p.lastIndexOf("/") + 1) }))
                    .sort((a, b) => a.name.localeCompare(b.name));
            }
        }
    }

    // Le fond actuel, tel que pywal l'a enregistré. Le fichier change à chaque
    // application : le marqueur de la grille suit sans rien demander.
    readonly property string currentWallpaper: wallFile.text().trim()

    FileView {
        id: wallFile
        path: Quickshell.env("HOME") + "/.cache/wal/wal"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }

    // Toute la chaîne (awww, pywal, hyprlock, refresh_colors, matugen) vit dans
    // un script Hyprland, partagé avec waypaper : un seul endroit à modifier.
    // Détaché : elle dure plusieurs secondes, la bulle est fermée bien avant.
    function setWallpaper(path: string): void {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/set_wallpaper.sh", path]);
    }
}
