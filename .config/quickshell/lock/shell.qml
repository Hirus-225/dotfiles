import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick

// Écran de verrouillage — processus À PART, lancé par `qs -n -c lock`, qui
// verrouille au démarrage et se termine au déverrouillage.
//
// Pourquoi pas dans `minimal/` : ext-session-lock garde la session verrouillée
// si le client meurt (NOTES-lockscreen.md §2). Dans le processus de la barre,
// un plantage de la barre — ou d'un rechargement à chaud raté — laissait un
// écran vide sans issue ; ici, la barre peut tomber sans toucher au verrou, et
// un second verrou concurrent ne tue que lui-même, pas la barre.
//
// Theme.qml et StyledText.qml sont des liens vers ../minimal : une seule
// palette (matugen → pywal) pour la barre et le verrou.
//
// Aperçu sans verrouiller : QS_LOCK_PREVIEW=1 qs -c lock
// (fenêtre ordinaire ; QS_LOCK_PAMDIR=<dossier> n'est lu qu'en aperçu, pour
// tester avec une pile pam_permit/pam_deny, cf. NOTES §3).
ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("QS_LOCK_PREVIEW") === "1"
    readonly property string user: Quickshell.env("USER")

    // Relance après un plantage (lock_cmd, hypridle.conf) : le champ seul, sans
    // rien de ce qui a pu le provoquer (lecteur, réseau, batterie).
    readonly property bool safe: Quickshell.env("QS_LOCK_SAFE") === "1"
    readonly property url cards: safe ? "" : Qt.resolvedUrl("LockCards.qml")
    readonly property url pill: safe ? "" : Qt.resolvedUrl("StatusPill.qml")

    // Défaut de pam_faillock sur cette machine (faillock.conf sans ligne
    // active, NOTES §4) : 3 échecs = compte bloqué 600 s, sudo et TTY compris.
    readonly property int faillockDeny: 3

    // --- État partagé par toutes les surfaces (une par écran) ----------------
    // Tenu à la main : un binding sur lock.locked ne se met jamais à jour
    // (NOTES §1).
    property bool unlocking: false
    property bool leaving: false       // mot de passe accepté : le volet se retire
    property string password: ""
    property bool busy: false          // conversation PAM en cours
    property bool responded: false     // le mot de passe a déjà été donné pour cet essai
    property string status: ""
    property bool statusIsError: false
    property string pamError: ""       // dernier message d'erreur PAM de l'essai
    signal failed()                    // pour l'animation du champ

    // --- Clavier : Verr. Maj. et disposition ---------------------------------
    // Quickshell n'expose pas l'état du clavier. Source exacte :
    // `hyprctl devices -j`, lue au verrouillage, après chaque appui sur
    // Verr. Maj., et au plus une fois par seconde pendant la frappe (le clavier
    // « main » de Hyprland est le dernier qui a tapé : brancher le clavier USB
    // AZERTY et taper dessus change la disposition affichée).
    // Complément sans processus pour Verr. Maj. : la casse d'une lettre tapée
    // contre l'état de Maj (LockSurface).
    // Un essai raté coûte un tiers du budget faillock : un mot de passe tapé
    // en majuscules ou dans la mauvaise disposition est un échec garanti.
    property bool capsLock: false
    property string keymap: ""

    function refreshKeyboard(): void {
        // 50 ms : laisse au compositeur le temps d'appliquer la touche.
        kbdDelay.restart();
    }

    // Appelé à chaque touche : au plus une lecture par seconde.
    function keyboardActivity(): void {
        if (kbdThrottle.running) return;
        kbdThrottle.start();
        refreshKeyboard();
    }

    Timer { id: kbdThrottle; interval: 1000 }

    Timer {
        id: kbdDelay
        interval: 50
        onTriggered: kbdQuery.running = true
    }

    Process {
        id: kbdQuery
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards || [];
                    root.capsLock = kbs.some(k => k.capsLock);
                    const main = kbs.find(k => k.main);
                    if (main) root.keymap = main.active_keymap;
                } catch (e) {
                    console.warn("Lock: hyprctl devices illisible (" + e + ")");
                }
            }
        }
    }

    // --- Extinction de l'écran -----------------------------------------------
    // Verrouillé à la main, l'écran resterait allumé jusqu'au listener 1200 s
    // d'hypridle. Ici : éteint après screenOffDelay sans touche ni souris,
    // rallumé par la première. dpms.sh et pas `hyprctl dispatch dpms` : cette
    // syntaxe ne marche plus avec la config Lua (voir le script).
    // Jamais en aperçu : on éteindrait l'écran de la vraie session.
    readonly property int screenOffDelay: 30000
    property bool screenOff: false
    readonly property string dpmsScript: Quickshell.env("HOME") + "/.config/hypr/scripts/dpms.sh"

    function activity(): void {
        if (preview) return;
        if (screenOff) {
            screenOff = false;
            dpms.exec([dpmsScript, "on"]);
        }
        screenOffTimer.restart();
    }

    Timer {
        id: screenOffTimer
        interval: root.screenOffDelay
        onTriggered: {
            if (root.busy || root.unlocking) { restart(); return; }
            root.screenOff = true;
            dpms.exec([root.dpmsScript, "off"]);
        }
    }

    Process { id: dpms }

    function submit(): void {
        if (busy || unlocking) return;
        // Une Entrée égarée ne doit pas coûter un tiers du budget faillock.
        if (password.length === 0) return;
        status = "";
        statusIsError = false;
        pamError = "";
        responded = false;
        // Refus synchrone et muet (config absente…) : aucun signal ne suivra,
        // il se traite ici ou jamais (NOTES §3.1).
        if (!pam.start()) {
            showError("PAM n'a pas démarré — voir le journal");
            password = "";
            return;
        }
        busy = true;
        watchdog.restart();
    }

    function showError(msg: string): void {
        status = msg;
        statusIsError = true;
        root.failed();
    }

    function unlock(): void {
        unlocking = true;
        status = "";
        screenOffTimer.stop();
        if (screenOff) dpms.exec([dpmsScript, "on"]);
        leaving = true;
        leaveTimer.start();
    }

    // Laisse au volet le temps de se retirer (LockSurface : 160 ms). Le mot de
    // passe est déjà accepté, ce délai ne retarde que l'affichage.
    Timer { id: leaveTimer; interval: 170; onTriggered: root.release() }

    function release(): void {
        if (preview) {
            Qt.quit();
            return;
        }
        lock.locked = false;
        // La sortie attend que le compositeur ait rendu le verrou (secure
        // repasse à false) ; le minuteur n'est qu'un filet.
        quitFallback.start();
    }

    PamContext {
        id: pam

        config: "login"   // fourni par le paquet pam, toujours là (NOTES §3)
        configDirectory: root.preview && Quickshell.env("QS_LOCK_PAMDIR")
                         ? Quickshell.env("QS_LOCK_PAMDIR") : "/etc/pam.d"
        user: root.user

        onPamMessage: {
            if (!root.busy) return;   // résidu d'un abort()
            if (responseRequired) {
                // Une seconde invite (mot de passe expiré, OTP…) : on ne
                // renvoie pas le même mot de passe, on rend la main.
                if (root.responded) {
                    abort();
                    root.busy = false;
                    watchdog.stop();
                    root.password = "";
                    root.showError(message || "Invite PAM inattendue");
                    return;
                }
                root.responded = true;
                respond(root.password);
            } else if (messageIsError) {
                root.pamError = message;
            }
        }

        // Le `completed` de PAM, pas celui de Component (NOTES §3).
        onCompleted: result => {
            root.busy = false;
            watchdog.stop();
            root.password = "";
            if (result === PamResult.Success) {
                root.unlock();
                return;
            }
            if (result === PamResult.MaxTries)
                root.showError(root.pamError || "Trop d'essais");
            else if (result === PamResult.Error)
                root.showError(root.pamError || "Erreur PAM");
            else
                root.showError(root.pamError || "Mot de passe incorrect");
            // Le message PAM dit déjà « compte verrouillé » le cas échéant ;
            // sinon on complète avec le budget restant.
            if (!root.pamError) tally.running = true;
        }

        onError: err => {
            root.busy = false;
            watchdog.stop();
            root.password = "";
            root.showError("Erreur PAM (" + err + ")");
        }
    }

    // Une invite laissée sans réponse bloque la conversation indéfiniment
    // (NOTES §3.5). abort() est synchrone, n'émet rien et ne coûte pas
    // d'essai : la remise en état suit l'appel.
    Timer {
        id: watchdog
        interval: 30000
        onTriggered: {
            pam.abort();
            root.busy = false;
            root.password = "";
            root.showError("PAM ne répond pas — réessayer");
        }
    }

    // Combien d'essais avant le blocage de 10 min. Le compteur est celui de
    // tout le compte (sudo compris), pas seulement de cet écran.
    Process {
        id: tally
        command: ["faillock", "--user", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = text.split("\n").filter(l => /\sV\s*$/.test(l)).length;
                const left = root.faillockDeny - n;
                if (!root.statusIsError) return;
                root.status = left > 0
                    ? "Mot de passe incorrect — encore " + left + " essai" + (left > 1 ? "s" : "")
                      + " avant blocage"
                    : "Compte bloqué 10 min (faillock)";
            }
        }
    }

    WlSessionLock {
        id: lock

        onSecureChanged: {
            console.log("Lock: secure=" + secure);
            if (!secure && root.unlocking) Qt.quit();
        }

        WlSessionLockSurface {
            id: surface
            color: Theme.bg   // avant que le fond d'écran ne soit décodé
            LockSurface {
                anchors.fill: parent
                ctx: root
                screenWidth: surface.width
                screenHeight: surface.height
                cards: root.cards
                pill: root.pill
            }
        }
    }

    Timer {
        id: quitFallback
        interval: 1000
        onTriggered: Qt.quit()
    }

    // Aperçu : la même interface, dans une fenêtre, sans rien verrouiller.
    LazyLoader {
        active: root.preview
        FloatingWindow {
            implicitWidth: 1440
            implicitHeight: 900
            color: Theme.bg
            LockSurface {
                anchors.fill: parent
                ctx: root
                screenWidth: 1440
                screenHeight: 900
                cards: root.cards
                pill: root.pill
            }
        }
    }

    Component.onCompleted: {
        refreshKeyboard();
        if (preview) return;
        screenOffTimer.start();
        // Pré-vol : ne JAMAIS fermer une porte dont on n'a pas la clé.
        // start() + abort() ne coûte aucun essai faillock (NOTES §3.3).
        if (!pam.start()) {
            console.error("Lock: PAM indisponible, verrouillage refusé");
            notify.running = true;
            return;
        }
        pam.abort();
        lock.locked = true;
        grantTimeout.start();
    }

    // Verrou refusé par le compositeur (un autre client le tient déjà : deux
    // `loginctl lock-session` simultanés, capot + before_sleep_cmd, passent
    // tous deux le test non atomique de `qs -n`). Le refus n'émet rien de
    // visible ici (`secure` reste false) : sans ce minuteur, l'instance
    // perdante restait en vie indéfiniment et, à cause de `-n`, bloquait
    // tous les verrouillages suivants.
    Timer {
        id: grantTimeout
        interval: 5000
        onTriggered: {
            if (lock.secure) return;
            console.warn("Lock: verrou non accordé par le compositeur en "
                         + interval + " ms, abandon");
            Qt.quit();
        }
    }

    Process {
        id: notify
        command: ["notify-send", "-u", "critical", "Verrouillage refusé",
                  "PAM ne répond pas : la session n'a PAS été verrouillée."]
        onExited: Qt.quit()
    }
}
