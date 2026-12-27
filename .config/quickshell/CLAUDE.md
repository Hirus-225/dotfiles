# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A Quickshell (QML-based Wayland shell) configuration directory. Not a software project — there is
no build system, package manager, test suite, or linter. QML is interpreted at runtime; the only
validation is running the shell and reading its logs.

Runtime targets Hyprland on Arch (Quickshell 0.3.2, `/usr/bin/qs`).

## Running

This directory holds **three independent configs** (`minimal`, `test`, `lock`), each a subdirectory with its own `shell.qml`.
There is no `shell.qml` at the root, so bare `qs` (the "default" config) will fail — always select one:

```sh
qs -c minimal          # the real bar
qs -c test             # smoke test: a transparent 40px panel saying "Hello Quickshell"
QS_LOCK_PREVIEW=1 qs -c lock   # lock screen UI in a plain window, locks nothing
qs -p ~/.config/quickshell/minimal   # equivalent, by path
```

Quickshell hot-reloads on file save, so an already-running instance picks up edits without a restart.

```sh
qs -c minimal -vv      # -v internal INFO logs, -vv DEBUG; QML errors print here
qs list                # running instances
qs kill -c minimal
qs log                 # logs of a daemonized instance (qs -d)
```

Adding a component: create its file BEFORE editing the one that uses it, and the running bar loads both
without a restart (measured 2026-12-26).

Two runtime gotchas seen on this machine (Quickshell 0.3.2 running on Qt 6.12.1, built for 6.12.0):

- After a hot reload **fails**, the instance can keep reporting `X is not a type` for an inline
  `component` even once the file is fixed. If a fresh `qs -p <copy>` loads the file fine, restart
  the instance.
- `qs kill` can crash during teardown (Qt fatal in `QWindow::unsetCursor`); the crash handler then
  **restarts the old instance**, and a following `qs -c minimal -d` leaves **two bars**. After a
  restart, check `qs list --all`; remove an extra instance with `kill -9 <pid>` (SIGKILL does not
  trigger the crash handler; the swaync `dbus-monitor` dies with it via pdeathsig).

## Dotfiles (since 2026-12-17)

`~/.config/quickshell` is a **symlink** to `~/Projets/dotfiles/.config/quickshell` (git repo
`Hirus-225/dotfiles`, **public**). Editing here edits the repo; `git pull`/`checkout` there changes
the live config at once. Never move or delete `~/Projets/dotfiles`. Paths listed in the repo's
`links.txt` are linked by `install.sh` (which also installs `packages/*.txt`); machine-specific or
generated files are kept out by the repo's `.gitignore` (nothing here so far). The pre-link folders are
`~/.config/*.bak-2026-12-17_193845`.

## Architecture (`minimal/`)

**No `qmldir` file, by design.** Quickshell auto-registers every `.qml` in the config directory:
each file becomes a component named after the file, and a file with `pragma Singleton` becomes a
singleton. That is why components are used bare — `Bar {}`, `Theme.accent`, `StyledText {}` — with
no import statement. Adding a new component means dropping a `.qml` file in the directory; nothing
else needs updating.

**Per-monitor instantiation.** `shell.qml` → `ShellRoot` → `Variants { model: Quickshell.screens }`
→ one `Scope` per screen holding `Bar`, `ScreenCorners`, `NotificationToasts` and `StageStrip`. `Variants`
injects `modelData` into the Scope, which passes it on (`Bar.modelData`, `ScreenCorners.screen`). Any new
top-level window replicated across monitors goes in that Scope.

**Screen corners.** `ScreenCorners.qml` creates four `ScreenCorner.qml` windows per screen: tiny
r×r overlay surfaces (not one fullscreen transparent layer, which the compositor would have to blend
every frame), input-transparent via an empty `mask: Region {}`, drawn as one `Shape` mirrored per
corner. Color/radius in `Theme.screenCorner`/`screenCornerRadius` (radius = Hyprland
`decoration.rounding`). Hyprland gives namespace `quickshell-corners` `no_anim`.

