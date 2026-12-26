import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects

// Le tiroir ouvert : l'îlot qui s'étire. Une fenêtre à part, au-dessus de la
// barre, dont la forme NAÎT exactement sur la pastille de l'îlot (même taille,
// même place, `pillWidth`) puis grandit. La barre garde ainsi sa petite surface
// de 35 px, et rien n'existe tant que le tiroir est fermé (LazyLoader).
//
// Ouvert, il parle la même langue que le centre de contrôle : fond et filet des
// bulles, marges de 16, un gros chiffre et deux lignes en tête, boutons ronds
// de 34, contenu en cartes `fgSurface`.
//
// Ce n'est pas une Popup : une Popup couvre l'écran, or il faut pouvoir lâcher
// un fichier dans l'application qui est dessous. Le masque limite donc la
// fenêtre à sa forme visible, et la fermeture est l'affaire de Shelf.held.
PanelWindow {
    id: root

    required property real pillWidth
    signal dismissed()

    readonly property bool opened: root.born && Shelf.openScreen === root.screen?.name
    property bool born: false
    Component.onCompleted: root.born = true

    readonly property int duration: 260

    // Fermé, on attend la fin du repli avant de détruire la fenêtre. Rouvert
    // entre-temps, elle reste.
    Timer {
        running: root.born && !root.opened
        interval: root.duration
        onTriggered: root.dismissed()
    }

    // --- Dimensions --------------------------------------------------------------
    readonly property int panelWidth: 400
    readonly property int margin: 16
    readonly property int gap: 10
    readonly property int maxCards: 3

    readonly property bool receiving: Shelf.dragOver || Shelf.pending > 0
    readonly property int count: Shelf.items.length
    readonly property int slots: root.count + (root.receiving ? 1 : 0)

    // Une à trois cartes se partagent la largeur ; au-delà, on fait défiler.
    readonly property real cardWidth: {
        const n = Math.max(1, Math.min(root.maxCards, root.slots));
        return (root.panelWidth - 2 * root.margin - (n - 1) * root.gap) / n;
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-shelf"
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    // Fenêtre de taille FIXE, avec la place de l'ombre : seule la forme bouge,
    // la surface n'est pas redimensionnée à chaque image de l'animation.
    anchors.top: true
    implicitWidth: root.panelWidth + 80
    implicitHeight: 290

    // Pendant un glisser arrivé par la barre, la bande de la barre reste à la
    // barre. Sinon la fenêtre, en apparaissant sous le curseur, lui prend le
    // glisser, et Hyprland n'annonce rien à la fenêtre avant le prochain
    // mouvement : lâcher sans bouger perdait le fichier.
    mask: Region {
        item: body

        Region {
            intersection: Intersection.Subtract
            width: root.width
            height: Shelf.dragOverBar ? Theme.barHeight : 0
        }
    }

    RectangularShadow {
        anchors.fill: body
        radius: body.radius
        offset.y: Theme.shadowOffsetY
        blur: Theme.shadowBlur
        color: Theme.shadowColor
        opacity: root.opened ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.duration } }
    }

    // Bouton rond de l'en-tête, jumeau de la roue dentée du centre de contrôle.
    component RoundButton: Rectangle {
        id: button

        property string glyph
        signal triggered()

        width: 34
        height: 34
        radius: width / 2
        color: buttonZone.containsMouse ? Theme.fgHover : Theme.fgSurface
        Behavior on color { ColorAnimation { duration: 120 } }

        StyledText {
            anchors.centerIn: parent
            text: button.glyph
            font.pixelSize: Theme.fontSize + 3
        }

        MouseArea {
            id: buttonZone
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.triggered()
        }
    }

    Rectangle {
        id: body

        anchors.horizontalCenter: parent.horizontalCenter
        y: (Theme.barHeight - Theme.pillHeight) / 2

        width: root.opened ? Math.max(root.pillWidth, root.panelWidth) : root.pillWidth
        height: root.opened ? content.height + 2 * root.margin : Theme.pillHeight
        radius: root.opened ? Theme.popupRadius : Theme.pillHeight / 2
        clip: true

        color: root.opened ? Theme.surfaceRaised : Theme.bg
        border.width: root.opened ? 1 : 0
        border.color: Shelf.dragOver ? Theme.accent : Theme.border

        Behavior on width { NumberAnimation { duration: root.duration; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: root.duration; easing.type: Easing.OutCubic } }
        Behavior on radius { NumberAnimation { duration: root.duration; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: root.duration } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        HoverHandler { onHoveredChanged: Shelf.hovered = hovered }

        DropArea {
            anchors.fill: parent
            onEntered: drag => {
                if (!Shelf.accepts(drag)) { drag.accepted = false; return; }
                drag.accept(Qt.CopyAction);
                Shelf.dragOverShelf = true;
            }
            onExited: Shelf.dragOverShelf = false
            onDropped: drop => { Shelf.take(drop); Shelf.dragOverShelf = false; }
        }

        // L'heure de l'îlot s'efface pendant qu'il s'étire, et revient quand il
        // se replie : la pastille n'est jamais vide.
        Clock {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (Theme.pillHeight - height) / 2
            enabled: false
            opacity: root.opened ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Column {
            id: content

            x: (body.width - width) / 2
            y: root.margin
            width: root.panelWidth - 2 * root.margin
            spacing: 12

            opacity: root.opened ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.opened ? 220 : 100; easing.type: Easing.InCubic } }

            // --- En-tête ------------------------------------------------------------------
            Item {
                width: parent.width
                height: 40

                // Recliquer là où étaient les mini-vignettes referme.
                MouseArea {
                    anchors.fill: parent
                    onClicked: Shelf.close()
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.count > 0 ? root.count : Glyphs.shelf
                        color: root.count > 0 ? Theme.fg : Theme.accent
                        font.pixelSize: 28
                        font.bold: true
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        StyledText {
                            text: Shelf.dragOver    ? "Lâche pour ranger"
                                : Shelf.pending > 0 ? "Rangement…"
                                : root.count === 0  ? "Tiroir vide"
                                : root.count === 1  ? "Fichier rangé"
                                                    : "Fichiers rangés"
                            color: Shelf.dragOver ? Theme.accent : Theme.fg
                            font.pixelSize: Theme.fontSize - 1
                        }

                        // Un message (erreur) ou l'OSD prend la place du détail :
                        // l'îlot, qui l'affiche d'habitude, est caché dessous.
                        StyledText {
                            text: Osd.shown ? Osd.icon + (Osd.isState ? (Osd.capsLock ? "  Majuscules" : "  Minuscules")
                                                        : Osd.muted   ? "  Muet" : "  " + Math.round(Osd.value * 100) + " %")
                                : Shelf.message !== "" ? Shelf.message
                                : root.count === 0     ? "Glisse une photo ou un document"
                                                       : Shelf.sizeText(Shelf.totalSize)
                            color: Shelf.message !== "" && !Osd.shown ? Theme.alert : Theme.fgSecondary
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Ranger ce qui est dans le presse-papiers.
                    RoundButton {
                        glyph: "\u{F0192}"   // md-content_paste
                        onTriggered: Shelf.paste()
                    }
                    RoundButton {
                        visible: root.count > 0
                        glyph: "\u{F0A7A}"   // md-trash_can_outline
                        onTriggered: Shelf.clear()
                    }
                }
            }

            // --- Cartes -------------------------------------------------------------------
            ListView {
                id: cards

                width: parent.width
                height: 134
                visible: root.slots > 0

                orientation: ListView.Horizontal
                spacing: root.gap
                clip: true
                // Le glisser à la souris sert à SORTIR un fichier, pas à défiler :
                // la molette et le pavé tactile s'en chargent.
                interactive: false

                readonly property real overflow: Math.max(0, contentWidth - width)

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    orientation: Qt.Vertical
                    onWheel: event => {
                        const d = event.angleDelta.x || event.angleDelta.y;
                        cards.contentX = cards.originX
                            + Math.max(0, Math.min(cards.overflow, cards.contentX - cards.originX - d));
                    }
                }

                // Où tombera le fichier : en tête, donc toujours visible.
                header: Item {
                    width: root.receiving ? root.cardWidth + (root.count > 0 ? root.gap : 0) : 0
                    height: cards.height

                    Rectangle {
                        visible: root.receiving
                        width: root.cardWidth
                        height: parent.height
                        radius: 12
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

                        Rectangle {
                            anchors.centerIn: parent
                            width: 44
                            height: 44
                            radius: width / 2
                            color: Theme.accent

                            StyledText {
                                anchors.centerIn: parent
                                text: Shelf.dragOver ? "\u{F0415}" : "\u{F051F}"   // md-plus / md-timer_sand
                                color: Theme.accentFg
                                font.pixelSize: 22
                            }
                        }
                    }
                }

                model: ScriptModel {
                    values: Shelf.items
                    objectProp: "id"
                }

                delegate: ShelfTile {
                    required property var modelData
                    item: modelData
                    width: root.cardWidth
                    height: cards.height
                }
            }

            // Position dans la liste, seulement quand tout ne tient pas.
            Rectangle {
                visible: cards.visible && cards.overflow > 1
                width: parent.width
                height: 4
                radius: 2
                color: Theme.fgLine

                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * cards.width / Math.max(1, cards.contentWidth)
                    x: (parent.width - width) * (cards.contentX - cards.originX) / Math.max(1, cards.overflow)
                    color: Theme.accent
                }
            }
        }
    }

    // La tête de liste change quand la case de dépôt apparaît.
    Connections {
        target: Shelf
        function onDragOverChanged() { cards.positionViewAtBeginning(); }
        function onItemsChanged() { cards.positionViewAtBeginning(); }
    }
}
