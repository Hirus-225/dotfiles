import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes

// Un coin d'écran arrondi : une petite fenêtre carrée, de la taille du rayon,
// collée au coin. Quatre par écran (ScreenCorners.qml).
//
// Quatre petites surfaces et pas une surface plein écran transparente : une
// couche plein écran au-dessus de tout obligerait Hyprland à la composer à
// chaque image, sur toute la dalle — y compris par-dessus une vidéo plein
// écran. Ici, 4 × 144 px.
PanelWindow {
    id: root

    // "topLeft", "topRight", "bottomLeft" ou "bottomRight".
    required property string corner

    readonly property bool isTop: root.corner.startsWith("top")
    readonly property bool isLeft: root.corner.endsWith("Left")
    readonly property int r: Theme.screenCornerRadius

    anchors {
        top: root.isTop
        bottom: !root.isTop
        left: root.isLeft
        right: !root.isLeft
    }

    implicitWidth: root.r
    implicitHeight: root.r

    // Au-dessus de tout, barre et fenêtres plein écran comprises : un coin
    // d'écran ne s'efface pas. Il ne réserve aucune place.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-corners"
    exclusionMode: ExclusionMode.Ignore

    color: "transparent"

    // Région de saisie VIDE : les clics traversent le coin jusqu'à ce qui
    // est dessous. Sans elle, les 12 px du coin seraient une zone morte.
    mask: Region {}

    // Le coin haut-gauche est dessiné une fois ; les trois autres en sont le
    // miroir. Remplissage entre le coin de l'écran et un quart de cercle
    // centré en (r, r).
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer   // bord de l'arc lissé

        transform: Scale {
            origin.x: root.r / 2
            origin.y: root.r / 2
            xScale: root.isLeft ? 1 : -1
            yScale: root.isTop ? 1 : -1
        }

        ShapePath {
            fillColor: Theme.screenCorner
            strokeWidth: -1

            startX: 0
            startY: 0
            PathLine { x: root.r; y: 0 }
            PathArc {
                x: 0
                y: root.r
                radiusX: root.r
                radiusY: root.r
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 0; y: 0 }
        }
    }
}
