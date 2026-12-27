import Quickshell.Wayland
import QtQuick

// La fenêtre de mot de passe de sudo. État et dialogue avec sudo : Sudo.qml.
// Un clic à côté ne la ferme pas : annuler coûte un essai (voir Sudo.qml).
Modal {
    id: root

    open: Sudo.open
    WlrLayershell.namespace: "quickshell-sudo"

    onDismissed: Sudo.mapped = false
    onClickedOutside: field.forceActiveFocus()

    Connections {
        target: Sudo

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
                text: Sudo.request?.from ? "Demandée par " + Sudo.request.from : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSize - 2
                color: Theme.fgSecondary
            }
        }
    }

    // La commande exacte. PlainText : un argument contenant des balises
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
            text: Sudo.request?.command ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 6
            elide: Text.ElideRight
        }
    }

    StyledText {
        width: parent.width
        visible: text !== ""
        text: Sudo.request?.prompt ?? ""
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
        border.color: Sudo.statusIsError ? Theme.alert
                      : field.activeFocus ? Theme.accent : Theme.fgLine
        opacity: Sudo.checking ? 0.5 : 1

        TextInput {
            id: field

            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            readOnly: Sudo.checking
            echoMode: TextInput.Password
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
                if (Sudo.checking || password === "") return;
                clear();
                Sudo.submit(password);
            }

            onAccepted: send()
            Keys.onEscapePressed: Sudo.cancel()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_CapsLock) Sudo.refreshCaps();
                event.accepted = false;
            }
        }
    }

    // Ligne toujours réservée : la fenêtre ne change pas de hauteur entre
    // « Vérification… » et le verdict.
    StyledText {
        width: parent.width
        text: Sudo.capsLock && !Sudo.checking ? Glyphs.capsLock + "  Verr. Maj. activé"
              + (Sudo.status ? "\n" + Sudo.status : "") : Sudo.status || " "
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSize - 2
        color: Sudo.statusIsError ? Theme.alert
               : Sudo.capsLock ? Theme.accent : Theme.fgSecondary
    }

    Item {
        width: parent.width
        height: confirm.height

        ModalHint {
            id: confirm
            text: "Entrée  valider"
            available: field.text !== "" && !Sudo.checking
            onTriggered: field.send()
        }
        ModalHint {
            anchors.right: parent.right
            text: "Échap  annuler"
            available: !Sudo.checking
            onTriggered: Sudo.cancel()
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
            width: parent.width * Sudo.remaining / Sudo.timeout
            color: Sudo.remaining <= 30 ? Theme.alert : Theme.accent
        }
    }
}
