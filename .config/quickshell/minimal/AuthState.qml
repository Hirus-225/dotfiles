import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// État commun des demandes de mot de passe, affichées par AuthPrompt.qml :
// Sudo.qml (terminal) et Polkit.qml (applications graphiques) l'étendent.
// Ni l'un ni l'autre ne juge le mot de passe ; il n'est ni gardé ni journalisé.
//
// Chacun fournit `subtitle`, `detail`, `prompt`, et submit() / cancel().
Singleton {
    id: root

    property bool open: false      // la fenêtre doit être visible
    property bool mapped: false    // elle existe (reste vrai pendant la sortie)
    property var screen: null      // choisi à l'ouverture, ne suit pas le focus

    property string subtitle: ""   // qui demande
    property string detail: ""     // ce qui est demandé
    property bool detailIsCommand: false
    property string prompt: ""
    property bool echo: false      // réponse affichable (code, et non mot de passe)
    property string notice: ""     // message du système, faute de mieux

    property bool checking: false  // réponse donnée, vérification en cours
    property bool refused: false

    signal asked()                 // nouvelle saisie : vider le champ, reprendre le focus
    signal failed()
    signal expired()               // personne n'a répondu à temps
    signal tallied()               // failures / blockedUntil sont à jour

    // Affiche une demande, ou un nouvel essai de la même.
    function present(refused: bool): void {
        root.refused = refused;
        root.checking = false;
        root.remaining = root.timeout;
        if (!root.open) {
            const name = Hyprland.focusedMonitor?.name;
            root.screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
        }
        root.mapped = true;
        root.open = true;
        root.refreshTally();
        root.refreshCaps();
        root.asked();
        if (refused) root.failed();
    }

    // --- Compte à rebours ---------------------------------------------------------
    // Comme sudo lui-même (passwd_timeout, 5 min). Un pas par seconde et pas une
    // animation : elle redessinerait l'écran flouté 300 s durant.
    readonly property int timeout: 300
    property int remaining: timeout

    Timer {
        interval: 1000
        repeat: true
        running: root.open && !root.checking
        onTriggered: if (--root.remaining <= 0) root.expired()
    }

    // --- Budget d'essais (pam_faillock) -------------------------------------------
    // Défauts de cette machine (lock/NOTES §4) : 3 échecs en 15 min = compte
    // bloqué 10 min, écran de verrouillage compris. ANNULER COMPTE AUSSI pour
    // un échec, sudo comme polkit (mesuré le 2026-12-27) : d'où l'affichage dès l'ouverture.
    readonly property int faillockDeny: 3
    property int failures: 0
    property string blockedUntil: ""

    readonly property string status: {
        if (checking) return "Vérification…";
        if (blockedUntil) return "Compte bloqué jusqu'à " + blockedUntil;
        const left = faillockDeny - failures;
        const budget = left <= 1 ? "dernier essai avant blocage de 10 min"
                                 : "encore " + left + " essais avant blocage";
        if (refused) return "Refusé — " + budget;
        if (failures > 0) return budget.charAt(0).toUpperCase() + budget.slice(1);
        return notice;
    }
    readonly property bool statusIsError: !checking && (refused || blockedUntil !== "" || failures >= faillockDeny - 1)

    function refreshTally(): void { tally.running = true; }

    Process {
        id: tally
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
                root.tallied();
            }
        }
    }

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
}
