import Quickshell
import Quickshell.Io
import QtQuick
import qs

// Par timedatectl ; les changements passent par polkit, dont l'agent demande
// le mot de passe. L'état est relu ensuite : un refus se voit donc.
SettingsPage {
    id: root

    property var zones: []
    property string zone: ""
    property bool ntp: false
    property bool canNtp: false

    function run(args): void {
        if (write.running) return;
        write.command = ["timedatectl"].concat(args);
        write.running = true;
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    SettingsGroup {
        SettingRow {
            label: Qt.locale("fr_FR").toString(clock.date, "dddd d MMMM yyyy")
            icon: "\u{F0954}"
            StyledText {
                text: Qt.formatTime(clock.date, "HH:mm")
                font.pixelSize: Theme.fontSize + 9
                font.bold: true
            }
        }
    }
    SettingsGroup {
        hint: "Le mot de passe administrateur est demandé pour changer ces réglages."
        SettingRow {
            label: "Heure automatique"
            detail: "Synchronisée par Internet"
            available: root.canNtp
            SettingSwitch {
                checked: root.ntp
                onToggled: root.run(["set-ntp", root.ntp ? "false" : "true"])
            }
        }
        SettingRow {
            label: "Fuseau horaire"
            SettingSelect {
                options: root.zones
                current: root.zones.indexOf(root.zone)
                fallback: root.zone
                onPicked: i => root.run(["set-timezone", root.zones[i]])
            }
        }
    }

    Process { id: write; onExited: read.running = true }
    Process {
        id: read
        running: true
        command: ["timedatectl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.zone = /^Timezone=(.*)$/m.exec(text)?.[1] ?? "";
                root.ntp = /^NTP=yes$/m.test(text);
                root.canNtp = /^CanNTP=yes$/m.test(text);
            }
        }
    }
    Process {
        running: true
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: root.zones = text.trim().split("\n") }
    }
}
