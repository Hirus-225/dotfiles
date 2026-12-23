import Quickshell
import Quickshell.Widgets
import QtQuick
import qs

SettingsPage {
    id: root

    Component.onCompleted: Launcher.refreshWallpapers()

    SettingsGroup {
        hint: "Les couleurs de la barre, des fenêtres et du terminal sont tirées de l'image choisie."
        SettingRow {
            label: "Dossier des images"
            detail: Launcher.wallpaperDir.replace(Quickshell.env("HOME"), "~")
            SettingButton { text: "Actualiser"; onClicked: Launcher.refreshWallpapers() }
            SettingButton {
                text: "Ouvrir"
                onClicked: Quickshell.execDetached(["xdg-open", Launcher.wallpaperDir])
            }
        }
    }

    Grid {
        id: grid
        width: parent.width
        columns: width < 480 ? 2 : 3
        spacing: 14

        Repeater {
            model: Launcher.wallpapers

            Item {
                id: cell
                required property var modelData
                readonly property bool current: modelData.path === Launcher.currentWallpaper

                width: (grid.width - (grid.columns - 1) * grid.spacing) / grid.columns
                height: thumb.height + 24
                activeFocusOnTab: true
                Keys.onReturnPressed: Launcher.setWallpaper(modelData.path)
                Keys.onSpacePressed: Launcher.setWallpaper(modelData.path)

                ClippingRectangle {
                    id: thumb
                    width: parent.width
                    height: width * 10 / 16
                    radius: 10
                    color: Theme.fgSurface
                    Image {
                        anchors.fill: parent
                        source: "file://" + cell.modelData.path
                        sourceSize.width: 460   // décodée à la taille de la miniature
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                Rectangle {
                    anchors.fill: thumb
                    radius: thumb.radius
                    color: "transparent"
                    border.width: cell.current ? 3 : cell.activeFocus || cellHover.hovered ? 2 : 0
                    border.color: cell.current ? Theme.accent : Theme.fgSecondary
                }
                StyledText {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: cell.modelData.name
                    font.pixelSize: Theme.fontSize - 2
                    color: cell.current ? Theme.fg : Theme.fgSecondary
                }
                HoverHandler { id: cellHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (!cell.current) Launcher.setWallpaper(cell.modelData.path) }
            }
        }
    }

    StyledText {
        visible: Launcher.wallpapers.length === 0
        text: "Aucune image dans ce dossier"
        color: Theme.fgDim
    }
}
