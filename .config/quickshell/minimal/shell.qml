import Quickshell

// Par écran : la barre et les quatre coins arrondis. Variants injecte
// `modelData` (l'écran) dans le Scope, qui le transmet aux deux.
ShellRoot {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property var modelData

            Bar { modelData: perScreen.modelData }
            ScreenCorners { screen: perScreen.modelData }
            NotificationToasts { modelData: perScreen.modelData }
        }
    }
}
