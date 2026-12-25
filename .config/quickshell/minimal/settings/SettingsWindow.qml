import Quickshell
import Quickshell.Io
import QtQuick
import qs

// La fenêtre « Paramètres » : barre latérale avec recherche, une page par
// domaine. Une vraie fenêtre (FloatingWindow), que Hyprland déplace,
// redimensionne et ferme (Super+Q) ; flottante et centrée par la règle
// « quickshell-settings » de modules/workspaces.lua, qui la reconnaît à son
// titre.
//
// Une seule page existe à la fois : changer de page détruit l'ancienne, et
// rend donc ses baux (scan Wi-Fi, micro).
FloatingWindow {
    id: root

    title: "Paramètres"
    color: Theme.bg
    implicitWidth: 1000
    implicitHeight: 660
    minimumSize: Qt.size(560, 420)

    onClosed: SettingsUi.open = false

    Component.onCompleted: {
        HyprSettings.refresh();
        Settings.refreshMonitors();
    }

    Connections {
        target: SettingsUi
        function onFocusRequested(): void { focusProc.running = true; }
    }
    Process {
        id: focusProc
        command: ["hyprctl", "dispatch", 'hl.dsp.focus({ window = "title:^Paramètres$" })']
    }

    // `keys` : ce que la recherche trouve dans la page.
    readonly property var pages: [
        { id: "network", label: "Réseau", glyph: "\u{F05A9}", view: networkPage,
          keys: ["Wi-Fi", "Réseaux disponibles", "Mot de passe Wi-Fi", "Adresse IP", "Correctif DNS pour Google", "VPN et Ethernet"] },
        { id: "bluetooth", label: "Bluetooth", glyph: "\u{F00AF}", view: bluetoothPage,
          keys: ["Appareils connus", "Associer un appareil"] },
        { id: "displays", label: "Écrans", glyph: "\u{F0379}", view: displaysPage,
          keys: ["Luminosité", "Lumière nocturne", "Définition", "Échelle", "Rotation", "Position", "Recopie d'écran"] },
        { id: "sound", label: "Son", glyph: "\u{F057E}", view: soundPage,
          keys: ["Volume", "Sortie audio", "Entrée audio", "Micro", "Volume des applications"] },
        { id: "notifications", label: "Notifications", glyph: "\u{F009A}", view: notificationsPage,
          keys: ["Ne pas déranger", "Effacer l'historique"] },
        { id: "power", label: "Énergie", glyph: "\u{F0079}", view: powerPage,
          keys: ["Batterie", "Profil de performance", "Veille", "Verrouillage automatique", "Extinction de l'écran", "Anti-veille"] },
        { id: "wallpaper", label: "Fond d'écran", glyph: "\u{F0E09}", view: wallpaperPage,
          keys: ["Couleurs du thème", "Image"] },
        { id: "windows", label: "Fenêtres et effets", glyph: "\u{F05B2}", view: windowsPage,
          keys: ["Espacement", "Marges", "Bordures", "Coins arrondis", "Flou", "Ombres", "Transparence", "Animations"] },
        { id: "keyboard", label: "Clavier", glyph: "\u{F030C}", view: keyboardPage,
          keys: ["Disposition du clavier", "Répétition des touches", "Verrouillage numérique"] },
        { id: "mouse", label: "Souris et pavé", glyph: "\u{F037D}", view: mousePage,
          keys: ["Vitesse du pointeur", "Accélération", "Défilement naturel", "Toucher pour cliquer", "Gaucher", "Focus"] },
        { id: "shortcuts", label: "Raccourcis", glyph: "\u{F0633}", view: shortcutsPage,
          keys: ["Raccourcis clavier"] },
        { id: "apps", label: "Applications", glyph: "\u{F003B}", view: appsPage,
          keys: ["Applications par défaut", "Navigateur web", "Gestionnaire de fichiers", "Lecteur PDF", "Lecteur vidéo"] },
        { id: "datetime", label: "Date et heure", glyph: "\u{F0954}", view: datetimePage,
          keys: ["Fuseau horaire", "Heure automatique"] },
        { id: "about", label: "À propos", glyph: "\u{F02FD}", view: aboutPage,
          keys: ["Système", "Processeur", "Mémoire", "Stockage", "Mises à jour", "Version"] }
    ]
    readonly property var page: pages.find(p => p.id === SettingsUi.page) ?? pages[0]

    function norm(s: string): string {
        return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/-/g, "").toLowerCase();
    }

    // Pages retenues par la recherche, avec le réglage qui correspond.
    readonly property var shown: {
        const q = norm(search.text.trim());
        if (q === "") return pages.map(p => ({ page: p, hit: "" }));
        return pages.map(p => ({ page: p, own: norm(p.label).includes(q),
                                 hit: p.keys.find(k => norm(k).includes(q)) ?? "" }))
                    .filter(r => r.own || r.hit !== "");
    }

    Component { id: networkPage; NetworkPage {} }
    Component { id: bluetoothPage; BluetoothPage {} }
    Component { id: displaysPage; DisplaysPage {} }
    Component { id: soundPage; SoundPage {} }
    Component { id: notificationsPage; NotificationsPage {} }
    Component { id: powerPage; PowerPage {} }
    Component { id: wallpaperPage; WallpaperPage {} }
    Component { id: windowsPage; WindowsPage {} }
    Component { id: keyboardPage; KeyboardPage {} }
    Component { id: mousePage; MousePage {} }
    Component { id: shortcutsPage; ShortcutsPage {} }
    Component { id: appsPage; AppsPage {} }
    Component { id: datetimePage; DateTimePage {} }
    Component { id: aboutPage; AboutPage {} }

    Item {
        anchors.fill: parent

        Shortcut { sequences: ["Ctrl+F"]; onActivated: search.forceActiveFocus() }
        Shortcut { sequences: ["Ctrl+W", "Ctrl+Q"]; onActivated: SettingsUi.open = false }

        // --- Barre latérale ---------------------------------------------------------
        Rectangle {
            id: sidebar

            width: root.width < 760 ? 190 : 250
            height: parent.height
            color: Theme.fgSurface

            Rectangle {
                id: searchBox
                x: 12
                y: 14
                width: parent.width - 24
                height: 36
                radius: 10
                color: Theme.fgSurface
                border.width: 1
                border.color: search.activeFocus ? Theme.accent : Theme.fgLine

                StyledText {
                    id: lens
                    x: 11
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0349}"   // md-magnify
                    color: Theme.fgSecondary
                }
                TextInput {
                    id: search
                    anchors.left: lens.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    focus: true
                    activeFocusOnTab: true
                    selectByMouse: true
                    selectionColor: Theme.accent
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize

                    function step(d: int): void {
                        const n = root.shown.length;
                        if (n === 0) return;
                        const i = root.shown.findIndex(r => r.page.id === root.page.id);
                        SettingsUi.page = root.shown[i < 0 ? 0 : (i + d + n) % n].page.id;
                    }
                    Keys.onEscapePressed: text = ""
                    Keys.onUpPressed: step(-1)
                    Keys.onDownPressed: step(1)
                    onAccepted: if (root.shown.length > 0) SettingsUi.page = root.shown[0].page.id

                    StyledText {
                        visible: search.text === ""
                        text: "Rechercher"
                        color: Theme.fgDim
                    }
                }
            }

            ListView {
                id: nav

                anchors.top: searchBox.bottom
                anchors.topMargin: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                x: 8
                width: parent.width - 16
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.shown

                delegate: Rectangle {
                    id: entry

                    required property var modelData
                    readonly property bool selected: modelData.page.id === root.page.id

                    width: ListView.view.width
                    height: modelData.hit !== "" ? 48 : 38
                    radius: 9
                    color: selected ? Theme.accent : navHover.hovered ? Theme.fgHover : "transparent"

                    StyledText {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.page.glyph
                        font.pixelSize: Theme.fontSize + 4
                        color: entry.selected ? Theme.accentFg : Theme.fg
                    }
                    Column {
                        x: 42
                        width: parent.width - 50
                        anchors.verticalCenter: parent.verticalCenter
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.page.label
                            color: entry.selected ? Theme.accentFg : Theme.fg
                        }
                        StyledText {
                            visible: text !== ""
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.hit
                            font.pixelSize: Theme.fontSize - 2
                            color: entry.selected ? Theme.accentFg : Theme.fgSecondary
                        }
                    }
                    HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: SettingsUi.page = entry.modelData.page.id }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 20
                    visible: nav.count === 0
                    text: "Aucun résultat"
                    color: Theme.fgDim
                }
            }
        }

        // --- Page -------------------------------------------------------------------
        Item {
            anchors.left: sidebar.right
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            Item {
                id: header
                width: parent.width
                height: 60

                // Se déplace par son en-tête, comme une barre de titre.
                DragHandler {
                    target: null
                    onActiveChanged: if (active) root.startSystemMove()
                }

                StyledText {
                    x: Math.max(24, (parent.width - 680) / 2)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.page.label
                    font.pixelSize: Theme.fontSize + 8
                    font.bold: true
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 15
                    color: closeHover.hovered ? Theme.fgLine : Theme.fgHover
                    StyledText { anchors.centerIn: parent; text: "\u{F0156}" }   // md-close
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: SettingsUi.open = false }
                }
            }

            Loader {
                anchors.top: header.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                sourceComponent: root.page.view
            }
        }
    }
}
