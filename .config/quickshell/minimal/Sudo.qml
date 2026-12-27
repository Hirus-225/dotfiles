pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Mot de passe de sudo demandé dans une fenêtre (AuthPrompt.qml) et non dans le
// terminal. Chaîne complète :
//
//   ~/.local/bin/sudo  ajoute -A à /usr/bin/sudo si cette barre écoute ;
//   sudo               lance scripts/sudo-askpass.py s'il lui FAUT un mot de passe ;
//   sudo-askpass.py    se connecte au socket ci-dessous et rend la réponse à sudo.
//
// La barre ne vérifie rien : seul sudo juge le mot de passe. Il ne dit pas s'il
// l'a accepté ; askpass l'observe et envoie « running » ou « gone ». Un refus se
// voit à une nouvelle demande du MÊME sudo (même pid).
//
// Affichage, compte à rebours, essais restants : AuthState.qml.
AuthState {
    id: root

    property var request: null     // { conn, pid, command, from, prompt }
    property var queue: []         // plusieurs sudo à la fois : un par un
    property int lastPid: 0        // dernier sudo à qui on a répondu
    property bool closing: false   // sudo est parti : fermer, sauf compte bloqué

    detailIsCommand: true
    onExpired: cancel()

    onTallied: {
        if (!closing) return;
        closing = false;
        checking = false;
        if (blockedUntil) {
            failed();
            blockedNotice.restart();
        } else {
            next();
        }
    }

    Timer { id: blockedNotice; interval: 4000; onTriggered: root.next() }

    // --- Demandes ----------------------------------------------------------------------
    function show(req: var): void {
        blockedNotice.stop();
        const again = req.pid === root.lastPid;
        root.lastPid = 0;
        root.closing = false;
        root.request = req;
        root.subtitle = req.from ? "Demandée par " + req.from : "";
        root.detail = req.command;
        root.prompt = req.prompt;
        root.present(again);
    }

    // La demande affichée est finie : la suivante, ou on ferme. `request` reste
    // en place pour que le texte ne disparaisse pas pendant la sortie.
    function next(): void {
        blockedNotice.stop();
        root.checking = false;
        if (root.queue.length > 0) {
            const req = root.queue[0];
            root.queue = root.queue.slice(1);
            root.show(req);
        } else {
            root.open = false;
        }
    }

    function reply(message: var): void {
        const conn = root.request?.conn;
        if (!conn) return;
        conn.write(JSON.stringify(message) + "\n");
        conn.flush();
    }

    function submit(password: string): void {
        // Une Entrée égarée ne doit pas coûter un essai.
        if (!root.open || root.checking || !root.request?.conn || password === "") return;
        root.lastPid = root.request.pid;
        root.checking = true;
        root.refused = false;
        root.reply({ password: password });
    }

    function cancel(): void {
        if (!root.open || root.checking) return;
        root.reply({ cancel: true });
        if (root.request) root.request.conn = null;
        root.next();
    }

    function receive(conn: var, line: string): void {
        let msg;
        try { msg = JSON.parse(line); } catch (e) { return; }

        if (msg.pid) {
            conn.write('{"ack": true}\n');
            conn.flush();
            const req = { conn: conn, pid: msg.pid, command: msg.command || "sudo",
                          from: msg.from || "", prompt: msg.prompt || "" };
            // Même sudo : il a refusé la réponse précédente et redemande.
            if (!root.open || req.pid === root.lastPid) root.show(req);
            else root.queue = root.queue.concat([req]);
        } else if (msg.event && root.checking && conn === root.request?.conn) {
            root.request.conn = null;
            if (msg.event === "running") {
                root.next();
            } else {
                // Fini : commande éclair, ou troisième refus. faillock tranche.
                root.closing = true;
                root.refreshTally();
            }
        }
    }

    // Ctrl+C dans le terminal, ou fin de la surveillance sans verdict.
    function dropped(conn: var): void {
        root.queue = root.queue.filter(r => r.conn !== conn);
        if (!root.open || !root.request || root.request.conn !== conn) return;
        root.request.conn = null;
        // Pendant la vérification, un nouvel essai arrive peut-être.
        if (root.checking) retryGrace.restart();
        else root.next();
    }

    Timer {
        id: retryGrace
        interval: 600
        onTriggered: if (root.checking && !root.request?.conn) root.next()
    }

    SocketServer {
        active: true
        path: Quickshell.env("QS_SUDO_SOCKET") || Quickshell.env("XDG_RUNTIME_DIR") + "/qs-sudo.sock"

        handler: Socket {
            id: conn

            parser: SplitParser { onRead: line => root.receive(conn, line) }
            onConnectedChanged: if (!connected) root.dropped(conn)
        }
    }
}
