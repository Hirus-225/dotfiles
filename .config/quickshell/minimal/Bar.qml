import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    // Cible du menu de tray, posée par le tiroir juste avant l'ouverture.
    // C'est le seul état que ce fichier porte : les deux autres fenêtres
    // (centre de contrôle, calendrier) n'ont besoin de rien pour naître, un
    // menu contextuel a besoin de savoir DE QUOI il est le menu.
    property var trayMenuItem: null
    property real trayMenuX: 0

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight

    // Barre TRANSPARENTE : chaque groupe de modules porte sa propre pastille
    // (Pill.qml, et le fond intégré de Tray et Connectivity). Le namespace est
    // la cible de la règle de flou Hyprland (apparence.lua) ; ignore_alpha y
    // limite le flou aux pastilles, l'espace entre elles reste net.
    color: "transparent"
    WlrLayershell.namespace: "quickshell-bar"

    // Caféine (Services.caffeine) : le protocole idle-inhibit exige une
    // surface visible ; chaque barre en porte un, tous liés au même état.
    IdleInhibitor {
        window: root
        enabled: Services.caffeine
    }

    // Écart entre deux pastilles, et entre une pastille et le bord de l'écran.
    readonly property int gap: 8

    // --- Gauche : espaces de travail -----------------------------------------
    Pill {
        id: workspacesPill

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.gap
        padding: 10

        Workspaces {
            screen: root.screen
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // --- Centre : l'îlot -----------------------------------------------------
    // L'horloge, qui se transforme en OSD (volume, luminosité, clavier) : voir
    // Island.qml et Osd.qml. Centré sur l'écran : le calendrier, centré lui
    // aussi, tombe dessous sans calcul de position.
    Island {
        id: clockPill

        anchors.centerIn: parent

        onClicked: calendar.active = true
        onShelfClicked: Shelf.openOn(root.screen.name)
    }

    // --- Tiroir à fichiers ----------------------------------------------------
    // TOUTE la barre déclenche le tiroir : on lance le fichier vers le haut de
    // l'écran sans viser l'îlot. Une DropArea ne prend aucun clic.
    DropArea {
        anchors.fill: parent

        onEntered: drag => {
            if (!Shelf.accepts(drag)) { drag.accepted = false; return; }
            drag.accept(Qt.CopyAction);
            Shelf.dragOverBar = true;
            Shelf.openOn(root.screen.name);
        }
        onExited: Shelf.dragOverBar = false
        onDropped: drop => { Shelf.take(drop); Shelf.dragOverBar = false; }
    }

    // La fenêtre survit à la fermeture le temps de se replier : c'est elle qui
    // rend la main (dismissed).
    readonly property bool shelfOpen: Shelf.openScreen === root.screen?.name
    onShelfOpenChanged: if (root.shelfOpen) shelf.active = true

    LazyLoader {
        id: shelf

        active: false

        ShelfWindow {
            screen: root.screen
            pillWidth: clockPill.width
            onDismissed: shelf.active = false
        }
    }

    // --- Droite : chaîne droite-à-gauche ------------------------------------
    // Chaque pastille s'accroche à la précédente ; seule la dernière tient
    // parent.right. Le tiroir de tray, le plus à gauche, grandit donc vers la
    // GAUCHE en s'ouvrant sans rien déplacer — d'où son chevron pointé à
    // gauche.
    //
    // Le volume n'a pas de module à lui : son état est une des icônes de
    // Connectivity, et son slider est dans le centre de contrôle.
    Tray {
        id: tray

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: connectivity.left
        anchors.rightMargin: root.gap

        // Le tiroir ne connaît pas TrayMenu, exactement comme l'horloge ne
        // connaît pas le calendrier. Il dit « cet item-là, à cette abscisse » ;
        // c'est ici qu'on décide que ça ouvre une fenêtre.
        //
        // Les deux valeurs sont mises de côté AVANT l'activation : le
        // LazyLoader construit la fenêtre au moment où `active` passe à vrai,
        // et elle lit ses propriétés dans la foulée.
        onMenuRequested: (trayItem, anchorX) => {
            root.trayMenuItem = trayItem;
            root.trayMenuX = anchorX;
            trayMenu.active = true;
        }
    }

    Connectivity {
        id: connectivity

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: systemPill.left
        anchors.rightMargin: root.gap

        onClicked: controlCenter.active = true
        onBellClicked: notificationCenter.active = true
    }

    // Batterie et extinction partagent une pastille : l'état de la machine et
    // l'action qui l'arrête, au bout de la barre. Batterie masquée (UPower pas
    // encore prêt, ou pas de batterie) : la Row l'ignore, la pastille se
    // resserre sur le bouton seul.
    //
    // PowerMenu n'émet rien vers ce fichier : il ouvre directement l'onglet
    // « Alimentation » du lanceur (Launcher.toggle("power")).
    Pill {
        id: systemPill

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: root.gap

        // Confidentialité : micro en cours d'utilisation, écran partagé.
        // Couleur d'alerte : ce sont les deux choses qu'on doit remarquer.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: Services.micInUse
            text: Glyphs.mic
            color: Theme.alert
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: Services.screenShared
            text: Glyphs.screenShare
            color: Theme.alert
        }

        // Disposition du clavier en cours (le clavier interne est en US,
        // le clavier USB en FR).
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: Services.keymapShort
            color: Theme.fgSecondary
        }

        // Rappel discret : la mise en veille est suspendue.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: Services.caffeine
            text: Glyphs.caffeine
            color: Theme.accent
        }

        Battery {
            anchors.verticalCenter: parent.verticalCenter
        }

        PowerMenu {
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Ouvert par Connectivity, jamais par Battery : un pourcentage de batterie
    // n'est pas un point d'entrée sémantique vers des réglages de radio.
    //
    // Deuxième clic : il n'atteint jamais la bulle. Panneau ouvert, la surface
    // plein écran de ControlCenter est au-dessus de la barre et avale le clic,
    // qui referme par la zone de rejet. La bascule est donc une simple
    // ouverture — il n'y a pas de double basculement possible.
    //
    // Seule trace du centre de contrôle dans ce fichier : sa naissance et sa
    // mort. Tout le reste est dans ControlCenter.qml.
    //
    // active: false ne cache pas le panneau, il l'empêche d'exister. Tant
    // qu'il vaut false, aucun objet du panneau n'est construit : pas de
    // fenêtre, pas de liaisons, pas de timers, pas de surface Wayland, et
    // aucune référence au singleton Services — donc aucune connexion D-Bus
    // vers NetworkManager ni BlueZ.
    //
    // Une instance par barre, donc par écran, comme le reste de la config.
    LazyLoader {
        id: controlCenter

        active: false

        ControlCenter {
            screen: root.screen
            onDismissed: controlCenter.active = false
        }
    }

    // Ouvert par l'horloge, et fermé de la même façon que le centre de
    // contrôle : `active: true` et non `active: !active`, parce qu'un second
    // clic sur l'horloge n'atteint jamais l'horloge. Calendrier ouvert, la
    // surface plein écran de CalendarPopup est au-dessus de la barre et avale
    // le clic, qui referme par la zone de rejet — c'est le raisonnement du
    // commentaire ci-dessus, appliqué au même motif de fenêtre. Une bascule
    // écrite ici serait un basculement de plus, jamais exécuté.
    //
    // Une seule bulle à la fois n'est PAS garanti par ce fichier : les deux
    // LazyLoaders sont indépendants. C'est la géométrie qui s'en charge —
    // panneau ouvert, le clic sur l'horloge tombe sur sa zone de rejet et
    // referme le panneau au lieu d'ouvrir le calendrier.
    //
    // Comme le centre de contrôle : tant que `active` vaut false, rien du
    // calendrier n'existe — ni fenêtre, ni surface Wayland, ni MonthGrid, ni
    // les 42 delegates de sa grille. Une instance par écran.
    // Centre de notifications : ouvert par la cloche, même motif que le
    // centre de contrôle (rien n'existe tant qu'il est fermé).
    LazyLoader {
        id: notificationCenter

        active: false

        NotificationCenter {
            screen: root.screen
            onDismissed: notificationCenter.active = false
        }
    }

    LazyLoader {
        id: calendar

        active: false

        CalendarPopup {
            screen: root.screen
            onDismissed: calendar.active = false
        }
    }

    // Troisième fenêtre, même motif que les deux précédentes : tant que
    // `active` vaut false, il n'y a ni fenêtre, ni surface Wayland, ni
    // QsMenuOpener — donc aucune connexion DBusMenu ouverte vers l'application
    // qui possède l'item. Un menu de tray fermé ne coûte rien à personne.
    //
    // Une instance par barre, donc par écran, comme le reste de la config.
    LazyLoader {
        id: trayMenu

        active: false

        TrayMenu {
            screen: root.screen
            trayItem: root.trayMenuItem
            anchorX: root.trayMenuX

            onDismissed: trayMenu.active = false
        }
    }

    // Quatrième fenêtre : le lanceur (LauncherPopup.qml). Contrairement aux
    // trois autres, son état vit dans un singleton (Launcher.qml) : il s'ouvre
    // par IPC depuis un raccourci clavier, sans clic dans une barre précise.
    // Il naît donc sur l'écran qui avait le FOCUS à l'ouverture
    // (Launcher.monitor), et y reste.
    //
    // Sans moniteur focalisé connu (démarrage de Hyprland), toutes les barres
    // se portent candidates plutôt qu'aucune : mieux vaut un lanceur par
    // écran qu'un raccourci sans effet.
    readonly property bool hasFocus:
        Launcher.monitor === null
        || Launcher.monitor === Hyprland.monitorFor(root.screen)

    // Ouverture au clavier (Panels.qml) : seule la barre de l'écran focalisé
    // répond. Ouvert, un second appel referme par l'animation de sortie.
    readonly property bool isFocusedScreen:
        Hyprland.focusedMonitor === Hyprland.monitorFor(root.screen)

    function togglePanel(loader: LazyLoader): void {
        if (!root.isFocusedScreen) return;
        if (loader.active && loader.item) loader.item.close();
        else loader.active = true;
    }

    Connections {
        target: Panels
        function onControlCenterRequested() { root.togglePanel(controlCenter); }
        function onCalendarRequested() { root.togglePanel(calendar); }
        function onNotificationsRequested() { root.togglePanel(notificationCenter); }
    }

    Connections {
        target: Shelf
        function onToggleRequested() {
            if (Shelf.openScreen !== "") Shelf.close();
            else if (root.isFocusedScreen || !Hyprland.focusedMonitor) Shelf.openOn(root.screen.name);
        }
    }

    LazyLoader {
        active: Launcher.open && root.hasFocus

        LauncherPopup {
            screen: root.screen
            onDismissed: Launcher.open = false
        }
    }
}
