import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import QtQuick

// Une notification : image ou icône, application, heure, titre, texte,
// boutons d'action, fermeture. Partagée par les bulles (NotificationToasts)
// et le centre de notifications (NotificationCenter) : `compact` limite le
// texte à 3 lignes dans les bulles.
//
// Clic sur la carte = action par défaut (Notifs.activate), croix = effacer.
Rectangle {
    id: root

    required property var notification
    property bool compact: false

    // Une bulle se pose sur le fond d'écran : elle porte son propre fond
    // opaque. Dans le centre, la carte est posée sur la bulle : fond léger.
    property bool floating: false

    readonly property bool critical: root.notification?.urgency === NotificationUrgency.Critical

    // `image` peut être une vraie image (pochette, avatar, capture) ou un NOM
    // d'icône déguisé (« image://icon/battery-caution », ce que donne
    // notify-send -i). Le second cas passe par le thème d'icônes comme les
    // applications : une icône absente du thème donnerait un damier.
    readonly property string rawImage: root.notification?.image ?? ""
    readonly property bool imageIsIcon: root.rawImage.startsWith("image://icon/")
    readonly property string image: root.imageIsIcon ? "" : root.rawImage

    readonly property string icon: {
        const n = root.notification;
        if (!n) return "";
        const named = root.imageIsIcon ? root.rawImage.slice("image://icon/".length) : "";
        return AppIcons.forIcon(named)
            || AppIcons.forIcon(n.appIcon)
            || AppIcons.forApp(n.desktopEntry || n.appName || "");
    }

    readonly property var actions:
        (root.notification?.actions ?? []).filter(a => a.identifier !== "default" && a.text !== "")

    implicitHeight: Math.max(body.implicitHeight, visual.height) + 24
    radius: 12
    color: root.floating ? Theme.surfaceRaised
         : hover.hovered ? Theme.fgHover
                         : Theme.fgSurface
    border.width: root.floating || root.critical ? 1 : 0
    border.color: root.critical ? Theme.alert : Theme.border

    Behavior on color { ColorAnimation { duration: 120 } }

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (!root.floating) return;
            if (hovered) Notifs.hold(root.notification);
            else Notifs.release(root.notification);
        }
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: Notifs.activate(root.notification)
    }
    // Clic du milieu ou droit : effacer, comme la croix.
    TapHandler {
        acceptedButtons: Qt.MiddleButton | Qt.RightButton
        onTapped: Notifs.dismiss(root.notification)
    }

    // --- Visuel à gauche : image de la notification, sinon icône de l'app ----
    ClippingRectangle {
        id: visual

        x: 12
        y: 12
        width: 36
        height: 36
        radius: root.image !== "" ? 8 : 0
        color: "transparent"

        Image {
            anchors.fill: parent
            visible: root.image !== "" && status === Image.Ready
            source: root.image
            sourceSize.width: 72
            sourceSize.height: 72
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        IconImage {
            anchors.centerIn: parent
            implicitSize: 32
            visible: root.image === "" && root.icon !== ""
            source: root.icon
            asynchronous: true
        }

        StyledText {
            anchors.centerIn: parent
            visible: root.image === "" && root.icon === ""
            text: Notifs.fallbackGlyph
            font.pixelSize: 22
            color: root.critical ? Theme.alert : Theme.accent
        }
    }

    // --- Texte ----------------------------------------------------------------
    Column {
        id: body

        anchors.left: visual.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: 12
        spacing: 3

        // Application · heure ................................. ×
        Item {
            width: parent.width
            height: closeButton.height

            StyledText {
                anchors.left: parent.left
                anchors.right: closeButton.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSize - 2
                color: Theme.fgSecondary
                text: {
                    const n = root.notification;
                    const app = n?.appName || "Notification";
                    const t = n ? Notifs.timeText(n) : "";
                    return t ? app + "  ·  " + t : app;
                }
            }

            Rectangle {
                id: closeButton

                anchors.right: parent.right
                width: 20
                height: 20
                radius: 10
                color: closeHover.hovered ? Theme.fgHover : "transparent"

                StyledText {
                    anchors.centerIn: parent
                    text: "\u{F0156}"   // md-close
                    font.pixelSize: Theme.fontSize - 1
                    color: closeHover.hovered ? Theme.fg : Theme.fgSecondary
                }

                HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Notifs.dismiss(root.notification) }
            }
        }

        StyledText {
            width: parent.width
            visible: text !== ""
            text: root.notification?.summary ?? ""
            font.bold: true
            elide: Text.ElideRight
            color: root.critical ? Theme.alert : Theme.fg
        }

        StyledText {
            width: parent.width
            visible: text !== ""
            text: root.notification?.body ?? ""
            // Le protocole autorise un sous-ensemble de HTML (<b>, <i>, <a>…).
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: root.compact ? 3 : 8
            elide: Text.ElideRight
            color: Theme.fgSecondary
            linkColor: Theme.accent
            onLinkActivated: link => Qt.openUrlExternally(link)
        }

        // Boutons d'action (« Répondre », « Ouvrir », « Ignorer »…).
        Flow {
            width: parent.width
            visible: root.actions.length > 0
            spacing: 6
            topPadding: 4

            Repeater {
                model: root.actions

                Rectangle {
                    id: actionButton

                    required property var modelData

                    width: actionLabel.implicitWidth + 24
                    height: 26
                    radius: 13
                    color: actionHover.hovered ? Theme.accent : Theme.fgLine
                    Behavior on color { ColorAnimation { duration: 120 } }

                    StyledText {
                        id: actionLabel
                        anchors.centerIn: parent
                        text: actionButton.modelData.text
                        font.pixelSize: Theme.fontSize - 1
                        color: actionHover.hovered ? Theme.accentFg : Theme.fg
                    }

                    HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Notifs.invoke(root.notification, actionButton.modelData) }
                }
            }
        }
    }
}
