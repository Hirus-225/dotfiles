pragma Singleton

import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Io
import Quickshell.Hyprland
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

    // Le micro par défaut, pour le volet Paramètres. Suivi par le MÊME tracker
    // que la sortie, mais seulement pendant que le volet est affiché
    // (micAcquire/micRelease, compteur comme `watchers`) : rien ne le lit
    // ailleurs, et un node suivi reste lié à PipeWire.
    readonly property PwNode mic: Pipewire.defaultAudioSource
    readonly property PwNodeAudio micAudio: root.micWatchers > 0 ? (mic?.audio ?? null) : null

    property int micWatchers: 0
    function micAcquire(): void { root.micWatchers++; }
    function micRelease(): void { root.micWatchers = Math.max(0, root.micWatchers - 1); }

    PwObjectTracker {
        objects: [root.sink, root.micWatchers > 0 ? root.mic : null].filter(n => n !== null)
    }

    // Flux de lecture des applications, pour la page Son de la fenêtre
    // Paramètres. Une fonction, comme audioDevices : la page les suit
    // elle-même (AppVolumes.qml), et seulement tant qu'elle est affichée.
    function audioStreams(): var {
        return root.pwNodes.filter(n => n.type === PwNodeType.AudioOutStream);
    }

    function toggleMute(): void {
        if (!root.audio) return;
        root.audio.muted = !root.audio.muted;
    }

    function setVolume(v: real): void {
        if (!root.audio) return;
        root.audio.volume = Math.max(0, Math.min(1, v));
        root.audio.muted = false;   // après l'écriture : pas de blip au volume précédent
    }

    function setMicVolume(v: real): void {
        if (!root.micAudio) return;
        root.micAudio.volume = Math.max(0, Math.min(1, v));
    }

    function setMicMuted(v: bool): void {
        if (root.micAudio) root.micAudio.muted = v;
    }

    // Périphériques matériels (pas les flux des applications), pour choisir la
    // sortie et l'entrée par défaut. Le choix passe par preferredDefault*, que
    // WirePlumber enregistre lui-même : il survit au redémarrage sans fichier
    // à nous.
    //
    // Une fonction et pas une propriété : la liste des nodes change à chaque
    // flux qui naît ou meurt (un son de notification, un onglet qui joue).
    // Une propriété du singleton refiltrerait à chaque fois, volet fermé ;
    // appelée dans une liaison du volet, elle ne vit qu'avec lui.
    function audioDevices(sinks: bool): var {
        return (Pipewire.nodes?.values ?? []).filter(n => n.audio && !n.isStream && n.isSink === sinks);
    }

    function nodeLabel(n): string {
        return n ? (n.description || n.nickname || n.name) : "";
    }

    function setDefaultSink(n): void { if (n) Pipewire.preferredDefaultAudioSink = n; }
    function setDefaultSource(n): void { if (n) Pipewire.preferredDefaultAudioSource = n; }

    // --- Profil d'énergie ------------------------------------------------------
    // power-profiles-daemon, par UPower. Le démon garde lui-même le dernier
    // profil choisi d'un démarrage à l'autre.
    readonly property int powerProfile: PowerProfiles.profile
    readonly property bool hasPerformanceProfile: PowerProfiles.hasPerformanceProfile

    function setPowerProfile(p: int): void { PowerProfiles.profile = p; }

    // Bascule rapide du centre de contrôle : Économie → Équilibré →
    // Performance (si la machine l'a) → Économie.
    function cyclePowerProfile(): void {
        const next = (root.powerProfile + 1) % (root.hasPerformanceProfile ? 3 : 2);
        root.setPowerProfile(next);
    }

    // --- Caféine ---------------------------------------------------------------
    // Empêche l'écran de s'éteindre et la session de se verrouiller. L'état
    // vit ici, une fois ; chaque barre porte un IdleInhibitor lié à cet état
    // (le protocole idle-inhibit exige une surface visible). hypridle respecte
    // ces inhibiteurs. Volontairement pas persistant : un rechargement ou un
    // redémarrage remet la mise en veille normale.
    property bool caffeine: false

    // --- Veilleuse ----------------------------------------------------------------
    // hyprsunset, lancé et arrêté par ce shell (Process enfant : il meurt avec
    // lui, la veilleuse ne survit donc pas à un rechargement). Indisponible
    // tant que hyprsunset n'est pas installé.
    property bool nightLightAvailable: false
    property bool nightLight: false
    readonly property int nightLightTemperature: 4000

    Process {
        running: true
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => root.nightLightAvailable = code === 0
    }

    Process {
        id: nightLightProc
        running: root.nightLight && root.nightLightAvailable
        command: ["hyprsunset", "-t", String(root.nightLightTemperature)]
        // Mort inattendue (hyprsunset déjà lancé ailleurs, crash) : le toggle
        // revient à l'état réel au lieu de rester allumé pour rien.
        onExited: root.nightLight = false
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

    // Temps restant estimé par UPower, en secondes (0 = inconnu : UPower
    // n'estime rien pendant la première minute après un branchement).
    // Texte prêt à afficher : « 3 h 12 restantes », « Pleine dans 45 min »,
    // ou "" quand il n'y a rien de fiable à dire.
    readonly property string batteryTimeText: {
        if (!root.batteryReady) return "";
        const fmt = s => {
            const m = Math.round(s / 60);
            if (m < 60) return m + " min";
            return Math.floor(m / 60) + " h " + String(m % 60).padStart(2, "0");
        };
        if (root.batteryCharging && root.battery.timeToFull > 0)
            return "Pleine dans " + fmt(root.battery.timeToFull);
        if (root.usingBattery && root.battery.timeToEmpty > 0)
            return fmt(root.battery.timeToEmpty) + " restantes";
        if (root.battery.state === UPowerDeviceState.FullyCharged) return "Chargée";
        return "";
    }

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
    // notify-send arrive à notre propre serveur (Notifs.qml), en « critique » :
    // il passe même en mode Ne pas déranger.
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
    // touches Fn (§S8).
    //
    // Le périphérique est détecté au démarrage (une seule lecture du dossier) :
    // un pilote de carte graphique (intel_, amdgpu_, nvidia_…) est préféré à
    // acpi_video*, souvent présent mais sans effet. « intel_backlight » reste
    // la valeur tant que la détection n'a pas répondu, ou si elle ne trouve
    // rien.
    property string backlight: "intel_backlight"

    Process {
        running: true
        command: ["ls", "/sys/class/backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.split("\n").filter(n => n.length > 0);
                if (names.length === 0) return;
                root.backlight = names.find(n => !n.startsWith("acpi_video")) ?? names[0];
            }
        }
    }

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

    // --- Notifications ---------------------------------------------------------
    // Plus de swaync : le serveur de notifications est dans Notifs.qml
    // (Quickshell est lui-même org.freedesktop.Notifications). L'ancien
    // moniteur D-Bus de swaync est décrit dans NOTES-mesures.md §S9–§S12.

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

    // --- Confidentialité : micro et partage d'écran ---------------------------
    // Lu dans le graphe PipeWire par le TYPE des nœuds : `properties` reste
    // vide tant qu'un nœud n'est pas lié (mesuré), le type est toujours là.
    //   micro  — un flux de capture audio (AudioInStream) existe ;
    //   écran  — xdg-desktop-portal-hyprland publie une source vidéo nommée
    //            « xdph… » pendant un partage d'écran (la webcam, elle, est
    //            une source v4l2_* : écartée par le nom).
    readonly property var pwNodes: Pipewire.nodes?.values ?? []

    readonly property var micUsers: root.pwNodes.filter(
        n => n.type === PwNodeType.AudioInStream)
    readonly property bool micInUse: root.micUsers.length > 0

    readonly property bool screenShared: root.pwNodes.some(
        n => n.type === PwNodeType.VideoSource && /^xdp[hw]/.test(n.name))

    // --- Disposition clavier ---------------------------------------------------
    // Celle du clavier « main » de Hyprland (le dernier utilisé). Lue une fois
    // au démarrage, puis tenue à jour par l'événement activelayout, qui porte
    // directement le nom de la disposition (« clavier,disposition »).
    property string keymap: ""

    // « French (AZERTY) » → « FR », « English (Macintosh…) » → « US ».
    readonly property string keymapShort: {
        const k = root.keymap;
        if (k === "") return "";
        const table = [["French", "FR"], ["English (UK)", "UK"], ["English", "US"],
                       ["German", "DE"], ["Spanish", "ES"], ["Italian", "IT"],
                       ["Portuguese", "PT"], ["Belgian", "BE"], ["Swiss", "CH"]];
        const hit = table.find(([name]) => k.startsWith(name));
        return hit ? hit[1] : k.slice(0, 2).toUpperCase();
    }

    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kb = JSON.parse(text).keyboards.find(k => k.main);
                    if (kb) root.keymap = kb.active_keymap;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activelayout") return;
            const data = event.data;
            root.keymap = data.slice(data.indexOf(",") + 1);
        }
    }

    // --- Statistiques système (CPU, mémoire, température) ----------------------
    // Échantillonnées toutes les 2 s, et SEULEMENT pendant qu'un centre de
    // contrôle est ouvert (root.active) : au repos, rien ne tourne.
    property real cpuUsage: -1        // [0, 1], -1 = pas encore mesuré
    property real memUsage: -1        // [0, 1]
    property int cpuTemp: -1          // °C, -1 = inconnu
    property var cpuPrev: null

    property string thermalZone: ""

    Process {
        running: true
        command: ["sh", "-c", "grep -l -x -e x86_pkg_temp -e k10temp -e cpu-thermal -e acpitz /sys/class/thermal/thermal_zone*/type | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (t) root.thermalZone = t.replace(/type$/, "temp");
            }
        }
    }

    FileView { id: procStat; path: "/proc/stat"; blockLoading: true }
    FileView { id: procMem; path: "/proc/meminfo"; blockLoading: true }
    FileView { id: thermal; path: root.thermalZone; blockLoading: true; printErrors: false }

    function sampleStats(): void {
        procStat.reload();
        procMem.reload();
        if (root.thermalZone) thermal.reload();

        const f = procStat.text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
        const idle = f[3] + (f[4] || 0);
        const total = f.reduce((a, b) => a + b, 0);
        if (root.cpuPrev && total > root.cpuPrev.total)
            root.cpuUsage = 1 - (idle - root.cpuPrev.idle) / (total - root.cpuPrev.total);
        root.cpuPrev = { idle: idle, total: total };

        const mem = procMem.text();
        const kb = key => parseInt((new RegExp("^" + key + ":\\s+(\\d+)", "m").exec(mem) || [])[1]) || 0;
        const memTotal = kb("MemTotal");
        if (memTotal > 0) root.memUsage = 1 - kb("MemAvailable") / memTotal;

        const t = parseInt(thermal.text());
        root.cpuTemp = isNaN(t) ? -1 : Math.round(t / 1000);
    }

    Timer {
        running: root.active
        repeat: true
        interval: 2000
        triggeredOnStart: true
        onTriggered: root.sampleStats()
        // Panneau refermé : la mesure suivante repart de zéro plutôt que de
        // comparer à un échantillon vieux de plusieurs minutes.
        onRunningChanged: if (!running) root.cpuPrev = null
    }
}
