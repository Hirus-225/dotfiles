import Quickshell
import QtQuick

// Contenu d'une surface de verrouillage (un écran), partagé avec l'écran de
// connexion (dépôt dotfiles, greeter/quickshell, par lien symbolique).
//
// Un volet opaque à gauche — heure, semaine, cartes, champ — et le fond d'écran
// NET à droite. Le texte n'est jamais posé sur l'image : le contraste est celui
// de la palette, quel que soit le fond (NOTES §6), et il n'y a ni voile ni flou
// à composer (Intel HD 6000).
//
// Tout l'état vit dans `ctx` (shell.qml) pour que plusieurs écrans montrent la
// même saisie. Les cartes (`cards`, `pill`) sont chargées à part, après le
// champ : si l'une d'elles est cassée, son Loader reste vide et on peut
// toujours taper son mot de passe.
Item {
    id: view

    required property var ctx
    // Prises sur l'écran et pas sur width/height de l'item : ceux-ci valent
    // encore 0 à la création, et un sourceSize nul décode le JPEG 4K entier
    // (NOTES §7).
    required property real screenWidth
    required property real screenHeight

    property string displayName: "Z O G O U E"
    property url cards: ""   // sous la semaine ; reçoit `ctx`
    property url pill: ""    // en haut à droite, sur l'image ; reçoit `ctx`

    // Bornées par l'écran : un compositeur imbriqué donne une surface logique
    // minuscule (NOTES §7). Trop étroit : le volet prend tout ; trop bas : la
    // semaine puis les cartes s'effacent, jamais le champ.
    readonly property int panelWidth: screenWidth < 560 ? screenWidth
        : Math.round(Math.max(300, Math.min(440, screenWidth * 0.28)))
    readonly property int margin: Math.round(Math.max(20, Math.min(44, panelWidth * 0.1)))
    readonly property int inner: panelWidth - 2 * margin
    // « HH:mm » fait 5 chasses de 0,6 em = 3 em.
    readonly property int clockSize: Math.floor(Math.min(inner / 3.02, screenHeight * 0.16))

    focus: true

    // --- Fond --------------------------------------------------------------------
    // Préparé par ~/.config/hypr/scripts/lock_wallpaper.sh, déjà à la taille de
    // l'écran. Cadré dans la partie visible : le sujet de l'image reste centré.
    // Repli : la version floutée, puis le fond brut.
    Image {
        readonly property var names: ["lock_wallpaper_sharp.jpg", "lock_wallpaper.jpg",
                                      "current_wallpaper.png"]
        property int candidate: 0
        anchors { left: panel.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        source: "file://" + Quickshell.env("HOME") + "/.cache/wal/" + names[candidate]
        // Différé : changer la source depuis son propre changement d'état est
        // une boucle de liaison.
        onStatusChanged: if (status === Image.Error && candidate < names.length - 1)
                             Qt.callLater(() => candidate++)
        sourceSize: Qt.size(view.screenWidth, view.screenHeight)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // La souris rallume l'écran (Hyprland ne le fait pas :
    // misc.mouse_move_enables_dpms vaut false). Un HoverHandler, et pas une
    // MouseArea : il voit aussi les mouvements au-dessus des boutons.
    // `point` change aussi sans que la souris bouge (mesuré : chaque animation
    // de la scène) ; sans la comparaison, l'écran ne s'éteindrait jamais.
    HoverHandler {
        property point last
        onPointChanged: {
            const p = point.scenePosition;
            if (p.x === last.x && p.y === last.y) return;
            last = p;
            view.ctx.activity();
        }
    }

    Loader {
        id: pillLoader
        anchors { top: parent.top; right: parent.right; margins: 20 }
        asynchronous: true
        visible: view.screenWidth - view.panelWidth > 200
    }

    // --- Volet -------------------------------------------------------------------
    Rectangle {
        id: panel
        width: view.panelWidth
        height: parent.height
        color: Theme.bg

        Rectangle {
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 1
            color: Theme.border
        }

        Item {
            id: content
            anchors.fill: parent
            anchors.margins: view.margin

            // Entrée : le contenu glisse en place. Sortie (`leaving`, verrou
            // seulement) : il repart par où il est venu.
            property bool shown: false
            Component.onCompleted: shown = true
            readonly property bool away: !shown || view.ctx.leaving === true
            opacity: away ? 0 : 1
            transform: Translate {
                x: content.away ? -28 : 0
                Behavior on x { NumberAnimation { duration: content.shown && content.away ? 160 : 320; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: content.shown && content.away ? 160 : 320 } }

            Column {
                id: top
                anchors { top: parent.top; left: parent.left; right: parent.right }
                spacing: 24

                // --- Heure et date ---
                SystemClock { id: clock; precision: SystemClock.Minutes }

                Column {
                    width: parent.width
                    spacing: 6
                    Row {
                        StyledText {
                            text: Qt.formatTime(clock.date, "HH")
                            font.pixelSize: view.clockSize; font.bold: true
                        }
                        StyledText {
                            text: ":"
                            color: Theme.accent
                            font.pixelSize: view.clockSize; font.bold: true
                        }
                        StyledText {
                            text: Qt.formatTime(clock.date, "mm")
                            font.pixelSize: view.clockSize; font.bold: true
                        }
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: clock.date.toLocaleString(Qt.locale("fr_FR"), "dddd d MMMM")
                        font.pixelSize: 17
                        color: Theme.fgVariant
                    }
                }

                // --- Semaine en cours ---
                Row {
                    id: week
                    visible: view.screenHeight >= 480
                    width: parent.width

                    // Une chaîne, pour ne reconstruire les jours qu'à minuit et
                    // pas à chaque minute.
                    readonly property string today: Qt.formatDate(clock.date, "yyyy-MM-dd")
                    readonly property var days: {
                        const p = week.today.split("-").map(Number);
                        const monday = p[2] - (new Date(p[0], p[1] - 1, p[2]).getDay() + 6) % 7;
                        return ["L", "M", "M", "J", "V", "S", "D"].map((name, i) => ({
                            name: name,
                            day: new Date(p[0], p[1] - 1, monday + i).getDate(),
                            current: monday + i === p[2]
                        }));
                    }

                    Repeater {
                        model: week.days
                        Column {
                            id: dayColumn
                            required property var modelData
                            width: week.width / 7
                            spacing: 6
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: dayColumn.modelData.name
                                color: dayColumn.modelData.current ? Theme.accent : Theme.fgVariant
                                font.bold: dayColumn.modelData.current
                            }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 32; height: 32; radius: 16
                                color: dayColumn.modelData.current ? Theme.accent : "transparent"
                                StyledText {
                                    anchors.centerIn: parent
                                    text: dayColumn.modelData.day
                                    color: dayColumn.modelData.current ? Theme.accentFg : Theme.fg
                                    font.bold: dayColumn.modelData.current
                                }
                            }
                        }
                    }
                }

                Loader {
                    id: cardsLoader
                    width: parent.width
                    asynchronous: true
                    visible: view.screenHeight >= 640
                    opacity: status === Loader.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }

            // --- Nom, message et champ ---------------------------------------------
            Column {
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                spacing: 12

                StyledText {
                    text: view.displayName
                    font.pixelSize: 22
                    font.bold: true
                }

                // Disposition du dernier clavier utilisé : intégré en us/mac, USB
                // en AZERTY — un mot de passe tapé dans la mauvaise est un échec
                // garanti. Verr. Maj. prend la même ligne : rien ne saute.
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: view.ctx.capsLock ? Glyphs.capsLock + "  Verr. Maj. activé"
                        : view.ctx.keymap   ? Glyphs.keyboard + "  " + view.ctx.keymap : " "
                    color: view.ctx.capsLock ? Theme.accent : Theme.fgVariant
                    font.bold: view.ctx.capsLock
                }

                Rectangle {
                    id: field
                    width: parent.width
                    height: 46
                    radius: 12
                    color: Theme.surfaceRaised
                    border.width: 2
                    border.color: fail.running || view.ctx.statusIsError ? Theme.alert
                                : view.ctx.busy || view.ctx.password.length > 0 ? Theme.accent
                                : Theme.border
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    StyledText {
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        visible: view.ctx.password.length === 0 && !view.ctx.busy
                        text: "Mot de passe"
                        color: Theme.fgVariant
                    }

                    Row {
                        id: dots
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Repeater {
                            // Autant que le champ peut en montrer, 16 au plus.
                            model: Math.max(0, Math.min(view.ctx.password.length, 16, Math.floor((field.width - 74) / 15)))
                            StyledText {
                                text: "✦"
                                font.pixelSize: 14
                                color: view.ctx.busy ? Theme.fgVariant : Theme.fg
                                NumberAnimation on scale { from: 0.3; to: 1; duration: 120; easing.type: Easing.OutBack }
                            }
                        }
                        // PAM peut prendre deux secondes sur un refus : on montre
                        // que ça travaille.
                        SequentialAnimation on opacity {
                            running: view.ctx.busy
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.35; duration: 400 }
                            NumberAnimation { to: 1; duration: 400 }
                        }
                    }

                    Rectangle {
                        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                        width: 32; height: 32; radius: 9
                        visible: view.ctx.password.length > 0 && !view.ctx.busy
                        color: submitZone.containsMouse ? Theme.fg : Theme.accent
                        StyledText {
                            anchors.centerIn: parent
                            text: "\u{F0054}"   // md-arrow_right
                            font.pixelSize: 18
                            color: Theme.accentFg
                        }
                        MouseArea {
                            id: submitZone
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.ctx.submit()
                        }
                    }

                    // Secousse à l'échec. Translation pure : rien à recomposer.
                    transform: Translate { id: shake }
                    SequentialAnimation {
                        id: fail
                        NumberAnimation { target: shake; property: "x"; to: -10; duration: 50 }
                        NumberAnimation { target: shake; property: "x"; to: 10; duration: 70 }
                        NumberAnimation { target: shake; property: "x"; to: -6; duration: 60 }
                        NumberAnimation { target: shake; property: "x"; to: 0; duration: 50 }
                    }
                    Connections {
                        target: view.ctx
                        function onFailed() { fail.restart(); }
                    }
                }

                // Deux lignes réservées : « Mot de passe incorrect — encore 2
                // essais avant blocage » ne tient pas sur une, et le champ ne
                // doit pas bouger quand un message arrive.
                StyledText {
                    width: parent.width
                    height: Theme.fontSize * 2.8
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: view.ctx.status || (view.ctx.busy ? "Vérification…" : "")
                    color: view.ctx.statusIsError ? Theme.alert : Theme.fgVariant
                }
            }
        }
    }

    Component.onCompleted: {
        if (view.cards != "") cardsLoader.setSource(view.cards, { ctx: view.ctx });
        if (view.pill != "") pillLoader.setSource(view.pill, { ctx: view.ctx });
    }

    // --- Saisie ------------------------------------------------------------------
    // Clavier lu à la main plutôt qu'un TextInput caché : rien d'éditable,
    // pas de presse-papiers, et le texte n'existe qu'à un endroit (ctx).
    Keys.onPressed: event => {
        event.accepted = true;
        const c = view.ctx;
        // Avant le test de `busy` : l'indicateur suit le clavier même pendant
        // la vérification PAM.
        c.activity();
        if (event.key === Qt.Key_CapsLock) {
            c.refreshKeyboard();
            return;
        }
        c.keyboardActivity();
        const t = event.text;
        if (t.length === 1 && t.toUpperCase() !== t.toLowerCase())
            c.capsLock = (t === t.toUpperCase()) !== Boolean(event.modifiers & Qt.ShiftModifier);
        if (c.busy || c.unlocking) return;
        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
            c.submit();
            return;
        case Qt.Key_Escape:
            c.password = "";
            return;
        case Qt.Key_Backspace:
            c.password = (event.modifiers & Qt.ControlModifier) ? "" : c.password.slice(0, -1);
            return;
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.MetaModifier)) return;
        if (event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
            c.password += event.text;
            // Un nouvel essai efface le message de l'échec précédent.
            if (c.statusIsError) { c.status = ""; c.statusIsError = false; }
        }
    }
}
