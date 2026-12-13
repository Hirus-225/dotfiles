import QtQuick

// Une pastille de la barre : un fond arrondi et un groupe de modules alignés
// en ligne. La barre est transparente, c'est la pastille qui porte le fond.
//
// Les enfants déclarés dans une Pill vont dans la Row (alias par défaut), donc
// `Pill { Battery {} PowerMenu {} }` les aligne avec `spacing` entre eux. Un
// enfant invisible est ignoré par la Row : la pastille se resserre d'elle-même.
//
// Tray et Connectivity dessinent leur propre pastille (ils en ont besoin pour
// leurs zones de clic) mais avec les mêmes constantes de Theme.
Rectangle {
    id: root

    default property alias content: row.data
    property alias spacing: row.spacing
    property int padding: Theme.pillPadding

    implicitWidth: row.implicitWidth + 2 * root.padding
    implicitHeight: Theme.pillHeight

    radius: height / 2
    color: Theme.pillColor

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 10
    }
}
