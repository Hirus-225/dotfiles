import QtQuick
import qs

SettingsPage {
    id: root

    readonly property var sinks: Services.audioDevices(true)
    readonly property var sources: Services.audioDevices(false)

    Component.onCompleted: Services.micAcquire()
    Component.onDestruction: Services.micRelease()

    AppVolumes { id: apps }

    SettingsGroup {
        title: "Sortie"
        SettingRow {
            label: "Périphérique"
            SettingSelect {
                options: root.sinks.map(n => Services.nodeLabel(n))
                current: root.sinks.indexOf(Services.sink)
                onPicked: i => Services.setDefaultSink(root.sinks[i])
            }
        }
        SettingRow {
            label: "Volume"
            available: Services.audio !== null
            SettingSlider {
                value: Services.audio?.volume ?? 0
                label: Math.round(value * 100) + " %"
                onMoved: v => Services.setVolume(v)
            }
        }
        SettingRow {
            label: "Couper le son"
            available: Services.audio !== null
            SettingSwitch {
                checked: Services.audio?.muted ?? false
                onToggled: Services.toggleMute()
            }
        }
    }

    SettingsGroup {
        title: "Entrée"
        SettingRow {
            label: "Périphérique"
            SettingSelect {
                options: root.sources.map(n => Services.nodeLabel(n))
                current: root.sources.indexOf(Services.mic)
                onPicked: i => Services.setDefaultSource(root.sources[i])
            }
        }
        SettingRow {
            label: "Volume du micro"
            available: Services.micAudio !== null
            SettingSlider {
                value: Services.micAudio?.volume ?? 0
                label: Math.round(value * 100) + " %"
                onMoved: v => Services.setMicVolume(v)
            }
        }
        SettingRow {
            label: "Couper le micro"
            available: Services.micAudio !== null
            SettingSwitch {
                checked: Services.micAudio?.muted ?? false
                onToggled: Services.setMicMuted(!(Services.micAudio?.muted ?? false))
            }
        }
    }

    SettingsGroup {
        title: "Applications"
        SettingRow {
            visible: apps.streams.length === 0
            label: "Aucune application ne joue de son"
        }
        Repeater {
            model: apps.streams
            SettingRow {
                id: app
                required property var modelData
                readonly property var audio: modelData.audio
                label: apps.label(modelData)
                available: audio !== null
                SettingSlider {
                    value: app.audio?.volume ?? 0
                    label: app.audio?.muted ? "Muet" : Math.round(value * 100) + " %"
                    onMoved: v => { app.audio.volume = v; app.audio.muted = false; }
                }
            }
        }
    }
}
