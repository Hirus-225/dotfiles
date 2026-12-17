------------------
---- MONITORS ----
------------------

-- Voir https://wiki.hypr.land/Configuring/Basics/Monitors/
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-- Réglages persistants du volet Paramètres de Quickshell (minimal/Settings.qml) :
-- generated/monitors.lua renvoie une table de règles, une par sortie, qui
-- s'ajoutent à la règle par défaut ci-dessus. Fichier absent ou invalide :
-- seule la règle par défaut s'applique, la config ne casse jamais.
-- Ne pas éditer à la main : le volet le réécrit en entier.
local path  = (os.getenv("HOME") or "") .. "/.config/hypr/generated/monitors.lua"
local chunk = loadfile(path)
if chunk then
    local ok, rules = pcall(chunk)
    if ok and type(rules) == "table" then
        for _, r in ipairs(rules) do
            if type(r) == "table" and type(r.output) == "string" then
                pcall(hl.monitor, r)
            end
        end
    end
end
