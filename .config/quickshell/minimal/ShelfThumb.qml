import Quickshell.Widgets
import QtQuick

// Vignette d'un fichier du tiroir : l'image, la première page ou une image de
// la vidéo ; à défaut, l'icône de son genre.
ClippingRectangle {
    id: root

    required property var item

    readonly property string picture: root.item.thumb || (root.item.kind === "image" ? root.item.path : "")

    // L'icône est posée sur un disque d'accent dans une carte (`disc`), nue
    // dans la mini-vignette de l'îlot.
    readonly property bool disc: root.width > 40

    color: Theme.fgSurface

    Image {
        id: image
        anchors.fill: parent
        source: root.picture ? Shelf.uri(root.picture) : ""
        // Décodée à la taille affichée : une photo de 12 Mpx ne reste pas
        // entière en mémoire pour 98 px.
        sourceSize.width: root.width * 2
        fillMode: Image.PreserveAspectCrop
        // Un document se reconnaît à son titre, une photo à son centre.
        verticalAlignment: root.item.kind === "pdf" ? Image.AlignTop : Image.AlignVCenter
        asynchronous: true
        autoTransform: true
        visible: status === Image.Ready
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.disc && glyph.visible
        width: 44
        height: 44
        radius: width / 2
        color: Theme.accent
    }

    StyledText {
        id: glyph
        anchors.centerIn: parent
        visible: image.status !== Image.Ready
        text: Glyphs.file(root.item.kind)
        color: root.disc ? Theme.accentFg : Theme.fgVariant
        font.pixelSize: root.disc ? 22 : 11
    }
}
