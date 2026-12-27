import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects

// Fenêtre centrée qui PREND le clavier, sur un écran voilé et flouté : mot de
// passe de sudo (SudoPrompt.qml), note rapide (NotePrompt.qml). Les bulles
// accrochées à la barre, elles, étendent Popup.qml.
//
// Le propriétaire pilote `open` ; `dismissed()` arrive quand la sortie est jouée,
// il peut alors détruire la fenêtre. Le contenu se pose dans une colonne.
// Le flou vient de Hyprland (apparence.lua, par namespace).
PanelWindow {
    id: root

    property bool open: false
    property real cardWidth: 420
    property bool ready: false

    signal dismissed()
    signal clickedOutside()

    default property alias content: column.data

    readonly property bool shown: open && ready
    readonly property int duration: shown ? 220 : 140
    readonly property int easing: shown ? Easing.OutCubic : Easing.InCubic

    function shake(): void { shakeAnim.restart(); }

    Component.onCompleted: ready = true

    WlrLayershell.layer: WlrLayer.Overlay
    // Rendu dès la fermeture demandée : la sortie ne doit pas avaler de frappe.
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    Timer {
        interval: 140
        running: !root.open
        onTriggered: root.dismissed()
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.modalVeil
        opacity: root.shown ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: root.duration; easing.type: root.easing } }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.clickedOutside()
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: card

        anchors.centerIn: parent
        width: Math.min(root.cardWidth, root.width - 48)
        height: column.implicitHeight + 40

        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.94

        Behavior on opacity { NumberAnimation { duration: root.duration; easing.type: root.easing } }
        Behavior on scale { NumberAnimation { duration: root.duration; easing.type: root.easing } }

        transform: Translate { id: offset }

        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: offset; property: "x"; to: -10; duration: 50 }
            NumberAnimation { target: offset; property: "x"; to: 10; duration: 70 }
            NumberAnimation { target: offset; property: "x"; to: -6; duration: 60 }
            NumberAnimation { target: offset; property: "x"; to: 0; duration: 50 }
        }

        RectangularShadow {
            anchors.fill: bubble
            radius: bubble.radius
            offset.y: Theme.shadowOffsetY
            blur: Theme.shadowBlur
            color: Theme.shadowColor
        }

        Rectangle {
            id: bubble

            anchors.fill: parent
            color: Theme.surfaceRaised
            radius: Theme.popupRadius
            border.width: 1
            border.color: Theme.border

            // Un clic dans la bulle n'est pas un clic dehors.
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        }

        Column {
            id: column

            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
            spacing: 14
        }
    }
}
