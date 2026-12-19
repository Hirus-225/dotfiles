pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick

// Le serveur de notifications (org.freedesktop.Notifications). Il remplace
// swaync, qui reste installé mais n'est plus activable par D-Bus (fichiers
// de service masqués dans ~/.local/share/dbus-1/services/, voir CLAUDE.md).
//
// Exception assumée à « Services.qml est le seul fichier qui parle aux
// services » : ici, Quickshell n'est pas client d'un service, il EST le
// service. Le serveur, l'historique, les bulles et le mode Ne pas déranger
// forment un tout qui n'a rien à partager avec le reste de Services.
//
// Trois listes :
//   list   — l'historique (tout ce qui est suivi : tracked), le plus récent
//            en tête. C'est ce que montre le centre de notifications ;
//   popups — les bulles affichées en ce moment, avec leur échéance ;
//   le serveur lui-même, qui ne garde que ce qu'on suit.
Singleton {
    id: root

    // --- Ne pas déranger -------------------------------------------------------------
    // Mémorisé entre deux sessions (fichier d'état de Quickshell). Les
    // notifications « critiques » passent quand même : batterie faible, etc.
    property bool dnd: false

    FileView {
        id: stateFile
        path: Quickshell.statePath("notifications.json")
        printErrors: false
        onLoaded: {
            try { root.dnd = JSON.parse(text()).dnd === true; } catch (e) {}
        }
    }

    function setDnd(v: bool): void {
        root.dnd = v;
        stateFile.setText(JSON.stringify({ dnd: v }));
        if (v) root.popups = root.popups.filter(p => p.n.urgency === NotificationUrgency.Critical);
    }

    // --- Serveur ---------------------------------------------------------------------
    NotificationServer {
        id: server

        // Les notifications survivent aux rechargements à chaud de la config.
        keepOnReload: true

        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: n => {
            // Sans `tracked`, le serveur oublie la notification aussitôt.
            // Les « transient » (une capture faite, un volume changé) ne
            // vont pas dans l'historique : bulle seulement.
            n.tracked = true;
            root.arrivals[n.id] = Date.now();
            root.show(n);
        }
    }

    // Heure d'arrivée par id : le protocole n'en transmet aucune.
    property var arrivals: ({})

    function timeText(n): string {
        const t = root.arrivals[n.id];
        if (!t) return "";
        const min = Math.floor((root.now - t) / 60000);
        if (min < 1) return "à l'instant";
        if (min < 60) return "il y a " + min + " min";
        return Qt.formatTime(new Date(t), "HH:mm");
    }

    // Horloge des « il y a N min », à la minute.
    property real now: Date.now()
    Timer {
        running: root.list.length > 0
        repeat: true
        interval: 30000
        onTriggered: root.now = Date.now()
    }

    readonly property var list: server.trackedNotifications.values.slice().reverse()
    readonly property int count: root.list.filter(n => !n.transient).length

    // Le nombre, et lui seul, pour l'écran de verrouillage (../lock/LockCards.qml),
    // qui tourne dans un autre processus.
    FileView {
        id: countFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/qs-notifs-count"
        printErrors: false
    }
    onCountChanged: countFile.setText(String(root.count))
    Component.onCompleted: countFile.setText(String(root.count))

    // --- Bulles ----------------------------------------------------------------------
    // Centres de notifications ouverts (un par écran au plus) : les bulles se
    // cachent pendant ce temps.
    property int centerOpen: 0

    // [{ n, until }] : until = échéance en ms (0 = reste jusqu'au clic).
    property var popups: []

    readonly property int defaultTimeout: 5000
    readonly property int maxPopups: 4

    function timeoutFor(n): int {
        if (n.urgency === NotificationUrgency.Critical) return 0;
        if (n.expireTimeout > 0) return Math.max(2000, n.expireTimeout);
        return root.defaultTimeout;
    }

    function show(n): void {
        if (root.dnd && n.urgency !== NotificationUrgency.Critical) {
            if (n.transient) n.expire();
            return;
        }
        const t = root.timeoutFor(n);
        // Une notification remplacée (même id, replaces_id) garde sa place.
        const rest = root.popups.filter(p => p.n !== n);
        const entry = { n: n, until: t > 0 ? Date.now() + t : 0 };
        root.popups = [entry].concat(rest).slice(0, root.maxPopups);
        // Celles qui tombent de la pile ne sont que masquées, pas effacées.
        n.closed.connect(() => root.hidePopup(n));
    }

    function hidePopup(n): void {
        const keep = root.popups.filter(p => p.n !== n);
        if (keep.length !== root.popups.length) root.popups = keep;
        // Une transitoire n'a plus de raison d'exister une fois sa bulle partie.
        if (n.transient && n.tracked) n.expire();
    }

    // Le survol d'une bulle suspend son échéance : on la relit tranquillement.
    property var hovered: null

    Timer {
        running: root.popups.some(p => p.until > 0)
        repeat: true
        interval: 250
        onTriggered: {
            const now = Date.now();
            for (const p of root.popups)
                if (p.until > 0 && p.until <= now && p.n !== root.hovered) root.hidePopup(p.n);
        }
    }

    function hold(n): void { root.hovered = n; }
    function release(n): void {
        if (root.hovered !== n) return;
        root.hovered = null;
        // Repart pour 2 s après le survol, au lieu d'expirer aussitôt.
        root.popups = root.popups.map(p =>
            p.n === n && p.until > 0 ? { n: p.n, until: Math.max(p.until, Date.now() + 2000) } : p);
    }

    // --- Actions ---------------------------------------------------------------------
    // Clic sur une notification : son action par défaut si elle en a une,
    // sinon rien de plus que la fermer.
    function activate(n): void {
        const def = n.actions.find(a => a.identifier === "default");
        if (def) def.invoke();
        else if (n.desktopEntry) {
            const e = DesktopEntries.byId(n.desktopEntry);
            if (e) e.execute();
        }
        root.dismiss(n);
    }

    function invoke(n, action): void {
        action.invoke();
        // Une notification « resident » reste après une action (lecteur,
        // téléchargement en cours) ; les autres disparaissent.
        if (!n.resident) root.dismiss(n);
    }

    function dismiss(n): void {
        root.hidePopup(n);
        if (n.tracked) n.dismiss();
    }

    function clearAll(): void {
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
        root.popups = [];
    }

    // Glyphe d'appoint quand la notification n'a ni image ni icône.
    readonly property string fallbackGlyph: "\u{F009A}"   // md-bell
}
