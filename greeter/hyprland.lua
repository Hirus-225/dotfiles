-- Hyprland réduit au minimum, pour porter l'écran de connexion Quickshell.
-- Installé dans /etc/greetd/hyprland.lua par `./install.sh --only greeter`.
-- Aucun raccourci ici, exprès : personne n'est encore authentifié.

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
-- Échelle fixée comme dans la session (« auto » choisirait peut-être autre chose).
hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1 })

-- Claviers : à garder identiques à ~/.config/hypr/modules/input.lua, sinon le
-- mot de passe est tapé dans une autre disposition que sur l'écran verrouillé.
hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "mac",
        kb_model   = "applealu6",
        kb_options = "nodeadkeys",
        touchpad   = { natural_scroll = true },
    },
    misc = {
        disable_hyprland_logo      = true,
        disable_splash_rendering   = true,
        disable_watchdog_warning   = true, -- lancé sans start-hyprland, voir greeter.sh
        disable_hyprland_guiutils_check = true,
        key_press_enables_dpms     = true,
    },
    ecosystem  = { no_update_news = true, no_donation_nag = true },
    animations = { enabled = false },
    xwayland   = { enabled = false },
})
hl.device({
    name       = "casue-usb-kb",
    kb_layout  = "fr",
    kb_variant = "azerty",
    kb_model   = "",
    kb_options = "",
})

hl.on("hyprland.start", function()
    hl.exec_cmd('"$GREETER_DIR/greeter.sh" ui')
end)