**Theme.qml is the single source of truth for color and font.** It is a singleton with two live
palette sources, by priority: **matugen** (`~/.cache/matugen/quickshell.json`, Material 3 roles —
`surface`/`on_surface`/`primary`/`on_primary`/`surface_container(_highest)`/`outline_variant`/
`on_surface_variant`/`error` mapped onto `bg`/`fg`/`accent`/`accentFg`/`surfaceRaised`/`muted`/
`border`/`fgVariant`/`alert`), then **pywal** (`~/.cache/wal/colors.json`, which leaves the
Material-only roles equal to the old pywal colors). `Theme.paletteSource` says which one is live;
deleting the matugen file falls back to pywal on the fly. The Catppuccin literals are only fallbacks
before load. The matugen file is written by `~/.config/hypr/scripts/refresh_colors.sh` (after pywal;
Hyprland, kitty, Neovim, Yazi and GTK get the same roles, hyprlock stays on pywal). Never hardcode a color or font in a component — add a
property to `Theme`. Text/icons drawn on `accent` use `accentFg`.

**StyledText.qml is the text base class.** `Clock` and `Battery` extend it rather than `Text`, which
is where they inherit `Theme.fg`, the font family/size, and `NativeRendering`. New text elements
should extend `StyledText` too. Its default style is `Text.Normal` (the bar is opaque); don't
re-add `style:` per component.

**Theme also owns the derived tones.** `fgSurface`/`fgHover`/`fgLine`/`fgUnavailable`/`fgFaint`/
`fgDim`/`fgSecondary` are `fg` at fixed opacities, plus `barHeight`, `popupRadius`, `popupGap`. Use
them instead of writing `Qt.rgba(Theme.fg.r, …)` in a component.

**Services.qml is the only file that talks to system services** (PipeWire, NetworkManager, BlueZ,
UPower, SystemTray, sysfs backlight). Exception: notifications, where Quickshell *is* the service
(`Notifs.qml`, below). `DnsFix.qml` (singleton, Réseau page) wraps the external script
`~/Projets/scripts/reparer_dns_wifi.py` and parses its French output: changing the script's messages
means updating it. It is a singleton so that leaving the page can't kill a reconnection halfway. Modules read its nullable/guarded properties and call
its functions; they don't import `Quickshell.Services.*` themselves. Low-battery notification lives
here (once for all screens). QML gotcha hit TWICE here: never name a property `onXxx` — it parses as
a signal handler (`usingBattery`, not `onBattery`; `accentFg`, not `onAccent`).

**Bar layout** is anchor-based inside a single **transparent** `PanelWindow` (`Theme.barHeight` =
35px, anchored top/left/right, layer namespace `quickshell-bar`). Every group of modules sits in its
own pill — `Pill.qml` (rounded `Theme.pillColor` background + a Row; invisible children are skipped)
or the built-in pill of `Tray`/`Connectivity`, all `Theme.pillHeight` tall. Left: `Workspaces` pill.
Center: `Island` (the clock pill, which morphs into
the OSD). Right-to-left: `[Battery +
PowerMenu]` ← `Connectivity` ← `Tray`, each anchored to the next with `root.gap`. Hyprland blurs
the bar layer (`~/.config/hypr/modules/apparence.lua`, `ignore_alpha` so only pills are blurred).

