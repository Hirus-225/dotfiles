pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // --- Palette ------------------------------------------------------------------
    // Deux sources, par ordre de priorité, et un repli :
    //
    //   1. matugen — palette Material 3 tirée du fond d'écran, rôles nommés
    //      (surface, primary, on_primary…). Générée par
    //      ~/.config/hypr/scripts/refresh_colors.sh dans
    //      ~/.cache/matugen/quickshell.json ;
    //   2. pywal   — ~/.cache/wal/colors.json, 16 couleurs sans rôle ;
    //   3. les valeurs Catppuccin ci-dessous, avant tout chargement.
    //
    // Pywal reste la source du reste du système (Hyprland, hyprlock, swaync) :
    // seule la barre passe à Material. Si le fichier matugen disparaît, la
    // barre retombe sur pywal toute seule.
    property string paletteSource: "fallback"   // "matugen", "wal" ou "fallback"

    property color bg: "#1e1e2e"          // fond des pastilles
    property color fg: "#cdd6f4"          // texte
    property color accent: "#89b4fa"      // état actif, sélection
    property color muted: "#45475a"       // pastille inactive, piste, toggle éteint
    property color alert: "#f38ba8"       // erreur, batterie faible

    // Rôles que pywal ne sait pas fournir. Avec pywal, ils retombent sur les
    // couleurs ci-dessus, c'est-à-dire sur l'ancien rendu.
    property color accentFg: "#1e1e2e"    // texte / icône posé SUR l'accent
    property color surfaceRaised: "#1e1e2e" // fond des bulles, un cran au-dessus de bg
    property color border: "#45475a"      // filet autour des bulles
    property color fgVariant: "#a6adc8"   // texte secondaire coloré (jours de la semaine)

    function applyMaterial(m: var): bool {
        const c = m && m.colors;
        if (!c || !c.surface || !c.primary) return false;
        const pick = role => c[role].dark.color;
        root.bg = pick("surface");
        root.fg = pick("on_surface");
        root.accent = pick("primary");
        root.muted = pick("surface_container_highest");
        root.alert = pick("error");
        root.accentFg = pick("on_primary");
        root.surfaceRaised = pick("surface_container");
        root.border = pick("outline_variant");
        root.fgVariant = pick("on_surface_variant");
        root.paletteSource = "matugen";
        return true;
    }

    function applyWal(wal: var): bool {
        if (!wal || !wal.special || !wal.colors) return false;
        root.bg = wal.special.background;
        root.fg = wal.special.foreground;
        root.accent = wal.colors.color4;
        root.muted = wal.colors.color8;
        root.alert = wal.colors.color1;
        root.accentFg = root.bg;
        root.surfaceRaised = root.bg;
        root.border = root.muted;
        root.fgVariant = root.muted;
        root.paletteSource = "wal";
        return true;
    }

    // Un fichier à moitié écrit ne fait pas tomber le thème : on garde les
    // couleurs courantes, la notification suivante relira le fichier complet.
    function parse(text: string, name: string): var {
        try {
            return JSON.parse(text);
        } catch (e) {
            console.warn("Theme: " + name + " illisible, couleurs conservées (" + e + ")");
            return null;
        }
    }

    // Déclinaisons de `fg` par opacité. Dérivées, donc elles suivent pywal
    // sans rien faire. Une seule échelle pour toute la config : un composant
    // qui écrit Qt.rgba(Theme.fg…) à la main invente une septième teinte.
    readonly property color fgSurface:     Qt.rgba(fg.r, fg.g, fg.b, 0.06)  // fond de liste, de champ
    readonly property color fgHover:       Qt.rgba(fg.r, fg.g, fg.b, 0.10)  // survol d'une ligne
    readonly property color fgLine:        Qt.rgba(fg.r, fg.g, fg.b, 0.15)  // filet, bordure au repos
    readonly property color fgUnavailable: Qt.rgba(fg.r, fg.g, fg.b, 0.22)  // source absente
    readonly property color fgFaint:       Qt.rgba(fg.r, fg.g, fg.b, 0.35)  // inactif, rien à montrer
    readonly property color fgDim:         Qt.rgba(fg.r, fg.g, fg.b, 0.45)  // éteint, indice
    readonly property color fgSecondary:   Qt.rgba(fg.r, fg.g, fg.b, 0.55)  // seconde ligne

    property string fontFamily: "JetBrainsMono Nerd Font"
    property int fontSize: 13

    // Partagée entre Bar.qml et les bulles : elles se placent sous la barre,
    // la constante ne doit exister qu'une fois.
    property int barHeight: 35

    // Pastilles de la barre (voir Pill.qml). La barre est transparente :
    // chaque groupe de modules porte son propre fond, légèrement translucide
    // pour laisser passer le flou que Hyprland pose derrière le layer
    // « quickshell-bar » (ignore_alpha : seules les pastilles sont floutées).
    property int pillHeight: 26
    property int pillPadding: 12
    readonly property color pillColor: Qt.rgba(bg.r, bg.g, bg.b, 0.78)

    // Coins d'écran arrondis (ScreenCorners.qml). Noir et pas Theme.bg : ils
    // imitent un écran physiquement arrondi, le bord doit se confondre avec la
    // dalle éteinte, pas avec la palette. Rayon égal à l'arrondi des fenêtres
    // Hyprland (decoration.rounding = 12, apparence.lua).
    property color screenCorner: "#000000"
    property int screenCornerRadius: 12

    // Ombre portée des bulles (Popup.qml). Mêmes valeurs que l'ombre des
    // fenêtres Hyprland (decoration.shadow dans apparence.lua : couleur
    // rgba(00000055), range 30, offset 0 8) : une bulle et une fenêtre posées
    // sur le même fond doivent avoir la même profondeur. En QML, une couleur
    // « #AARRGGBB » met l'alpha EN TÊTE.
    property color shadowColor: "#55000000"
    property int shadowBlur: 30
    property int shadowOffsetY: 8

    // Écran de verrouillage (config ../lock, qui lit ce fichier par lien
    // symbolique). Deux voiles et pas un : NOTES-lockscreen.md §6 a mesuré
    // qu'un voile plat ne rend pas un texte clair lisible sur un fond clair
    // sans éteindre l'image ; voile global léger + bandeaux denses là où il y a
    // du texte donnent 5.7:1 (horloge) et 4.55:1 (date) sur du blanc uni.
    readonly property color lockVeil: Qt.rgba(bg.r, bg.g, bg.b, 0.32)
    readonly property color lockBand: Qt.rgba(bg.r, bg.g, bg.b, 0.80)

    // Voile derrière les fenêtres centrées (Modal.qml : mot de passe, note rapide), posé
    // sur l'écran flouté par Hyprland.
    readonly property color modalVeil: Qt.rgba(bg.r, bg.g, bg.b, 0.55)

    // Silhouette commune des trois bulles (voir Popup.qml).
    property int popupRadius: 14
    property int popupGap: 8

    FileView {
        id: walFile

        path: Quickshell.env("HOME") + "/.cache/wal/colors.json"
        watchChanges: true
        onFileChanged: reload()

        // Ignoré tant que matugen fournit la palette : pywal tourne avant
        // matugen à chaque changement de fond d'écran, sa palette ne ferait
        // que clignoter avant d'être remplacée.
        onLoaded: {
            if (root.paletteSource === "matugen") return;
            root.applyWal(root.parse(text(), "colors.json"));
        }
    }

    FileView {
        id: materialFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell.json"
        watchChanges: true
        onFileChanged: reload()

        // Absent n'est pas une erreur : c'est le cas où matugen n'a jamais
        // tourné, et la palette pywal est alors la bonne.
        printErrors: false

        onLoaded: {
            const m = root.parse(text(), "quickshell.json");
            if (m && !root.applyMaterial(m))
                console.warn("Theme: quickshell.json sans les rôles attendus, palette inchangée");
        }

        // Fichier supprimé : on rend la main à pywal.
        onLoadFailed: {
            if (root.paletteSource !== "matugen") return;
            root.paletteSource = "wal";
            walFile.reload();
        }
    }
}
