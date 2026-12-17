import Quickshell.Wayland
import QtQuick

// Le centre de contrôle. Fenêtre, fermeture au clic extérieur, silhouette et
// animation de hauteur : voir Popup.qml. Ce fichier ne fixe que la place de la
// bulle (à droite, sous la bulle de connectivité) et son contenu.
Popup {
    id: root

    // Le namespace rend la surface identifiable dans `hyprctl layers`.
    WlrLayershell.namespace: "quickshell-controlcenter"

    // 340 px de large, collée au bord droit. La hauteur suit le contenu : le
    // panneau grandit quand un menu se déplie, plutôt que d'être une boîte à
    // moitié vide en attendant.
    bubbleWidth: 340
    bubbleHeight: content.implicitHeight + 2 * content.anchors.margins
    bubbleX: root.width - bubble.width - 8   // aligné sur la dernière pastille de la barre

    // Prise et restitution du compteur de Services. Les deux sont pilotées par
    // le cycle de vie de l'objet, lui-même piloté par le LazyLoader : il
    // n'existe aucun chemin où le panneau vit sans avoir acquis, ni où il est
    // détruit sans avoir rendu.
    Component.onCompleted: Services.acquire()
    Component.onDestruction: Services.release()

    // --- Menu déplié --------------------------------------------------------
    // `expanded` est l'INTENTION (ce sur quoi on a cliqué), `shown` est la
    // réalité (ce qui a encore un sens à afficher). Même découpage que
    // toggleState / shown / face dans Toggle.qml, et pour la même raison :
    // sans lui, couper le Bluetooth pendant que son menu est ouvert laisserait
    // une liste d'appareils inconnectables sous un chevron retourné.
    //
    // Un seul menu à la fois, par construction : c'est une chaîne, pas deux
    // booléens. Deux menus ouverts, ce serait deux listes empilées dans une
    // bulle de 340 px — et, quand le Wi-Fi arrivera, un scan que rien
    // n'obligerait à s'arrêter en ouvrant l'autre.
    property string expanded: ""

    // Une tuile de statistique (rangée CPU / mémoire / température).
    component Stat: Rectangle {
        id: stat

        property string glyph
        property string value

        width: statRow.cell
        height: 32
        radius: 10
        color: Theme.fgSurface

        Row {
            anchors.centerIn: parent
            spacing: 8

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: stat.glyph
                color: Theme.accent
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: stat.value
            }
        }
    }

    readonly property string shown:
          root.expanded === "bt"   && Services.btAvailable   && Services.btEnabled   ? "bt"
        : root.expanded === "wifi" && Services.wifiAvailable && Services.wifiEnabled ? "wifi"
                                                                                     : ""

    function toggleMenu(name: string): void {
        root.expanded = (root.expanded === name) ? "" : name;
    }

    Column {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16

        spacing: 12

        // Lecteur multimédia, seulement quand il y en a un. Loader et pas
        // `visible` : la carte n'existe pas sans lecteur, et ne compte donc
        // pas comme spectateur de Media (rafraîchissement de la position).
        Loader {
            width: parent.width
            active: Media.active
            visible: active
            sourceComponent: Component { MediaCard {} }
        }

        // `active` est le point de garde unique de chaque service, celui
        // que Services.qml a rendu possible : à la toute première ouverture
        // après un démarrage, audio et brightnessReady sont encore vides
        // pendant ~27 ms. Le slider s'affiche éteint puis s'allume, sans
        // rien lever.
        Slider {
            width: parent.width

            active: Services.audio !== null
            value: Services.audio?.volume ?? 0
            icon: Services.audio?.muted ? "\u{F0581}" : "\u{F057E}"

            iconClickable: true

            onMoved: v => Services.setVolume(v)
            onIconClicked: Services.toggleMute()
        }

        Slider {
            width: parent.width

            active: Services.brightnessReady
            value: Services.brightness
            icon: "\u{F00DF}"

            onMoved: v => Services.setBrightness(v)
        }

        // Les trois traductions ci-dessous ont volontairement la même
        // forme, alors que les trois sources n'ont pas la même nature.
        // C'est Services.qml qui absorbe l'asymétrie ; ici on ne fait que
        // choisir parmi quatre états. La seule différence visible est que
        // le Wi-Fi n'a pas de cas Busy : NetworkManager n'expose aucun état
        // transitoire, et sa correction dure ~15 ms — moins d'une frame.
        Row {
            id: toggles

            width: parent.width
            spacing: 10

            readonly property real cell: (width - 2 * spacing) / 3

            Toggle {
                width: toggles.cell

                icon: "\u{F1EB}"
                toggleState: !Services.wifiAvailable ? Toggle.State.Unavailable
                           : Services.wifiEnabled    ? Toggle.State.On
                                                     : Toggle.State.Off

                expandable: true
                expanded: root.shown === "wifi"

                onToggled: Services.setWifi(!Services.wifiEnabled)
                onExpandRequested: root.toggleMenu("wifi")
            }

            Toggle {
                width: toggles.cell

                icon: "\u{F293}"
                toggleState: !Services.btAvailable ? Toggle.State.Unavailable
                           : Services.btBusy       ? Toggle.State.Busy
                           : Services.btEnabled    ? Toggle.State.On
                                                   : Toggle.State.Off

                expandable: true
                expanded: root.shown === "bt"

                onToggled: Services.setBluetooth(!Services.btEnabled)
                onExpandRequested: root.toggleMenu("bt")
            }

            Toggle {
                width: toggles.cell

                icon: "\u{F1F6}"
                toggleState: Notifs.dnd ? Toggle.State.On : Toggle.State.Off

                onToggled: Notifs.setDnd(!Notifs.dnd)
            }
        }

        // Seconde rangée : ce qui ne touche pas à une radio. Même grille de
        // trois cellules que la première, pour que les tuiles s'alignent.
        Row {
            id: toggles2

            width: parent.width
            spacing: 10

            readonly property real cell: (width - 2 * spacing) / 3

            // Caféine : pas d'extinction d'écran ni de verrouillage auto.
            Toggle {
                width: toggles2.cell

                icon: Glyphs.caffeine
                toggleState: Services.caffeine ? Toggle.State.On : Toggle.State.Off

                onToggled: Services.caffeine = !Services.caffeine
            }

            // Veilleuse (hyprsunset). Indisponible tant qu'il n'est pas installé.
            Toggle {
                width: toggles2.cell

                icon: Glyphs.nightLight
                toggleState: !Services.nightLightAvailable ? Toggle.State.Unavailable
                           : Services.nightLight           ? Toggle.State.On
                                                           : Toggle.State.Off

                onToggled: Services.nightLight = !Services.nightLight
            }

            // Profil d'énergie : un clic passe au suivant. « Équilibré » est
            // l'état normal, affiché éteint ; les deux autres s'allument.
            Toggle {
                width: toggles2.cell

                icon: Glyphs.powerProfiles[Services.powerProfile] ?? Glyphs.powerProfiles[1]
                toggleState: Services.powerProfile === 1 ? Toggle.State.Off : Toggle.State.On

                onToggled: Services.cyclePowerProfile()
            }
        }

        // Le menu est un ENFANT du panneau, pas une fenêtre à part. C'est
        // ce qui donne sa garantie de cycle de vie : détruire le panneau
        // détruit le menu, sans qu'aucun code n'ait à s'en souvenir.
        // Mesuré (sonde de cycle de vie) — panneau fermé menu ouvert, les
        // deux Component.onDestruction se déclenchent, le parent d'abord.
        //
        // `visible: active` n'est pas cosmétique : une Column exclut de sa
        // hauteur les enfants invisibles, mais compte l'espacement d'un
        // enfant visible de hauteur nulle. Sans ça, le panneau garderait
        // 12 px de vide sous les toggles, menu fermé.
        Loader {
            width: parent.width

            active: root.shown === "bt"
            visible: active

            sourceComponent: Component { BluetoothMenu {} }
        }

        // Deux Loaders et pas un seul dont on changerait le
        // sourceComponent : passer d'un menu à l'autre doit DÉTRUIRE le
        // premier, pas le remplacer en douceur. C'est cette destruction qui
        // rend le bail de scan du Wi-Fi. Un Loader partagé laisserait à
        // Quickshell le choix de l'ordre entre la construction du nouveau
        // et la destruction de l'ancien.
        Loader {
            width: parent.width

            active: root.shown === "wifi"
            visible: active

            sourceComponent: Component { WifiMenu {} }
        }

        // Charge de la machine, mesurée seulement pendant que ce panneau
        // est ouvert (Services.active). « — » avant la première mesure.
        Row {
            id: statRow

            width: parent.width
            spacing: 10

            readonly property real cell: (width - 2 * spacing) / 3

            Stat {
                glyph: Glyphs.cpu
                value: Services.cpuUsage < 0 ? "—" : Math.round(Services.cpuUsage * 100) + " %"
            }
            Stat {
                glyph: Glyphs.memory
                value: Services.memUsage < 0 ? "—" : Math.round(Services.memUsage * 100) + " %"
            }
            Stat {
                glyph: Glyphs.temperature
                value: Services.cpuTemp < 0 ? "—" : Services.cpuTemp + " °C"
            }
        }

        // Vers l'onglet Paramètres du lanceur (audio, écrans, énergie) : les
        // réglages rares, qui n'ont pas leur place dans ce panneau rapide.
        Item {
            width: parent.width
            height: 28

            // À gauche : la batterie en clair (pourcentage + temps estimé).
            // La pastille de la barre n'a pas la place pour le temps restant.
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                visible: Services.batteryReady

                Battery { anchors.verticalCenter: parent.verticalCenter }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: Services.batteryTimeText
                    color: Theme.fgSecondary
                }
            }

            Rectangle {
                id: settingsLink

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: settingsRow.implicitWidth + 20
                height: parent.height
                radius: height / 2
                color: settingsHover.hovered ? Theme.fgHover : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Row {
                    id: settingsRow
                    anchors.centerIn: parent
                    spacing: 8

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0493}"   // md-cog
                        color: Theme.fgSecondary
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Paramètres"
                        color: settingsHover.hovered ? Theme.fg : Theme.fgSecondary
                    }
                }

                HoverHandler { id: settingsHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        root.close();
                        Launcher.show("settings");
                    }
                }
            }
        }
    }
}
