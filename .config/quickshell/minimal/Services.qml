pragma Singleton

import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Io
import QtQuick

// Point d'accès unique aux services système, et seul endroit de la config qui
// connaisse leur forme brute. Les modules ne parlent qu'à Services.
//
// Deux raisons d'exister :
//
// 1. Les singletons de service s'initialisent à la PREMIÈRE référence, et
//    l'initialisation est asynchrone : au premier tick tout vaut null / [] /
//    false, et se peuple ~27 ms plus tard (mesuré). Chaque service se réduit
//    donc ici à UNE propriété nullable, et les modules n'ont qu'un point de
//    garde.
//
// 2. Les propriétés coûteuses (scan Wi-Fi) suivent la visibilité du panneau.
//    Les lier ici garantit qu'aucun module ne peut les allumer sans les
//    éteindre.
//
// Le singleton est chargé dès le démarrage (Connectivity.qml le lit en
// permanence). Coût mesuré : nul au repos, seul le scan coûte — voir
// NOTES-mesures.md §S1. Les renvois §Sx ci-dessous pointent vers ce fichier.
Singleton {
    id: root

    // --- Compteurs : panneaux ouverts, menus Wi-Fi ouverts -------------------
    // Des compteurs et pas des booléens : un panneau par écran, deux peuvent
    // coexister, et fermer le premier ne doit pas éteindre le scan du second.
    property int watchers: 0
    readonly property bool active: watchers > 0

    function acquire(): void {
        root.watchers++;
    }
    // GARANTIE 2 — le filet. La destruction du panneau arrive AVANT celle du
    // menu (mesuré, §S2) et remet le compteur de scans à zéro.
    function release(): void {
        root.watchers = Math.max(0, root.watchers - 1);
        if (root.watchers === 0) root.scanners = 0;
    }

    // Le scan suit les menus Wi-Fi ouverts, pas les panneaux : un panneau
    // ouvert sur les sliders n'a aucune raison de balayer les ondes.
    property int scanners: 0

    // GARANTIE 1 — la porte. Un `scanners` non nul sans panneau est forcément
    // une fuite : cette conjonction la neutralise.
    readonly property bool scanning: root.watchers > 0 && root.scanners > 0

    function scanAcquire(): void { root.scanners++ }

    // GARANTIE 3 — le plancher. Une libération en trop ne rend jamais le
    // compteur négatif, donc insensible à l'acquisition suivante.
    function scanRelease(): void { root.scanners = Math.max(0, root.scanners - 1) }

    // --- Accès protégés -----------------------------------------------------
    // Tout est readonly et nullable. Les modules écrivent sur les propriétés
    // de l'objet rendu, jamais sur ces propriétés-ci : une affectation
    // détruirait la liaison et figerait l'accès.

    // --- Audio ---------------------------------------------------------------
    // PwNodeAudio n'est peuplé que si le node est suivi par un
    // PwObjectTracker. Celui-ci est le SEUL de la config : le supprimer
    // couperait le son de la bulle et du slider à la fois (§S3).
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNodeAudio audio: sink?.audio ?? null

    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    function toggleMute(): void {
        if (!root.audio) return;
        root.audio.muted = !root.audio.muted;
    }

    function setVolume(v: real): void {
        if (!root.audio) return;
        root.audio.volume = Math.max(0, Math.min(1, v));
        root.audio.muted = false;   // après l'écriture : pas de blip au volume précédent
    }

    // --- Wi-Fi ---------------------------------------------------------------
    // Propriété optimiste : NetworkManager corrige une écriture refusée en
    // ~15 ms, moins d'une frame (§S4). wifiHardwareEnabled ne suit que le
    // blocage matériel, pas rfkill logiciel.
    readonly property bool wifiAvailable: root.wifi !== null && Networking.wifiHardwareEnabled
    readonly property bool wifiEnabled: Networking.wifiEnabled

    function setWifi(v: bool): void { Networking.wifiEnabled = v; }

    // Les réseaux visibles. Scanner éteint, le modèle contient déjà les
    // réseaux connus (§S5) : le scan ne fait qu'ajouter les inconnus.
    //
    // Trié connecté / connu / nom, et surtout PAS par puissance : elle bouge
    // à chaque balayage, et les lignes sauteraient sous le curseur.
    readonly property var wifiNetworks: {
        if (!root.wifi) return [];
        const out = [];
        for (const n of root.wifi.networks.values) out.push(n);
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return a.name.localeCompare(b.name);
        });
        return out;
    }

    // Le réseau connecté, ou null. Le tri ci-dessus le met en tête, et il est
    // toujours dans la liste même scanner éteint : c'est un réseau connu.
    readonly property var wifiConnected:
        root.wifiNetworks.length > 0 && root.wifiNetworks[0].connected
            ? root.wifiNetworks[0] : null

    // Un mot de passe PSK est-il attendu ? Liste volontairement restrictive :
    // Quickshell refuse connectWithPsk sur les autres types, en silence (§S5).
    function wifiNeedsPsk(n): bool {
        return n.security === WifiSecurityType.WpaPsk
            || n.security === WifiSecurityType.Wpa2Psk
            || n.security === WifiSecurityType.Sae;
    }

    // Ouvert : rien à saisir. Owe est du chiffrement opportuniste, sans
    // secret côté client — il se connecte comme un réseau ouvert.
    function wifiIsOpen(n): bool {
        return n.security === WifiSecurityType.Open
            || n.security === WifiSecurityType.Owe;
    }

    // Tout le reste — EAP d'entreprise, WEP, LEAP, inconnu — demande des
    // réglages que cette bulle n'a pas à porter. On l'affiche, on ne prétend
    // pas savoir le faire.
    function wifiSupported(n): bool {
        return n.known || root.wifiIsOpen(n) || root.wifiNeedsPsk(n);
    }

    // Le seul point d'entrée de connexion, et le seul endroit où un mot de
    // passe est manipulé. Il ne le stocke pas, ne le journalise pas et ne le
    // renvoie pas : il le passe à connectWithPsk et l'oublie.
    //
    // Un réseau CONNU se reconnecte par connect() même s'il est protégé :
    // NetworkManager a déjà le secret.
    function wifiActivate(n, psk: string): void {
        if (!n) return;
        if (n.known || psk === "") n.connect();
        else n.connectWithPsk(psk);
    }

    readonly property WifiDevice wifi: {
        for (const d of Networking.devices.values)
            if (d.type === DeviceType.Wifi) return d;
        return null;
    }

    // --- Bluetooth -------------------------------------------------------
    // Miroir strict, à l'inverse du Wi-Fi : une écriture refusée ne bouge
    // rien. Enabling / Disabling sont natifs et durent 154 à 241 ms (§S6).
    // Blocked couvre rfkill, logiciel comme matériel.
    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter

    readonly property bool btAvailable:
        root.adapter !== null && root.adapter.state !== BluetoothAdapterState.Blocked
    readonly property bool btBusy:
        root.adapter !== null
        && (root.adapter.state === BluetoothAdapterState.Enabling
            || root.adapter.state === BluetoothAdapterState.Disabling)
    readonly property bool btEnabled: root.adapter?.enabled ?? false

    function setBluetooth(v: bool): void {
        if (root.adapter) root.adapter.enabled = v;
    }

    // Les appareils CONNUS, sans aucune découverte : BlueZ les expose déjà
    // (§S6). Filtre `paired || bonded || trusted` et pas `paired` seul : la
    // manette DualSense est trusted mais ni paired ni bonded.
    //
    // Connectés en tête. `connected` et `name` sont lus pendant l'évaluation,
    // donc suivis comme dépendances.
    readonly property var btDevices: {
        if (!root.adapter) return [];
        const out = [];
        for (const d of root.adapter.devices.values)
            if (d.paired || d.bonded || d.trusted) out.push(d);
        out.sort((a, b) => a.connected !== b.connected
                           ? (a.connected ? -1 : 1)
                           : a.name.localeCompare(b.name));
        return out;
    }

    // Une seule porte pour les deux sens. Rien pendant une transition : un
    // clic empilé sur une commande en vol produirait deux demandes contraires.
    function btToggleDevice(d): void {
        if (!d) return;
        if (d.state === BluetoothDeviceState.Connecting
            || d.state === BluetoothDeviceState.Disconnecting) return;
        if (d.connected) d.disconnect(); else d.connect();
    }

    // --- Batterie ------------------------------------------------------------
    // displayDevice est l'agrégat UPower. `ready` couvre la fenêtre de
    // démarrage où percentage vaut encore 0 ; isLaptopBattery écarte une
    // machine sans batterie (le module se masque alors).
    readonly property UPowerDevice battery: UPower.displayDevice

    readonly property bool batteryReady:
        root.battery !== null && root.battery.ready && root.battery.isLaptopBattery
    readonly property int batteryPct:
        root.batteryReady ? Math.round(root.battery.percentage * 100) : 0
    readonly property bool batteryCharging:
        root.batteryReady && root.battery.state === UPowerDeviceState.Charging

    // UPower.onBattery et pas « pas en charge » : branché mais en attente de
    // charge (PendingCharge) n'est pas une situation d'alerte.
    //
    // Nommée usingBattery et SURTOUT pas onBattery : en QML, `onXxx:` dans
    // une déclaration se lit comme un gestionnaire de signal. Mesuré, la
    // propriété restait à false sur batterie.
    readonly property bool usingBattery: UPower.onBattery
    readonly property bool batteryLow:
        root.batteryReady && root.usingBattery && root.batteryPct <= 20
    readonly property bool batteryCritical:
        root.batteryReady && root.usingBattery && root.batteryPct <= 10

    // Une notification par descente sous 10 %, pas une par point perdu : le
    // front montant de batteryCritical ne se reproduit qu'après être repassé
    // au-dessus ou sur secteur. Ici et pas dans Battery.qml, qui existe une
    // fois par écran — deux écrans donneraient deux notifications.
    //
    // notify-send peut activer swaync par D-Bus s'il est éteint : c'est voulu,
    // une alerte de batterie doit s'afficher.
    onBatteryCriticalChanged: if (root.batteryCritical) lowBatteryNotify.running = true

    Process {
        id: lowBatteryNotify

        command: ["notify-send", "-u", "critical", "-a", "Quickshell",
                  "-i", "battery-caution",
                  "Batterie faible",
                  root.batteryPct + " % restants — brancher le chargeur."]
    }

    // --- Tray (StatusNotifier) ----------------------------------------------
    // Quickshell prend org.kde.StatusNotifierWatcher à la première référence
    // à SystemTray, donc au démarrage. Un tiroir vide se diagnostique sur le
    // bus avant le QML — commande et mesures dans §S7.
    //
    // SystemTray.items est un UntypedObjectModel : on expose .values, le
    // tableau JS, que les consommateurs filtrent.
    readonly property var trayModel: SystemTray.items ?? null
    readonly property var trayItems: root.trayModel ? root.trayModel.values : []

    // L'énumération vit dans Quickshell.Services.SystemTray : l'exposer ici
    // évite à Tray.qml d'importer le module de service.
    readonly property int trayAttention: Status.NeedsAttention

    // --- Luminosité ---------------------------------------------------------
    // Écriture directe dans sysfs (groupe `video`) : ni brightnessctl ni
    // Process, donc aucun fork par cran de molette. watchChanges capte les
    // touches Fn (§S8). Seul chemin de la config qui dépende du matériel.
    readonly property string backlight: "intel_backlight"

    readonly property int brightnessMax: parseInt(blMax.text()) || 0
    readonly property int brightnessRaw: parseInt(blCur.text()) || 0
    readonly property bool brightnessReady: brightnessMax > 0
    readonly property real brightness: brightnessReady ? brightnessRaw / brightnessMax : 0

    // Plancher à 1 %. Écrire 0 éteint complètement le rétroéclairage, et il ne
    // reste alors rien à l'écran pour revenir en arrière.
    function setBrightness(v: real): void {
        if (!root.brightnessReady) return;
        const floor = Math.max(1, Math.round(root.brightnessMax * 0.01));
        const raw = Math.round(Math.max(0, Math.min(1, v)) * root.brightnessMax);
        blCur.setText(String(Math.max(floor, raw)));
    }

    FileView {
        id: blMax
        path: "/sys/class/backlight/" + root.backlight + "/max_brightness"
    }

    FileView {
        id: blCur
        path: "/sys/class/backlight/" + root.backlight + "/brightness"
        atomicWrites: false     // rename() impossible sur sysfs
        watchChanges: true
        onFileChanged: reload()
    }

    // --- swaync : présence, compteur, « ne pas déranger » -------------------
    // UNE source pour les trois : swaync émet compteur et DND dans le même
    // signal SubscribeV2 (§S9). Lu par un moniteur permanent plutôt qu'un
    // sondage : 0 réveil au repos, coût proportionnel aux notifications (§S10).
    //
    // Règle centrale : rien ici ne doit RÉVEILLER swaync, dont le nom est
    // activable par D-Bus. Toute commande passe par la porte NameHasOwner, et
    // le moniteur filtre sur `interface=`, jamais sur le nom (§S11).
    property bool swayncAvailable: false
    property int notifCount: 0
    property bool dndEnabled: false
    property bool dndBusy: false

    // La porte : 23 ms, honnête, n'active rien. swaync-client ment (rc=0
    // démon mort) et un busctl nu l'activerait (§S11).
    readonly property string swayncGate:
        "busctl --user call org.freedesktop.DBus /org/freedesktop/DBus"
        + " org.freedesktop.DBus NameHasOwner s org.erikreider.swaync.cc"

    readonly property string swayncRead:
        "busctl --user call org.erikreider.swaync.cc /org/erikreider/swaync/cc"
        + " org.erikreider.swaync.cc GetSubscribeData"

    function swayncCmd(action: string): var {
        return ["sh", "-c",
            'case "$(' + root.swayncGate + ')" in *true*) ' + action + ' ;; *) echo absent ;; esac'];
    }

    // --- Le moniteur --------------------------------------------------------
    // Deux règles dans le même processus : SubscribeV2, et NameOwnerChanged
    // pour savoir quand swaync meurt ou revient — sans elle, le compteur
    // afficherait sa dernière valeur comme si elle était vraie.
    // `interface=` + `arg0=` : `sender=` + `arg0=` ne délivre rien sur
    // dbus-broker (§S11).
    //
    // setpriv --pdeathsig : l'enfant meurt avec le shell, même sur kill -9
    // (§S12).
    Process {
        id: swayncMon

        running: true
        command: ["setpriv", "--pdeathsig", "TERM",
                  "dbus-monitor", "--session",
                  "type='signal',interface='org.erikreider.swaync.cc',member='SubscribeV2'",
                  "type='signal',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.erikreider.swaync.cc'"]

        stdout: SplitParser { onRead: line => root.swayncLine(line) }

        // La graine part APRÈS l'attachement des règles : dans l'autre ordre,
        // un événement tombé entre les deux serait perdu.
        onStarted: root.seedSwaync()

        // Moniteur mort : on ne sait plus rien, et ne pas savoir n'est pas
        // « zéro ». 2 s de battement pour ne pas boucler à pleine vitesse.
        onExited: {
            root.swayncAvailable = false;
            monRevive.restart();
        }
    }

    Timer {
        id: monRevive

        interval: 2000

        onTriggered: swayncMon.running = true
    }

    // dbus-monitor imprime un en-tête puis une ligne par argument. On compte
    // des lignes : l'en-tête dit combien en attendre. Pas d'awk dans un
    // tuyau — deux processus de plus pour six lignes de QML.
    property int swayncPending: 0
    property string swayncKind: ""
    property var swayncArgs: []

    // Compteur d'événements reçus, pour départager une graine en vol et un
    // signal arrivé entre-temps (voir seedProc).
    property int swayncSeq: 0

    function swayncLine(line: string): void {
        if (root.swayncPending > 0) {
            // "   uint32 4" / "   boolean false" / "   string \":1.84\""
            const v = line.trim().split(" ").slice(1).join(" ");
            root.swayncArgs.push(v.replace(/^"|"$/g, ""));
            if (--root.swayncPending > 0) return;
            if (root.swayncKind === "sub") root.applySubscribe(root.swayncArgs);
            else root.applyNameOwner(root.swayncArgs);
            return;
        }
        if (line.indexOf("member=SubscribeV2") !== -1) {
            root.swayncKind = "sub"; root.swayncArgs = []; root.swayncPending = 4;
        } else if (line.indexOf("member=NameOwnerChanged") !== -1) {
            root.swayncKind = "noc"; root.swayncArgs = []; root.swayncPending = 3;
        }
    }

    // Recevoir un signal PROUVE la présence : aucune porte à rejouer ici.
    function applySubscribe(a: var): void {
        root.swayncAvailable = true;
        root.notifCount = parseInt(a[0]);
        root.dndEnabled = a[1] === "true";
        root.swayncSeq++;
    }

    // NameOwnerChanged(nom, ancien, nouveau). Nouveau vide = swaync est mort :
    // on déclare l'ignorance plutôt que garder le dernier compteur. Nouveau
    // non vide = retour du démon, on redemande l'état. swaync émet un
    // SubscribeV2 ~20 ms après (§S9) : d'où la graine datée.
    function applyNameOwner(a: var): void {
        const arrived = a[2] !== "";
        root.swayncAvailable = arrived;
        if (!arrived) {
            root.notifCount = 0;
            root.dndEnabled = false;
        } else {
            root.seedSwaync();
        }
    }

    // --- La graine ----------------------------------------------------------
    // Le moniteur ne dit rien tant que rien ne bouge : au démarrage, swaync
    // peut avoir quatre notifications en attente sans rien émettre. Un seul
    // appel one-shot, gaté, au démarrage et à chaque retour du démon.
    property int seedSeq: 0

    function seedSwaync(): void {
        if (seedProc.running) return;
        root.seedSeq = root.swayncSeq;
        seedProc.command = root.swayncCmd(root.swayncRead);
        seedProc.running = true;
    }

    Process {
        id: seedProc

        stdout: StdioCollector {
            onStreamFinished: {
                const m = /^\(bbub\) (true|false) (true|false) (\d+)/.exec(text.trim());
                // "absent", vide, ou n'importe quoi d'autre : on ne sait pas,
                // et ne pas savoir n'est pas « zéro notification ».
                if (!m) { root.swayncAvailable = false; return; }
                root.swayncAvailable = true;
                if (root.swayncSeq !== root.seedSeq) return;   // doublée par un signal
                root.dndEnabled = m[1] === "true";
                root.notifCount = parseInt(m[3]);
            }
        }
    }

    // --- Les deux seules actions --------------------------------------------
    // Elles écrivent une commande, elles ne lisent aucun état : la
    // confirmation arrive par le moniteur, comme un DND basculé depuis
    // n'importe où ailleurs.
    //
    // La porte est rejouée à chaque appel : entre le clic et le fork, swaync
    // peut mourir, et sans porte swaync-client le ressusciterait.
    function setDnd(v: bool): void {
        if (root.dndBusy) return;   // une commande est déjà en vol
        root.dndBusy = true;
        dndProc.command = root.swayncCmd(v ? "swaync-client -dn" : "swaync-client -df");
        dndProc.running = true;
        dndWatchdog.restart();
    }

    // Ouvre le centre de notifications de swaync — PAS le centre de contrôle.
    function toggleNotificationCenter(): void {
        if (ccProc.running) return;
        ccProc.command = root.swayncCmd("swaync-client -t");
        ccProc.running = true;
    }

    Process {
        id: dndProc

        stdout: StdioCollector {
            onStreamFinished: {
                dndWatchdog.stop();
                if (text.trim() === "absent") root.swayncAvailable = false;
                root.dndBusy = false;
            }
        }
    }

    Process {
        id: ccProc

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "absent") root.swayncAvailable = false;
            }
        }
    }

    // Filet : si le bus se coince, dndBusy resterait vrai pour toujours.
    // 3 s = 45 fois le pire cas mesuré (§S12).
    Timer {
        id: dndWatchdog

        interval: 3000

        onTriggered: {
            dndProc.running = false;
            root.swayncAvailable = false;
            root.dndBusy = false;
        }
    }

    // --- État coûteux, asservi à la visibilité ------------------------------
    // Liaison déclarative : il n'existe pas de chemin de code qui allume sans
    // éteindre. `when` couvre la fenêtre où la cible est encore nulle. Sur
    // kill -9, NetworkManager n'a rien à fuir (§S13).
    Binding {
        target: root.wifi
        property: "scannerEnabled"
        value: root.scanning
        when: root.wifi !== null
    }

    // Il n'y a PAS de liaison sur `discovering`, et c'est délibéré : le menu
    // Bluetooth ne liste que des appareils connus, sans découverte. Et on ne
    // la force pas à false non plus : blueman peut être en train d'apparier.
}
