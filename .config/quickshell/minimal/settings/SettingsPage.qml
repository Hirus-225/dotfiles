import QtQuick
import QtQuick.Templates as T
import qs

// Page défilante : une colonne de groupes, centrée et de largeur bornée (une
// ligne de réglage de 1400 px éloigne le libellé de son bouton).
Flickable {
    id: root

    default property alias content: col.data

    contentHeight: col.height + 48
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    // Un champ atteint par Tab est ramené dans la vue.
    readonly property Item focused: Window.activeFocusItem
    onFocusedChanged: {
        let p = root.focused;
        while (p && p !== col) p = p.parent;
        if (!p) return;
        const y = root.focused.mapToItem(root.contentItem, 0, 0).y;
        if (y < root.contentY) root.contentY = Math.max(0, y - 20);
        else if (y + root.focused.height > root.contentY + root.height)
            root.contentY = Math.min(root.contentHeight - root.height, y + root.focused.height + 20 - root.height);
    }

    Column {
        id: col
        y: 8
        width: Math.min(root.width - 48, 680)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 22
    }

    T.ScrollBar.vertical: T.ScrollBar {
        id: bar
        width: 10
        padding: 2
        visible: size < 1
        contentItem: Rectangle {
            radius: 3
            color: bar.pressed || bar.hovered ? Theme.fgDim : Theme.fgLine
        }
    }
}
