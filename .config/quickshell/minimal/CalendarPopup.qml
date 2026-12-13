import Quickshell.Wayland
import QtQuick

// Bulle du calendrier. Fenêtre, fermeture au clic extérieur et silhouette :
// voir Popup.qml.
//
// Centrée horizontalement — c'est le défaut de Popup — parce que l'horloge
// l'est : elle est posée en `anchors.centerIn` d'une barre qui occupe toute la
// largeur de l'écran, le centre de l'écran EST le centre de l'horloge. Aucun
// calcul de position d'un module vers un autre.
//
// Ce fichier est le SEUL à savoir où le calendrier s'affiche. Calendar.qml
// n'a pas d'anchors et ne se dimensionne pas : il expose ses tailles
// implicites, la bulle les lit — changer la taille des cases redimensionne la
// bulle sans toucher à ce fichier.
Popup {
    WlrLayershell.namespace: "quickshell-calendar"

    bubbleWidth: calendar.implicitWidth
    bubbleHeight: calendar.implicitHeight

    Calendar {
        id: calendar

        anchors.fill: parent
    }
}
