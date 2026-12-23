--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- Voir https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- et  https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/

hl.window_rule({
	-- Ignore les demandes de maximisation de toutes les applis.
	name = "suppress-maximize-events",
	match = { class = ".*" },

	suppress_event = "maximize",
})

hl.window_rule({
	-- Corrige des soucis de drag & drop avec XWayland
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},

	no_focus = true,
})

-- Hyprland-run windowrule
hl.window_rule({
	name = "move-hyprland-run",
	match = { class = "hyprland-run" },

	move = "20 monitor_h-120",
	float = true,
})

-- Fenêtres flottantes centrées, avec une taille imposée.
for _, rule in ipairs({
	{ name = "floating-kitty", class = "floating_kitty", size = "1000 600", opacity = 0.95 },
	{ name = "waypaper", class = "waypaper", size = "400 500" },
	{ name = "gnome-calculator", class = "org.gnome.Calculator", size = "400 600" },
	{ name = "pavucontrol", class = "org.pulseaudio.pavucontrol", size = "500 400" },
	{ name = "blueman-manager", class = "blueman-manager", size = "600 400" },
	-- { name = "1password", class = "^(1[Pp]assword|com\\.onepassword\\.OnePassword)$", size = "1000 500" },
	{ name = "portal-gtk", class = "xdg-desktop-portal-gtk", size = "600 400" },
	{ name = "onlyoffice", class = "DesktopEditors" },
	-- Blip (appli Kotlin/XWayland) s'annonce avec la classe « MainKt ».
	{ name = "blip", class = "MainKt" },
}) do
	hl.window_rule({
		name = "float-" .. rule.name,
		match = { class = rule.class },
		float = true,
		center = true,
		size = rule.size,
		opacity = rule.opacity,
	})
end

-- Fenêtre Paramètres de Quickshell. Reconnue à son titre : toutes les fenêtres
-- de Quickshell partagent la même classe.
hl.window_rule({
	name = "quickshell-settings",
	match = { class = "^org\\.quickshell$", title = "^Paramètres$" },
	float = true,
	center = true,
	size = "1000 660",
})

-- Little Zen (fenêtre « rapide » de Zen Browser) : flottante et centrée.
-- Elle a la même classe que les fenêtres Zen normales (« zen ») ; seul son
-- titre la distingue. Ce titre est posé APRÈS l'ouverture, donc une
-- window_rule statique (float/center) ne l'attraperait pas : on réagit à
-- l'événement de changement de titre, en deux temps :
--   1. « Little Zen » (page pas encore chargée, ou barre d'adresse seule)
--      → flottante, centrée, épinglée ;
--   2. « <page> — Little Zen » (une page est chargée) → taille imposée et
--      recentrage, une seule fois par fenêtre (pour ne pas la ramener au
--      centre à chaque navigation si on l'a déplacée).
-- Format « paysage » façon macOS/Windows (écran 1440×900).
local LITTLE_ZEN_SIZE = { x = 1200, y = 720 }
local little_zen_sized = {}

local function little_zen(w)
	if not w or not w.class:match("^zen") then
		return
	end
	local title = w.title or ""
	if not title:match("Little Zen$") then
		return
	end
	if not w.floating then
		hl.dispatch(hl.dsp.window.float({ action = "enable", window = w }))
		hl.dispatch(hl.dsp.window.center({ window = w }))
		-- Épinglée : elle reste visible quand on change de workspace.
		hl.dispatch(hl.dsp.window.pin({ action = "enable", window = w }))
	end
	if title:match(" — Little Zen$") and not little_zen_sized[w.address] then
		little_zen_sized[w.address] = true
		hl.dispatch(hl.dsp.window.resize({ x = LITTLE_ZEN_SIZE.x, y = LITTLE_ZEN_SIZE.y, window = w }))
		hl.dispatch(hl.dsp.window.center({ window = w }))
	end
end

hl.on("window.open", little_zen)
hl.on("window.title", little_zen)
hl.on("window.close", function(w)
	if w then
		little_zen_sized[w.address] = nil
	end
end)

-- Envoyer Obsidian dans le workspace spécial
hl.window_rule({
	name = "obsidian-special",
	match = { class = "obsidian" },
	workspace = "special",
})

-- Redimensionner les fenêtres (répétition à l'appui maintenu, delta en pixels)
local resize = { repeating = true, description = "Redimensionner la fenêtre" }
hl.bind("SUPER + ALT + right", hl.dsp.window.resize({ x = 30, y = 0, relative = true }), resize)
hl.bind("SUPER + ALT + left", hl.dsp.window.resize({ x = -30, y = 0, relative = true }), resize)
hl.bind("SUPER + ALT + up", hl.dsp.window.resize({ x = 0, y = -30, relative = true }), resize)
hl.bind("SUPER + ALT + down", hl.dsp.window.resize({ x = 0, y = 30, relative = true }), resize)
