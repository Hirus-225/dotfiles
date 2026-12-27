pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Mot de passe de sudo demandé dans une fenêtre (SudoPrompt.qml) et non dans le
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
// Le mot de passe n'est ni gardé, ni journalisé, ni passé en argument.
Singleton {
    id: root

    property bool open: false      // la fenêtre doit être visible
    property bool mapped: false    // elle existe (reste vrai pendant la sortie)
    property var screen: null      // choisi à l'ouverture, ne suit pas le focus

    property var request: null     // { conn, pid, command, from, prompt }
    property var queue: []         // plusieurs sudo à la fois : un par un
    property bool checking: false  // réponse donnée, sudo vérifie
    property bool refused: false
    property int lastPid: 0        // dernier sudo à qui on a répondu

    // Une nouvelle demande est affichée : champ à vider, focus à reprendre.
    signal asked()
    signal failed()

    // --- Compte à rebours ---------------------------------------------------------
    // Comme sudo lui-même (passwd_timeout, 5 min). Un pas par seconde et pas une
    // animation : elle redessinerait l'écran flouté 300 s durant.
    readonly property int timeout: 300
    property int remaining: timeout

    Timer {
        interval: 1000
        repeat: true
        running: root.open && root.request !== null && !root.checking
        onTriggered: if (--root.remaining <= 0) root.cancel()
    }

    // --- Budget d'essais (pam_faillock) -------------------------------------------
    // Défauts de cette machine (lock/NOTES §4) : 3 échecs en 15 min = compte
    // bloqué 10 min, écran de verrouillage compris. ANNULER COMPTE AUSSI pour un
    // échec (mesuré le 2026-12-27) : d'où l'affichage dès l'ouverture.
    readonly property int faillockDeny: 3
    property int failures: 0
    property string blockedUntil: ""

    readonly property string status: {
        if (checking) return "Vérification…";
        if (blockedUntil) return "Compte bloqué jusqu'à " + blockedUntil;
        const left = faillockDeny - failures;
        const budget = left === 1 ? "dernier essai avant blocage de 10 min"
                                  : "encore " + left + " essais avant blocage";
        if (refused) return "Refusé — " + budget;
        if (failures > 0) return budget.charAt(0).toUpperCase() + budget.slice(1);
        return "";
    }
    readonly property bool statusIsError: !checking && (refused || blockedUntil !== "" || failures >= faillockDeny - 1)

    Process {
        id: tally

        property bool closing: false   // sudo est parti : fermer, sauf compte bloqué

        command: ["faillock", "--user", Quickshell.env("USER")]
        stdout: StdioCollector {
            onStreamFinished: {
                const now = Date.now();
                const times = text.split("\n").filter(l => /\sV\s*$/.test(l))
                    .map(l => new Date(l.slice(0, 19).replace(" ", "T")).getTime())
                    .filter(t => now - t < 900000);
                const last = Math.max(0, ...times);
                root.failures = times.length;
                root.blockedUntil = times.length >= root.faillockDeny && now - last < 600000
                    ? new Date(last + 600000).toLocaleTimeString(Qt.locale("fr_FR"), "HH:mm") : "";
                if (!tally.closing) return;
                tally.closing = false;
                root.checking = false;
                if (root.blockedUntil) {
                    root.failed();
                    blockedNotice.restart();
                } else {
                    root.next();
                }
            }
        }
    }

    Timer { id: blockedNotice; interval: 4000; onTriggered: root.next() }

    // --- Verr. Maj. ------------------------------------------------------------------
    // Même source que l'écran de verrouillage : Quickshell ne l'expose pas.
    property bool capsLock: false

    function refreshCaps(): void { capsDelay.restart(); }

    Timer { id: capsDelay; interval: 50; onTriggered: caps.running = true }

    Process {
        id: caps
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.capsLock = (JSON.parse(text).keyboards || []).some(k => k.capsLock);
                } catch (e) {
                    root.capsLock = false;
                }
            }
        }
    }

    // --- Demandes ----------------------------------------------------------------------
    function show(req: var): void {
        blockedNotice.stop();
        root.refused = req.pid === root.lastPid;
        root.lastPid = 0;
        root.request = req;
        root.checking = false;
        root.remaining = root.timeout;
        if (!root.open) {
            const name = Hyprland.focusedMonitor?.name;
            root.screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
        }
        root.mapped = true;
        root.open = true;
        tally.closing = false;
        tally.running = true;
        root.refreshCaps();
        root.asked();
        if (root.refused) root.failed();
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
                tally.closing = true;
                tally.running = true;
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
