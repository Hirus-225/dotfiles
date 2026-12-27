---------------------
---- KEYBINDINGS ----
---------------------

-- Voir https://wiki.hypr.land/Configuring/Basics/Binds/

local prog = require("modules.my_programs")

-- `description` : le texte affiché par la page Raccourcis de la fenêtre
-- Paramètres (hyprctl binds). Un raccourci sans description n'y figure pas.
local mainMod = "SUPER" -- Touche "Windows"/"Cmd" comme modificateur principal

hl.bind(mainMod .. " + N", hl.dsp.exec_cmd(prog.fileManager), { description = "Fichiers dans le terminal (Yazi)" })
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd(prog.fileManagerGui), { description = "Fichiers (Thunar)" })
-- Lanceur Quickshell (~/.config/quickshell/minimal/Launcher.qml), quatre
-- onglets : applications, presse-papiers, alimentation, fonds d'écran.
-- Chacun a un repli (Rofi, waypaper) si la barre ne tourne pas : `qs ipc`
-- échoue alors avec un code non nul.
local launcher = "qs ipc -c minimal call launcher toggle "
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(launcher .. "apps || " .. prog.menu), { description = "Lanceur d'applications" })
-- Fonds d'écran : onglet du lanceur Quickshell, repli sur waypaper. Les deux
-- passent par la même chaîne (awww, pywal, refresh_colors, matugen).
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd(launcher .. "wallpapers || waypaper"), { description = "Fonds d'écran" })
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), { description = "Taille libre dans la mosaïque" }) -- dwindle
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Changer le sens du partage" }) -- dwindle
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd(prog.terminal), { description = "Terminal" })
hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Fermer la fenêtre" })
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd("hyprctl kill"), { description = "Forcer la fermeture d'une fenêtre" })
hl.bind(mainMod .. " + M", hl.dsp.exit(), { description = "Quitter la session" })
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }), { description = "Fenêtre flottante ou en mosaïque" })
-- Épingler / désépingler la fenêtre flottante active (ex. Little Zen)
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.window.pin({ action = "toggle" }), { description = "Épingler la fenêtre flottante" })
hl.bind(mainMod .. " + SHIFT + Return", hl.dsp.exec_cmd("kitty --class floating_kitty"), { description = "Terminal flottant" })

hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.exec_cmd("1password --quick-access"), { description = "1Password, accès rapide" })
-- Tout verrouillage passe par logind → hypridle lock_cmd : un seul point
-- d'entrée, donc jamais deux clients de verrouillage (NOTES-lockscreen §5).
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"), { description = "Verrouiller l'écran" })
-- hl.bind(mainMod .. " + SHIFT + B",   hl.dsp.exec_cmd("killall waybar && waybar &")) -- Bouton d'urgence barre
-- hl.bind(mainMod .. " + R",           hl.dsp.exec_cmd("~/.config/waybar/scripts/launch.sh"))

-- Historique du presse-papiers : onglet du lanceur, repli sur l'ancien Rofi.
hl.bind(
	mainMod .. " + H",
	hl.dsp.exec_cmd(
		launcher
			.. "clipboard || "
			.. [[cliphist list | rofi -dmenu -theme ~/.config/rofi/launchers/type-2/style-1.rasi -p "History" | cliphist decode | wl-copy]]
	),
	{ description = "Historique du presse-papiers" }
)

-- Alimentation : onglet du lanceur, repli sur l'ancien powermenu.sh (Rofi).
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd(launcher .. "power || /home/zogoue_charles/.local/bin/powermenu.sh"), { description = "Menu d'alimentation" })
-- Bouton d'alimentation physique : même menu, au lieu d'éteindre aussitôt (logind
-- est neutralisé par scripts/power_button.sh). `open` et pas `toggle` : le bouton
-- est déclaré par deux périphériques, un appui reçu en double refermerait le menu.
hl.bind(
	"XF86PowerOff",
	hl.dsp.exec_cmd("qs ipc -c minimal call launcher open power || /home/zogoue_charles/.local/bin/powermenu.sh"),
	{ description = "Menu d'alimentation" }
)

-- Fenêtre Paramètres de Quickshell (settings/SettingsWindow.qml), sans repli.
hl.bind(mainMod .. " + comma", hl.dsp.exec_cmd("qs ipc -c minimal call settings toggle"), { description = "Paramètres" })

