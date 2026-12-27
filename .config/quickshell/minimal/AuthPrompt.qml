import Quickshell.Wayland
import QtQuick

// La fenêtre de mot de passe, pour sudo (Sudo.qml) comme pour les applications
// graphiques (Polkit.qml) : `source` est l'un des deux, voir AuthState.qml.
// Un clic à côté ne la ferme pas : annuler peut coûter un essai.
Modal {
    id: root

    required property AuthState source

    screen: source.screen
    open: source.open
    WlrLayershell.namespace: "quickshell-auth"

    onDismissed: root.source.mapped = false
    onClickedOutside: field.forceActiveFocus()

    Connections {
        target: root.source

        function onAsked(): void {
            field.clear();
            field.forceActiveFocus();
        }
        function onFailed(): void { root.shake(); }
    }

    Row {
        width: parent.width
        spacing: 12

        Rectangle {
            width: 36
            height: 36
            radius: 18
            color: Theme.accent

            StyledText {
                anchors.centerIn: parent
                text: "\u{F0341}"   // md-lock_outline
                font.pixelSize: Theme.fontSize + 5
                color: Theme.accentFg
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 48
            spacing: 2

            StyledText {
                text: "Autorisation requise"
                font.pixelSize: Theme.fontSize + 1
                font.bold: true
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                text: root.source.subtitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSize - 2
                color: Theme.fgSecondary
            }
        }
    }

    // La commande exacte, ou la phrase de polkit. PlainText : un argument contenant des balises
    // ne doit pas pouvoir changer ce qu'on lit.
    Rectangle {
        width: parent.width
        height: command.height + 20
        radius: 8
        color: Theme.fgSurface

        StyledText {
            id: command

            x: 12
            y: 10
            width: parent.width - 24
            text: root.source.detail
            textFormat: Text.PlainText
            wrapMode: root.source.detailIsCommand ? Text.WrapAnywhere : Text.Wrap
            maximumLineCount: 6
            elide: Text.ElideRight
        }
    }

    StyledText {
        width: parent.width
        visible: text !== ""
        text: root.source.prompt
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: Theme.fontSize - 2
        color: Theme.fgSecondary
    }

    Rectangle {
        width: parent.width
        height: 40
        radius: 10
        color: Theme.fgSurface
        border.width: 1
        border.color: root.source.statusIsError ? Theme.alert
                      : field.activeFocus ? Theme.accent : Theme.fgLine
        opacity: root.source.checking ? 0.5 : 1

        TextInput {
            id: field

            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            readOnly: root.source.checking
            echoMode: root.source.echo ? TextInput.Normal : TextInput.Password
            passwordCharacter: "•"
            passwordMaskDelay: 0

            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + 1
            renderType: Text.NativeRendering
            selectByMouse: true
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentFg
            clip: true

            function send(): void {
                const password = text;
                if (root.source.checking || password === "") return;
                clear();
                root.source.submit(password);
            }

            onAccepted: send()
            Keys.onEscapePressed: root.source.cancel()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_CapsLock) root.source.refreshCaps();
                event.accepted = false;
            }
        }
    }

    // Ligne toujours réservée : la fenêtre ne change pas de hauteur entre
    // « Vérification… » et le verdict.
    StyledText {
        width: parent.width
        text: root.source.capsLock && !root.source.checking ? Glyphs.capsLock + "  Verr. Maj. activé"
              + (root.source.status ? "\n" + root.source.status : "") : root.source.status || " "
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSize - 2
        color: root.source.statusIsError ? Theme.alert
               : root.source.capsLock ? Theme.accent : Theme.fgSecondary
    }

    Item {
        width: parent.width
        height: confirm.height

        ModalHint {
            id: confirm
            text: "Entrée  valider"
            available: field.text !== "" && !root.source.checking
            onTriggered: field.send()
        }
        ModalHint {
            anchors.right: parent.right
            text: "Échap  annuler"
            available: !root.source.checking
            onTriggered: root.source.cancel()
        }
    }

    // Temps restant avant annulation.
    Rectangle {
        width: parent.width
        height: 2
        radius: 1
        color: Theme.fgLine

        Rectangle {
            height: parent.height
            radius: 1
            width: parent.width * root.source.remaining / root.source.timeout
            color: root.source.remaining <= 30 ? Theme.alert : Theme.accent
        }
    }
}
