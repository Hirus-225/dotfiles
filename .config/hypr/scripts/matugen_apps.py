#!/usr/bin/env python3
"""Couleurs de Hyprland, du terminal, de Neovim et des fichiers, alignées sur la barre Quickshell.

Appelé par refresh_colors.sh après matugen. Écrit dans ~/.cache/matugen/ :
  - colors-hyprland.lua (chargé par ~/.config/hypr/modules/colors.lua)
  - colors-kitty.conf (include dans ~/.config/kitty/kitty.conf)
  - colors-nvim.lua   (lu par ~/.config/nvim/lua/plugins/theme.lua)
  - yazi-theme.toml   (lien depuis ~/.config/yazi/theme.toml)
  - colors-gtk3.css   (@import dans ~/.config/gtk-3.0/gtk.css : Thunar, apps GTK3)
  - colors-gtk4.css   (@import dans ~/.config/gtk-4.0/gtk.css : apps libadwaita)

Mêmes rôles Material que Theme.qml et swaync, avec le même repli pywal si la
palette matugen manque. Écriture atomique (os.replace) pour chaque fichier.

Usage : matugen_apps.py <quickshell.json> <wal colors.json> <dossier de sortie>
"""
import json
import os
import sys
import tempfile

mat_path, wal_path, out_dir = sys.argv[1:4]

ROLES = [
    "surface", "surface_container_low", "surface_container",
    "surface_container_high", "surface_container_highest",
    "on_surface", "on_surface_variant", "outline", "outline_variant",
    "primary", "on_primary", "primary_container", "on_primary_container",
    "secondary", "tertiary", "error", "on_error",
]

try:
    colors = json.load(open(mat_path))["colors"]
    c = {r: colors[r]["dark"]["color"] for r in ROLES}
    source = "matugen"
except Exception:
    wal = json.load(open(wal_path))
    w, sp = wal["colors"], wal["special"]
    c = {
        "surface": sp["background"],
        "surface_container_low": sp["background"],
        "surface_container": sp["background"],
        "surface_container_high": w["color0"],
        "surface_container_highest": w["color8"],
        "on_surface": sp["foreground"],
        "on_surface_variant": w["color7"],
        "outline": w["color7"],
        "outline_variant": w["color8"],
        "primary": w["color4"],
        "on_primary": sp["background"],
        "primary_container": w["color8"],
        "on_primary_container": sp["foreground"],
        "secondary": w["color5"],
        "tertiary": w["color6"],
        "error": w["color1"],
        "on_error": sp["background"],
    }
    source = "pywal (repli)"

HEADER = f"Généré par ~/.config/hypr/scripts/matugen_apps.py ({source}). Ne pas éditer."


def write(name, text):
    path = os.path.join(out_dir, name)
    fd, tmp = tempfile.mkstemp(dir=out_dir, prefix=f".{name}.")
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)


# --- Yazi ---------------------------------------------------------------
# Seules les sections stylées sont surchargées ; Yazi garde son preset pour
# le reste (icônes, règles de type de fichier par extension).
# Silhouette de la barre : onglets et mode en « pills » arrondies (Nerd Font).
def s(**kw):
    parts = []
    for k, v in kw.items():
        parts.append(f'{k} = {"true" if v is True else json.dumps(v)}')
    return "{ " + ", ".join(parts) + " }"


P, OP = c["primary"], c["on_primary"]
PC, OPC = c["primary_container"], c["on_primary_container"]
FG, FGV = c["on_surface"], c["on_surface_variant"]
HI, OV, OUT = c["surface_container_highest"], c["outline_variant"], c["outline"]
SEC, TER, ERR, OERR = c["secondary"], c["tertiary"], c["error"], c["on_error"]
PILL = '{ open = "", close = "" }'

