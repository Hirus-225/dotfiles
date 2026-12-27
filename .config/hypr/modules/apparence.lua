-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Voir https://wiki.hypr.land/Configuring/Basics/Variables/

local colors = require("modules.colors")
local primary, tertiary = "rgb(" .. colors.primary .. ")", "rgb(" .. colors.tertiary .. ")"

-- --- APPARENCE (Look "Glass" & Moderne) ---
hl.config({
	general = {
		gaps_in = 6,
		gaps_out = 12,
		border_size = 2,

		col = {
			-- 3 stops, dégradé animé (voir l'animation `borderangle`)
			active_border = { colors = { primary, tertiary, primary }, angle = 45 },
			inactive_border = "rgba(" .. colors.outline_variant .. "aa)", -- Gris discret pour les fenêtres inactives
		},

		layout = "dwindle",

		resize_on_border = true, -- Active le redimensionnement aux bords
		extend_border_grab_area = 20, -- Augmente la zone de clic autour du bord (en pixels)
		hover_icon_on_border = true, -- Change le curseur quand tu es sur le bord
	},

	decoration = {
		rounding = 12,

		-- Profondeur : focus lisible + effet "verre"
		active_opacity = 1.0,
		inactive_opacity = 0.92,
		dim_inactive = true,
		dim_strength = 0.1,

		blur = {
			enabled = true,
			size = 6,
			passes = 2,
			new_optimizations = true,
			xray = true, -- le blur voit à travers les fenêtres : plus vif et moins gourmand
			ignore_opacity = true, -- floute même le contenu transparent
			noise = 0.015, -- grain subtil "givre"
			popups = true, -- floute aussi les popups/menus
		},

		shadow = {
			enabled = true,
			range = 30,
			render_power = 2,
			color = "rgba(00000055)",
			color_inactive = "rgba(00000022)", -- ombres discrètes hors focus
			offset = { 0, 8 }, -- ombre portée vers le bas
		},
	},
})

-- Blur sur les layers (waybar, gtklock)
-- NB : en syntaxe Lua, `name` est l'identifiant de la règle et `match.namespace`
-- est le motif qui cible réellement le layer.
for _, ns in ipairs({
	"waybar",
	--"swaync-notification-window",
	--"swaync-control-center",
	"gtklock",
}) do
	hl.layer_rule({
		name = "blur-" .. ns,
		match = { namespace = "^" .. ns .. "$" },
		blur = true,
	})
end

-- Barre Quickshell : la surface est transparente, seules les pastilles ont un
-- fond (translucide, alpha 0.78). ignore_alpha limite le flou aux pixels plus
-- opaques que le seuil : les pastilles sont floutées, l'espace entre elles
-- reste net. Le namespace est posé dans ~/.config/quickshell/minimal/Bar.qml.
hl.layer_rule({
	name = "blur-quickshell-bar",
	match = { namespace = "^quickshell-bar$" },
	blur = true,
	ignore_alpha = 0.3,
})

-- Coins d'écran arrondis de Quickshell (ScreenCorner.qml) : quatre petites
-- surfaces fixes. Sans no_anim, elles glisseraient ou apparaîtraient en fondu
-- à chaque démarrage du shell, comme n'importe quel layer.
hl.layer_rule({
	name = "noanim-quickshell-corners",
	match = { namespace = "^quickshell-corners$" },
	no_anim = true,
})

-- Tiroir à fichiers de Quickshell (ShelfWindow.qml) : il naît exactement sur la
-- pastille de l'îlot et s'anime lui-même. Une animation de Hyprland par-dessus
-- ferait clignoter la pastille au départ et à l'arrivée.
hl.layer_rule({
	name = "noanim-quickshell-shelf",
	match = { namespace = "^quickshell-shelf$" },
	no_anim = true,
})

-- Bande de cartes de Quickshell (StageStrip.qml) : les cartes glissent et
-- s'envolent d'elles-mêmes, un fondu de Hyprland par-dessus les brouillerait.
hl.layer_rule({
	name = "noanim-quickshell-stage",
	match = { namespace = "^quickshell-stage(-edge)?$" },
	no_anim = true,
})

-- Fenêtres centrées de Quickshell (Modal.qml : mot de passe, note rapide) : tout l'écran flouté derrière un voile.
-- xray désactivé ici : sinon le flou traverserait les fenêtres et ne montrerait
-- que le fond d'écran. Simple fondu, la bulle s'anime d'elle-même.
hl.layer_rule({
	name = "blur-quickshell-modal",
	match = { namespace = "^quickshell-(auth|note)$" },
	blur = true,
	xray = false,
	ignore_alpha = 0.05,
	animation = "fade",
})
