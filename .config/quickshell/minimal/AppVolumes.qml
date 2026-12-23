import Quickshell.Services.Pipewire
import QtQuick

// Suit les flux de lecture des applications tant qu'il existe : sans
// PwObjectTracker, ni leur volume ni leur nom ne sont remplis (Services, §S3).
Item {
    id: root

    readonly property var streams: Services.audioStreams()

    function label(n): string {
        return n.properties["application.name"] || n.description || n.name;
    }

    visible: false
    PwObjectTracker { objects: root.streams }
}