yazi = f"""# {HEADER}
#:schema https://yazi-rs.github.io/schemas/theme.json

[mgr]
cwd = {s(fg=P, bold=True)}
find_keyword  = {s(fg=P, bold=True, underline=True)}
find_position = {s(fg=TER, bold=True)}
marker_copied   = {s(fg=SEC, bg=SEC)}
marker_cut      = {s(fg=ERR, bg=ERR)}
marker_marked   = {s(fg=TER, bg=TER)}
marker_selected = {s(fg=P, bg=P)}
count_copied   = {s(fg=OP, bg=SEC)}
count_cut      = {s(fg=OERR, bg=ERR)}
count_selected = {s(fg=OP, bg=P)}
border_symbol = "│"
border_style  = {s(fg=OV)}

[tabs]
active   = {s(fg=OP, bg=P, bold=True)}
inactive = {s(fg=FGV, bg=HI)}
sep_inner = {PILL}
sep_outer = {PILL}

[mode]
normal_main = {s(fg=OP, bg=P, bold=True)}
normal_alt  = {s(fg=FG, bg=HI)}
select_main = {s(fg=OP, bg=SEC, bold=True)}
select_alt  = {s(fg=FG, bg=HI)}
unset_main  = {s(fg=OERR, bg=ERR, bold=True)}
unset_alt   = {s(fg=FG, bg=HI)}

[indicator]
parent  = {s(fg=FG, bg=HI)}
current = {s(fg=OPC, bg=PC, bold=True)}
preview = {s(fg=FG, bg=HI)}

[status]
sep_left  = {PILL}
sep_right = {PILL}
perm_sep   = {s(fg=OUT)}
perm_type  = {s(fg=P)}
perm_read  = {s(fg=TER)}
perm_write = {s(fg=ERR)}
perm_exec  = {s(fg=SEC)}
progress_label  = {s(fg=FG, bold=True)}
progress_normal = {s(fg=P, bg=HI)}
progress_error  = {s(fg=ERR, bg=HI)}

[which]
border          = {s(fg=OV)}
cand            = {s(fg=P)}
rest            = {s(fg=OUT)}
desc            = {s(fg=FGV)}
separator_style = {s(fg=OUT)}

[confirm]
border  = {s(fg=OV)}
title   = {s(fg=P, bold=True)}
btn_yes = {s(fg=OP, bg=P)}

[spot]
border   = {s(fg=OV)}
title    = {s(fg=P, bold=True)}
tbl_col  = {s(fg=P)}
tbl_cell = {s(fg=OPC, bg=PC)}

[notify]
title_info  = {s(fg=P)}
title_warn  = {s(fg=TER)}
title_error = {s(fg=ERR)}

[pick]
border = {s(fg=OV)}
active = {s(fg=P, bold=True)}

[input]
border   = {s(fg=P)}
selected = {s(fg=OPC, bg=PC)}

[cmp]
border = {s(fg=OV)}
active = {s(fg=OPC, bg=PC)}

[tasks]
border  = {s(fg=OV)}
hovered = {s(fg=P, bold=True)}

[help]
border  = {s(fg=OV)}
chord   = {s(fg=P)}
hovered = {s(fg=OPC, bg=PC, bold=True)}

[filetype]
rules = [
\t{{ mime = "**/image/*", fg = "{TER}" }},
\t{{ mime = "**/{{audio,video}}/*", fg = "{SEC}" }},
\t{{ mime = "**/application/{{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}}", fg = "{ERR}" }},
\t{{ mime = "**/application/{{pdf,doc,rtf}}", fg = "{FGV}" }},
\t{{ mime = "vfs/{{absent,stale}}", fg = "{OUT}" }},
\t{{ url = "*", is = "orphan", fg = "{OERR}", bg = "{ERR}" }},
\t{{ url = "*", is = "exec", fg = "{SEC}", bold = true }},
\t{{ url = "*", is = "dummy", fg = "{OERR}", bg = "{ERR}" }},
\t{{ url = "*/", is = "dummy", fg = "{OERR}", bg = "{ERR}" }},
\t{{ url = "*/", fg = "{P}" }},
\t{{ url = "*", fg = "{FG}" }},
]
"""
write("yazi-theme.toml", yazi)

# --- Hyprland (bordures, fond avant awww) --------------------------------
# Hexadécimal nu : apparence.lua met rgb(), ou rgba() avec sa transparence.
write("colors-hyprland.lua", f"-- {HEADER}\nreturn {{\n" + "".join(
    f'    {k} = "{v.lstrip("#")[:6]}",\n' for k, v in c.items()
) + "}\n")

