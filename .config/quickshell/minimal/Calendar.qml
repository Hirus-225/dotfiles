import QtQuick
import QtQuick.Controls

// Calendrier : carte du jour en haut, grille du mois dessous. Ce module ne
// sait NI où il est affiché, ni dans quoi : il n'a pas d'anchors, il expose
// implicitWidth / implicitHeight et c'est son parent qui le pose.
// CalendarPopup.qml est le seul fichier qui décide d'un placement.
//
// MonthGrid, DayOfWeekRow et WeekNumberColumn viennent de QtQuick.Controls.
//
// Aucun timer : le LazyLoader détruit et reconstruit ce module à chaque
// ouverture, donc `today` est relu à la construction. Un shell laissé ouvert
// pendant un passage de minuit rouvrira sur la bonne date sans rien surveiller
// entre-temps.
Item {
    id: root

    readonly property var fr: Qt.locale("fr_FR")

    // La date du jour, figée à la construction — voir ci-dessus.
    readonly property date today: new Date()

    // Le jour que décrit la carte. Aujourd'hui tant qu'on n'a rien cliqué.
    property date selected: root.today

    // Le mois AFFICHÉ, qui n'est plus celui du jour dès le premier clic de
    // navigation. 0-base : c'est la convention de MonthGrid.month ET celle de
    // Date.getMonth(). Aucune conversion ±1 à faire nulle part.
    property int shownYear: root.today.getFullYear()
    property int shownMonth: root.today.getMonth()

    readonly property int todayIndex: root.dayIndex(root.today)
    readonly property int selectedIndex: root.dayIndex(root.selected)
    // Calculé depuis les dates et pas depuis les deux indices ci-dessus :
    // comparés ici, ceux-ci laissaient la liaison figée à false à l'ouverture.
    readonly property bool atHome: root.dayIndex(root.selected) === root.dayIndex(root.today)
        && root.shownYear === root.today.getFullYear()
        && root.shownMonth === root.today.getMonth()

    readonly property int cellWidth: 38
    readonly property int cellHeight: 34
    readonly property int weekWidth: 30
    readonly property int navSize: 30
    readonly property int pad: 14
    readonly property int innerWidth: root.weekWidth + 7 * root.cellWidth

    implicitWidth: root.innerWidth + 2 * root.pad
    implicitHeight: content.implicitHeight + 2 * root.pad

    // --- Calculs de dates ---------------------------------------------------
    // Numéro de jour absolu. Passe par UTC : en heure locale, un changement
    // d'heure donne une journée de 23 h et un écart faux d'un jour.
    function indexOf(y: int, m: int, d: int): int {
        return Math.round(Date.UTC(y, m, d) / 86400000);
    }
    function dayIndex(d: date): int {
        return root.indexOf(d.getFullYear(), d.getMonth(), d.getDate());
    }

    // Semaine ISO : celle du jeudi de la même semaine (lundi en premier).
    function isoWeek(d: date): int {
        const thursday = new Date(d.getFullYear(), d.getMonth(),
                                  d.getDate() + 3 - (d.getDay() + 6) % 7);
        const first = root.indexOf(thursday.getFullYear(), 0, 1);
        return 1 + Math.floor((root.dayIndex(thursday) - first) / 7);
    }

    function capitalized(s: string): string {
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    function distanceText(days: int): string {
        if (days === 0) return "Aujourd'hui";
        if (days === 1) return "Demain";
        if (days === -1) return "Hier";
        return days > 0 ? "Dans " + days + " jours" : "Il y a " + -days + " jours";
    }

    // --- Navigation ---------------------------------------------------------
    // Le débordement de Date gère les changements d'année : le mois 12 est
    // janvier suivant, le mois -1 décembre précédent.
    function show(year: int, month: int): void {
        const d = new Date(year, month, 1);
        const delta = (d.getFullYear() - root.shownYear) * 12
                    + d.getMonth() - root.shownMonth;
        if (delta === 0) return;
        root.shownYear = d.getFullYear();
        root.shownMonth = d.getMonth();
        // Le nouveau mois arrive du côté vers lequel on avance.
        slide.from = delta > 0 ? 18 : -18;
        monthChange.restart();
    }
    function shift(delta: int): void {
        root.show(root.shownYear, root.shownMonth + delta);
    }
    function select(year: int, month: int, day: int): void {
        root.selected = new Date(year, month, day);
        root.show(year, month);
    }
    function goHome(): void {
        root.select(root.today.getFullYear(), root.today.getMonth(), root.today.getDate());
    }

    // Défilement : un mois par cran. Le trackpad envoie une rafale de petits
    // deltas, d'où le cumul ; le délai évite qu'un seul geste, inertie
    // comprise, traverse l'année.
    WheelHandler {
        property real total: 0

        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (wheelPause.running) return;
            total += event.angleDelta.y;
            if (Math.abs(total) < 120) return;
            root.shift(total > 0 ? -1 : 1);
            total = 0;
            wheelPause.start();
        }
    }
    Timer { id: wheelPause; interval: 220 }

    ParallelAnimation {
        id: monthChange

        NumberAnimation {
            id: slide
            target: monthShift; property: "x"; to: 0
            duration: 200; easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: month; property: "opacity"; from: 0; to: 1
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    Column {
        id: content

        x: root.pad
        y: root.pad
        width: root.innerWidth
        spacing: 12

        // --- Carte du jour --------------------------------------------------
        // Décrit le jour sélectionné. La seule grande surface d'accent de la
        // bulle : tout le reste se contente de petites touches.
        Rectangle {
            id: hero

            width: parent.width
            height: 112
            radius: 12
            color: Theme.accent

            StyledText {
                id: bigDay

                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.top: parent.top
                anchors.topMargin: 6

                text: root.selected.getDate()
                color: Theme.accentFg
                font.pixelSize: 54
                font.bold: true
            }

            Column {
                anchors.left: bigDay.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: bigDay.verticalCenter
                spacing: 2

                StyledText {
                    text: root.capitalized(root.selected.toLocaleString(root.fr, "dddd"))
                    color: Theme.accentFg
                    font.pixelSize: Theme.fontSize + 5
                    font.bold: true
                }
                StyledText {
                    text: root.capitalized(root.selected.toLocaleString(root.fr, "MMMM yyyy"))
                    color: Theme.accentFg
                }
                StyledText {
                    text: root.distanceText(root.selectedIndex - root.todayIndex)
                    color: Theme.accentFg
                    opacity: 0.75
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            // Avancement dans l'année du jour sélectionné.
            Item {
                id: year

                readonly property int first: root.indexOf(root.selected.getFullYear(), 0, 1)
                readonly property int length: root.indexOf(root.selected.getFullYear() + 1, 0, 1) - year.first
                readonly property int day: root.selectedIndex - year.first + 1

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.bottomMargin: 12
                height: 22

                StyledText {
                    anchors.left: parent.left
                    text: "Semaine " + root.isoWeek(root.selected)
                    color: Theme.accentFg
                    font.pixelSize: Theme.fontSize - 2
                }
                StyledText {
                    anchors.right: parent.right
                    text: "Jour " + year.day + " sur " + year.length
                    color: Theme.accentFg
                    font.pixelSize: Theme.fontSize - 2
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.accentFg
                    opacity: 0.22
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width * year.day / year.length
                    height: 4
                    radius: 2
                    color: Theme.accentFg

                    Behavior on width {
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        // --- En-tête du mois ------------------------------------------------
        Item {
            width: parent.width
            height: root.navSize

            StyledText {
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter

                // `title` est fourni par MonthGrid et suit son locale ; le
                // français écrit les mois en minuscule.
                text: root.capitalized(grid.title)
                font.pixelSize: Theme.fontSize + 2
                font.bold: true
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Retour à aujourd'hui, présent seulement quand on s'en est
                // éloigné.
                NavButton {
                    visible: !root.atHome
                    glyph: "\u{F00F6}"      // md-calendar_today
                    tint: Theme.accent
                    onTriggered: root.goHome()
                }
                NavButton {
                    glyph: "\u{F0141}"      // md-chevron_left
                    onTriggered: root.shift(-1)
                }
                NavButton {
                    glyph: "\u{F0142}"      // md-chevron_right
                    onTriggered: root.shift(1)
                }
            }
        }

        // --- Mois -----------------------------------------------------------
        Item {
            id: month

            width: parent.width
            height: days.height + grid.height
            transform: Translate { id: monthShift }

            // Le locale donne les noms français ET met lundi en première
            // colonne.
            //
            // Les paddings sont remis à plat un par un : le style Basic les
            // fixe dans son propre fichier, et un `padding: 0` global ne les
            // écrase pas. Même chose pour WeekNumberColumn.
            DayOfWeekRow {
                id: days

                x: root.weekWidth
                locale: root.fr
                spacing: 0
                padding: 0
                topPadding: 0
                bottomPadding: 4

                // Delegates remplacés partout : ceux d'origine prennent la
                // police et la couleur du style Qt, pas celles de Theme.
                delegate: StyledText {
                    required property var model

                    width: root.cellWidth
                    height: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter

                    // shortName (« lun. ») et pas narrowName : deux M et deux
                    // S seraient indistinguables.
                    text: model.shortName
                    color: model.day === 0 || model.day === 6 ? Theme.accent : Theme.fgVariant
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            WeekNumberColumn {
                anchors.top: grid.top
                width: root.weekWidth
                height: grid.height

                locale: root.fr
                year: root.shownYear
                month: root.shownMonth
                spacing: 0
                padding: 0
                leftPadding: 0
                rightPadding: 0

                delegate: StyledText {
                    required property var model

                    width: root.weekWidth
                    height: root.cellHeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter

                    text: model.weekNumber
                    color: Theme.fgDim
                    font.pixelSize: Theme.fontSize - 3
                }
            }

            MonthGrid {
                id: grid

                x: root.weekWidth
                anchors.top: days.bottom

                locale: root.fr
                year: root.shownYear
                month: root.shownMonth
                spacing: 0
                padding: 0

                delegate: Item {
                    id: cell

                    required property var model

                    readonly property int index: root.indexOf(model.year, model.month, model.day)
                    readonly property bool inMonth: model.month === grid.month
                    readonly property bool isToday: cell.index === root.todayIndex && cell.inMonth
                    readonly property bool isSelected: cell.index === root.selectedIndex && cell.inMonth
                    // L'indice 0 (1er janvier 1970) est un jeudi.
                    readonly property bool isWeekend: (cell.index + 3) % 7 >= 5
                    // Semaine d'aujourd'hui : même lundi.
                    readonly property bool inThisWeek:
                        Math.floor((cell.index + 3) / 7) === Math.floor((root.todayIndex + 3) / 7)

                    implicitWidth: root.cellWidth
                    implicitHeight: root.cellHeight

                    // Bandeau de la semaine en cours, d'un seul tenant : seules
                    // les cases des bords sont arrondies.
                    Rectangle {
                        readonly property int column: (cell.index + 3) % 7

                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        visible: cell.inThisWeek
                        color: Theme.fgSurface
                        topLeftRadius: column === 0 ? height / 2 : 0
                        bottomLeftRadius: topLeftRadius
                        topRightRadius: column === 6 ? height / 2 : 0
                        bottomRightRadius: topRightRadius
                    }

                    // Aujourd'hui : pastille pleine. Jour choisi : anneau.
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.cellHeight - 4
                        height: width
                        radius: width / 2
                        color: cell.isToday ? Theme.accent
                             : zone.containsMouse ? Theme.fgHover
                             : "transparent"
                        border.width: cell.isSelected && !cell.isToday ? 2 : 0
                        border.color: Theme.accent
                    }

                    StyledText {
                        anchors.centerIn: parent
                        text: cell.model.day
                        color: cell.isToday    ? Theme.accentFg
                             : !cell.inMonth   ? Theme.fgUnavailable
                             : cell.isWeekend  ? Theme.fgSecondary
                                               : Theme.fg
                        font.bold: cell.isToday || cell.isSelected
                    }

                    // Un jour d'un mois voisin emmène dans ce mois.
                    MouseArea {
                        id: zone
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.select(cell.model.year, cell.model.month, cell.model.day)
                    }
                }
            }
        }
    }

    // Bouton de l'en-tête. Composant local et pas un fichier à part : un .qml
    // à plat dans minimal/ est enregistré globalement par Quickshell.
    component NavButton: Rectangle {
        id: navRoot

        property string glyph
        property color tint: Theme.fg
        signal triggered()

        width: root.navSize
        height: root.navSize
        radius: width / 2
        color: navZone.containsMouse ? Theme.fgHover : Theme.fgSurface

        Behavior on color { ColorAnimation { duration: 120 } }

        StyledText {
            anchors.centerIn: parent
            text: navRoot.glyph
            color: navRoot.tint
            font.pixelSize: Theme.fontSize + 3
        }

        MouseArea {
            id: navZone
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navRoot.triggered()
        }
    }
}
