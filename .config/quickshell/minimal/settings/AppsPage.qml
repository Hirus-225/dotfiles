import Quickshell
import Quickshell.Io
import QtQuick
import qs

// Applications par défaut, par les outils freedesktop : `gio mime` liste les
// candidats, xdg-mime enregistre (~/.config/mimeapps.list).
SettingsPage {
    id: root

    readonly property var kinds: [
        { id: "browser", label: "Navigateur web", icon: "\u{F059F}", types: ["x-scheme-handler/https", "x-scheme-handler/http", "text/html"] },
        { id: "mail", label: "Courrier", icon: "\u{F01EE}", types: ["x-scheme-handler/mailto"] },
        { id: "files", label: "Fichiers", icon: "\u{F024B}", types: ["inode/directory"] },
        { id: "text", label: "Texte", icon: "\u{F0219}", types: ["text/plain"] },
        { id: "pdf", label: "PDF", icon: "\u{F0226}", types: ["application/pdf"] },
        { id: "image", label: "Images", icon: "\u{F02E9}", types: ["image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/tiff", "image/svg+xml"] },
        { id: "video", label: "Vidéos", icon: "\u{F0381}", types: ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo"] },
        { id: "audio", label: "Musique", icon: "\u{F075A}", types: ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"] }
    ]

    // { browser: { current: "zen.desktop", apps: ["zen.desktop", …] } }
    property var found: ({})

    function appName(id: string): string {
        const short_ = id.replace(/\.desktop$/, "");
        return DesktopEntries.byId(short_)?.name || short_;
    }

    SettingsGroup {
        title: "Applications par défaut"
        Repeater {
            model: root.kinds
            SettingRow {
                id: kind
                required property var modelData
                readonly property var info: root.found[modelData.id] ?? { current: "", apps: [] }
                label: modelData.label
                icon: modelData.icon
                SettingSelect {
                    options: kind.info.apps.map(a => root.appName(a))
                    current: kind.info.apps.indexOf(kind.info.current)
                    fallback: "Aucune"
                    onPicked: i => {
                        if (write.running) return;
                        write.command = ["xdg-mime", "default", kind.info.apps[i]].concat(kind.modelData.types);
                        write.running = true;
                    }
                }
            }
        }
    }

    Process { id: write; onExited: list.running = true }

    Process {
        id: list
        running: true
        // `gio mime` n'interroge qu'un type : le premier de chaque famille.
        command: ["sh", "-c", 'for t; do echo "@@$t"; LC_ALL=C gio mime "$t"; done', "sh"]
            .concat(root.kinds.map(k => k.types[0]))
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                let kind = null;
                for (const line of text.split("\n")) {
                    if (line.startsWith("@@")) {
                        const id = root.kinds.find(k => k.types[0] === line.slice(2)).id;
                        kind = out[id] = { current: "", apps: [] };
                    } else if (kind && line.startsWith("Default application")) {
                        kind.current = line.slice(line.lastIndexOf(" ") + 1);
                    } else if (kind && line.startsWith("\t") && kind.apps.indexOf(line.trim()) === -1) {
                        kind.apps.push(line.trim());
                    }
                }
                root.found = out;
            }
        }
    }
}