# --- Kitty --------------------------------------------------------------
# Même fond et mêmes accents que la barre. Material n'a ni vert ni jaune, dont
# le terminal a besoin (git diff, invite zsh, avertissements) : deux teintes
# fixes, de la même clarté que les autres, tirées un peu vers « primary ».
def mix(a, b, t):
    """Mélange a vers b ; t = part de b, de 0 à 1."""
    ca, cb = (bytes.fromhex(x.lstrip("#")[:6]) for x in (a, b))
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(ca, cb))


GREEN, YELLOW = mix("#a3d9a5", P, 0.15), mix("#ecd08c", P, 0.15)
ANSI = [HI, ERR, GREEN, YELLOW, P, TER, SEC, FGV]
# Variantes vives : éclaircies, sauf 8 (texte discret, suggestions de zsh).
ANSI += [OUT] + [mix(x, "#ffffff", 0.3) for x in ANSI[1:7]] + [FG]

KITTY = {
    "foreground": FG,
    "background": c["surface"],
    "cursor": P,
    "cursor_text_color": OP,
    "selection_foreground": OPC,
    "selection_background": PC,
    "url_color": P,
    "active_border_color": P,
    "inactive_border_color": OV,
    "active_tab_foreground": OP,
    "active_tab_background": P,
    "inactive_tab_foreground": FGV,
    "inactive_tab_background": HI,
    **{f"color{i}": x for i, x in enumerate(ANSI)},
}
write("colors-kitty.conf", f"# {HEADER}\n" + "".join(f"{k} {v}\n" for k, v in KITTY.items()))

# --- Neovim -------------------------------------------------------------
# Les rôles tels quels, plus le vert et le jaune du terminal : theme.lua les
# place dans tokyonight, et surveille ce fichier pour suivre en direct.
write("colors-nvim.lua", f"-- {HEADER}\nreturn {{\n" + "".join(
    f'  {k} = "{v}",\n' for k, v in {**c, "green": GREEN, "yellow": YELLOW}.items()
) + "}\n")

# --- GTK ----------------------------------------------------------------
# Couleurs nommées de libadwaita, que adw-gtk3 reprend pour GTK3.
GTK = {
    "accent_color": P,
    "accent_bg_color": P,
    "accent_fg_color": OP,
    "window_bg_color": c["surface"],
    "window_fg_color": FG,
    "view_bg_color": c["surface"],
    "view_fg_color": FG,
    "headerbar_bg_color": c["surface_container"],
    "headerbar_fg_color": FG,
    "headerbar_backdrop_color": c["surface"],
    "headerbar_border_color": OV,
    "sidebar_bg_color": c["surface_container_low"],
    "sidebar_fg_color": FG,
    "sidebar_backdrop_color": c["surface"],
    "secondary_sidebar_bg_color": c["surface_container_low"],
    "secondary_sidebar_fg_color": FG,
    "card_bg_color": c["surface_container"],
    "card_fg_color": FG,
    "dialog_bg_color": c["surface_container_high"],
    "dialog_fg_color": FG,
    "popover_bg_color": c["surface_container_high"],
    "popover_fg_color": FG,
    "thumbnail_bg_color": c["surface_container_high"],
    "thumbnail_fg_color": FG,
    "destructive_color": ERR,
    "destructive_bg_color": ERR,
    "destructive_fg_color": OERR,
    "error_color": ERR,
    "error_bg_color": ERR,
    "error_fg_color": OERR,
    "warning_color": TER,
    "success_color": SEC,
}

gtk3 = f"/* {HEADER} */\n" + "".join(f"@define-color {k} {v};\n" for k, v in GTK.items())
write("colors-gtk3.css", gtk3)

# libadwaita >= 1.6 lit des variables CSS ; on garde aussi les couleurs
# nommées pour les applis GTK4 plus anciennes.
gtk4 = gtk3 + ":root {\n" + "".join(
    f"  --{k.replace('_', '-')}: {v};\n" for k, v in GTK.items()
) + "}\n"
write("colors-gtk4.css", gtk4)
