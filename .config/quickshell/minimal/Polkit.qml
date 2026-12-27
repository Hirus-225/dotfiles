pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import QtQuick

// Agent polkit de la session : le mot de passe que demandent les applications
// graphiques (disques, Bluetooth, réglage de l'heure, pkexec…). Affichage,
// compte à rebours, essais restants : AuthState.qml.
//
// polkit n'accepte qu'UN agent par session : hyprpolkitagent doit être arrêté.
// Sans cette barre, plus d'agent — les demandes sont alors refusées.
AuthState {
    id: root

    readonly property var flow: agentLoader.item?.flow ?? null
    readonly property bool registered: agentLoader.item?.isRegistered ?? false

    // Réponse tapée avant que polkit ne la demande (quelques ms au début).
    property string pending: ""

    onExpired: cancel()

    function clean(text: string): string {
        return (text || "").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u206f]+/g, " ").trim();
    }

    function begin(): void {
        const f = root.flow;
        if (!f) return;
        root.pending = "";
        // polkit propose tous les administrateurs : toi, si tu en es. Seulement si
        // le premier proposé est un autre : changer relance des sessions PAM.
        const me = f.identities.find(i => !i.isGroup && i.string === Quickshell.env("USER"));
        if (me && f.selectedIdentity !== me) f.selectedIdentity = me;
        root.subtitle = clean(f.actionId);
        root.detail = clean(f.message);
        root.notice = "";
        root.prompt = clean(f.inputPrompt);
        root.echo = f.responseVisible;
        root.present(false);
    }

    function submit(answer: string): void {
        if (!root.open || root.checking || !root.flow || answer === "") return;
        root.checking = true;
        root.refused = false;
        root.notice = "";
        if (root.flow.isResponseRequired) root.flow.submit(answer);
        else root.pending = answer;
    }

    function cancel(): void {
        if (!root.open || root.checking) return;
        if (root.flow) root.flow.cancelAuthenticationRequest();
        else root.finish();
    }

    function finish(): void {
        root.pending = "";
        root.checking = false;
        root.open = false;
    }

    // Deux demandes à la fois : Quickshell 0.3.2 affiche la seconde et OUBLIE la
    // première, dont l'application attendrait sans fin (mesuré le 2026-12-27). La
    // reprendre n'est pas fiable (l'objet peut disparaître), la refuser tout de
    // suite fait oublier la seconde : on la refuse une fois la seconde réglée.
    property var current: null
    property var forgotten: []

    onFlowChanged: {
        if (flow && current && current.isCompleted === false) forgotten = forgotten.concat([current]);
        current = flow;
        if (flow) { begin(); return; }
        finish();
        const left = forgotten;
        forgotten = [];
        for (const f of left)
            if (f && f.isCompleted === false) f.cancelAuthenticationRequest();
    }

    // Sans verdict, la fenêtre garderait le clavier et Échap y est inactif.
    Timer {
        interval: 30000
        running: root.checking
        onTriggered: { root.checking = false; root.cancel(); root.finish(); }
    }

    Connections {
        target: root.flow

        // Vidée pendant la vérification : on garde l'ancienne, la fenêtre bougerait.
        function onInputPromptChanged(): void {
            if (root.flow.inputPrompt) root.prompt = root.clean(root.flow.inputPrompt);
        }
        function onResponseVisibleChanged(): void { root.echo = root.flow.responseVisible; }
        function onSupplementaryMessageChanged(): void { root.notice = root.clean(root.flow.supplementaryMessage); }

        function onIsResponseRequiredChanged(): void {
            if (!root.flow.isResponseRequired) return;
            root.prompt = root.clean(root.flow.inputPrompt);
            root.echo = root.flow.responseVisible;
            if (root.pending !== "") {
                const answer = root.pending;
                root.pending = "";
                root.flow.submit(answer);
            } else if (root.checking) {
                root.present(false);   // seconde question (code à usage unique…)
            }
        }

        // polkit rouvre aussitôt une session : la même demande continue.
        function onAuthenticationFailed(): void {
            root.pending = "";
            root.present(true);
        }
        function onAuthenticationSucceeded(): void { root.finish(); }
        function onAuthenticationRequestCancelled(): void { root.finish(); }
    }

    // --- Enregistrement --------------------------------------------------------------
    // Refusé tant qu'un autre agent tient la session, et Quickshell ne réessaie
    // pas : on recrée l'agent, quelques fois au démarrage puis sur demande
    // (`qs ipc -c minimal call polkit register`).
    property int tries: 0

    function register(): void {
        if (root.registered) return;
        agentLoader.active = false;
        agentLoader.active = true;
    }

    LazyLoader {
        id: agentLoader
        active: true
        PolkitAgent {}
    }

    Timer {
        interval: 3000
        repeat: true
        running: !root.registered && root.tries < 5
        onTriggered: { root.tries++; root.register(); }
    }

    IpcHandler {
        target: "polkit"

        // Sans résultat : polkit confirme un peu après, `status` le dira.
        function register(): void { root.register(); }
        function status(): string { return root.registered ? "agent actif" : "agent non enregistré"; }
    }
}
