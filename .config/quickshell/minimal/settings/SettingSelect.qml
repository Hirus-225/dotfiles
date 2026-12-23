import QtQuick
import QtQuick.Templates as T
import qs

// Liste déroulante. `options` : des libellés ; `current` : l'index choisi, -1
// pour une valeur hors liste. Au-delà de 12 choix, un champ filtre la liste.
Rectangle {
    id: root

    property var options: []
    property int current: -1
    property string fallback: "—"
    signal picked(int index)

    readonly property bool searchable: options.length > 12

    function norm(s: string): string {
        return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/_/g, " ").toLowerCase();
    }

    width: 260
    height: 32
    radius: 9
    enabled: options.length > 0
    color: hover.hovered || menu.visible ? Theme.fgLine : Theme.fgHover
    border.width: activeFocus ? 2 : 0
    border.color: Theme.accent
    activeFocusOnTab: true

    Keys.onSpacePressed: menu.open()
    Keys.onReturnPressed: menu.open()

    StyledText {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: chevron.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: root.options.length === 0 ? "Indisponible" : root.options[root.current] ?? root.fallback
    }
    StyledText {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0140}"   // md-chevron-down
        color: Theme.fgSecondary
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: menu.open() }

    T.Popup {
        id: menu

        y: root.height + 4
        width: root.width
        height: Math.min(list.contentHeight, 280) + 12 + (root.searchable ? 36 : 0)
        margins: 8          // reste dans la fenêtre : remonte si besoin
        padding: 6
        modal: true
        focus: true
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside

        onAboutToShow: {
            filter.text = "";
            list.currentIndex = root.current;
            list.positionViewAtIndex(Math.max(0, root.current), ListView.Center);
        }
        onOpened: (root.searchable ? filter : list).forceActiveFocus()
        onClosed: root.forceActiveFocus()

        function choose(): void {
            const row = list.model[list.currentIndex];
            menu.close();
            if (row && row.index !== root.current) root.picked(row.index);
        }

        background: Rectangle {
            radius: 11
            color: Theme.surfaceRaised
            border.width: 1
            border.color: Theme.border
        }

        contentItem: Item {
            TextInput {
                id: filter
                visible: root.searchable
                x: 10
                width: parent.width - 20
                height: 30
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                selectionColor: Theme.accent
                onTextEdited: list.currentIndex = 0
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onReturnPressed: menu.choose()

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: filter.text === ""
                    text: "Filtrer…"
                    color: Theme.fgDim
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.topMargin: root.searchable ? 36 : 0
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                Keys.onReturnPressed: menu.choose()
                Keys.onSpacePressed: menu.choose()

                model: {
                    const all = root.options.map((label, index) => ({ label, index }));
                    const q = root.norm(filter.text.trim());
                    return q === "" ? all : all.filter(o => root.norm(o.label).includes(q));
                }

                delegate: Rectangle {
                    id: option
                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    height: 32
                    radius: 7
                    color: ListView.isCurrentItem ? Theme.fgHover : "transparent"

                    StyledText {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: check.left
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: option.modelData.label
                    }
                    StyledText {
                        id: check
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: option.modelData.index === root.current ? "\u{F012C}" : ""
                        color: Theme.accent
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: list.currentIndex = option.index
                        onClicked: { list.currentIndex = option.index; menu.choose(); }
                    }
                }
            }
        }
    }
}