-- Note rapide (minimal/Note.qml), rangée en Markdown dans ~/Documents/01 - Perso/Quick-Notes.
-- Le même raccourci referme ; le brouillon est gardé.
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("qs ipc -c minimal call note toggle"), { description = "Note rapide" })

-- Bulles de la barre Quickshell (~/.config/quickshell/minimal/Panels.qml) :
-- elles s'ouvrent sur l'écran qui a le focus, et le même raccourci les referme.
-- Pas de repli : sans la barre, il n'y a ni centre de contrôle ni serveur de
-- notifications.
local panels = "qs ipc -c minimal call panels "
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd(panels .. "controlCenter"), { description = "Centre de contrôle" })
-- Notifications : D pour ouvrir l'historique, Maj+D pour « Ne pas déranger »
-- (les critiques passent quand même), Ctrl+D pour tout effacer.
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd(panels .. "notifications"), { description = "Notifications" })
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd(panels .. "dnd"), { description = "Ne pas déranger" })
hl.bind(mainMod .. " + CONTROL + D", hl.dsp.exec_cmd(panels .. "clearNotifications"), { description = "Effacer les notifications" })

-- Bande de cartes (~/.config/quickshell/minimal/StageStrip.qml) : les autres
-- espaces, au bord gauche. Bref : elle sort et reste. Super tenu : chaque Tab
-- passe à la suivante, relâcher y va. Pousser la souris contre le bord gauche la
-- sort aussi.
hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd("qs ipc -c minimal call stage next"), { description = "Cartes des autres espaces" })

-- Toggle Fullscreen (Mode Focus)
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen(0), { description = "Plein écran" })

-- --- SECTION SCRATCHPAD (SUPER + S) ---
-- Envoie la fenêtre active dans le tiroir caché
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special" }), { description = "Envoyer la fenêtre dans le tiroir" })
-- Affiche/Cache le tiroir (toggle)
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special(), { description = "Afficher le tiroir" })

-- Navigation (Focus)
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }), { description = "Fenêtre de gauche" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Fenêtre de droite" })
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }), { description = "Fenêtre du dessus" })
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }), { description = "Fenêtre du dessous" })

-- Navigation (Workspaces) + déplacement de fenêtre vers un workspace
for i = 1, 10 do
	local key = i % 10 -- 10 est mappé sur la touche 0
	hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = i == 1 and "Aller à l'espace 1 (de même jusqu'à 0, le dixième)" or nil })
	hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = i == 1 and "Envoyer la fenêtre à l'espace 1 (de même jusqu'à 0)" or nil })
end

-- Switch de workspace avec la molette (ou défilement trackpad + Cmd)
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Espace de travail suivant" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Espace de travail précédent" })
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Déplacer la fenêtre" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Redimensionner la fenêtre" })

-- Plugins
-- Les dispatchers de plugins passent désormais par le namespace `hl.plugin`
-- (ex. hl.plugin.hyprexpo...). Voir la doc du plugin ; l'ancien binding
-- `bind = $mainMod, E, hyprexpo:expo, toggle` était déjà désactivé.

--------------------------------
---   SCREENSHOTS (SECURE)   ---
--------------------------------

-- Sélectionner une zone -> Presse-papier (Rapide & intuitif)
hl.bind(
	"SUPER + C",
	hl.dsp.exec_cmd(
		[[grim -g "$(slurp)" - | wl-copy && notify-send -t 2000 "Capture d'écran" "Zone copiée dans le presse-papier"]]
	),
	{ description = "Capturer une zone (copie)" }
)

-- Tout l'écran -> Presse-papier
hl.bind(
	"SUPER + SHIFT + C",
	hl.dsp.exec_cmd(
		[[grim - | wl-copy && notify-send -t 2000 "Capture d'écran" "Écran copié dans le presse-papier"]]
	),
	{ description = "Capturer l'écran (copie)" }
)

-- Sélectionner une zone -> Enregistrer dans ~/Images (Archive)
hl.bind(
	"SUPER + CONTROL + C",
	hl.dsp.exec_cmd(
		[[f="$HOME/Images/$(date +'%Y-%m-%d_%Hh%Mm%Ss').png"; grim -g "$(slurp)" "$f" && notify-send -t 2500 "Capture d'écran" "Enregistrée : $f"]]
	),
	{ description = "Capturer une zone (fichier)" }
)

-- Verrouiller quand on ferme le capot
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("loginctl lock-session"), { locked = true })
