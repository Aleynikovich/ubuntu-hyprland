# Hyprland desktop (optional)

[← Back to the README](../README.md)

This is the laptop owner's own desktop: Hyprland with end-4's dots. The [laptop fixes](../README.md#the-fixes-at-a-glance) don't need any of it.

Hyprland 0.56 with [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) ("illogical-impulse") as an **extra login session** on Ubuntu 24.04, next to an untouched Plasma X11 session. Optionally (phase 80), Hyprland becomes the **only** desktop: Plasma, GNOME and the X11 sessions are removed and SDDM logs straight into Hyprland.

The upstream installer is Arch-first, and on Ubuntu it only offers an experimental Nix route that doesn't match the current (Lua-config) dots. This repo builds everything from source into one folder in your home instead.

Tested 2026-10-02 (dGPU-only) and 2026-10-04 (Hybrid): Ubuntu 24.04.5, SDDM, Lenovo Legion 7 16IRX9 with an RTX 4070 (driver 595, `nvidia_drm modeset=1`). Isaac Sim runs well in both, including on Wayland (Hyprland); apps started from Hyprland use the normal system libraries (see "How it stays isolated").

![The desktop: kitty with the time-of-day ASCII sunrise greeting, btop, eza, bat and a GPU monitor](screenshots/desktop.jpg)

The terminal greeting is `templates/kitty-fetch`: an ASCII sun over a horizon (fastfetch beside it) that rises in about half a second and sits higher or lower, and warmer or paler, depending on the time of day.

## Quick start

```bash
git clone <this repo> ~/src/ubuntu-hyprland && cd ~/src/ubuntu-hyprland
./setup.sh --list        # what each phase does
./setup.sh 00            # read-only preflight
./setup.sh 10            # optional: remove all snaps + pin snapd (asks first, backs up ~/snap)
./setup.sh               # 00 15 20 30 40 48 50 60: backup, deps, build (~30-60 min), runtime, kitty, dots, login entry
./setup.sh 45            # optional: EasyEffects + ddcutil (apt) + songrec (author's PPA, key fingerprint checked)
./setup.sh 70            # optional: VS Code from Microsoft's apt repo
./setup.sh 80            # optional, destructive: remove Plasma/KDE apps/GNOME/X11 sessions, autologin into Hyprland
./setup.sh 96            # optional: brightness keys/slider (udev rule + video group; log out and in afterwards)
```

The laptop phases (90-99) are listed in the [README](../README.md#the-fixes-at-a-glance).

Phase 80 pins `packages/hyprland-only-keep.txt` (what the dots use from KDE/GNOME: Dolphin, the KDE file dialog, the network/Bluetooth/users KCMs, plasma-systemmonitor, Breeze, gnome-keyring, fprintd; plus sssd, printing, audio/network plumbing) as manually installed, then purges what `apt --auto-remove` computes around `packages/hyprland-only-roots.txt`. It shows the list first (and `EXPECT=<file>` aborts unless the list matches a reviewed one). It removes ~660 packages / 2.4 GB on a `kde-full` + `ubuntu-desktop` install; nothing is installed. The X server core stays (the NVIDIA driver package depends on it), and so does XWayland. Removed packages are listed in `~/src/hypr/apt-removed-hyprland-only-*.txt` for reinstalling; `/etc` changes are in etckeeper.

Log out and pick **Hyprland (illogical-impulse)** in SDDM. Phases can be re-run: the build is resumable (stamps in `~/src/hypr/.stamps`); to rebuild one component, delete its stamp and run `phases/30-build.sh <component>`.

## What goes where

| Where | What |
|---|---|
| `~/.local/opt/hyprland` (`PREFIX`) | Hyprland, Quickshell, Qt 6.10, KF6 Kirigami, newer wayland/libinput/xkbcommon/libei/PipeWire-client, tools |
| `~/src/hypr` (`SRC`) | sources, build trees, logs, lists of apt packages installed (for rollback) |
| `~/.config/{hypr,quickshell,fuzzel,matugen,wlogout,fish,xdg-desktop-portal}` | dots: **only copied if the folder doesn't exist** |
| `~/.local/share/{fonts/illogical-impulse,icons,themes}` | fonts, Bibata cursor, adw-gtk3 |
| `/usr/share/wayland-sessions/hyprland-ii.desktop`, `/opt/MicroTeX` (link into `PREFIX`) | written outside your home (besides apt packages); phase 80 adds `/etc/sddm.conf.d/hyprland-ii-autologin.conf`; phase 95 adds `/usr/local/sbin/gpu-warm`, `/etc/systemd/system/gpu-warm.service`, `/etc/udev/rules.d/99-gpu-warm.rules` |

Not touched: Plasma configs (`kdeglobals`, `dolphinrc`, `konsolerc`, `fontconfig`, ...), user groups (except phase 96: `video`, phase 97: `pipewire`), `gsettings`, `/etc/pam.d`, the NVIDIA driver, anything in `config.env`'s `PROTECTED_UNITS`/`PROTECTED_PACKAGES`/`PROTECTED_PATHS` (the Fleet/osquery agent `orbit`, `fleet-osquery`, `sunrise-firstboot`; fingerprinted before and checked after every run). No phase here touches them, including the laptop phases (90-97).

## How it stays isolated

- **RPATH, not `LD_LIBRARY_PATH`.** Every binary carries its own library path, so the session sets no library or QML path variables and apps launched from Hyprland (Isaac Sim, etc.) get the normal system libraries.
- **apt: new packages only.** Each apt phase dry-runs first and refuses to proceed if an existing package would be upgraded or removed.
- **Private Qt.** Qt 6.10 comes from Qt's official binaries (aqtinstall); Ubuntu's Qt 6.4 is left alone. The shell's QML modules are linked into the private Qt's `qml/` folder.
- **pkg-config filter.** CMake otherwise resolves private libs to `/usr/lib` copies (via `-L/usr/lib/...` from `libseat.pc`); `tools/bin/pkg-config-filtered` strips system `-L` flags.

## Ubuntu-specific workarounds

- **Compiler:** Hyprland 0.56 uses C++26 `#embed`; built with `clang-20` from Ubuntu updates against the system libstdc++ 14.
- **`patches/`:** libstdc++ 14 lacks a few C++23/26 library bits (`vector::append_range`, `string + string_view`, `ranges::starts_with`), and clang-20 + libstdc++ 14 trips on `range | std::ranges::to<T>()`. The patches swap these for equivalent C++20 code (17 one-line changes). hyprsunset's patch keeps its systemd unit inside `PREFIX`. aquamarine's patch backports three DRM teardown fixes from upstream main (after 0.15.1, DRM.cpp only, no ABI change) plus the same null-connector guard on the VT switch-away path; aquamarine is built with debug info so DRM/session crashes resolve to a source line.
- **Built because noble lacks or has too-old versions:** swappy 1.8, wayland 1.26, wayland-protocols 1.49, libinput 1.32, xkbcommon 1.13, libdisplay-info 0.4, libei 1.6, Lua 5.5, xcb-util-errors, readline (no ncurses-dev needed), PipeWire 1.2 client lib (xdph needs ≥ 1.1.82), sdbus-c++ 2, cpptrace with libunwind.
- **Plasma 5 vs the dots' KDE 6 expectations:** `session-bin/kcmshell6` forwards to `kcmshell5`.
- **Terminal:** kitty, from the upstream release binary (phase 48, version pinned as `KITTY_VER` in `config.env`, installed in `~/.local/kitty.app`). Ubuntu's kitty 0.32 has no `cursor_trail` and ran Python with `-OO` without shipping those `.pyc` files, recompiling ~100 modules on every launch (~0.5 s); upstream's bundle starts in ~80 ms (foot ~50 ms), and `kitty -1` (single instance) makes later windows faster still. `templates/kitty.conf` has the Catppuccin palette, 72% `background_opacity`, the cursor trail, and `remember_window_size no` (a remembered "maximized" state in `~/.cache/kitty/main.json` made kitty open fullscreen instead of tiling). `templates/hypr-custom/variables.lua` sets `terminal` to the **full path**: Hyprland's PATH has no `~/.local/bin`, so a bare `kitty` does nothing on Super+Enter. `templates/hypr-custom/rules.lua` turns blur back on for foot/kitty (the dots disable it for every window) and lets the bar blur at low alpha. The shell's `config.json` update/password actions run kitty ("update" runs `maintenance/update.sh`). kitty runs fish (`shell fish` in kitty.conf; the login shell stays zsh); `templates/fish-rice.fish` (zoxide, fzf, bat, eza aliases, fastfetch greeting) and `templates/starship.toml` (two-line prompt with path/git pills) are installed by phase 50, and `symbol_map` sends icon glyphs to the Mono Nerd Font so the pill caps aren't clipped. foot stays installed as a fallback with `templates/foot.ini`. The dots' OSC theming template hard-coded `[100]` (opaque) for foot at every shell start; phase 50 changes it to `[$alpha]` and sets `term_alpha=72` in `applycolor.sh`. Kitty ignores that OSC alpha and uses `background_opacity`.
- **Update counter:** `session-bin/checkupdates` stands in for Arch's `checkupdates` (`apt list --upgradable`).
- **ImageMagick 6:** `session-bin/magick` maps IM7-style calls to IM6 tools.
- **Lock screen:** Quickshell's lock and the hyprlock fallback both use `/etc/pam.d/login` (hyprlock is configured with `auth:pam:module = login`), so no PAM file is added.
- **Shell logs:** `session-bin/qs` is a shim that keeps each shell instance's output (Quickshell logs to stdout) in `~/.local/state/hyprland-ii/qs-<config>.log` (previous run as `.1`) with start/exit lines; `ipc`/`kill`/etc. subcommands pass straight through. Quickshell's own `.qslog` files are in `$XDG_RUNTIME_DIR` and are lost at logout.
- **Icons:** `QS_ICON_THEME=breeze-dark` (the private Qt has no KDE platform theme).
- **VS Code on Hyprland:** `~/.vscode/argv.json` gets `"password-store": "gnome-libsecret"` (Hyprland isn't auto-detected).

## Monitors

`templates/hypr-custom/general.lua` (copied to `~/.config/hypr/custom/general.lua`) has three monitor rules:

- **Laptop panel** (`eDP-1`): 3200x2000@165, scale 1.25, pinned to `0x0`, so it is 2560x1600 logical.
- **Home monitor, Samsung Odyssey G93SC** (49" OLED, HDMI or the USB-C dock): 5120x1440@240 over HDMI 2.1, @120 through the USB-C dock, scale 1, directly above the laptop panel and centred on it (`auto-center-up`). It is matched by description, not port, and VRR is left off (OLED flicker). It needs this rule: without it, it came up at 3840x2160@60 under the dots' old fallback, and at 3840x1080@120 (the mode it reports as preferred) under the new one. Keep the mode explicit: `highres` would pick 3840x2160.
  - **Degraded dock link (2026-12-01).** Booting with the dock plugged in can train the DisplayPort link at a lower rate; the NVIDIA driver then offers only 3840x1080@60 and 2560x1440@120. With the old fixed position `-1280x-1440` that left a 360 px gap above the panel the pointer could not cross, hence `auto-center-up`. `templates/scripts/dock-link-check.sh` (run from `custom/execs.lua` at login and on every `monitor.added`) notices the missing 5120x1440, disables the output with `hyprctl eval`, reloads the config to re-enable it (a retrain), and if 5120x1440 is still missing sends a "re-plug the dock" notification. At most once a minute. The rule itself asks for 120 Hz: through the dock a 240 request is applied as an unadvertised mode and the screen stays black. The same script (also run on `config.reloaded`) switches to 5120x1440@240 with `hyprctl eval` when the link advertises it, i.e. on HDMI. Wallpaper Engine does not follow a new connector name (DP-1 on the dock, HDMI-A-1 direct), so `templates/scripts/wallpaper-follow-outputs.sh` (on `monitor.added`) restarts WE Manager when a physical output has no `--screen-root`; `FORCE=1` restarts it regardless. Log: `journalctl --user -t wallpaper-follow-outputs`. Log: `journalctl --user -t dock-link-check`. The retrain path was tested on a healthy link (the Odyssey came back above the panel); not yet on a degraded one. No firmware update for the dock (Fresco Logic billboard, Genesys hub) on LVFS.
- **Any other monitor** (office, projector; HDMI or USB-C): its own preferred mode, scale `auto`, placed above the laptop (`auto-up`). This replaces the dots' fallback in `hyprland/general.lua`, which forced the laptop panel's 3200x2000@165 at scale 1.25 onto every monitor. For a monitor you use often, add a rule like the Odyssey's (`hyprctl monitors` shows its description).

## Independent workspaces per monitor

Each monitor switches independently. Move the pointer onto a monitor, then press SUPER+1..0 to select a workspace there; the other monitors stay on their current workspaces. `input.follow_mouse = 1` in `custom/general.lua` makes focus follow the pointer, and the dots' `workspace_in_group` bindings select within that monitor's group.

- **Groups:** the laptop panel owns 1-10. Other physical monitors get 11-20, 21-30, ... sorted by description (make, model, serial), regardless of port or dock. SUPER+2 selects 2 on the laptop or 12 on the first external, depending on pointer position. SUPER+SHIFT+2 sends the focused window to workspace 2 in its group.
- **Special workspaces:** SUPER+S toggles a separate scratchpad for the regular workspace under the pointer: workspace 2 uses `special:workspace-2`, workspace 12 uses `special:workspace-12`. SUPER+ALT+S sends the focused window there. CTRL+SUPER+S and SUPER+mouse:275 use the same per-workspace target. Switching regular workspaces hides the previous scratchpad; its windows stay saved for when you return and press SUPER+S.
- **Placement and hotplug:** `session/shims/hypr-sync-workspaces` retains its historical name and startup entry, but only repairs workspace ownership and out-of-group selections. It never matches one monitor's selection to another's. Unplugging an external folds its windows onto the laptop's matching workspaces (12 → 2). The folds are remembered (`$XDG_RUNTIME_DIR/hypr/<instance>/sync-workspaces.folded.json`) and undone when that group's monitor is back; a folded window you moved somewhere else in the meantime stays put. This matters for more than cables: the Odyssey drops off the bus when DPMS turns it off at idle (its standby looks like an unplug), and before 2026-12-01 every window on it ended up on the laptop after being away. Tested by disabling the Odyssey output with a window on 13 (folded to 3, back on 13 after re-enabling). `general.lua` pins 1-10 to the laptop from startup.
- **Virtual outputs:** outputs with no make or model (such as a recorder's headless canvas) keep their own workspaces and windows.
- **Robustness:** with only an external monitor, the helper does nothing. It runs once per session, reconnects if the event socket drops, and exits with Hyprland. Identical monitors without serial numbers may swap groups between plugs.

## Desk apps (phase 55)

Slack, WhatsApp, Gmail, Notion Calendar, Linear and Notion each get a fixed place and a jump key, so they are always one key away on either monitor. `templates/scripts/desk-app.sh` (installed to `~/.config/hypr/custom/scripts/`) opens them as Vivaldi app windows (`vivaldi --app=URL`, same profile, so already logged in). In tabs they are all `vivaldi-stable` to Hyprland; an app window gets its own class (`vivaldi-<host>__<path>-Default`).

| Key | App | Home |
|---|---|---|
| SUPER+ALT+C | Slack | 1 |
| SUPER+ALT+W | WhatsApp | 1 |
| SUPER+ALT+E | Gmail | 1 |
| SUPER+ALT+K | Notion Calendar | 1 |
| SUPER+ALT+L | Linear | 3 |
| SUPER+ALT+N | Notion | 2 |

- **Jump (SUPER+ALT+key):** focuses the app's window on a visible workspace (laptop or external), else the one on its home desk, else the most recent one. Not running: opens it on its home workspace. Pressed again on it: the next window of that app, or back where you were if there is only one (a peek-and-return toggle).
- **New here (SUPER+SHIFT+ALT+key):** another window of the app on the focused workspace, e.g. a Slack channel next to VS Code. Nothing pins the app's windows, so it stays there.
- **Monitors:** "home desk" counts in every monitor's group, so a Slack moved from 1 to 11 (the external's half of desk 1) is still at home; focusing it selects that workspace on its monitor; other monitors keep their current workspace. Unplugged, it folds back to 1.
- **Launcher:** each app has a `~/.local/share/applications/desk-<app>.desktop` running `desk-app.sh <app>`, so SUPER, typing "linear" (or "mail", "chat", "docs") and Enter does the same as the jump key. The icons in `templates/desk-icons` are the apps' favicons, copied from Vivaldi's favicon cache.
- **Bar:** the bar's workspaces show every app on a workspace, one icon each, and a workspace grows to fit them. Upstream shows only the biggest window's. That is `templates/quickshell-ii/modules/ii/bar/Workspaces.qml`, which replaces upstream's (saved as `Workspaces.qml.orig`), plus a class-to-icon mapping for the desk apps in `services/AppSearch.qml`.
- **Links:** `templates/scripts/link-router.sh` is the default http(s) handler (`link-router.desktop`, via `xdg-mime`). A Linear, Notion, Gmail or Notion Calendar link opened from outside Vivaldi (VS Code, a terminal, Electron apps, the portal) opens as a new app window next to that app's most recent window (else on its home desk) and takes focus; every other link goes to Vivaldi as before. A link clicked inside a Vivaldi window (Linear in the Slack app) doesn't pass through it: Vivaldi opens those as tabs itself. Slack links aren't routed (`<team>.slack.com` URLs need the team id). Undo: `xdg-mime default vivaldi-stable.desktop x-scheme-handler/http x-scheme-handler/https`; Vivaldi's "make default browser" prompt does the same.
- **Adding an app:** one line in the script's `case` (URL and home workspace) and one entry (key, app, name) in the `ipairs({...})` table in `custom/keybinds.lua`. The binds show in the cheatsheet (SUPER+/) under "Desk".
- **Tested** 2026-10-23 with the Odyssey connected: open at home, toggle back, new window here, cycling two windows, and jumping to a window on the external's visible workspace and on its home desk (12). Link router tested 2026-10-27 with `xdg-open`: Notion and Linear (with a `?a&b` query) open at home, a second Linear link follows the Linear window to desk 4, other URLs go to Vivaldi.

## Blur and transparency

Floating terminals, Quickshell sidebars (including AI), the start menu and bars blur the windows directly underneath. Blur stays at two passes and size 6 for iGPU performance; transparency settings are unchanged.

- `templates/hypr-custom/general.lua` disables `decoration.blur.xray` and `misc.session_lock_xray`. It sets `decoration.blur.noise = 0` to remove the grain added by upstream's `0.05` setting.
- `templates/hypr-custom/rules.lua` disables xray for all layers and sets `blur = true, ignore_alpha = 0.01` for the sidebars, overview and bars. Upstream's `0.79` cutoff skipped highly transparent panel content, leaving sharp text visible underneath. Fully transparent margins stay clear.
- **Existing installs:** phase 50 preserves nonempty files in `~/.config/hypr/custom/`. Copy the corresponding blur overrides from these templates into the live custom files, then run `hyprctl reload`. Applied on this machine on 2026-11-04; reloads reported no configuration errors.

## Known issues

- **Keyring prompt off-screen (2026-11-19):** after a reboot a `gcr-prompter` password prompt opened at y=-777 on workspace 11 and silently blocked apps waiting on the keyring. `templates/hypr-custom/rules.lua` now floats, centres and pins it. The same template update makes Firefox the first choice for `browser` (Vivaldi second) and adds guarded login hooks to `execs.lua` for Remoter (`remoter.service`, if it exists) and 1Password in the tray (`/opt/1Password/1password --silent`, if installed). Hyprland doesn't run `~/.config/autostart`, so without that hook 1Password's SSH agent isn't up after login. Live configs on this machine already have these.

- **Wallpaper Engine selection resets at login (2026-11-05):** the initial `space` startup playlist contained Deep Space and overwrote a later manual selection. `bin/ii-wallpaper-start` now prepares WE Manager's native playlist resume state from its saved screen assignments before launching it. Matching saved playlists are preserved; other selections get a one-item restore playlist. Phase 50 installs the helper and the custom startup template calls it. Applied to the live startup hook; Blue Space 4k restored successfully through a manager restart on both outputs. A full reboot has not yet been tested.

- **Wallpaper Engine paused in game mode and power-saver (2026-11-25):** `templates/quickshell-ii/services/LiteMode.qml` freezes the `linux-wallpaperengine` renderer with SIGSTOP (it keeps its last frame on screen) while game mode is on or the power profile is power-saver, and resumes it with SIGCONT otherwise. It re-applies every 15 s so an engine WE Manager restarts is frozen too. The music-reactive bar (`bar/BarMorph.qml`) stops `cava` under the same two conditions. The engine's own control file has no pause key (only `fps-battery`, `idle-pause` and `lock-pause`), and `fps-battery` doesn't help on a charger that can't keep up, so this pauses the process instead. `templates/quickshell-ii/install.sh` copies the service and adds `LiteMode.load()` to `shell.qml`. Caveat: while frozen, the engine handles WE Manager's signals (wallpaper change, stop) only once it resumes.
  - **Game mode kills Wallpaper Engine and stops syncthing (2026-12-09).** Freezing kept the renderer's video memory (about 1.2 GB). With Isaac Sim using 3.6 GB of the 8 GB card, the screenshot region selector then failed to allocate its surface (EGL_BAD_ALLOC in the Quickshell log) and drew no rectangle. LiteMode now kills WE Manager and `linux-wallpaperengine` and stops `syncthing.service` while game mode is on, leaving `~/.local/state/hypr-gamemode-stopped-wallpaper` / `-syncthing` for each one it stopped. Leaving game mode starts exactly those again (`ii-wallpaper-start` restores the last wallpaper). The desktop shows the shell's plain background meanwhile. The 15 s re-check kills a WE Manager started by hand during game mode. Power-saver still only freezes the renderer. Measured: 1.4 GB of VRAM freed (7208 to 5796 MiB).
  - **Power-saver also drops blur and animations (2026-11-25).** Game mode already did that, with more (gaps, rounding, shadows). LiteMode creates `~/.local/state/hypr-powersave`, so `custom/rules.lua` skips the 96% window translucency rule just as it does for `hypr-gamemode`. It then runs `hyprctl reload` and sets the two options with `hyprctl eval 'hl.config(...)'`. With the Lua config `hyprctl keyword` is refused ("keyword can't work with non-legacy parsers"), and `eval` takes one `hl.config` table per call. After every config reload it sets them again. Leaving power-saver removes the flag and reloads. Game mode is now detected from its flag file rather than from `animations:enabled`, since power-saver also turns animations off.
  - **Opaque panels while blur is off (2026-11-25).** The shell's colours are translucent by design (automatic content transparency is 0.9) and assume blur behind them. With blur off in game mode, the sidebar showed the window behind it through its background and buttons. `install.sh` adds a `liteMode` switch to `modules/common/Appearance.qml` that sets both transparencies to 0, and LiteMode turns it on. It's a property rather than an import, because `qs.services` already imports `qs.modules.common`.
  - Applied on this machine, and `custom/rules.lua` was patched live as well. Tested through game mode's own on/off commands: game+power-saver, power-saver, balanced, game from balanced, back to balanced, power-saver again, and game from power-saver. Each set the engine, `cava`, blur, animations and the flag files as expected, and the sidebar was solid in power-saver and game mode and blurred in balanced. A first version raced: switching game mode on briefly made LiteMode inactive (the profile left power-saver before the reload revealed the game flag), and the resume and freeze `pkill`s landed in the wrong order. It now applies the wallpaper state once, 750 ms after the last change.

- **Wallpaper Engine colors (2026-11-04):** `bin/ii-wallpaper-colors --watch` follows WE Manager's selected wallpaper preview and runs end-4's shell and terminal color generators without switching the wallpaper player. Phase 50 installs it; the custom startup template starts it when WE Manager is configured. Kitty includes the generated terminal palette after its fallback colors. Existing installs need the include and startup hook added to their live configs (applied on this machine). With different wallpapers per monitor, the first assignment supplies the single global palette.
- **ydotool** is a shim over `wtype` (`session-bin/ydotool`): real ydotool needs `/dev/uinput`, i.e. permission for any of your programs to type into every session; wtype uses Hyprland's virtual-keyboard protocol and only reaches Hyprland windows. It covers `key` and `type`, which is all the dots use (clipboard auto-paste, the on-screen keyboard; US key table). Mouse commands aren't implemented; nothing in the dots (or upstream at the pinned commit) uses them.
- `maintenance/repair-etckeeper.sh`: one-off repair for a corrupt `/etc/.git` (apt prints `fatal: bad object HEAD`, `object file ... is empty` or `index file corrupt`, usually after a crash or power loss during an apt run). It refuses to run if `git fsck` finds nothing wrong, and backs `/etc/.git` up to `/root` first.
- The session wrapper picks the display GPU at login from `/sys/class/drm` (the card with the built-in panel connected) and exports NVIDIA variables (`GBM_BACKEND`, `__GLX_VENDOR_LIBRARY_NAME`, `LIBVA_DRIVER_NAME`, `NVD_BACKEND`) only when that card is the NVIDIA one; with several GPUs, `AQ_DRM_DEVICES` lists the display GPU first. Card numbers change between boots (the iGPU was `card2` once and `card1` another time); the wrapper handles that. What it picked is in `~/.local/share/sddm/wayland-session.log`. Tested on dGPU-only (MUX) and on Hybrid (iGPU draws the panel, [details](hybrid-graphics.md)); an external monitor on the NVIDIA ports in Hybrid is not tested yet.
- Switching to a text console (Ctrl+Alt+F*n*) inside Hyprland used to crash it (segfault in aquamarine when the seat is disabled); fixed by `patches/aquamarine-drm-teardown-fixes.patch` (confirmed 2026-10-02: tty1 <-> tty3 and back). If it ever returns: `journalctl -k -b | grep segfault`, then `llvm-addr2line-20 -f -C -i -e ~/.local/opt/hyprland/lib/libaquamarine.so.0.15.1 0x<offset>` with the offset from the `[...]` part.
