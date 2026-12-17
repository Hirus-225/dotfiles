---------------------------
---- MEDIA CONTROLS ----
---------------------------

-- Rappel de correspondance avec l'ancienne syntaxe :
--   bindel -> { locked = true, repeating = true }
--   bindl  -> { locked = true }

local osd    = { locked = true, repeating = true }
local locked = { locked = true }

-- --- Volume et luminosité : OSD Quickshell ---
-- L'OSD est la pastille de l'horloge de la barre Quickshell
-- (~/.config/quickshell/minimal/Osd.qml). Elle réagit d'elle-même aux
-- changements de PipeWire et de /sys/class/backlight : ces touches n'ont qu'à
-- changer la valeur, sans client d'OSD. Appeler aussi SwayOSD ici afficherait
-- deux OSD à chaque touche.
--
-- Volume plafonné à 100 % (-l 1), comme le slider de la barre. Monter le son
-- lève la sourdine, comme la molette de la barre.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 && wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), osd)
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),                                                   osd)
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),                                               locked)

-- Plancher à 1 % : à 0 le rétroéclairage s'éteint et l'écran devient noir.
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -q -d intel_backlight --min-value=1% set 5%+"), osd)
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q -d intel_backlight --min-value=1% set 5%-"), osd)

-- Retour à SwayOSD : remplacer les cinq lignes ci-dessus par celles-ci, et
-- réactiver swayosd-server + swayosd-libinput-backend dans autostart.lua.
-- hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume raise"),       osd)
-- hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume lower"),       osd)
-- hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("swayosd-client --output-volume mute-toggle"), locked)
-- hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("swayosd-client --device intel_backlight --brightness raise"), osd)
-- hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("swayosd-client --device intel_backlight --brightness lower"), osd)

-- --- Rétroéclairage du clavier (F5 et F6) ---
-- brightnessctl pilote la LED smc::kbd_backlight ; le script affiche l'OSD
-- Quickshell (par IPC).
hl.bind("XF86KbdBrightnessUp",   hl.dsp.exec_cmd("~/.config/hypr/scripts/kbd_backlight.sh up"),   osd)
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("~/.config/hypr/scripts/kbd_backlight.sh down"), osd)

-- --- Verrouillage majuscule ---
-- OSD Quickshell. Au RELÂCHEMENT, quand Hyprland a déjà basculé l'état, et
-- non_consuming : la touche doit garder son effet.
hl.bind("Caps_Lock", hl.dsp.exec_cmd("~/.config/hypr/scripts/capslock_osd.sh"), { release = true, non_consuming = true })

-- --- Contrôles Media (F7, F8, F9) ---
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), locked)
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   locked)
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       locked)
