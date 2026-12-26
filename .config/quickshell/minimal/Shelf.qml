pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Le tiroir à fichiers : on y glisse une photo, une vidéo ou un document, on
// change de fenêtre, et on l'en ressort. Un singleton : le contenu est le même
// sur tous les écrans, chaque barre ne fait qu'afficher (ShelfWindow.qml,
// mini-vignettes dans Island.qml).
//
// Wayland ne prévient une surface d'un glisser que lorsqu'il passe AU-DESSUS
// d'elle : le tiroir ne peut pas s'ouvrir dès que le glisser commence ailleurs.
// C'est la barre entière (DropArea de Bar.qml) qui sert de déclencheur.
//
// Tout ce qui touche au disque et au réseau est dans scripts/shelf.py.
//
//   qs ipc -c minimal call shelf toggle   (aussi utile en plein écran)
//   qs ipc -c minimal call shelf paste
Singleton {
    id: root

    // Le plus récent en tête. { id, name, path, kind, thumb, owned } ; `owned` :
    // copie faite par le tiroir (image du web), pas un fichier de l'utilisateur.
    property var items: []
    property var missing: []      // chemins disparus, relus à chaque ouverture
    property var sizes: ({})      // chemin -> octets, relus avec `missing`
    property int pending: 0       // ajouts en cours
    property string message: ""   // erreur, affichée à la place du détail
    property string copiedId: ""  // dernière carte copiée, le temps de le dire

    readonly property real totalSize: root.items.reduce((sum, i) => sum + (root.sizes[i.path] ?? 0), 0)

    function sizeText(bytes: real): string {
        if (bytes <= 0) return "";
        const units = ["o", "Ko", "Mo", "Go"];
        let n = bytes, u = 0;
        while (n >= 1000 && u < 3) { n /= 1000; u++; }
        return (u > 1 && n < 100 ? n.toFixed(1).replace(".", ",") : Math.round(n)) + " " + units[u];
    }

    readonly property string script: Quickshell.shellPath("scripts/shelf.py")
    readonly property string folder: Quickshell.dataPath("shelf")

    // --- Ouverture ---------------------------------------------------------------
    property string openScreen: ""     // nom de l'écran où il est ouvert, "" = fermé

    // Ce qui le retient ouvert.
    property bool dragOverBar: false
    property bool dragOverShelf: false
    property bool hovered: false
    property bool dragging: false      // un fichier est en train d'en sortir
    readonly property bool dragOver: root.dragOverBar || root.dragOverShelf
    readonly property bool held: root.dragOver || root.hovered || root.dragging || root.pending > 0

    onHeldChanged: root.held ? closeTimer.stop() : root.closeIn(1800)

    function openOn(screenName: string): void {
        if (root.openScreen === "") root.refresh();
        root.openScreen = screenName;
        if (!root.held) root.closeIn(4000);   // ouvert au clavier : le temps d'y aller
    }

    function closeIn(ms: int): void {
        closeTimer.interval = ms;
        closeTimer.restart();
    }

    function close(): void {
        closeTimer.stop();
        root.openScreen = "";
        root.hovered = false;
        root.dragOverShelf = false;
    }

    // Laisse le temps de revenir dessus après un dépôt ou une sortie.
    Timer {
        id: closeTimer
        onTriggered: root.close()
    }

    signal toggleRequested()

    IpcHandler {
        target: "shelf"
        function toggle(): void { root.toggleRequested(); }
        function paste(): void { root.paste(); }
    }

    // --- Entrée ------------------------------------------------------------------
    // Refusés : ce qui sort du tiroir lui-même, et les onglets de Zen, qu'on
    // fait passer près de la barre en les réordonnant.
    function accepts(drag): bool {
        if (root.dragging) return false;
        const f = drag.formats;
        if (f.some(t => t.startsWith("application/x-moz-tabbrowser-tab"))) return false;
        return drag.hasUrls || f.some(t => t.startsWith("image/") || t === "text/html");
    }

    function take(drop): void {
        const data = { urls: drop.urls.map(u => u.toString()), html: "", raw: "", name: "" };
        if (!data.urls.some(u => u.startsWith("file:"))) {
            if (drop.formats.includes("text/html")) data.html = drop.getDataAsString("text/html");

            // Les navigateurs joignent les octets de l'image : pas besoin de la
            // retélécharger, donc ça marche aussi sur un site où il faut être
            // connecté. Chromium donne le fichier d'origine, son nom dans le
            // type. Zen donne l'image réencodée dans le format demandé, et le nom
            // à part. Toujours lui demander du PNG : son « image/jpeg » sort en
            // NIVEAUX DE GRIS (vérifié, Zen 1.28b). shelf.py refait le JPEG.
            const promised = "application/x-moz-file-promise-dest-filename";
            const f = drop.formats;
            const original = f.find(t => t.startsWith("application/octet-stream;name="));
            if (original)
                data.name = original.slice(original.indexOf("=") + 1).replace(/^"|"$/g, "");
            else if (f.includes(promised))
                data.name = root.utf16(drop.getDataAsArrayBuffer(promised));

            const type = original ?? (f.includes("image/png") ? "image/png" : f.find(t => t.startsWith("image/")));
            if (type) {
                const bytes = drop.getDataAsArrayBuffer(type);
                if (bytes && bytes.byteLength > 0) {
                    data.raw = Quickshell.env("XDG_RUNTIME_DIR") + "/qs-shelf-" + Date.now();
                    rawFile.path = data.raw;
                    rawFile.setData(bytes);
                    rawFile.waitForJob();
                }
            }
        }
        drop.accept(Qt.CopyAction);
        root.run(["add", root.folder, JSON.stringify(data)], root.received);
    }

    function utf16(bytes): string {
        const n = bytes ? Math.floor(bytes.byteLength / 2) : 0;
        return n ? String.fromCharCode(...new Uint16Array(bytes, 0, n)).replace(/\0/g, "") : "";
    }

    FileView { id: rawFile; printErrors: false; preload: false }

    function paste(): void { root.run(["paste", root.folder], root.received); }

    function received(r): void {
        if (r.error) { root.say(r.error); return; }
        const paths = r.items.map(i => i.path);
        root.items = r.items.concat(root.items.filter(i => !paths.includes(i.path)));
        root.save();
        root.refresh();
    }

    // --- Sortie ------------------------------------------------------------------
    function uri(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function copy(item): void {
        Quickshell.execDetached(["python3", root.script, "copy", item.path, item.kind]);
        root.copiedId = item.id;
        messageTimer.restart();
    }

    // Ne supprime jamais l'original : seules nos copies partent, à la corbeille.
    function remove(gone): void {
        root.items = root.items.filter(i => !gone.includes(i));
        root.save();
        Quickshell.execDetached(["python3", root.script, "discard", root.folder, JSON.stringify(gone)]);
    }

    function clear(): void { root.remove(root.items); }

    function say(text: string): void {
        root.message = text;
        messageTimer.restart();
    }

    Timer {
        id: messageTimer
        interval: 3500
        onTriggered: { root.message = ""; root.copiedId = ""; }
    }

    function refresh(): void {
        if (root.items.length === 0) return;
        root.run(["check"].concat(root.items.map(i => i.path)), r => {
            root.missing = r.missing ?? [];
            root.sizes = r.sizes ?? {};
        });
    }

    // --- Exécution du script -------------------------------------------------------
    // Un processus par demande : déposer deux images de suite ne doit pas faire
    // attendre la seconde derrière le téléchargement de la première.
    function run(args, done): void {
        const adding = args[0] !== "check";
        if (adding) root.pending++;
        job.createObject(root, { command: ["python3", root.script].concat(args), done: done, adding: adding });
    }

    Component {
        id: job

        Process {
            id: proc
            property var done
            property bool adding
            running: true
            stdout: StdioCollector { id: out }
            onExited: {
                let r = { error: "Impossible de ranger ce fichier" };
                try { r = JSON.parse(out.text); } catch (e) {}
                proc.done(r);
                if (proc.adding) root.pending--;
                proc.destroy();
            }
        }
    }

    // --- Mémoire -------------------------------------------------------------------
    FileView {
        id: stateFile
        path: Quickshell.statePath("shelf.json")
        printErrors: false
        onLoaded: {
            try { root.items = JSON.parse(text()).items ?? []; } catch (e) {}
        }
    }

    function save(): void { stateFile.setText(JSON.stringify({ items: root.items })); }
}
