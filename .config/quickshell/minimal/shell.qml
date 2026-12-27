import Quickshell
import qs.settings

// Par écran : la barre, les quatre coins arrondis, les notifications et la
// bande de cartes. Variants injecte `modelData` (l'écran) dans le Scope, qui le
// transmet à chacun.
ShellRoot {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property var modelData

            Bar { modelData: perScreen.modelData }
            ScreenCorners { screen: perScreen.modelData }
            NotificationToasts { modelData: perScreen.modelData }
            StageStrip { screen: perScreen.modelData }
        }
    }

    // La fenêtre Paramètres : une seule pour tous les écrans, détruite une
    // fois fermée.
    LazyLoader {
        active: SettingsUi.open
        SettingsWindow {}
    }

    // Le mot de passe de sudo (Sudo.qml) : une fenêtre, sur l'écran actif.
    LazyLoader {
        active: Sudo.mapped
        AuthPrompt { source: Sudo }
    }

    // Celui que demandent les applications graphiques (Polkit.qml).
    LazyLoader {
        active: Polkit.mapped
        AuthPrompt { source: Polkit }
    }

    // La note rapide (Note.qml), Super+E.
    LazyLoader {
        active: Note.mapped
        NotePrompt { screen: Note.screen }
    }
}
