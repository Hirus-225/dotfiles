import QtQuick

// Une carte du tiroir, un fichier : on le GLISSE vers une autre application, ou on
// CLIQUE pour le mettre dans le presse-papiers.
Item {
    id: root

    required property var item

    readonly property bool gone: Shelf.missing.includes(root.item.path)
    readonly property bool hovered: zone.containsMouse || removeZone.containsMouse
    readonly property string extension: (root.item.name.match(/.\.([^.]{1,5})$/) ?? ["", ""])[1].toUpperCase()

    // --- Glisser vers l'extérieur ---------------------------------------------------
    // Drag.Automatic : un vrai glisser du système, que les autres applications
    // reçoivent comme un fichier venu du gestionnaire de fichiers. Copie
    // seulement : aucune application ne peut déplacer l'original.
    Item {
        id: ghost
        Drag.active: zone.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: ({ "text/uri-list": Shelf.uri(root.item.path) + "\r\n" })
        Drag.hotSpot.x: thumb.width / 2
        Drag.hotSpot.y: thumb.height / 2
        Drag.onDragStarted: Shelf.dragging = true
        Drag.onDragFinished: Shelf.dragging = false
    }

    // Vidé ou retiré pendant qu'on le glisse : ne pas laisser le tiroir bloqué.
    Component.onDestruction: if (zone.drag.active) Shelf.dragging = false

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: root.hovered ? Theme.fgHover : Theme.fgSurface
        opacity: zone.drag.active ? 0.5 : 1
        Behavior on color { ColorAnimation { duration: 120 } }

        ShelfThumb {
            id: thumb
            item: root.item
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 8
            height: 76
            radius: 8
            opacity: root.gone ? 0.35 : 1
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.top: thumb.bottom
            anchors.topMargin: 8
            spacing: 2

            // Sans l'extension, donnée juste dessous : la place va au nom.
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: root.item.kind === "folder" ? root.item.name : root.item.name.replace(/(.)\.[^.]{1,5}$/, "$1")
                font.pixelSize: Theme.fontSize - 1
                font.bold: true
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: root.gone                          ? "Introuvable"
                    : Shelf.copiedId === root.item.id    ? "Copié"
                    : root.item.kind === "folder"        ? "Dossier"
                    : [root.extension, Shelf.sizeText(Shelf.sizes[root.item.path] ?? 0)].filter(t => t).join(" · ")
                color: root.gone ? Theme.alert
                     : Shelf.copiedId === root.item.id ? Theme.accent : Theme.fgSecondary
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }

    MouseArea {
        id: zone
        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.gone
        cursorShape: Qt.OpenHandCursor
        drag.target: ghost

        // L'image qui suit le curseur : la vignette déjà affichée, pas le
        // fichier d'origine, que Qt relirait en entier.
        onPressed: thumb.grabToImage(r => ghost.Drag.imageSource = r.url)
        onClicked: Shelf.copy(root.item)
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        width: 22
        height: 22
        radius: 11
        visible: root.hovered || root.gone
        color: removeZone.containsMouse ? Theme.accent : Theme.surfaceRaised
        Behavior on color { ColorAnimation { duration: 120 } }

        StyledText {
            anchors.centerIn: parent
            text: "\u{F0156}"   // md-close
            font.pixelSize: Theme.fontSize
            color: removeZone.containsMouse ? Theme.accentFg : Theme.fg
        }

        MouseArea {
            id: removeZone
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Shelf.remove([root.item])
        }
    }
}
