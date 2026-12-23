------------------
---- RÉGLAGES ----
------------------

-- Options changées depuis la fenêtre Paramètres de Quickshell
-- (minimal/HyprSettings.qml) : generated/settings.lua renvoie une table pour
-- hl.config. Chargé en DERNIER : ces choix l'emportent sur apparence.lua,
-- animations.lua et input.lua, qui restent les valeurs par défaut.
-- Fichier absent ou invalide : rien ne change, la config ne casse jamais.
-- Ne pas éditer generated/settings.lua à la main : il est réécrit en entier.
local path = (os.getenv("HOME") or "") .. "/.config/hypr/generated/settings.lua"
local chunk = loadfile(path)
if chunk then
	local ok, settings = pcall(chunk)
	if ok and type(settings) == "table" then
		pcall(hl.config, settings)
	end
end
