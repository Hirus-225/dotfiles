import QtQuick

// Contenu de l'onglet « Paramètres » du lanceur : audio, écrans, énergie.
// Les données et l'écriture sont dans Services (audio, profil d'énergie) et
// Settings (écrans, délais d'inactivité) ; ici, seulement les lignes.
//
// Piloté au clavier par le champ de recherche de LauncherPopup, qui garde le
// focus : ↑↓ choisissent la ligne (via currentIndex, comme la liste), ←→
// règlent (adjust), Entrée valide (activate) ; sur le micro, Entrée coupe.
//
// Les lignes ne portent que leur STRUCTURE (id, section, libellé, genre) ;
// les valeurs sont lues en direct par chaque délégué. Ainsi un réglage ne
// reconstruit pas la liste, et le slider du micro ne perd pas son
// glissement en cours.
ListView {
    id: root

    property string query: ""
    property int rowHeight: 44
    property int maxHeight: 440

    // Recherche insensible à la casse et aux accents, comme LauncherPopup.norm.
    function norm(s): string {
        return (s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    readonly property var transforms: ["Normale", "90°", "180°", "270°"]

    // Filtrées une fois par changement de la liste PipeWire, pas à chaque
    // appel de options()/index()/pick().
    readonly property var sinks: Services.audioDevices(true)
    readonly property var sources: Services.audioDevices(false)

    // Le micro n'est suivi que pendant que la vue existe (onglet affiché).
    Component.onCompleted: Services.micAcquire()
    Component.onDestruction: Services.micRelease()

    height: Math.max(rowHeight, Math.min(contentHeight, maxHeight))
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false

    // --- Structure ------------------------------------------------------------------
    readonly property var rows: {
        const r = [];

        r.push({ id: "out", section: "Audio", label: "Sortie", kind: "choice" });
        r.push({ id: "in", section: "Audio", label: "Entrée", kind: "choice" });
        r.push({ id: "micvol", section: "Audio", label: "Volume du micro", kind: "slider" });

        for (const m of Settings.monitors) {
            const sec = "Écran · " + m.name + (m.description ? " · " + m.description : "");
            r.push({ id: "mode:" + m.name, section: sec, label: "Définition", kind: "choice" });
            r.push({ id: "scale:" + m.name, section: sec, label: "Échelle", kind: "choice" });
            r.push({ id: "rot:" + m.name, section: sec, label: "Rotation", kind: "choice" });
            // Placement et recopie n'ont de sens qu'à partir de deux écrans.
            if (Settings.monitors.length > 1) {
                r.push({ id: "pos:" + m.name, section: sec, label: "Position", kind: "choice" });
                r.push({ id: "mirror:" + m.name, section: sec, label: "Recopie de", kind: "choice" });
            }
        }
        if (Settings.monitors.length > 0) {
            const sec = Settings.monitors.length > 1 ? "Écrans" : r[r.length - 1].section;
            r.push({ id: "apply", section: sec, label: "", kind: "action" });
            r.push({ id: "revert", section: sec, label: "", kind: "action" });
        }

        r.push({ id: "profile", section: "Énergie", label: "Profil", kind: "choice" });
        r.push({ id: "idle:dpms", section: "Énergie", label: "Éteindre l'écran après", kind: "choice" });
        r.push({ id: "idle:lock", section: "Énergie", label: "Verrouiller après", kind: "choice" });
        r.push({ id: "idle:suspend", section: "Énergie", label: "Mettre en veille après", kind: "choice" });

        const q = root.norm(root.query.trim());
        if (!q) return r;
        return r.filter(x => root.norm(x.section + " " + x.label + " " + root.actionLabel(x.id)).includes(q));
    }

    model: rows

    // La sélection suit la LIGNE, pas l'index, quand la liste change (écran
    // branché, recherche).
    property string currentId: ""
    onCurrentIndexChanged: {
        if (rows[currentIndex]) currentId = rows[currentIndex].id;
        // Pas de `highlight` (le fond est dans le délégué) : c'est donc ici
        // que la ligne choisie au clavier est ramenée dans la vue.
        positionViewAtIndex(currentIndex, ListView.Contain);
    }
    onRowsChanged: {
        const i = rows.findIndex(x => x.id === currentId);
        currentIndex = i >= 0 ? i : 0;
    }

    // --- Valeurs ----------------------------------------------------------------------
    // Une ligne « choice » est une liste d'options et un index courant.
    // Les autres sorties, que celle-ci peut recopier.
    function others(name: string): var {
        return Settings.monitors.map(o => o.name).filter(n => n !== name);
    }

    function monitorOf(id: string): var {
        const name = id.slice(id.indexOf(":") + 1);
        return Settings.monitors.find(m => m.name === name) ?? null;
    }

    function options(id: string): var {
        if (id === "out") return root.sinks.map(n => Services.nodeLabel(n));
        if (id === "in") return root.sources.map(n => Services.nodeLabel(n));
        if (id === "profile")
            return Services.hasPerformanceProfile ? ["Économie", "Équilibré", "Performance"]
                                                  : ["Économie", "Équilibré"];
        if (id.startsWith("idle:")) return Settings.idleOptions.map(s => Settings.idleLabel(s));

        const m = root.monitorOf(id);
        const d = m ? Settings.draft[m.name] : null;
        if (!d) return [];
        if (id.startsWith("mode:")) return m.modes.map(s => s.replace("@", " · ") + " Hz");
        if (id.startsWith("scale:")) return Settings.scalesFor(d.mode).map(s => s.toString().replace(".", ",") + "×");
        if (id.startsWith("rot:")) return root.transforms;
        if (id.startsWith("pos:")) return Settings.positions.map(p => p.label);
        if (id.startsWith("mirror:")) return ["Non"].concat(root.others(m.name));
        return [];
    }

    function index(id: string): int {
        if (id === "out") return root.sinks.indexOf(Services.sink);
        if (id === "in") return root.sources.indexOf(Services.mic);
        // PowerProfile : PowerSaver = 0, Balanced = 1, Performance = 2.
        if (id === "profile") return Services.powerProfile;
        if (id.startsWith("idle:")) return Settings.idleOptions.indexOf(Settings.idle[id.slice(5)]);

        const m = root.monitorOf(id);
        const d = m ? Settings.draft[m.name] : null;
        if (!d) return -1;
        if (id.startsWith("mode:")) return m.modes.indexOf(d.mode);
        if (id.startsWith("scale:")) return Settings.scalesFor(d.mode).indexOf(d.scale);
        if (id.startsWith("rot:")) return d.transform;
        if (id.startsWith("pos:")) return Settings.positions.findIndex(p => p.value === d.position);
        if (id.startsWith("mirror:")) return d.mirror === "" ? 0 : root.others(m.name).indexOf(d.mirror) + 1;
        return -1;
    }

    function pick(id: string, i: int): void {
        if (id === "out") Services.setDefaultSink(root.sinks[i]);
        else if (id === "in") Services.setDefaultSource(root.sources[i]);
        else if (id === "profile") Services.setPowerProfile(i);
        else if (id.startsWith("idle:")) Settings.setIdle(id.slice(5), Settings.idleOptions[i]);
        else {
            // Les écrans ne changent que le brouillon, et pas pendant la
            // confirmation d'une application en cours.
            const m = root.monitorOf(id);
            if (!m || Settings.confirming) return;
            if (id.startsWith("mode:")) Settings.setDraft(m.name, "mode", m.modes[i]);
            else if (id.startsWith("scale:")) Settings.setDraft(m.name, "scale", Settings.scalesFor(Settings.draft[m.name].mode)[i]);
            else if (id.startsWith("rot:")) Settings.setDraft(m.name, "transform", i);
            else if (id.startsWith("pos:")) Settings.setDraft(m.name, "position", Settings.positions[i].value);
            else if (id.startsWith("mirror:")) Settings.setDraft(m.name, "mirror", i === 0 ? "" : root.others(m.name)[i - 1]);
        }
    }

    // Le réglage diffère-t-il de ce qui est appliqué ? (écrans seulement)
    function modified(id: string): bool {
        const m = root.monitorOf(id);
        const d = m ? Settings.draft[m.name] : null;
        if (!d) return false;
        if (id.startsWith("mode:")) return d.mode !== m.mode;
        if (id.startsWith("scale:")) return d.scale !== m.scale;
        if (id.startsWith("rot:")) return d.transform !== m.transform;
        if (id.startsWith("pos:")) return d.position !== m.position;
        if (id.startsWith("mirror:")) return d.mirror !== m.mirror;
        return false;
    }

    function actionLabel(id: string): string {
        if (id === "apply")
            return Settings.confirming ? "Conserver ces réglages" : "Appliquer les réglages d'écran";
        if (id === "revert")
            return Settings.confirming ? "Revenir aux anciens réglages" : "Annuler les modifications";
        return "";
    }

    function actionHint(id: string): string {
        if (id === "apply")
            return Settings.confirming ? "Retour automatique dans " + Settings.remaining + " s"
                 : Settings.dirty      ? "Retour automatique sans confirmation sous "
                                         + Settings.confirmSeconds + " s"
                                       : "Aucune modification";
        return "";
    }

    function actionEnabled(id: string): bool {
        return Settings.confirming || Settings.dirty;
    }

    // --- Commandes (clavier et souris) ------------------------------------------------
    function adjust(d: int): void {
        const row = rows[currentIndex];
        if (!row) return;
        if (row.kind === "slider") {
            Services.setMicVolume((Services.micAudio?.volume ?? 0) + d * 0.05);
        } else if (row.kind === "choice") {
            root.step(row.id, d);
        }
    }

    function step(id: string, d: int): void {
        const n = root.options(id).length;
        if (n === 0) return;
        const i = root.index(id);
        root.pick(id, ((i < 0 ? 0 : i + d) % n + n) % n);
    }

    function activate(): void {
        const row = rows[currentIndex];
        if (!row) return;
        if (row.kind === "choice") root.step(row.id, 1);
        else if (row.kind === "slider") Services.setMicMuted(!(Services.micAudio?.muted ?? false));
        else if (row.id === "apply") Settings.confirming ? Settings.keepMonitors() : Settings.applyMonitors();
        else if (row.id === "revert") Settings.confirming ? Settings.revertMonitors() : Settings.resetDraft();
    }

    // --- Rendu ------------------------------------------------------------------------
    // L'en-tête de section est dessiné par la première ligne de chaque section,
    // pas par `section.delegate` : avec un tableau JS pour modèle, celui-ci
    // affichait le titre d'une autre section (mesuré : « Énergie » au-dessus
    // de l'écran).
    readonly property int headerHeight: 30

    function startsSection(i: int): bool {
        return i === 0 || rows[i - 1]?.section !== rows[i]?.section;
    }

    delegate: Item {
        id: row

        required property var modelData
        required property int index

        readonly property string rid: modelData.id
        readonly property bool selected: ListView.isCurrentItem
        readonly property var opts: modelData.kind === "choice" ? root.options(rid) : []
        readonly property int cur: modelData.kind === "choice" ? root.index(rid) : -1
        readonly property bool enabled_: modelData.kind !== "action" || root.actionEnabled(rid)

        readonly property bool header: root.startsSection(index)

        width: ListView.view.width
        height: root.rowHeight + (header ? root.headerHeight : 0)

        StyledText {
            visible: row.header
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            y: root.headerHeight - height - 6
            elide: Text.ElideRight
            text: row.modelData.section
            font.pixelSize: Theme.fontSize - 2
            font.bold: true
            color: Theme.accent
        }

        // La ligne elle-même, sous l'en-tête éventuel.
        Item {
            id: body

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.rowHeight

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: row.selected ? Theme.fgHover : "transparent"
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: row.modelData.kind === "slider" ? Qt.ArrowCursor : Qt.PointingHandCursor

                // Comme la liste : la sélection suit le MOUVEMENT de la souris.
                onPositionChanged: if (root.currentIndex !== row.index) root.currentIndex = row.index
                onClicked: {
                    root.currentIndex = row.index;
                    if (row.modelData.kind === "action") root.activate();
                }
                onWheel: event => {
                    if (row.modelData.kind === "choice") root.step(row.rid, event.angleDelta.y > 0 ? -1 : 1);
                }
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: valueBox.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.modelData.kind === "action" ? root.actionLabel(row.rid) : row.modelData.label
                    color: !row.enabled_ ? Theme.fgDim
                         : row.modelData.kind === "action" && row.selected ? Theme.accent
                         : Theme.fg
                }
                StyledText {
                    width: parent.width
                    visible: text !== ""
                    elide: Text.ElideRight
                    text: row.modelData.kind === "action" ? root.actionHint(row.rid)
                        : root.modified(row.rid) ? "Modifié, pas encore appliqué"
                        : ""
                    font.pixelSize: Theme.fontSize - 2
                    color: Settings.confirming && row.rid === "apply" ? Theme.alert : Theme.fgSecondary
                }
            }

            // Valeur : ‹ option › pour un choix, slider pour le micro.
            Item {
                id: valueBox

                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: row.modelData.kind === "action" ? 0 : 300
                height: parent.height

                Row {
                    anchors.fill: parent
                    visible: row.modelData.kind === "choice"
                    spacing: 4

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0141}"   // md-chevron-left
                        color: row.selected ? Theme.accent : Theme.fgDim
                        TapHandler { onTapped: { root.currentIndex = row.index; root.step(row.rid, -1); } }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 2 * 22
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: row.opts.length === 0 ? "Indisponible"
                            : row.cur >= 0 ? row.opts[row.cur] : "—"
                        color: row.opts.length === 0 ? Theme.fgDim
                             : root.modified(row.rid) ? Theme.accent
                             : Theme.fg
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0142}"   // md-chevron-right
                        color: row.selected ? Theme.accent : Theme.fgDim
                        TapHandler { onTapped: { root.currentIndex = row.index; root.step(row.rid, 1); } }
                    }
                }

                Slider {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 26
                    visible: row.modelData.kind === "slider"

                    active: Services.micAudio !== null
                    value: Services.micAudio?.volume ?? 0
                    icon: Services.micAudio?.muted ? "\u{F036D}" : "\u{F036C}"   // md-microphone-off / md-microphone
                    iconClickable: true
                    onMoved: v => Services.setMicVolume(v)
                    onIconClicked: Services.setMicMuted(!(Services.micAudio?.muted ?? false))
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.count === 0
        text: "Aucun réglage"
        color: Theme.fgDim
    }
}
