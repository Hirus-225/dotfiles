import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd
import QtQuick

// Écran de connexion — lancé par greetd (../greeter.sh), avant toute session,
// sous l'utilisateur « greeter ». Remplace GDM.
//
// L'affichage est celui du verrou : LockSurface.qml, PowerRow.qml, StatusPill.qml, Theme.qml,
// StyledText.qml et Glyphs.qml sont des liens vers ~/.config/quickshell, remplacés par de
// vraies copies à l'installation dans /etc/greetd (le compte « greeter » ne peut
// pas lire /home/<utilisateur>, en 710). Après toute modification, relancer
// `./install.sh --only greeter`.
//
// Ces fichiers lisent $HOME/.cache/… : greeter.sh donne à ce processus un HOME
// qui ne contient que le fond d'écran et les palettes, tenus à jour par
// ~/.config/hypr/scripts/greeter_theme.sh.
//
// Ici, pas de PAM : c'est greetd qui mène l'authentification, on ne fait que lui
// passer le mot de passe par son socket ($GREETD_SOCK).
//
// Aperçu dans une fenêtre, sans greetd : QS_GREETER_PREVIEW=1 qs -p greeter/quickshell
ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("QS_GREETER_PREVIEW") === "1"
    readonly property string user: Quickshell.env("GREETER_USER") || Quickshell.env("USER")

    // --- État lu par LockSurface (même interface que lock/shell.qml) ----------
    property bool unlocking: false
    property string password: ""
    property bool busy: false
    property bool responded: false
    property string status: ""
    property bool statusIsError: false
    property string pamError: ""
    signal failed()

    // --- Clavier (repris de lock/shell.qml) -----------------------------------
    property bool capsLock: false
    property string keymap: ""

    function refreshKeyboard(): void { kbdDelay.restart(); }

    function keyboardActivity(): void {
        if (kbdThrottle.running) return;
        kbdThrottle.start();
        refreshKeyboard();
    }

    Timer { id: kbdThrottle; interval: 1000 }
    Timer { id: kbdDelay; interval: 50; onTriggered: kbdQuery.running = true }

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
                    console.warn("Greeter: hyprctl devices illisible (" + e + ")");
                }
            }
        }
    }

    // --- Extinction de l'écran ------------------------------------------------
    property bool screenOff: false

    function setDpms(state: string): void {
        // Syntaxe Lua : voir ~/.config/hypr/scripts/dpms.sh.
        dpms.exec(["hyprctl", "dispatch", "hl.dsp.dpms({ action = \"" + state + "\" })"]);
    }

    function activity(): void {
        if (preview) return;
        if (screenOff) {
            screenOff = false;
            setDpms("on");
        }
        screenOffTimer.restart();
    }

    Timer {
        id: screenOffTimer
        interval: 120000
        running: !root.preview
        onTriggered: {
            if (root.busy || root.unlocking) { restart(); return; }
            root.screenOff = true;
            root.setDpms("off");
        }
    }

    Process { id: dpms }

    // --- Connexion ------------------------------------------------------------
    function submit(): void {
        if (busy || unlocking || password.length === 0) return;
        status = "";
        statusIsError = false;
        pamError = "";
        responded = false;
        if (!Greetd.available) {
            password = "";
            showError("greetd ne répond pas");
            return;
        }
        busy = true;
        watchdog.restart();
        Greetd.createSession(user);
    }

    function showError(msg: string): void {
        status = msg;
        statusIsError = true;
        root.failed();
    }

    // Fin d'un essai raté. cancelSession() : greetd refuse un nouvel essai tant
    // que le précédent n'est pas annulé.
    function fail(msg: string): void {
        watchdog.stop();
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        busy = false;
        unlocking = false;
        showError(msg);
        password = "";
    }

    Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            if (!root.busy) return;
            if (!responseRequired) {
                // Ex. pam_faillock : « compte verrouillé ».
                if (error || /lock|verrou|bloqu/i.test(message)) root.pamError = message.trim();
                return;
            }
            // Une seconde invite (mot de passe expiré, OTP…) : on ne renvoie
            // pas le même mot de passe.
            if (root.responded) {
                root.fail(message.trim() || "Invite inattendue");
                return;
            }
            root.responded = true;
            Greetd.respond(root.password);
        }

        function onAuthFailure(message: string): void {
            console.log("Greeter: refus (" + message + ")");
            root.fail(root.pamError || "Mot de passe incorrect");
        }

        function onError(error: string): void {
            console.warn("Greeter: erreur greetd (" + error + ")");
            root.fail("Erreur de connexion — voir le journal");
        }

        function onReadyToLaunch(): void {
            watchdog.stop();
            root.unlocking = true;
            root.busy = false;
            root.password = "";
            root.status = "Ouverture de la session…";
            // Ce que GDM posait et que greetd ne pose pas. La session ne démarre
            // qu'à la mort de greeter.sh : « true » fait quitter Quickshell.
            Greetd.launch([(Quickshell.env("GREETER_DIR") || "/etc/greetd") + "/session.sh"], [
                "XDG_SESSION_TYPE=wayland",
                "XDG_CURRENT_DESKTOP=Hyprland",
                "XDG_SESSION_DESKTOP=hyprland",
                "DESKTOP_SESSION=hyprland"
            ], true);
        }
    }

    Timer {
        id: watchdog
        interval: 30000
        onTriggered: root.fail("Pas de réponse — réessayer")
    }

    // --- Surfaces ---------------------------------------------------------------
    component Screen: Item {
        id: screenView
        required property real w
        required property real h
        LockSurface {
            anchors.fill: parent
            ctx: root
            screenWidth: screenView.w
            screenHeight: screenView.h
            cards: Qt.resolvedUrl("PowerRow.qml")
            pill: Qt.resolvedUrl("StatusPill.qml")
        }
    }

    Variants {
        model: root.preview ? [] : Quickshell.screens
        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-greeter"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: Theme.bg
            Screen {
                anchors.fill: parent
                w: panel.modelData.width
                h: panel.modelData.height
            }
        }
    }

    LazyLoader {
        active: root.preview
        FloatingWindow {
            implicitWidth: 1440
            implicitHeight: 900
            color: Theme.bg
            Screen { anchors.fill: parent; w: 1440; h: 900 }
        }
    }

    Component.onCompleted: {
        refreshKeyboard();
        if (!preview && !Greetd.available)
            console.error("Greeter: GREETD_SOCK absent ou injoignable");
    }
}
