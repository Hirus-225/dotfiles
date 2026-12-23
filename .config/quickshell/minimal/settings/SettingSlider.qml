import QtQuick
import qs

// Curseur fin avec sa valeur en clair. Pas de molette, à la différence de
// Slider.qml : ici la molette fait défiler la page.
Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 0.01
    property string label: ""
    signal moved(real v)

    readonly property real ratio: Math.max(0, Math.min(1, (value - from) / (to - from)))

    function ask(v: real): void {
        const s = Math.round((Math.max(from, Math.min(to, v)) - from) / step) * step + from;
        if (Math.abs(s - value) > step / 10) root.moved(s);
    }

    width: 260
    height: 28
    activeFocusOnTab: true
    Keys.onLeftPressed: ask(value - step)
    Keys.onRightPressed: ask(value + step)

    Item {
        id: track
        width: parent.width - 62
        height: parent.height

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 6
            radius: 3
            color: Theme.muted

            Rectangle {
                width: knob.x + knob.width / 2
                height: parent.height
                radius: 3
                color: Theme.accent
            }
        }
        Rectangle {
            id: knob
            x: root.ratio * (parent.width - width)
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: 9
            color: Theme.accent
            border.width: root.activeFocus ? 2 : 0
            border.color: Theme.fg
        }
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function pick(x: real): void {
                root.ask(root.from + (x - knob.width / 2) / (width - knob.width) * (root.to - root.from));
            }
            onPressed: e => pick(e.x)
            onPositionChanged: e => { if (pressed) pick(e.x); }
        }
    }

    StyledText {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.fgSecondary
    }
}
