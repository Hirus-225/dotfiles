import Quickshell
import QtQuick

// Contenu d'une surface de verrouillage (un écran). Même disposition que
// l'ancien hyprlock.conf : heure et date en haut à gauche, nom et champ en
// bas à droite. Tout l'état vit dans `ctx` (shell.qml) pour que plusieurs
// écrans montrent la même saisie.
Item {
    id: view

    required property var ctx
    // Prises sur l'écran et pas sur width/height de l'item : ceux-ci valent
    // encore 0 à la création, et un sourceSize nul décode le JPEG 4K entier
    // (NOTES §7).
    required property real screenWidth
    required property real screenHeight

    property string displayName: "Z O G O U E"

    // Tailles bornées par l'écran : un compositeur imbriqué en scale 2 donne
    // une surface logique minuscule, où des tailles fixes se chevauchaient
    // (NOTES §7).
    readonly property int clockSize: Math.round(Math.min(120, screenHeight * 0.13))
    readonly property int margin: Math.round(Math.min(72, screenWidth * 0.05))

    focus: true

    // --- Fond ------------------------------------------------------------------
    // Fond préparé par ~/.config/hypr/scripts/lock_wallpaper.sh au changement
    // de fond d'écran : déjà flouté et à la taille de l'écran, donc aucun flou
    // en direct (Intel HD 6000) et rien de lourd à décoder. Repli sur le fond
    // brut si le fichier n'existe pas encore.
    Image {
        property bool useRaw: false
        anchors.fill: parent
        source: "file://" + Quickshell.env("HOME") + "/.cache/wal/"
                + (useRaw ? "current_wallpaper.png" : "lock_wallpaper.jpg")
        onStatusChanged: if (status === Image.Error && !useRaw) useRaw = true
        sourceSize: Qt.size(view.screenWidth, view.screenHeight)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.lockVeil
    }

    // Bandeaux dégradés, seulement là où il y a du texte (NOTES §6).
    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: parent.height * 0.35
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.lockBand }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: parent.height * 0.35
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Theme.lockBand }
        }
    }

    // --- Heure et date (haut gauche) -------------------------------------------
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors { top: parent.top; left: parent.left; margins: view.margin }
        spacing: 4

        StyledText {
            text: Qt.formatTime(clock.date, "HH:mm")
            font.pixelSize: view.clockSize
            font.bold: true
        }
        StyledText {
            text: "— " + clock.date.toLocaleString(Qt.locale("fr_FR"), "dddd · d MMMM").toUpperCase() + " —"
            font.pixelSize: Math.round(view.clockSize * 0.16)
            color: Theme.fgVariant
            leftPadding: Math.round(view.clockSize * 0.06)
        }
    }

    // --- Nom, message et champ (bas droite) ------------------------------------
    Column {
        anchors { bottom: parent.bottom; right: parent.right; margins: view.margin }
        spacing: 14

        StyledText {
            anchors.right: parent.right
            text: view.displayName
            font.pixelSize: 30
            font.bold: true
        }

        // Disposition du dernier clavier utilisé : intégré en us/mac, USB en
        // AZERTY — un mot de passe tapé dans la mauvaise est un échec garanti.
        StyledText {
            anchors.right: parent.right
            text: Glyphs.keyboard + "  " + view.ctx.keymap
            color: Theme.fgVariant
            opacity: view.ctx.keymap ? 1 : 0
        }

        // Toujours dans la colonne (opacité, pas visible) : le nom ne saute
        // pas quand l'indicateur apparaît.
        StyledText {
            anchors.right: parent.right
            text: Glyphs.capsLock + "  VERR. MAJ. ACTIVÉ"
            color: Theme.accent
            font.bold: true
            opacity: view.ctx.capsLock ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }

        StyledText {
            anchors.right: parent.right
            width: Math.min(implicitWidth, view.screenWidth * 0.4)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: view.ctx.status || " "
            color: view.ctx.statusIsError ? Theme.alert : Theme.fgVariant
        }

        Rectangle {
            id: field
            anchors.right: parent.right
            width: 250
            height: 40
            color: "transparent"
            border.width: 3
            border.color: view.ctx.busy ? Theme.fgVariant
                        : fail.running || view.ctx.statusIsError ? Theme.alert
                        : Theme.accent

            // fade_on_empty de hyprlock : le champ n'apparaît qu'en tapant,
            // ou pour porter un message.
            opacity: view.ctx.password.length > 0 || view.ctx.busy || view.ctx.status ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Row {
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: Math.min(view.ctx.password.length, 16)
                    StyledText {
                        text: "✦"
                        font.pixelSize: 14
                        color: view.ctx.busy ? Theme.fgVariant : Theme.fg
                    }
                }
            }

            // Secousse à l'échec. Translation pure : pas de clip, rien à
            // recomposer sous le champ.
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
    }

    // La souris rallume l'écran (Hyprland ne le fait pas :
    // misc.mouse_move_enables_dpms vaut false).
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onPositionChanged: view.ctx.activity()
    }

    // --- Saisie ----------------------------------------------------------------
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
