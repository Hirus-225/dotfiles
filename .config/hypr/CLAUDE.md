# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Personal Hyprland (Wayland compositor) configuration for an Arch Linux MacBook. Not a software project — these are runtime config files read by `hyprland.lua` and the Hypr ecosystem daemons (`hypridle`, `hyprlock`). Comments throughout are in French; match that language when editing existing comments.

**Config language:** since Hyprland 0.55 the compositor config is **Lua**, not hyprlang. The entrypoint is `hyprland.lua`; Hyprland picks it over `hyprland.conf` at startup (the choice is made once, at launch). The legacy `.conf` files are still on disk but **inert** — they are the revert path, not the live config. Timestamped snapshots of the pre-migration tree live in `backups/`.

`hyprlock` and `hypridle` are separate programs and have **not** migrated: `hyprlock.conf` and `hypridle.conf` are still hyprlang.

## Dotfiles (since 2026-12-17)

`~/.config/hypr` is a **symlink** to `~/Projets/dotfiles/.config/hypr` (git repo
`Hirus-225/dotfiles`, **public**). Editing here edits the repo; `git pull`/`checkout` there changes
the live config at once. Never move or delete `~/Projets/dotfiles`. Paths listed in the repo's
`links.txt` are linked by `install.sh` (which also installs `packages/*.txt`); machine-specific or
generated files are kept out by the repo's `.gitignore` (`generated/`, `.claude/`, `*.bak`, archives). The pre-link folders are
`~/.config/*.bak-2026-12-17_193845`.

## Applying / testing changes

There is no build or test step.

