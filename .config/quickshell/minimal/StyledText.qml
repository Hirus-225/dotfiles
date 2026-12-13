import QtQuick

// Pas de contour : la barre est transparente, mais chaque texte est posé sur
// une pastille (Pill.qml) ou une bulle, jamais directement sur le fond
// d'écran. Un texte qui le serait un jour se verrait mal : c'est ici qu'on
// remettrait `style: Text.Outline; styleColor: Theme.bg`, et nulle part
// ailleurs.
Text {
    color: Theme.fg
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    renderType: Text.NativeRendering
}
