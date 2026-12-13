pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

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
//   qs ipc -c minimal call launcher toggle apps|clipboard|power|wallpapers
// et par le bouton d'extinction de la barre (PowerMenu.qml).
Singleton {
    id: root

    readonly property var tabs: ["apps", "clipboard", "power", "wallpapers"]

    property bool open: false
    property string tab: "apps"

    // La bulle écoute ce signal pour jouer son animation de sortie ; elle remet
    // `open` à false une fois refermée (Bar.qml, onDismissed).
    signal closeRequested()

    function show(t: string): void {
        root.tab = root.tabs.indexOf(t) !== -1 ? t : "apps";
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
        function show(tab: string): void { root.show(tab); }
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
