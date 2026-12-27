pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Note rapide (Super+E) : état, brouillon et rangement. La fenêtre est
// NotePrompt.qml, l'écriture sur disque scripts/note.py.
//
// Le brouillon survit à tout (fermeture, rechargement, redémarrage) et n'est
// effacé qu'une fois la note écrite : fermer ne perd jamais de texte.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("QS_NOTES_DIR") || Quickshell.env("HOME") + "/Documents/01 - Perso/Quick-Notes"

    property bool open: false
    property bool mapped: false
    property var screen: null

    property string title: ""
    property string body: ""
    property bool daily: false     // false : un fichier par note ; true : journal du jour
    property string error: ""
    readonly property bool saving: writer.running
    readonly property bool empty: title.trim() === "" && body.trim() === ""

    signal saveFailed()

    function show(): void {
        const name = Hyprland.focusedMonitor?.name;
        if (!root.open)
            root.screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
        root.error = "";
        root.mapped = true;
        root.open = true;
    }

    function close(): void {
        root.open = false;
        root.saveDraft();
    }

    function openFolder(): void {
        root.close();
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && xdg-open "$1"', "sh", root.dir]);
    }

    // --- Brouillon --------------------------------------------------------------
    onTitleChanged: draftDelay.restart()
    onBodyChanged: draftDelay.restart()
    onDailyChanged: draftDelay.restart()

    function saveDraft(): void {
        draftDelay.stop();
        draft.setText(JSON.stringify({ title: root.title, body: root.body, daily: root.daily }));
    }

    Timer { id: draftDelay; interval: 500; onTriggered: root.saveDraft() }

    FileView {
        id: draft
        path: Quickshell.statePath("note-draft.json")
        blockLoading: true
        atomicWrites: true
        printErrors: false   // absent la première fois
    }

    Component.onCompleted: {
        try {
            const d = JSON.parse(draft.text());
            root.title = d.title || "";
            root.body = d.body || "";
            root.daily = d.daily === true;
        } catch (e) {}
        draftDelay.stop();
    }

    // --- Enregistrement ------------------------------------------------------------
    function save(): void {
        if (root.saving || root.empty) return;
        root.error = "";
        writer.running = true;
    }

    Process {
        id: writer

        command: [Quickshell.shellPath("scripts/note.py")]
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify({ dir: root.dir, title: root.title, body: root.body, daily: root.daily }));
            stdinEnabled = false;   // fin de fichier
        }
        stdout: StdioCollector { id: written }
        stderr: StdioCollector { id: failure }
        onExited: code => {
            stdinEnabled = true;
            if (code !== 0) {
                root.error = failure.text.trim().split("\n").pop() || "Enregistrement impossible";
                root.saveFailed();
                return;
            }
            const name = written.text.trim().split("/").pop().replace(/\.md$/, "");
            // Le mode choisi reste : on enchaîne souvent plusieurs notes du même genre.
            root.title = "";
            root.body = "";
            root.close();
            Quickshell.execDetached(["notify-send", "-t", "2500",
                root.daily ? "Ajouté au journal" : "Note enregistrée", name]);
        }
    }

    IpcHandler {
        target: "note"

        function toggle(): void { if (root.open) root.close(); else root.show(); }
        function open(): void { root.show(); }
        function close(): void { root.close(); }
    }
}