- `Hyprland --verify-config` — **validate without restarting**. Parses the config and prints `config ok` or the errors. Use this after every edit; it is the only safe check while a session is running.
- `hyprctl reload` — apply changes to `hyprland.lua` or any `modules/*.lua`. Re-executes the whole Lua config.
- Lock screen: **Quickshell** (`~/.config/quickshell/lock`), not hyprlock, since 2026-12-13. Every lock path
  (Super+L, lid, launcher, idle, sleep) goes `loginctl lock-session` → hypridle `lock_cmd = qs -n -c lock`;
  never call a locker directly. Preview without locking: `QS_LOCK_PREVIEW=1 qs -c lock`.
  `misc.allow_session_lock_restore = true` (animations.lua) lets a new locker take over if one dies.
  `hyprlock.conf` is kept as the revert path. Its background is `~/.cache/wal/lock_wallpaper.jpg`,
  pre-scaled and pre-blurred by `scripts/lock_wallpaper.sh`, which both wallpaper paths call
  (`set_wallpaper.sh` and waypaper's `post_command`).
- **DPMS: `hyprctl dispatch dpms on|off` does NOT work with the Lua config** (hyprctl hands the line
  to `hl.dispatch()`, which fails to parse it). Use `scripts/dpms.sh on|off`, which sends
  `hl.dsp.dpms({ action = "..." })`. hypridle and the Quickshell lock both go through it.
- **Power button**: `scripts/power_button.sh` (autostart) holds a logind `handle-power-key` inhibitor for the
  lifetime of Hyprland; the `XF86PowerOff` bind opens the launcher's power tab. Without the inhibitor,
  logind powers off at once. On the greeter (no inhibitor) the button still powers off.
- `hyprctl reload && pkill hypridle && hypridle &` — apply `hypridle.conf` changes.
- Permission changes (`modules/permissions.lua`) require a full Hyprland **restart**, not a reload — they are not applied on the fly.

Errors also land in `journalctl --user -xe -t Hyprland` and `hyprctl configerrors`.

## Architecture

`hyprland.lua` is the entrypoint. It does nothing but `require` the modules in a fixed order, so **order matters** — colors must load before the modules that consume them. Order: monitors → my_programs → autostart → variables → permissions → colors → apparence → animations → input → raccourcis-clavier → media-controls → workspaces → reglages.

`require` is rooted at the config directory (`package.path` starts with `~/.config/hypr/?.lua`), so submodules are addressed with a dot: `require("modules.colors")`.

Each module owns one concern:
- `my_programs.lua` — **returns a table** (`terminal`, `fileManager`, `menu`) that `raccourcis-clavier.lua` requires. Replaces the old `$terminal`/`$menu` hyprlang variables.
- `colors.lua` — **returns the matugen palette table** (see below).
- `raccourcis-clavier.lua` — keybindings via `hl.bind("SUPER + K", hl.dsp....)`. `mainMod = "SUPER"`. Workspace nav is generated in a `for i = 1, 10` loop. Screenshots (grim/slurp), scratchpad (`SUPER+S`), lid-close lock.
- `media-controls.lua` — volume/brightness/media keys call `wpctl`/`brightnessctl` directly; the OSD is the Quickshell island (Caps Lock: `scripts/capslock_osd.sh`). SwayOSD is no longer started (commented binds kept as the revert path). Old bind suffixes map to option tables: `bindel` → `{ locked = true, repeating = true }`, `bindl` → `{ locked = true }`, `binde` → `{ repeating = true }`, `bindm` → `{ mouse = true }`.
- `workspaces.lua` — window rules (floating apps, sizes, special-workspace assignment) AND resize keybinds. Repetitive float+center+size rules are generated from a table literal.
- `input.lua` — `us`/`mac` layout by default, per-device override (`casue-usb-kb` → French azerty) via `hl.device`. Natural scroll + 3-finger workspace gesture via `hl.gesture`.
- `apparence.lua` — look & feel (gaps, blur, shadows, rounding) plus `hl.layer_rule` blur for waybar/gtklock.
- `animations.lua` — `hl.curve` (beziers) + `hl.animation` (leaves), plus dwindle/master/misc. The `workspaces` leaf has a counterpart in Quickshell: `settleDelay` in `StageStrip.qml`.
- `autostart.lua` — the old `exec-once` list, now `hl.on("hyprland.start", ...)` + `hl.exec_cmd`. That event fires only at startup, not on `hyprctl reload`, which preserves exec-once semantics. `hl.exec_cmd` runs its argument through a shell, so `&&`, `&` and `$(...)` work.

### Lua API reference

The authoritative, version-matched API reference is installed locally — prefer it over the wiki:
- `/usr/share/hypr/stubs/hl.meta.lua` — full LuaLS type stubs: every `hl.*` function, every dispatcher under `hl.dsp.*`, every config key, every event name.
- `/usr/share/hypr/hyprland.lua` — the shipped default config, i.e. worked examples of every construct.

`hl.dsp.*` builders are lazy: they validate their arguments at `hl.bind()` time, not when called. A bad dispatcher arg surfaces as a Lua error naming the expected shape.

## Generated settings (`generated/`)

Written **only** by the Quickshell settings (`~/.config/quickshell/minimal/Settings.qml`, `HyprSettings.qml`), always
rewritten whole — never edit by hand. `generated/monitors.lua` returns a table of `hl.monitor` specs,
applied by `modules/monitors.lua` after the catch-all rule (missing/invalid file → catch-all only).
`generated/hypridle.conf` holds the idle listeners, `source`d by `hypridle.conf` (the pre-split file
is `hypridle.conf.bak`); its `# qs:dpms=… lock=… suspend=…` line is what Quickshell reads back.
`generated/settings.lua` returns an `hl.config` table with only the options changed in the settings window;
`modules/reglages.lua` applies it last, so it overrides `apparence.lua`/`animations.lua`/`input.lua`.
Binds carry a `description`, shown by the window's Shortcuts page: give one to every new bind.

## Dynamic theming (the one non-obvious system)

Colors are **not hardcoded** — they come from the current wallpaper, through matugen (pywal remains for hyprlock and the fallbacks):

1. `scripts/set_wallpaper.sh <image>` (Quickshell wallpaper picker; waypaper does the same via its
   `post_command`) shows it with awww and runs `wal -i <image> -n -s`, which writes `~/.cache/wal/colors`.
   `-s` matters: without it pywal recolors every open terminal, over kitty's matugen palette.
   At login, autostart runs `wal -R -n -s` (restore the last palette, matching the cached wallpaper awww-daemon restores by itself),
   falling back to `od_outrun_wave.png` only without a pywal cache.
2. `scripts/refresh_colors.sh` writes that pywal palette atomically to `~/.cache/wal/colors-hyprland.conf`
   (hyprlang), still `source`d by `hyprlock.conf`.
3. `modules/colors.lua` loads `~/.cache/matugen/colors-hyprland.lua` (Material roles, written in step 4) and returns it with a **fallback palette behind a metatable**, so a missing or half-written cache file can never break the config. Consume it with `local colors = require("modules.colors")` then `"rgb(" .. colors.primary .. ")"` — values are bare hex, so alpha can be appended with `rgba()`.
4. `refresh_colors.sh` also runs **matugen** on the same wallpaper (`--source-color-index 0 --json hex
   --dry-run`) and writes `~/.cache/matugen/quickshell.json` atomically — a Material 3 palette read
   only by the Quickshell bar, which watches the file itself. From it (or from pywal if matugen
   failed) it also writes `~/.cache/matugen/colors-swaync.css`, the `@define-color md_*` palette
   that `~/.config/swaync/style.css` imports, so notifications match the bar.
   `scripts/matugen_apps.py` does the same for Hyprland (`colors-hyprland.lua`), kitty (`colors-kitty.conf`, `include`d by `kitty.conf`),
   Neovim (`colors-nvim.lua`, fed to tokyonight by `~/.config/nvim/lua/plugins/theme.lua`,
   which watches the file), Yazi and GTK. Pywal only colors hyprlock, plus the fallbacks.
5. `refresh_colors.sh` then live-reloads every themed component: `pkill -USR1 -x kitty` (kitty re-reads its config) and `hyprctl reload` (waybar, SwayOSD and swaync are gone; Quickshell watches its palette file itself and also serves notifications — `swaync-client -rs` is commented out and swaync's D-Bus activation is masked in `~/.local/share/dbus-1/services/`, see `~/.config/quickshell/CLAUDE.md`). The swaync colors file is still written, for the revert path.

When changing wallpaper/colors, run `scripts/refresh_colors.sh` rather than reloading Hyprland directly, so all UI components pick up the new palette. Both generated cache files are overwritten on the next Pywal run — never edit them by hand, and never edit the fallback table in `colors.lua` as a way to change colors.

## External dependencies referenced here

Configs assume these are installed and on PATH: `waybar`, `kitty`, `yazi`, `thunar`, `swaync`/`swaync-client`, `swayosd-server`/`swayosd-client`, `swayosd-libinput-backend`, `wal` (pywal), `waypaper`, `awww`/`awww-daemon` (wallpaper daemon), `cliphist` + `wl-clipboard`, `grim`/`slurp`, `playerctl`, `brightnessctl`, `hypridle`, `hyprlock`, `hyprpm`, `proton-pass`. A sibling config lives in `~/.config/waybar`.
