-- Palette matugen (rôles Material), générée depuis le fond d'écran courant : la
-- même que la barre, kitty, Neovim et Yazi.
--
-- `scripts/matugen_apps.py`, appelé par `scripts/refresh_colors.sh`, écrit
-- ~/.cache/matugen/colors-hyprland.lua (table Lua). Ce module la charge et
-- retombe sur une palette de secours si elle manque : la config ne casse jamais.
-- hyprlock, resté en hyprlang, lit encore la palette pywal.
--
-- Valeurs en hexadécimal nu : "rgb(" .. colors.primary .. ")".

-- Palette de secours. Ne pas l'éditer pour changer de couleurs : elle ne sert
-- que de filet si le fichier généré est absent.
local fallback = {
    surface                   = "111318",
    surface_container_low     = "1a1b20",
    surface_container         = "1e1f25",
    surface_container_high    = "282a2f",
    surface_container_highest = "33353a",
    on_surface                = "e2e2e9",
    on_surface_variant        = "c4c6d0",
    outline                   = "8e9099",
    outline_variant           = "44474f",
    primary                   = "adc6ff",
    on_primary                = "102f60",
    primary_container         = "2b4678",
    on_primary_container      = "d8e2ff",
    secondary                 = "bfc6dc",
    tertiary                  = "debcdf",
    error                     = "ffb4ab",
    on_error                  = "690005",
}

local colors = {}

local path  = (os.getenv("HOME") or "") .. "/.cache/matugen/colors-hyprland.lua"
local chunk = loadfile(path)
if chunk then
    local ok, loaded = pcall(chunk)
    if ok and type(loaded) == "table" then
        colors = loaded
    end
end

-- Toute couleur manquante est résolue depuis la palette de secours.
return setmetatable(colors, { __index = fallback })