**Popups** (`ControlCenter`, `CalendarPopup`, `TrayMenu`) all extend `Popup.qml`: a fullscreen
transparent overlay `PanelWindow` whose outside area closes it on click or Escape, holding one
themed bubble that animates in (slide + scale + fade) and out, with a drop shadow
(`RectangularShadow`, a sibling that mirrors the bubble's geometry and animations because the bubble
clips; values in `Theme.shadow*`, matched to Hyprland's window shadow). A popup only sets
`bubbleWidth`/`bubbleHeight`/`bubbleX` and its content. To close one, call `close()` — it plays the
exit animation and only then emits `dismissed()`; never emit `dismissed()` directly. `Bar.qml`
owns each one through a `LazyLoader` (`active: true` to open; the popup emits `dismissed()`), so a
closed popup does not exist at all.

**OSD.** `Osd.qml` (singleton) owns OSD state for volume, brightness and keyboard backlight, once
for all screens; `Island.qml` (one per bar) only renders it, cross-fading clock ↔ OSD while the pill
width animates. Volume is detected from PipeWire signals, brightness from the sysfs `FileView` in
`Services`, keyboard backlight by IPC (`qs ipc -c minimal call osd keyboard <0..1>`, called by
`~/.config/hypr/scripts/kbd_backlight.sh`). It is armed 1.5 s after (re)load and muted while the
control center is open. Shared icons live in `Glyphs.qml`.

**Island modes**, by priority: `osd` > `media` > `clock`. `Media.qml` (singleton) picks the MPRIS
player (playing first, else the last shown; `playerctld` proxy and title-less players excluded),
peeks 3 s on track change, and refreshes `position` once a second only while an island shows the
player (`Media.viewers`). In clock mode a small round cover precedes the clock; hovering *it* (not
the clock, which must stay clickable for the calendar) expands the player; leaving the island
collapses it after 400 ms.

**File shelf (« tiroir », since 2026-12-26).** Drag a photo, video or document to the bar, drop it, drag it
out later. `Shelf.qml` (singleton: items, open state, persistence in `Quickshell.statePath("shelf.json")`,
IPC target `shelf`: `toggle`, `paste`), `ShelfWindow.qml` (the island stretched: its own overlay window, born
on the pill's exact geometry), `ShelfTile.qml` (drag out / click = copy), `ShelfThumb.qml`, mini-thumbnails
in `Island.qml`, and `scripts/shelf.py` for everything on disk or network. Traps, all measured:
- Wayland tells a surface about a drag only once it is OVER it, so the whole bar is the trigger
  (`DropArea` in `Bar.qml`); the shelf cannot open when a drag merely starts elsewhere.
- Not a `Popup`: a fullscreen surface would swallow the drop meant for the app below. Hence the `mask`,
  which also leaves the bar strip to the bar during a drag: otherwise the window steals the drag as it
  maps, and a drop without further motion is lost.
- Browsers attach the image bytes (`application/octet-stream;name=` in Chromium, `image/png` in Zen), used before
  any download so that logged-in sites work. Never ask Zen for `image/jpeg`: it comes out grayscale.
- Local files are referenced, never copied or deleted; web images and files under `/tmp` are copied to
  `Quickshell.dataPath("shelf")`, and go to the trash when removed (`owned`).

**Stage strip (« bande de cartes », since 2026-12-26).** After macOS's Stage Manager: the OTHER workspaces of a
screen wait as small cards at its left edge, hidden by default. One card per workspace, not per window; choosing
one switches workspace, and no window is ever moved or resized. `Stage.qml` (singleton: the screen it is out on,
mouse or keyboard mode, IPC target `stage`: `next`, `close`), `StageStrip.qml` (one per screen: the 2 px sensitive
edge, and the strip, a fullscreen overlay window that only exists while out), `StageCard.qml` (thumbnails, icons,
workspace number, and the card growing onto the real windows). Mouse: rest 120 ms against the left edge, it leaves
with the pointer. Keyboard: `Super+Tab` (a short press leaves it out; Super held, each Tab moves on and releasing
goes there), then arrows, Enter, the digit shown on a card, Escape. Traps, all measured:
- Thumbnails are captured ONCE, as the strip comes out: `live: true` on two windows cost 30 % of a core.
- `switchDelay`/`settleDelay` hide the `workspaces` slide of `~/.config/hypr/modules/animations.lua` behind the
  grown card. Change that animation and they must follow, or the same window shows twice.
- `cards` is updated by hand, and not while a card flies: a `Binding` with `when: false` stays bound, so the
  chosen card was destroyed as its workspace became active.
- The edge is on the Top layer, below fullscreen windows: no strip over a game or a video.
- As the strip unmaps, Hyprland sends the edge below an enter for a pointer that never moved (`edge.stale`).
- The cards are children of the hovered Item; as siblings they hid the pointer from it and the strip closed.
- Out by keyboard, it holds the keyboard: any new window, layer or workspace change closes it (`onRawEvent`).
  A new layer that opens by itself, as the notifications do, must be added to `ours`.

**sudo prompt (since 2026-12-27).** `~/.local/bin/sudo` (repo `.local/bin/sudo`) adds `-A` to `/usr/bin/sudo`
when this bar listens; sudo then runs `scripts/sudo-askpass.py`, which talks JSON lines to `Sudo.qml` (singleton,
`SocketServer` on `$XDG_RUNTIME_DIR/qs-sudo.sock`, override `QS_SUDO_SOCKET`); `AuthPrompt.qml` is the window
(one per source, in `shell.qml`, `Exclusive` keyboard); countdown, faillock budget and Caps Lock are in `AuthState.qml`. The bar checks nothing: only sudo judges the password. Traps:
- Cancelling costs a `pam_faillock` failure, as a wrong password does (measured). Never test with the real sudo:
  imitate it with a small program that runs `$SUDO_ASKPASS` up to three times, in a nested Hyprland.
- sudo never says it accepted: after answering, askpass forks a watcher that reports `running` (sudo has a child)
  or `gone`. A refusal shows as a new request from the same sudo pid.
- No `ack` within 1.5 s, or the connection lost: askpass falls back to the terminal, so a broken bar never costs sudo.
- Everything shown comes from another process: `Text.PlainText`, unprintable characters replaced, long commands
  cut in the middle.

**polkit agent (since 2026-12-27).** `Polkit.qml` (singleton over `AuthState`, `PolkitAgent`) shows the same
`AuthPrompt` for graphical apps. It replaces `hyprpolkitagent` (kept installed, disabled): one agent per session, and
without the bar there is none. Quickshell does not retry a refused registration, so the agent is recreated (5 tries,
then `qs ipc -c minimal call polkit register`; `status` tells). Traps, measured with a fake polkitd and PAM helper:
- Two requests at once: Quickshell 0.3.2 forgets the first. It is refused once the second is settled; refusing it
  at once loses the second, resuming it later is unreliable (the object may be gone).
- Setting `selectedIdentity` restarts PAM sessions: done only when the first administrator offered is not the user.
- Cancelling costs a `pam_faillock` failure here too (measured on the real system).
- To test: private system bus (`DBUS_SYSTEM_BUS_ADDRESS`) and `bwrap` to bind a fake `/run/polkit/agent-helper.socket`.

**Centered windows.** `Modal.qml` (veil, blur by namespace in `apparence.lua`, `Exclusive` keyboard, `shake()`) is the
base of `AuthPrompt` and `NotePrompt`; `ModalHint.qml` is their clickable key hint. Bubbles under the bar use `Popup`.

**Quick note (since 2026-12-27).** `Super+E`, or « note » in the launcher. `Note.qml` (singleton: draft in
`Quickshell.statePath("note-draft.json")`, folder `dir` = `~/Documents/01 - Perso/Quick-Notes`, override
`QS_NOTES_DIR`, IPC target `note`: `toggle`, `open`, `close`), `NotePrompt.qml` (the window), `scripts/note.py`
(writes; never overwrites). Mode « Note »: one Markdown file per note, named after the title and without an H1,
the file name being meant as the Notion page title. Mode « Journal » (Ctrl+J): appended to `Journal YYYY-MM-DD.md`.
The draft is cleared only once the file is written.

**Launcher.** `Launcher.qml` (singleton: state, IPC target `launcher` with `toggle/open/hide(tab)`,
data and actions) + `LauncherPopup.qml` (a `Popup` with `Exclusive` keyboard focus, opened by a
`LazyLoader` in `Bar.qml` on the Hyprland-focused screen only). Tabs: `apps` (`DesktopEntries`,
accent-insensitive scoring, then launch count from `Quickshell.statePath("launcher-usage.json")` —
bound to the file's `text()`, since `loaded` never fired with `blockLoading`), `clipboard`
(`cliphist list`, copy/delete pass the whole line on stdin via `$1`, detached so a closing popup
can't kill them), `power` (lock, logout, suspend, reboot, power off; everything but lock needs a second Enter),
`wallpapers` (a `GridView` of `~/Images/Wallpapers`, thumbnails decoded at thumbnail size, opens on
the current one read from `~/.cache/wal/wal`; applying runs `~/.config/hypr/scripts/set_wallpaper.sh`
= awww + `wal -n` + hyprlock copy + `refresh_colors.sh`). Hyprland binds `Super+Space`/`Super+H`/
`Super+Escape`/`Super+W` call `qs ipc … toggle <tab>`; if the bar is down they restart it (`qs -c minimal -n -d`) then open the tab (`Super+W` falls back to waypaper).
`PowerMenu.qml` (bar button) opens the power tab, the ControlCenter's cog the settings
window (below). The launcher is pinned to the monitor focused when it OPENS (`Launcher.monitor`,
reset if that monitor disappears), not to the live focus.

**Settings data.** The settings window (next paragraph) sits over `Services` (default
sink/source via `Pipewire.preferredDefault*`, `audioDevices()` a function so nothing refilters the
node list while the page is closed, mic tracked only between `micAcquire`/`micRelease`, `PowerProfiles` — WirePlumber and
power-profiles-daemon persist those themselves) and `Settings.qml` (singleton: monitors and idle
delays, persisted by rewriting `~/.config/hypr/generated/monitors.lua` (loaded by
`modules/monitors.lua`) and `generated/hypridle.conf` (`source`d by `hypridle.conf`, then hypridle is
restarted). With 2+ screens, each also gets Position
(Hyprland `auto-right/left/up/down`, read back from the generated file since Hyprland only reports
coordinates) and Recopie (`mirror`, read from `mirrorOf`). Monitor changes edit a draft; « Appliquer » writes it and `hyprctl reload`s with a 15 s
safety net run by a **detached** shell (backup `.bak` + token in `$XDG_RUNTIME_DIR/qs-monitors.pending`),
so the old file comes back even if the bar dies before « Conserver ».

**Settings window (`settings/`, since 2026-12-23).** A real toplevel (`FloatingWindow`), not a popup:
`settings/SettingsWindow.qml`, created **once** (not per screen) by a `LazyLoader` in `shell.qml`.
State + IPC in `SettingsUi.qml` (`qs ipc -c minimal call settings toggle|close|open <page>`; `Super+,`,
the ControlCenter cog, and `quickshell-settings.desktop`). Hyprland floats it by **title** (`workspaces.lua`).
This subfolder is the one exception to the flat layout: its files need `import qs`, and
`shell.qml` needs `import qs.settings`. One page (`*Page.qml`) exists at a time, so leaving a page
releases its leases (Wi-Fi scan, mic). To add a page: a `SettingsPage` file, a `Component` and an entry in
`SettingsWindow.pages` (`keys` = what the search finds). Building blocks: `SettingsGroup`, `SettingRow`,
`SettingSwitch/Select/Slider/Button`, and `HyprSlider/HyprSwitch/HyprReset` bound to a Hyprland option.
`HyprSettings.qml` (singleton) reads options with `hyprctl getoption` and writes only the overridden ones to
`~/.config/hypr/generated/settings.lua` (whitelist `keys`), then reloads; « Rétablir » just drops the keys.
The Shortcuts page lists `hyprctl binds` entries that have a `description`. The QML JS engine rejects `??=`.

**Lock screen (`lock/`, separate config).** A one-shot process: `qs -n -c lock` locks on start
(`WlSessionLock`, after a PAM start/abort preflight) and quits on unlock. hypridle's `lock_cmd`
wraps it in `flock -n $XDG_RUNTIME_DIR/qs-lock.flock`: closing the lid fires two simultaneous
`loginctl lock-session` (Lid Switch bind + `before_sleep_cmd`), and `-n` alone is not atomic. As a
second guard, an instance whose lock the compositor hasn't granted within 5 s quits. Kept out of `minimal/` on
purpose: ext-session-lock keeps the session locked if the client dies, so the lock must not share
a process with the bar or its hot reloads. `lock/Theme.qml`, `lock/StyledText.qml` and `lock/Glyphs.qml`
are symlinks to `minimal/`, as are `Media.qml` and `MediaCard.qml`. Layout (since 2026-12-19): an opaque
left panel (clock, week, cards, password field) and the **sharp** wallpaper on the right, no text on the image.
`LockCards.qml` (`PowerRow.qml`, shared with the greeter, then player + notification **count only**, never content) and `StatusPill.qml` (Wi-Fi, battery)
are loaded by async `Loader`s so a broken card never takes the password field down. The count comes from
`$XDG_RUNTIME_DIR/qs-notifs-count`, written by `minimal/Notifs.qml`. After a crash Quickshell re-execs itself
(same PID, so flock holds) unless it lived < 10 s; `lock_cmd` then starts `QS_LOCK_SAFE=1` (field only).
Pointer activity must compare positions: `HoverHandler.onPointChanged` also fires on scene animations. Caps Lock state: `hyprctl devices -j` (at lock and on each Caps Lock
press, throttled to 1/s while typing) plus letter case vs Shift, since Quickshell exposes no
keyboard state; the same query gives the active keymap of Hyprland's `main` (last-used) keyboard.
The lock turns the screen off after 30 s idle and back on at the first key/mouse move, via
`~/.config/hypr/scripts/dpms.sh` (never in preview). Background: `~/.cache/wal/lock_wallpaper_sharp.jpg`
(pre-scaled by `~/.config/hypr/scripts/lock_wallpaper.sh`), falling back to the blurred
`lock_wallpaper.jpg` (also hyprlock's), then `current_wallpaper.png`. Never run `qs -c lock` without `QS_LOCK_PREVIEW=1` to test: it really locks.
`QS_LOCK_PAMDIR` (preview only) points PAM at a `pam_permit`/`pam_deny` test stack.

**Additions of 2026-12-17.**
- `Panels.qml` (singleton, IPC target `panels`): `controlCenter`, `calendar` (open/close the bubble on
  the Hyprland-focused screen, handled in `Bar.qml`), `caffeine`, `nightLight` (toggles). Hyprland
  binds (`raccourcis-clavier.lua`): `Super+A` control center, `Super+D` notification center,
  `Super+Shift+D` do-not-disturb, `Super+Ctrl+D` clear notifications.
- `Services`: backlight device auto-detected from `/sys/class/backlight` (GPU driver preferred over
  `acpi_video*`); `batteryTimeText`; `caffeine` (one `IdleInhibitor` per bar, not persisted);
  `nightLight` (a child `hyprsunset -t 4000` process, toggle Unavailable when hyprsunset is not
  installed); `cyclePowerProfile()`; privacy flags `micInUse` / `screenShared` read from PipeWire node
  **`type`** (`PwNodeType.AudioInStream`, `VideoSource` named `xdph*`) because `properties` stays
  empty for unbound nodes; `keymap`/`keymapShort` (startup `hyprctl devices -j`, then the
  `activelayout` raw event); `cpuUsage`/`memUsage`/`cpuTemp` sampled every 2 s only while a control
  center is open (`Services.active`).
- Control center: `MediaCard.qml` on top when a player exists (counts as a `Media.viewers`, seekable
  progress), second toggle row (caffeine, night light, power profile cycle), stats row, battery
  line next to « Paramètres ». Inline components (`Stat`) must sit at the file root.
- App icons: `AppIcons.qml` singleton (`forApp(appId)` via `DesktopEntries.heuristicLookup`),
  shared by the launcher and workspaces. Bar: the system pill shows mic /
  screen-share (alert color), caffeine and keymap markers; hovering a workspace dot opens a
  `PopupWindow` with that workspace's window icons after 350 ms.
- Launcher `apps` tab: a math query shows `= result` (`Launcher.calc`, hand-written parser, never
  `eval`), `:word` searches `Emoji.js` (curated list, French keywords), « capture » lists the grim/slurp
  screenshot tools (`Launcher.tools`). Enter copies via `Launcher.copyText` (wl-copy).

**Measurement notes.** `minimal/NOTES-mesures.md` keeps the measurements behind non-obvious
decisions in `Services.qml`/`Tray.qml` (referenced as `§Sx`/`§Tx` in comments).
`minimal/NOTES-lockscreen.md` holds the lock-screen measurements and traps (§1–§7) that `lock/`
is built on.

## System dependencies the config assumes

- **Hyprland** (Lua config) — `Workspaces.qml` uses `Quickshell.Hyprland` (`Hyprland.workspaces`,
  `Hyprland.monitorFor`, `workspace.activate()`). `Hyprland.dispatch("workspace N")` fails to parse
  with the Lua config, so always go through `activate()`. Special workspaces (id < 0) are hidden.
- **UPower** — via `Services.battery` (`UPower.displayDevice`) and `UPower.onBattery`.
- **notify-send** (libnotify) — low-battery alert at 10 % on battery.
- **Media keys** (`~/.config/hypr/modules/media-controls.lua`) call `wpctl` / `brightnessctl` directly,
  not SwayOSD, so the Island is the only OSD. SwayOSD is no longer started: Caps Lock is a
  release + non-consuming bind running `~/.config/hypr/scripts/capslock_osd.sh`, which reads
  `hyprctl devices -j` and calls `qs ipc … osd capslock true|false` (Osd kind `capslock`, a label
  instead of the gauge). The old SwayOSD bindings are kept there, commented, as the revert path.
  `swayosd-libinput-backend` is a root systemd service, still enabled until disabled by hand.
- **pywal** — `~/.cache/wal/colors.json`; without it the theme silently stays on the fallback palette.
- **Notifications: Quickshell is the server** (`Notifs.qml`, `NotificationServer`, `keepOnReload`,
  every notification `tracked`, history newest first, arrival times kept in `arrivals` since the
  protocol has none). Toasts: `NotificationToasts.qml`, one window per screen in `shell.qml`, shown
  only on the Hyprland-focused screen and hidden while a center is open; 5 s default timeout,
  critical ones stay, hovering pauses the timeout. History: `NotificationCenter.qml` (a `Popup`
  opened by the bell in `Connectivity`, `qs ipc -c minimal call panels notifications`), cards in
  `NotificationCard.qml` (`image://icon/<name>` images are resolved through the icon theme like app
  icons, otherwise Qt draws a checkerboard). Do-not-disturb is persisted in
  `Quickshell.statePath("notifications.json")`; critical notifications still pop. IPC `panels`:
  `dnd`, `clearNotifications`.
  **swaync** stays installed but disabled: `~/.local/share/dbus-1/services/org.erikreider.swaync{,.cc}.service`
  mask the system activation files (`Exec=/bin/false`), and `refresh_colors.sh` no longer calls
  `swaync-client -rs` (commented). If another daemon holds the name, Quickshell logs « Could not
  register » and takes it over as soon as it is released. Revert path: delete the two mask files,
  `busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig`,
  uncomment the line, and restore the swaync code in `Services.qml`/`Connectivity.qml` from
  `~/.cache/quickshell-backup-2026-12-17-notifs.tar.gz`. The old swaync D-Bus monitor is documented
  in `NOTES-mesures.md` §S9–§S12.
- **JetBrainsMono Nerd Font** — hardcoded in `Theme.fontFamily`.
- The clock is formatted with an explicit `fr_FR` locale, independent of the system locale.

## Login screen (`~/Projets/dotfiles/greeter`)

The greetd login screen symlinks `lock/LockSurface.qml`, `lock/StatusPill.qml`, `lock/PowerRow.qml`, `minimal/Theme.qml`, `StyledText.qml` and
`Glyphs.qml`, and gets real copies in `/etc/greetd`. After changing any of them, run
`./install.sh --only greeter`. Its `shell.qml` must keep exposing every `ctx` member LockSurface uses.
