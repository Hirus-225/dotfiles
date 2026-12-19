import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick

// La bulle du lanceur. État, données et actions : Launcher.qml. Fenêtre,
// fermeture, silhouette, ombre et animations : Popup.qml.
//
// Tout se pilote au clavier depuis le champ de recherche, qui a le focus dès
// l'ouverture :
//   ↑ ↓ / Pg↑ Pg↓  sélection          Entrée     ouvrir / copier / exécuter
//   ← →            (fonds d'écran, alimentation) tuile voisine
//   ← →            (paramètres) régler la ligne sélectionnée
//   Tab / Maj+Tab  onglet suivant     Ctrl+1..5  onglet direct
//   Maj+Suppr      effacer l'entrée du presse-papiers sélectionnée
//   Échap          fermer
Popup {
    id: root

    WlrLayershell.namespace: "quickshell-launcher"

    // Exclusive et non OnDemand comme les autres bulles : on tape dès
    // l'ouverture, sans cliquer d'abord dans le champ.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property int pad: 14
    readonly property int rowHeight: 44
    readonly property int maxRows: 8

    bubbleWidth: 720
    bubbleHeight: content.implicitHeight + 2 * root.pad

    // L'onglet des fonds d'écran est une GRILLE de miniatures, l'alimentation
    // une rangée de tuiles (PowerTiles), les paramètres leur propre liste
    // (SettingsView), les deux autres une liste.
    // Tout ce qui déplace ou lit la sélection passe par `view`, qui désigne
    // celle qui est affichée.
    readonly property bool gridMode: Launcher.tab === "wallpapers"
    readonly property bool settingsMode: Launcher.tab === "settings"
    readonly property bool powerMode: Launcher.tab === "power"
    readonly property bool listMode: !root.gridMode && !root.settingsMode && !root.powerMode
    readonly property var view: root.gridMode ? grid : root.powerMode ? power : root.settingsMode ? root.settings : list

    // La vue des paramètres n'existe que sur son onglet (Loader plus bas) :
    // l'ouverture la plus fréquente, Super+Espace, ne la construit pas.
    readonly property var settings: settingsLoader.item
    readonly property int columns: 3

    // --- État local ---------------------------------------------------------------
    property string query: ""

    // Action d'alimentation armée, en attente d'une seconde validation. Toute
    // autre action (déplacement, frappe, changement d'onglet) la désarme.
    property string confirming: ""

    function resetForTab(): void {
        search.text = "";
        root.query = "";
        root.confirming = "";
        list.currentIndex = 0;
        grid.currentIndex = 0;
        power.currentIndex = 0;
        if (Launcher.tab === "clipboard") Launcher.refreshClipboard();
        if (Launcher.tab === "settings") Settings.refreshMonitors();
        if (Launcher.tab === "wallpapers") Launcher.refreshWallpapers();
    }

    // La grille s'ouvre sur le fond ACTUEL, pas sur la première image.
    function selectCurrentWallpaper(): void {
        if (!root.gridMode || root.query !== "") return;
        const i = root.items.findIndex(it => it.path === Launcher.currentWallpaper);
        if (i >= 0) grid.currentIndex = i;
    }

    Component.onCompleted: {
        root.resetForTab();
        // Après la construction complète : le Popup pose aussi un focus (sa
        // zone de rejet, pour Échap) et c'est le champ qui doit gagner.
        Qt.callLater(() => search.forceActiveFocus());
    }

    Connections {
        target: Launcher
        function onCloseRequested(): void { root.close(); }
        function onTabChanged(): void { root.resetForTab(); }
        function onWallpapersChanged(): void { Qt.callLater(root.selectCurrentWallpaper); }
    }

    // --- Recherche ----------------------------------------------------------------
    // Insensible à la casse ET aux accents : « telechargement » trouve
    // « Téléchargements ».
    function norm(s): string {
        return (s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }

    // Les lettres de q apparaissent dans s dans l'ordre : « ffx » → « firefox ».
    function subsequence(q: string, s: string): bool {
        let i = 0;
        for (let j = 0; j < s.length && i < q.length; j++)
            if (s[j] === q[i]) i++;
        return i === q.length;
    }

    // Plus haut = plus pertinent, -1 = écarté. Le nom prime sur tout le reste,
    // le début d'un mot sur le milieu, et la sous-séquence vient en dernier.
    function appScore(e, q: string): int {
        const name = root.norm(e.name);
        if (name.startsWith(q)) return 100;
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 80;
        if (name.includes(q)) return 60;
        if (root.norm(e.genericName).includes(q)) return 40;
        if ((e.keywords || []).some(k => root.norm(k).includes(q))) return 30;
        if (root.norm(e.comment).includes(q)) return 10;
        if (q.length >= 2 && root.subsequence(q, name)) return 5;
        return -1;
    }

    function iconFor(icon: string): string { return AppIcons.forIcon(icon); }

    // Une seule forme de ligne pour tous les onglets : le délégué n'a pas à
    // savoir d'où vient ce qu'il affiche.
    readonly property var items: {
        const q = root.norm(root.query.trim());

        if (Launcher.tab === "apps") {
            // « :mot » — emoji, rien d'autre.
            if (root.query.trim().startsWith(":")) {
                const eq = root.norm(root.query.trim().slice(1));
                return Launcher.emoji
                    .filter(e => !eq || root.norm(e.name + " " + e.keys).includes(eq))
                    .slice(0, 80)
                    .map(e => ({
                        kind: "emoji",
                        title: e.name,
                        subtitle: "",
                        icon: "",
                        glyph: e.char,
                        text: e.char
                    }));
            }

            const head = [];

            // Un calcul : son résultat d'abord, Entrée le copie.
            const result = Launcher.calc(root.query);
            if (result !== null) head.push({
                kind: "calc",
                title: "= " + result.replace(".", ","),
                subtitle: "Entrée : copier le résultat",
                icon: "",
                glyph: "\u{F00EC}",   // md-calculator
                text: result
            });

            // Les captures d'écran, dès que la recherche les nomme.
            if (q.length >= 3) for (const t of Launcher.tools) {
                if (!root.norm(t.label + " " + t.keys).includes(q)) continue;
                head.push({
                    kind: "tool",
                    title: t.label,
                    subtitle: t.subtitle,
                    icon: "",
                    glyph: t.glyph,
                    tool: t
                });
            }

            const usage = Launcher.usage;
            const scored = [];
            for (const e of Launcher.apps) {
                const s = q ? root.appScore(e, q) : 0;
                if (s >= 0) scored.push({ e: e, s: s, n: usage[e.id] || 0 });
            }
            // Pertinence, puis fréquence d'usage, puis ordre alphabétique.
            scored.sort((a, b) => b.s - a.s || b.n - a.n || a.e.name.localeCompare(b.e.name));
            return head.concat(scored.slice(0, 60).map(x => ({
                kind: "app",
                title: x.e.name,
                subtitle: x.e.genericName || x.e.comment || "",
                icon: root.iconFor(x.e.icon),
                glyph: x.e.name.charAt(0).toUpperCase(),
                entry: x.e
            })));
        }

        if (Launcher.tab === "clipboard") {
            const out = [];
            for (const c of Launcher.clipboard) {
                if (q && !root.norm(c.preview).includes(q)) continue;
                const image = c.preview.startsWith("[[ binary data");
                out.push({
                    kind: "clip",
                    title: c.preview,
                    subtitle: "",
                    icon: "",
                    glyph: image ? "\u{F02E9}" : "\u{F09A8}",   // md-image / md-text
                    line: c.line
                });
                // Une liste de 750 entrées ne se parcourt pas : on cherche.
                if (out.length >= 200) break;
            }
            return out;
        }

        if (Launcher.tab === "wallpapers") {
            return Launcher.wallpapers
                .filter(w => !q || root.norm(w.name).includes(q))
                .map(w => ({
                    kind: "wall",
                    title: w.name,
                    subtitle: "",
                    icon: "",
                    glyph: "",
                    path: w.path
                }));
        }

        if (Launcher.tab === "settings") return [];   // SettingsView a ses propres lignes

        return Launcher.powerActions
            .filter(a => !q || root.norm(a.label).includes(q))
            .map(a => ({
                kind: "power",
                title: a.label,
                subtitle: "",
                icon: "",
                glyph: a.glyph,
                action: a
            }));
    }

    // --- Actions ------------------------------------------------------------------
    function activate(i: int): void {
        const it = root.items[i];
        if (!it) return;

        if (it.kind === "app") {
            Launcher.launchApp(it.entry);
            root.close();
        } else if (it.kind === "clip") {
            Launcher.copyClip(it.line);
            root.close();
        } else if (it.kind === "calc" || it.kind === "emoji") {
            Launcher.copyText(it.text);
            root.close();
        } else if (it.kind === "tool") {
            root.close();
            Launcher.runTool(it.tool);
        } else if (it.kind === "wall") {
            Launcher.setWallpaper(it.path);
            root.close();
        } else {
            const a = it.action;
            if (a.confirm && root.confirming !== a.id) {
                root.confirming = a.id;
                return;
            }
            root.close();
            Launcher.runPower(a);
        }
    }

    function move(d: int): void {
        const v = root.view;
        if (!v) return;
        if (v.count === 0) return;
        v.currentIndex = Math.max(0, Math.min(v.count - 1, v.currentIndex + d));
        root.confirming = "";
    }

    function cycleTab(d: int): void {
        const n = Launcher.tabs.length;
        Launcher.tab = Launcher.tabs[(Launcher.tabs.indexOf(Launcher.tab) + d + n) % n];
    }

    function deleteSelected(): void {
        const it = root.items[root.view.currentIndex];
        if (it && it.kind === "clip") Launcher.deleteClip(it.line);
    }

    // --- Contenu ------------------------------------------------------------------
    Column {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.pad

        spacing: 10

        // Onglets ------------------------------------------------------------------
        Row {
            id: tabRow

            width: parent.width
            spacing: 6

            Repeater {
                model: [
                    { id: "apps",      label: "Applications",   glyph: "\u{F003B}" },   // md-apps
                    { id: "clipboard", label: "Presse-papiers", glyph: "\u{F0147}" },   // md-clipboard
                    { id: "power",     label: "Alimentation",   glyph: "\u{F0425}" },   // md-power
                    { id: "wallpapers", label: "Fonds d'écran", glyph: "\u{F0E09}" },   // md-wallpaper
                    { id: "settings",  label: "Paramètres",     glyph: "\u{F0493}" }    // md-cog
                ]

                Rectangle {
                    id: tabButton

                    required property var modelData
                    readonly property bool current: Launcher.tab === modelData.id

                    width: (tabRow.width - 4 * tabRow.spacing) / 5
                    height: 32
                    radius: height / 2

                    color: tabButton.current ? Theme.accent
                         : tabHover.hovered  ? Theme.fgHover
                                             : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tabButton.modelData.glyph
                            color: tabButton.current ? Theme.accentFg : Theme.fgSecondary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tabButton.modelData.label
                            color: tabButton.current ? Theme.accentFg : Theme.fgSecondary
                        }
                    }

                    HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            Launcher.tab = tabButton.modelData.id;
                            search.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Champ de recherche -------------------------------------------------------
        Rectangle {
            width: parent.width
            height: 40
            radius: 10

            color: Theme.fgSurface
            border.width: 1
            border.color: search.activeFocus ? Theme.accent : Theme.fgLine
            Behavior on border.color { ColorAnimation { duration: 120 } }

            StyledText {
                id: magnifier

                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                text: "\u{F0349}"   // md-magnify
                font.pixelSize: Theme.fontSize + 2
                color: Theme.fgSecondary
            }

            TextInput {
                id: search

                anchors.left: magnifier.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 1
                renderType: Text.NativeRendering
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentFg
                clip: true
                focus: true

                onTextChanged: {
                    root.query = text;
                    root.confirming = "";
                    if (root.view) root.view.currentIndex = 0;
                }

                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier;
                    const shift = event.modifiers & Qt.ShiftModifier;

                    // En grille, ↑↓ sautent une rangée et ←→ une tuile. Dans
                    // les listes, ←→ restent au champ (déplacer le curseur).
                    const step = root.gridMode ? root.columns : 1;

                    if (event.key === Qt.Key_Down)             root.move(step);
                    else if (event.key === Qt.Key_Up)          root.move(-step);
                    else if ((root.gridMode || root.powerMode) && event.key === Qt.Key_Right) root.move(1);
                    else if ((root.gridMode || root.powerMode) && event.key === Qt.Key_Left)  root.move(-1);
                    else if (root.settingsMode && event.key === Qt.Key_Right) root.settings?.adjust(1);
                    else if (root.settingsMode && event.key === Qt.Key_Left)  root.settings?.adjust(-1);
                    else if (event.key === Qt.Key_PageDown)    root.move(root.maxRows * step);
                    else if (event.key === Qt.Key_PageUp)      root.move(-root.maxRows * step);
                    else if (root.settingsMode && (event.key === Qt.Key_Return
                          || event.key === Qt.Key_Enter))      root.settings?.activate();
                    else if (event.key === Qt.Key_Return
                          || event.key === Qt.Key_Enter)       root.activate(root.view.currentIndex);
                    else if (event.key === Qt.Key_Tab)         root.cycleTab(1);
                    else if (event.key === Qt.Key_Backtab)     root.cycleTab(-1);
                    else if (event.key === Qt.Key_Escape)      root.close();
                    else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_5)
                        Launcher.tab = Launcher.tabs[event.key - Qt.Key_1];
                    else if (shift && event.key === Qt.Key_Delete
                             && Launcher.tab === "clipboard")  root.deleteSelected();
                    else return;   // le reste est de la saisie
                    event.accepted = true;
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: search.text === ""

                    text: Launcher.tab === "apps"      ? "Application, calcul, « capture », ou :emoji…"
                        : Launcher.tab === "clipboard" ? "Rechercher dans l'historique…"
                        : Launcher.tab === "wallpapers" ? "Rechercher un fond d'écran…"
                        : Launcher.tab === "settings"   ? "Rechercher un réglage…"
                                                       : "Filtrer…"
                    color: Theme.fgDim
                    font.pixelSize: Theme.fontSize + 1
                }
            }
        }

        // Liste --------------------------------------------------------------------
        // ListView et pas MenuList : jusqu'à 200 lignes (presse-papiers), dont on
        // ne construit que les visibles, et une sélection qui fait défiler la
        // liste d'elle-même.
        ListView {
            id: list

            width: parent.width
            height: root.rowHeight * Math.max(1, Math.min(count, root.maxRows))
            visible: root.listMode

            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false   // le champ de recherche s'en charge

            model: root.listMode ? root.items : []

            highlightMoveDuration: 120
            highlight: Rectangle {
                radius: 8
                color: Theme.fgHover
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index

                readonly property bool selected: ListView.isCurrentItem

                width: ListView.view.width
                height: root.rowHeight

                Item {
                    id: iconBox

                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28

                    // Taille fixée DÈS la création (implicitSize) et pas par
                    // anchors.fill : au premier instant la largeur vaut 0, et
                    // un SVG sans taille demandée est rendu à sa taille
                    // native — Qt refuse alors des tampons géants (mesuré :
                    // « requested buffer size is too big »).
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 28
                        visible: row.modelData.icon !== ""
                        source: row.modelData.icon
                        asynchronous: true
                    }

                    // Glyphe d'onglet, ou initiale d'une application sans icône.
                    StyledText {
                        anchors.centerIn: parent
                        visible: row.modelData.icon === ""
                        text: row.modelData.glyph
                        font.pixelSize: row.modelData.kind === "emoji" ? 22 : Theme.fontSize + 4
                        color: row.selected ? Theme.accent : Theme.fgSecondary
                    }
                }

                Column {
                    anchors.left: iconBox.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.modelData.title
                    }

                    StyledText {
                        width: parent.width
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: row.modelData.subtitle
                        font.pixelSize: Theme.fontSize - 2
                        color: Theme.fgSecondary
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    // Sur MOUVEMENT seulement, pas à l'entrée : quand le clavier
                    // fait défiler la liste sous un curseur immobile, une ligne
                    // « entre » sous lui sans que la souris ait bougé, et lui
                    // volerait la sélection.
                    onPositionChanged: {
                        if (list.currentIndex !== row.index) list.currentIndex = row.index;
                    }
                    onClicked: root.activate(row.index)
                }
            }

            // État vide : une réponse, pas une liste muette.
            StyledText {
                anchors.centerIn: parent
                visible: list.count === 0

                text: Launcher.tab === "clipboard" && Launcher.clipboardLoading ? "Chargement…"
                    : Launcher.tab === "clipboard" && root.query === ""          ? "Historique vide"
                                                                                : "Aucun résultat"
                color: Theme.fgDim
            }
        }

        // Grille des fonds d'écran ----------------------------------------------------
        // Trois colonnes de miniatures au format de l'écran (16:10), trois
        // rangées visibles au plus. Le fond actuel porte une coche.
        GridView {
            id: grid

            readonly property real thumbHeight: (cellWidth - 12) * 10 / 16

            width: parent.width
            height: cellHeight * Math.max(1, Math.min(Math.ceil(count / root.columns), 3))
            visible: root.gridMode

            cellWidth: width / root.columns
            cellHeight: thumbHeight + 32

            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            highlightMoveDuration: 120

            model: root.gridMode ? root.items : []

            delegate: Item {
                id: cell

                required property var modelData
                required property int index

                readonly property bool selected: GridView.isCurrentItem
                readonly property bool current: modelData.path === Launcher.currentWallpaper

                width: grid.cellWidth
                height: grid.cellHeight

                ClippingRectangle {
                    id: thumb

                    anchors.top: parent.top
                    anchors.topMargin: 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 12
                    height: grid.thumbHeight
                    radius: 10
                    color: Theme.fgSurface

                    // sourceSize : décodée à la taille de la miniature, pas à
                    // celle de l'image (jusqu'à 3840×2160 ici). Le double pour
                    // rester nette. Asynchrone : la grille s'affiche avant les
                    // images, qui arrivent une à une.
                    Image {
                        anchors.fill: parent
                        // Au changement d'onglet, la grille reçoit un instant les
                        // lignes de l'onglet quitté, sans chemin.
                        source: cell.modelData.path ? "file://" + cell.modelData.path : ""
                        sourceSize.width: thumb.width * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                    }
                }

                // Cadre de sélection, par-dessus l'image (un ClippingRectangle
                // ne dessine pas de bordure au-dessus de son contenu).
                Rectangle {
                    anchors.fill: thumb
                    radius: thumb.radius
                    color: "transparent"
                    border.width: cell.selected ? 3 : (cell.current ? 2 : 0)
                    border.color: cell.selected ? Theme.accent : Theme.fgSecondary
                    Behavior on border.width { NumberAnimation { duration: 100 } }
                }

                // Coche du fond actuel.
                Rectangle {
                    visible: cell.current
                    anchors.right: thumb.right
                    anchors.top: thumb.top
                    anchors.margins: 6
                    width: 20
                    height: 20
                    radius: 10
                    color: Theme.accent

                    StyledText {
                        anchors.centerIn: parent
                        text: "\u{F012C}"   // md-check
                        color: Theme.accentFg
                        font.pixelSize: Theme.fontSize - 1
                    }
                }

                StyledText {
                    anchors.top: thumb.bottom
                    anchors.topMargin: 5
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: thumb.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: cell.modelData.title
                    font.pixelSize: Theme.fontSize - 2
                    color: cell.selected ? Theme.fg : Theme.fgSecondary
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: if (grid.currentIndex !== cell.index) grid.currentIndex = cell.index
                    onClicked: root.activate(cell.index)
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: grid.count === 0
                text: root.query === "" ? "Aucune image dans " + Launcher.wallpaperDir : "Aucun résultat"
                color: Theme.fgDim
            }
        }

        // Alimentation ----------------------------------------------------------------
        PowerTiles {
            id: power

            width: parent.width
            visible: root.powerMode
            model: root.powerMode ? root.items : []
            confirming: root.confirming

            onPicked: i => { power.currentIndex = i; root.confirming = ""; }
            onActivated: i => {
                // Un clic sans mouvement préalable vise une autre tuile que la
                // sélection : elles doivent désigner la même action.
                power.currentIndex = i;
                root.activate(i);
            }
        }

        // Paramètres ------------------------------------------------------------------
        Loader {
            id: settingsLoader

            width: parent.width
            active: root.settingsMode
            visible: active

            sourceComponent: SettingsView {
                rowHeight: root.rowHeight
                query: root.query
            }
        }

        // Aide -----------------------------------------------------------------------
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight

            text: root.confirming !== "" ? "Entrée ou clic encore une fois pour confirmer · ←→ annuler"
                : root.settingsMode ? "↑↓ naviguer · ←→ régler · Entrée valider · Tab onglet · Échap fermer"
                : (root.gridMode ? "←↑↓→" : root.powerMode ? "←→" : "↑↓") + " naviguer · Entrée "
                + (Launcher.tab === "apps"       ? "ouvrir"
                 : Launcher.tab === "clipboard"  ? "copier"
                 : Launcher.tab === "wallpapers" ? "appliquer"
                                                 : "exécuter")
                + (Launcher.tab === "clipboard" ? " · Maj+Suppr effacer" : "")
                + " · Tab onglet · Échap fermer"
            font.pixelSize: Theme.fontSize - 3
            color: root.confirming !== "" ? Theme.alert : Theme.fgDim
        }
    }
}
