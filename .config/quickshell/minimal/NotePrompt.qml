import Quickshell.Wayland
import QtQuick

// La fenêtre de note rapide. État, brouillon et rangement : Note.qml.
Modal {
    id: root

    open: Note.open
    cardWidth: 560
    WlrLayershell.namespace: "quickshell-note"

    onDismissed: Note.mapped = false
    onClickedOutside: Note.close()

    // Lus une fois, puis les champs écrivent dans Note : une liaison dans les
    // deux sens ramènerait le curseur à la fin à chaque frappe.
    Component.onCompleted: {
        titleField.text = Note.title;
        bodyField.text = Note.body;
        // Un brouillon reprend où il s'arrêtait ; une note neuve commence par
        // son texte, le titre étant facultatif (Maj+Tab y monte).
        bodyField.cursorPosition = bodyField.length;
        bodyField.forceActiveFocus();
    }

    Connections {
        target: Note
        function onSaveFailed(): void { root.shake(); }
    }

    // Communs aux deux champs.
    function handleKey(event: var): void {
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (event.key === Qt.Key_Escape) Note.close();
        else if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) Note.save();
        else if (ctrl && event.key === Qt.Key_J) Note.daily = !Note.daily;
        else return;
        event.accepted = true;
    }

    component Tab: Rectangle {
        id: tab

        property string label
        property bool selected: false
        signal picked()

        width: caption.implicitWidth + 24
        height: 26
        radius: 13
        color: selected ? Theme.accent : tabHover.hovered ? Theme.fgHover : "transparent"

        StyledText {
            id: caption
            anchors.centerIn: parent
            text: tab.label
            font.pixelSize: Theme.fontSize - 2
            font.bold: tab.selected
            color: tab.selected ? Theme.accentFg : Theme.fgSecondary
        }
        HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: tab.picked() }
    }

    Item {
        width: parent.width
        height: 32

        TextInput {
            id: titleField

            anchors { left: parent.left; right: tabs.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            clip: true
            readOnly: Note.saving
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + 5
            renderType: Text.NativeRendering
            selectByMouse: true
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentFg

            onTextChanged: Note.title = text
            onAccepted: bodyField.forceActiveFocus()
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: event => root.handleKey(event)
            Keys.onTabPressed: bodyField.forceActiveFocus()

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: titleField.text === "" && titleField.preeditText === ""
                text: "Titre (facultatif)"
                font.pixelSize: titleField.font.pixelSize
                color: Theme.fgFaint
            }
        }

        Rectangle {
            id: tabs

            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: tabRow.width + 6
            height: 32
            radius: 16
            color: Theme.fgSurface

            Row {
                id: tabRow
                anchors.centerIn: parent
                Tab { label: "Note"; selected: !Note.daily; onPicked: Note.daily = false }
                Tab { label: "Journal"; selected: Note.daily; onPicked: Note.daily = true }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: Math.min(300, root.height - 220)
        radius: 10
        color: Theme.fgSurface
        border.width: 1
        border.color: Note.error ? Theme.alert : bodyField.activeFocus ? Theme.accent : Theme.fgLine

        Flickable {
            id: flick

            anchors { fill: parent; margins: 14 }
            clip: true
            contentHeight: Math.max(height, bodyField.implicitHeight)
            boundsBehavior: Flickable.StopAtBounds

            // Garde le curseur en vue pendant la frappe.
            function follow(r: rect): void {
                if (r.y < contentY) contentY = r.y;
                else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
            }

            TextEdit {
                id: bodyField

                width: flick.width
                height: flick.contentHeight
                readOnly: Note.saving
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 1
                renderType: Text.NativeRendering
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentFg

                onTextChanged: Note.body = text
                onCursorRectangleChanged: flick.follow(cursorRectangle)
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => root.handleKey(event)
                Keys.onBacktabPressed: titleField.forceActiveFocus()

                StyledText {
                    visible: bodyField.text === "" && bodyField.preeditText === ""
                    text: "Écris ici…"
                    font.pixelSize: bodyField.font.pixelSize
                    color: Theme.fgFaint
                }
            }
        }
    }

    Item {
        width: parent.width
        height: where.height

        // Où ira la note ; un clic ouvre le dossier.
        ModalHint {
            id: where

            anchors { left: parent.left; right: keys.left; rightMargin: 16 }
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: Note.error || (Note.daily ? "Ajout au journal du jour" : "Nouveau fichier")
            color: Note.error ? Theme.alert : Theme.fgSecondary
            onTriggered: Note.openFolder()
        }

        Row {
            id: keys

            anchors.right: parent.right
            spacing: 18

            ModalHint {
                text: "Ctrl+Entrée  enregistrer"
                available: !Note.empty && !Note.saving
                onTriggered: Note.save()
            }
            ModalHint { text: "Échap  garder"; onTriggered: Note.close() }
        }
    }
}
