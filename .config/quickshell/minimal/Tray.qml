import Quickshell
import QtQuick

// Tiroir de tray, dans la barre. Un chevron toujours visible ; le reste des
// items n'existe que déplié.
//
// Ce module ne connaît pas sa place dans la barre : aucun `anchors` ici, il
// n'expose qu'une taille implicite. C'est Bar.qml qui l'ancre, comme pour
// Connectivity et Battery.
//
// Il ne connaît pas non plus le service : il lit Services.trayItems et
// Services.trayAttention, jamais Quickshell.Services.SystemTray. Le seul
// import Quickshell de ce fichier sert à QsWindow (pour ouvrir le menu) et à
// Quickshell.hasThemeIcon (pour détecter une icône absente) — deux fonctions
// du cœur, pas un service.
//
// Tiroir vide : vérifier d'abord le bus (qui s'est enregistré auprès du
// watcher ?) avant le QML — commande dans NOTES-mesures.md §S7.
//
// Pas d'animation de largeur, volontairement : le contenu est détruit au
// repli, il n'y a rien à faire glisser (§T1). Seul le chevron tourne.
Item {
    id: root

    property bool expanded: false

    // Le module ne sait pas ouvrir de fenêtre, il demande. Même découpage que
    // Clock et Connectivity, qui émettent `clicked` sans jamais nommer la
    // surface qui s'ouvre : c'est Bar.qml qui décide, et c'est Bar.qml qui
    // tient toutes les fenêtres de la config.
    //
    // anchorX est le centre de la cellule cliquée en coordonnées de la barre.
    // C'est une MESURE, pas un placement : le module dit où il est, pas où le
    // menu doit se poser.
    signal menuRequested(var trayItem, real anchorX)

    readonly property var items: Services.trayItems

    // Les items en alerte sortent du tiroir : ils restent affichés replié.
    // Un tiroir qui avale les alertes est une machine à les rater.
    readonly property var alerts:
        root.items.filter(i => i.status === Services.trayAttention)

    // Cible de clic, pas taille de dessin. 26 px parce que la machine se
    // pilote au pavé tactile : viser 22 px à la main y est un exercice.
    readonly property int cellSize: 26
    readonly property int iconSize: 22

    // Hauteur commune à toutes les pastilles de la barre (Theme.pillHeight) :
    // elles sont côte à côte, deux hauteurs différentes se verraient.
    readonly property int pillHeight: Theme.pillHeight

    implicitWidth: row.implicitWidth + 8
    implicitHeight: root.pillHeight

    Rectangle {
        id: pill

        anchors.fill: parent
        radius: height / 2
        color: Theme.pillColor
    }

    // spacing: 0 volontairement. Chaque cellule fait 26 px pour une icône de
    // 22 : elle porte déjà 2 px de gouttière de chaque côté, donc 4 px entre
    // deux icônes voisines, ce qui suffit au pavé tactile. Un spacing en plus
    // s'ajouterait aussi autour du Loader replié — un Row compte l'espacement
    // d'un enfant de largeur nulle — et la pastille grandirait sans que rien
    // n'apparaisse.
    Row {
        id: row

        anchors.centerIn: parent
        spacing: 0

        // Le contenu du tiroir n'existe pas replié : rien n'est construit,
        // aucune icône chargée, aucune MouseArea à l'écoute.
        //
        // Loader (QtQuick) et non LazyLoader : ce dernier n'entre pas dans
        // l'arbre visuel d'un Row (§T2).
        //
        // La largeur explicite contourne un BUG DE QQuickLoader : déchargé, il
        // garde la taille implicite du dernier item, et la pastille restait
        // large et vide après le repli. Visible seulement à l'aller-retour
        // (§T3). Le Row se sert de `width`, c'est donc `width` qu'on force.
        Loader {
            active: root.expanded

            width: root.expanded ? implicitWidth : 0

            sourceComponent: Row {
                spacing: 0

                Repeater {
                    model: root.items
                    delegate: trayCell
                }
            }
        }

        // Les alertes, hors tiroir. Modèle vide quand le tiroir est ouvert :
        // sinon l'item en alerte serait dessiné deux fois, ici et dans le
        // tiroir.
        Repeater {
            model: root.expanded ? [] : root.alerts
            delegate: trayCell
        }

        // Le chevron. Toujours là, y compris tiroir vide — atténué, pas
        // absent : un module qui disparaît quand il n'a rien à dire se
        // confond avec un module cassé.
        //
        // Il reste cliquable dans ce cas. La rotation est alors la seule
        // réponse visible, et c'est le but : elle prouve que le module est
        // vivant et que le tray est simplement vide.
        Item {
            implicitWidth: root.cellSize
            implicitHeight: root.cellSize

            StyledText {
                anchors.centerIn: parent

                // md-chevron_left. Codepoint VÉRIFIÉ au rendu, pas de
                // mémoire : F0140 est chevron_down, F0141 chevron_left,
                // F0142 chevron_right, F0143 chevron_up.
                //
                // Il pointe à gauche replié parce que le tiroir s'ouvre vers
                // la gauche — le module est ancré à droite dans la barre, sa
                // largeur croît donc de ce côté. Déplié, la rotation le
                // renvoie vers la droite : « repousse tout ça ».
                text: "\u{F0141}"

                // Trois niveaux, même langage que le tint() de Connectivity :
                // rien à montrer / replié / ouvert.
                color: root.items.length === 0
                       ? Theme.fgFaint
                       : root.expanded ? Theme.accent : Theme.fg

                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Behavior on color { ColorAnimation { duration: 150 } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton

                onClicked: root.expanded = !root.expanded
            }
        }
    }

    // Une seule définition de cellule, utilisée par les deux Repeater : celui
    // du tiroir et celui des alertes. Un item en alerte doit être dessiné et
    // se comporter à l'identique des deux côtés du repli.
    Component {
        id: trayCell

        Item {
            id: cell

            required property var modelData

            implicitWidth: root.cellSize
            implicitHeight: root.cellSize

            // Repli lisible plutôt que joli : la première lettre du nom de
            // l'item. Une icône absente ne doit pas laisser un trou anonyme
            // dans la pastille.
            readonly property string initial: {
                const s = (cell.modelData.title || cell.modelData.id || "").trim();
                return s ? s.charAt(0).toUpperCase() : "?";
            }

            // La surface peinte de la cellule : le survol.
            Rectangle {
                id: slot

                anchors.centerIn: parent
                // 4 px plus basse que la pastille : le survol reste à
                // l'intérieur de ses bords arrondis.
                width: parent.width
                height: root.pillHeight - 4
                radius: height / 2

                // La seule affordance qui ne dépende PAS de l'icône. Elle
                // vaut aussi pour le trou assumé de TrayIcon.iconMissing() :
                // même parfaitement transparent, un item reste survolable,
                // donc trouvable au pavé tactile.
                color: Theme.accent
                opacity: zone.containsMouse ? 0.25 : 0

                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            TrayIcon {
                anchors.centerIn: parent

                size: root.iconSize
                source: cell.modelData.icon
                fallbackText: cell.initial
            }

            // Marqueur d'alerte. Ancré sur `slot` et non sur la cellule, pour
            // la même raison que la hauteur de `slot` : rester dans la
            // pastille.
            Rectangle {
                visible: cell.modelData.status === Services.trayAttention

                width: 6
                height: 6
                radius: 3
                color: Theme.alert

                anchors.right: slot.right
                anchors.top: slot.top
                anchors.rightMargin: 1
                anchors.topMargin: 1
            }

            // Pas de modelData.display() : menu de plateforme, indisponible
            // hors QApplication et sourd à Theme (§T4). Le menu est rendu en
            // QML (TrayMenu.qml) ; QsWindow.itemRect() ne sert qu'à mesurer
            // où est la cellule dans la barre.
            //
            // Renvoie false si rien n'a pu être demandé. hasMenu peut rester
            // faux juste après l'apparition de l'item : DBusMenu est distant,
            // donc asynchrone.
            function openMenu(): bool {
                if (!cell.modelData.hasMenu) return false;

                const r = cell.QsWindow.itemRect(cell);
                root.menuRequested(cell.modelData, r.x + r.width / 2);
                return true;
            }

            MouseArea {
                id: zone

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                // Clic droit : le menu. Clic gauche : l'activation — sauf si
                // l'item déclare onlyMenu, auquel cas il n'a pas d'action
                // d'activation et le clic gauche doit ouvrir le menu lui aussi.
                //
                // Repli si le menu n'est pas (encore) là : on active. Un item
                // onlyMenu dont le DBusMenu n'a pas fini d'arriver rend ainsi
                // un clic inerte plutôt qu'un clic perdu.
                onClicked: event => {
                    const wantsMenu =
                        event.button === Qt.RightButton || cell.modelData.onlyMenu;

                    if (wantsMenu && cell.openMenu()) return;
                    if (event.button === Qt.LeftButton) cell.modelData.activate();
                }
            }
        }
    }
}
