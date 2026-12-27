-------------------
---- AUTOSTART ----
-------------------

-- Voir https://wiki.hypr.land/Configuring/Basics/Autostart/
-- Équivalent Lua des anciens `exec-once` : on s'abonne à l'événement
-- "hyprland.start", qui ne se déclenche qu'au démarrage (pas sur `hyprctl reload`).

hl.on("hyprland.start", function()
	hl.exec_cmd("qs -c minimal -d")
	-- hl.exec_cmd("~/.config/waybar/scripts/launch.sh")
	-- Le bouton d'alimentation ouvre un menu au lieu d'éteindre (logind).
	hl.exec_cmd("~/.config/hypr/scripts/power_button.sh")
	hl.exec_cmd("nm-applet --indicator") -- Wi-Fi
	hl.exec_cmd("blueman-applet") -- Bluetooth
	hl.exec_cmd("awww-daemon 2>/dev/null &")
	-- Palette : on RESTAURE celle du dernier fond choisi (wal -R), au lieu de
	-- la recalculer sur une image fixe. awww-daemon réaffiche le dernier
	-- fond ; recalculer sur od_outrun_wave.png donnait à chaque
	-- démarrage des couleurs qui ne correspondaient plus au fond affiché.
	-- od_outrun_wave.png ne sert plus qu'au tout premier démarrage (pas de
	-- cache pywal). -n : c'est awww qui affiche le fond, pas pywal.
	-- -s : les terminaux suivent matugen (refresh_colors.sh), pas pywal.
	hl.exec_cmd(
		"(wal -R -n -s -q || wal -i /home/zogoue_charles/Images/Wallpapers/od_outrun_wave.png -n -s -q) && ~/.config/hypr/scripts/refresh_colors.sh"
	)
	-- Pas de `awww restore` : awww-daemon réaffiche seul le dernier fond (cache).
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")

	-- Agent polkit (élévations GUI : blueman, gnome-disks, montages…) : la barre
	-- Quickshell (minimal/Polkit.qml). hyprpolkitagent reste installé en repli,
	-- mais désactivé : polkit n'accepte qu'un agent par session.
	-- Retour en arrière : systemctl --user enable --now hyprpolkitagent, puis
	-- relancer la barre.

	-- SwayOSD n'est plus lancé : l'îlot de la barre Quickshell affiche volume,
	-- luminosité, clavier ET verrouillage majuscule (capslock_osd.sh).
	-- hl.exec_cmd("swayosd-server")
	-- hl.exec_cmd("swayosd-libinput-backend")
	hl.exec_cmd("hypridle")
	hl.exec_cmd("hyprpm reload -n")
end)
