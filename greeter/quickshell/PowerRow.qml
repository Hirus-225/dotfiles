import Quickshell
import Quickshell.Io
import QtQuick

// Veille, redémarrage, extinction : les « cartes » de l'écran de connexion, là
// où le verrou montre le lecteur et les notifications (LockSurface.cards).
// Deux clics : le premier arme le bouton 3 s, le second agit.
Row {
    id: row

    property var ctx
    property string armed: ""

    spacing: 10
    enabled: !(row.ctx?.unlocking ?? false)

    Timer { id: disarm; interval: 3000; onTriggered: row.armed = "" }
    Process { id: proc }

    Repeater {
        model: [
            { icon: "\u{F0904}", label: "Veille",     verb: "suspend" },   // md-power_sleep
            { icon: "\u{F0709}", label: "Redémarrer", verb: "reboot" },    // md-restart
            { icon: "\u{F0425}", label: "Éteindre",   verb: "poweroff" }   // md-power
        ]
        Rectangle {
            id: button
            required property var modelData
            readonly property bool isArmed: row.armed === modelData.verb
            readonly property color tint: isArmed ? Theme.alert : mouse.containsMouse ? Theme.fg : Theme.fgVariant

            width: (row.width - 2 * row.spacing) / 3
            height: 68
            radius: 12
            color: mouse.containsMouse ? Theme.fgHover : Theme.fgSurface
            border.width: isArmed ? 2 : 0
            border.color: Theme.alert

            Column {
                anchors.centerIn: parent
                spacing: 6
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: button.modelData.icon
                    font.pixelSize: 20
                    color: button.tint
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: button.isArmed ? "Confirmer" : button.modelData.label
                    font.pixelSize: 12
                    color: button.tint
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!button.isArmed) {
                        row.armed = button.modelData.verb;
                        disarm.restart();
                        return;
                    }
                    row.armed = "";
                    if (row.ctx?.preview ?? true) console.log("Greeter (aperçu): " + button.modelData.verb);
                    else proc.exec(["systemctl", button.modelData.verb]);
                }
            }
        }
    }
}
