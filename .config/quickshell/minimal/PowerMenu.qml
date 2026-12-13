import QtQuick

// Bouton d'extinction de la barre : ouvre l'onglet « Alimentation » du
// lanceur (Launcher.qml), qui porte les cinq actions et leurs confirmations.
// Il remplace l'ancien ~/.local/bin/powermenu.sh (Rofi), laissé sur le disque
// mais plus appelé.
//
// Le glyphe est celui de l'entrée « Éteindre » du lanceur (U+F0425,
// md-power) : la barre et le menu qu'elle ouvre nomment la même chose de la
// même façon.
//
// Comme l'horloge et la bulle de connectivité, ce module ne sait pas où il est
// posé : il n'expose qu'une taille implicite, les ancrages vivent dans Bar.qml.
StyledText {
    id: root

    text: "\u{F0425}"   // md-power

    // Cible de 26 px au minimum, pour le trackpad. Le glyphe fait ~13 px de
    // large : la zone déborde donc le texte des deux côtés. Le débordement est
    // invisible à la mise en page : implicitWidth reste celle du glyphe.
    MouseArea {
        anchors.centerIn: parent
        width: Math.max(parent.implicitWidth, 26)
        height: Theme.barHeight

        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        // Bascule : un second clic referme. Le lanceur prend tout l'écran
        // (comme les autres bulles), donc ce second clic tombe en pratique sur
        // sa zone de rejet — même résultat.
        onClicked: Launcher.toggle("power")
    }
}
