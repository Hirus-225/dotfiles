import Quickshell.Wayland
import QtQuick

// Le centre de contrôle. Fenêtre, fermeture au clic extérieur, silhouette et
// animation de hauteur : voir Popup.qml. Ce fichier ne fixe que la place de la
// bulle (à droite, sous la bulle de connectivité) et son contenu.
Popup {
    id: root

    // Le namespace rend la surface identifiable dans `hyprctl layers`.
    WlrLayershell.namespace: "quickshell-controlcenter"

    // 360 px de large, collée au bord droit. La hauteur suit le contenu : le
    // panneau grandit quand un menu se déplie, plutôt que d'être une boîte à
    // moitié vide en attendant.
    bubbleWidth: 360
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
    // bulle de 360 px — et, quand le Wi-Fi arrivera, un scan que rien
    // n'obligerait à s'arrêter en ouvrant l'autre.
    property string expanded: ""

    // Une mesure (CPU, mémoire, température). Sans fond, à l'inverse des
    // boutons au-dessus : elle informe, elle ne se clique pas.
    component Stat: Column {
        id: stat

        property string glyph
        property string name
        property string value
        property real level: 0          // [0, 1], remplissage de la jauge
        property bool hot: false        // passe en couleur d'alerte

        width: statRow.cell
        spacing: 6

        Item {
            width: parent.width
            height: statName.implicitHeight

            StyledText {
                id: statName
                anchors.left: parent.left
                text: stat.glyph + " " + stat.name
                color: Theme.fgSecondary
                font.pixelSize: Theme.fontSize - 2
            }
            StyledText {
                anchors.right: parent.right
                text: stat.value
                color: stat.hot ? Theme.alert : Theme.fg
                font.pixelSize: Theme.fontSize - 2
            }
        }

        Gauge {
            width: parent.width
            value: stat.level
            tint: stat.hot ? Theme.alert : Theme.accent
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

        // --- En-tête : batterie et lien vers les réglages --------------------
        Item {
            width: parent.width
            height: 40

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                visible: Services.batteryReady

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Services.batteryPct + " %"
                    color: Services.batteryLow ? Theme.alert : Theme.fg
                    font.pixelSize: 28
                    font.bold: true
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    StyledText {
                        text: Services.usingBattery    ? "Sur batterie"
                            : Services.batteryCharging ? "En charge"
                                                       : "Sur secteur"
                        font.pixelSize: Theme.fontSize - 1
                    }
                    // Vide tant qu'UPower n'a pas d'estimation.
                    StyledText {
                        visible: text !== ""
                        text: Services.batteryTimeText
                        color: Theme.fgSecondary
                        font.pixelSize: Theme.fontSize - 2
                    }
                }
            }

            // Vers l'onglet Paramètres du lanceur (audio, écrans, énergie) :
            // les réglages rares, qui n'ont pas leur place dans ce panneau.
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                radius: width / 2
                color: settingsHover.hovered ? Theme.fgHover : Theme.fgSurface
                Behavior on color { ColorAnimation { duration: 120 } }

                StyledText {
                    anchors.centerIn: parent
                    text: "\u{F0493}"   // md-cog
                    font.pixelSize: Theme.fontSize + 3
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

        Gauge {
            visible: Services.batteryReady
            width: parent.width
            value: Services.batteryPct / 100
            tint: Services.batteryLow ? Theme.alert : Theme.accent
        }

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
        LabeledSlider {
            width: parent.width

            readonly property int pct: Math.round((Services.audio?.volume ?? 0) * 100)
            readonly property bool muted: Services.audio?.muted ?? false

            label: !Services.audio ? "—" : muted ? "Muet" : pct + " %"

            slider.active: Services.audio !== null
            slider.value: Services.audio?.volume ?? 0
            slider.icon: Glyphs.volume(Services.audio !== null, muted, pct)
            slider.iconClickable: true
            slider.onMoved: v => Services.setVolume(v)
            slider.onIconClicked: Services.toggleMute()
        }

        LabeledSlider {
            width: parent.width

            label: Services.brightnessReady ? Math.round(Services.brightness * 100) + " %" : "—"

            slider.active: Services.brightnessReady
            slider.value: Services.brightness
            slider.icon: Glyphs.brightness
            slider.onMoved: v => Services.setBrightness(v)
        }

        // Les deux radios, en tuiles : elles ont un état à nommer.
        //
        // Les traductions d'état ont volontairement la même
        // forme, alors que les sources n'ont pas la même nature.
        // C'est Services.qml qui absorbe l'asymétrie ; ici on ne fait que
        // choisir parmi quatre états. La seule différence visible est que
        // le Wi-Fi n'a pas de cas Busy : NetworkManager n'expose aucun état
        // transitoire, et sa correction dure ~15 ms — moins d'une frame.
        Row {
            id: toggles

            width: parent.width
            spacing: 10

            readonly property real cell: (width - spacing) / 2

            Toggle {
                width: toggles.cell

                icon: "\u{F1EB}"
                title: "Wi-Fi"
                detail: !Services.wifiAvailable ? "Indisponible"
                      : !Services.wifiEnabled   ? "Désactivé"
                      : Services.wifiConnected  ? Services.wifiConnected.name || "Réseau masqué"
                                                : "Non connecté"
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

                readonly property var linked: Services.btDevices.filter(d => d.connected)

                icon: "\u{F293}"
                title: "Bluetooth"
                detail: !Services.btAvailable ? "Indisponible"
                      : Services.btBusy       ? "Patientez…"
                      : !Services.btEnabled   ? "Désactivé"
                      : linked.length === 0   ? "Activé"
                      : linked.length === 1   ? linked[0].name
                                              : linked.length + " appareils"
                toggleState: !Services.btAvailable ? Toggle.State.Unavailable
                           : Services.btBusy       ? Toggle.State.Busy
                           : Services.btEnabled    ? Toggle.State.On
                                                   : Toggle.State.Off

                expandable: true
                expanded: root.shown === "bt"

                onToggled: Services.setBluetooth(!Services.btEnabled)
                onExpandRequested: root.toggleMenu("bt")
            }
        }

        // Seconde rangée : ce qui ne touche pas à une radio, en pastilles
        // légendées. Les légendes tiennent en 12 caractères, la largeur d'une
        // cellule.
        Row {
            id: toggles2

            width: parent.width
            spacing: 10

            readonly property real cell: (width - 3 * spacing) / 4

            // Ne pas déranger.
            Toggle {
                width: toggles2.cell

                icon: "\u{F1F6}"
                caption: "Silence"
                toggleState: Notifs.dnd ? Toggle.State.On : Toggle.State.Off

                onToggled: Notifs.setDnd(!Notifs.dnd)
            }

            // Caféine : pas d'extinction d'écran ni de verrouillage auto.
            Toggle {
                width: toggles2.cell

                icon: Glyphs.caffeine
                caption: "Anti-veille"
                toggleState: Services.caffeine ? Toggle.State.On : Toggle.State.Off

                onToggled: Services.caffeine = !Services.caffeine
            }

            // Veilleuse (hyprsunset). Indisponible tant qu'il n'est pas installé.
            Toggle {
                width: toggles2.cell

                icon: Glyphs.nightLight
                caption: "Nuit"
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
                caption: ["Économie", "Équilibré", "Performance"][Services.powerProfile] ?? "Équilibré"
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
            spacing: 16

            readonly property real cell: (width - 2 * spacing) / 3

            Stat {
                glyph: Glyphs.cpu
                name: "CPU"
                value: Services.cpuUsage < 0 ? "—" : Math.round(Services.cpuUsage * 100) + " %"
                level: Services.cpuUsage
                hot: Services.cpuUsage >= 0.9
            }
            Stat {
                glyph: Glyphs.memory
                name: "RAM"
                value: Services.memUsage < 0 ? "—" : Math.round(Services.memUsage * 100) + " %"
                level: Services.memUsage
                hot: Services.memUsage >= 0.9
            }
            // Jauge de 30 à 100 °C : en dessous, aucun processeur allumé.
            Stat {
                glyph: Glyphs.temperature
                name: "Temp"
                value: Services.cpuTemp < 0 ? "—" : Services.cpuTemp + " °C"
                level: (Services.cpuTemp - 30) / 70
                hot: Services.cpuTemp >= 85
            }
        }
    }
}
