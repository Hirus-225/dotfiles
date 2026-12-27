-- Couleurs : tokyonight (le thème par défaut de LazyVim, qui habille aussi tous
-- les plugins), repeint avec la palette matugen du fond d'écran, la même que la
-- barre, kitty et Yazi. Le fichier est écrit par
-- ~/.config/hypr/scripts/matugen_apps.py ; s'il manque, tokyonight reste tel quel.
local dir = vim.fn.expand("~/.cache/matugen")
local file = "colors-nvim.lua"

local function palette()
  local ok, p = pcall(dofile, dir .. "/" .. file)
  return ok and type(p) == "table" and p or nil
end

local function on_colors(c)
  local p = palette()
  if not p then
    return
  end
  local util = require("tokyonight.util")
  local mix = util.blend -- mix(a, part de a, b)
  local bg = p.surface
  -- Bases des mélanges que tokyonight fait lui-même (diagnostics, etc.).
  util.bg, util.fg = bg, p.on_surface
  local orange = mix(p.error, 0.5, p.yellow)
  local teal = mix(p.green, 0.5, p.primary)
  local purple = mix(p.tertiary, 0.6, p.primary)

  local new = {
    -- Fonds. « bg » doit rester égal au fond de kitty : c'est ce qui le garde
    -- transparent.
    bg = bg,
    bg_dark = p.surface_container_low,
    bg_dark1 = p.surface_container_low,
    bg_highlight = p.surface_container_high,
    bg_popup = p.surface_container,
    bg_float = p.surface_container,
    bg_sidebar = bg,
    bg_statusline = p.surface_container,
    bg_visual = p.primary_container,
    bg_search = mix(p.tertiary, 0.35, bg),
    black = mix(bg, 0.8, "#000000"),
    terminal_black = p.outline,
    border = p.outline_variant,
    border_highlight = p.primary,

    -- Textes
    fg = p.on_surface,
    fg_dark = p.on_surface_variant,
    fg_float = p.on_surface,
    fg_sidebar = p.on_surface_variant,
    fg_gutter = p.outline_variant,
    comment = p.outline,
    dark3 = p.outline,
    dark5 = p.outline,

    -- Accents
    blue = p.primary,
    blue0 = p.primary_container,
    blue1 = mix(p.primary, 0.6, p.secondary),
    blue2 = p.primary,
    blue5 = p.secondary,
    blue6 = p.on_primary_container,
    blue7 = p.primary_container,
    cyan = p.secondary,
    magenta = p.tertiary,
    magenta2 = p.error,
    purple = purple,
    red = p.error,
    red1 = p.error,
    orange = orange,
    yellow = p.yellow,
    green = p.green,
    green1 = teal,
    green2 = p.green,
    teal = teal,

    -- États
    error = p.error,
    warning = p.yellow,
    info = p.primary,
    hint = teal,
    todo = p.primary,
    git = { add = p.green, change = p.primary, delete = p.error, ignore = p.outline },
    diff = {
      add = mix(p.green, 0.2, bg),
      delete = mix(p.error, 0.2, bg),
      change = mix(p.primary, 0.12, bg),
      text = p.primary_container,
    },
    rainbow = { p.primary, p.yellow, p.green, teal, p.tertiary, purple, orange, p.error },
  }
  for k, v in pairs(new) do
    c[k] = v
  end

  local light = function(x)
    return mix(x, 0.7, "#ffffff")
  end
  c.terminal = {
    black = p.surface_container_highest,
    black_bright = p.outline,
    red = p.error,
    red_bright = light(p.error),
    green = p.green,
    green_bright = light(p.green),
    yellow = p.yellow,
    yellow_bright = light(p.yellow),
    blue = p.primary,
    blue_bright = light(p.primary),
    magenta = p.tertiary,
    magenta_bright = light(p.tertiary),
    cyan = p.secondary,
    cyan_bright = light(p.secondary),
    white = p.on_surface_variant,
    white_bright = p.on_surface,
  }
end

-- Suit le fond d'écran en direct. On surveille le dossier et non le fichier :
-- celui-ci est remplacé d'un coup (os.replace), ce qui casserait la surveillance.
local w, timer -- gardés ici, sinon le ramasse-miettes les fermerait
local function watch()
  w, timer = vim.uv.new_fs_event(), vim.uv.new_timer()
  if not w or not timer or vim.fn.isdirectory(dir) == 0 then
    return
  end
  w:start(dir, {}, function(err, name)
    if err or name ~= file then
      return
    end
    timer:start(100, 0, vim.schedule_wrap(function()
      -- Ne touche à rien si un autre thème a été choisi entre-temps.
      if (vim.g.colors_name or ""):find("^tokyonight") then
        vim.cmd.colorscheme(vim.g.colors_name)
      end
    end))
  end)
end

return {
  {
    "folke/tokyonight.nvim",
    opts = { on_colors = on_colors },
    init = watch,
  },
}
