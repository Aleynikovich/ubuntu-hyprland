# This machine: Dell XPS 15 9560, Arch Linux, webcam server

You are probably running on the machine that `arch/install.sh` just set up, to finish and tune it with the owner. The rest of the
repo is for a different laptop (Lenovo Legion, Ubuntu 24.04): **don't run `setup.sh` or `maintenance/` here**, and don't change
files outside `arch/` to suit this machine. Exception: `arch/desktop.sh` calls phases 47, 48 and 89, which work here.

Goal: a webcam server first; the desktop should look and feel like the Ubuntu laptop's (`docs/hyprland-desktop.md`).

**Installed and checked on this machine on 2026-12-28:** every installer step passes, no failed units, desktop, NVIDIA driver and webcam
server work. What is still untested is listed below. Put each fix in `arch/` as well as on the system, and test before saying it works.

## Check first

```bash
less /var/log/xps-install.log                       # its Summary lists failed steps; steps are the s_* functions in install.sh
systemctl --failed; journalctl -b -p err
systemctl status webcam-server; webcam-server-config --list
lspci -nnk | grep -iA3 -E 'vga|3d'; nvidia-smi; vainfo
hyprctl configerrors; hyprctl monitors              # expect eDP-1 at 2560x1440, scale 1.33
cat ~/.local/share/sddm/wayland-session.log ~/.local/state/hyprland-ii/qs-ii.log
```

Re-running the installer is safe: `sudo env XPS_USER=$USER bash install.sh`. Only the look: `bash desktop.sh` (as the user).

## Verified (2026-12-28)

- **Webcam server, built-in camera:** login, snapshot, MP4, RTSP, encode on the Intel GPU, and the stream going
  and coming back when the camera's driver is unbound and bound. 1280x720; 30 fps in good light, 10-15 in a dim room (the camera
  lengthens its exposure; not a fault). About 8-11 Mbit/s per stream. The camera sits below the screen and sees mostly keyboard.
- **USB camera (Logitech C615):** added by itself when plugged in, 1920x1080 MJPG. Recorded with ffmpeg together with the built-in one, both
  encoded on the Intel GPU, without USB bandwidth trouble (15 fps in a dim room: `exposure_dynamic_framerate`). Streams through go2rtc
  together with the other cameras. After half an hour it fell off the bus (`error -71`, port 1-2) until it was plugged in again: if that repeats, suspect
  the port, the cable or the camera.
- **Phone camera (Note 20 Ultra, the owner's IP Camera app, own private repo `android-ip-camera`):** found by itself over mDNS, saved by the service
  user, streams 1920x1080 at about 4 Mbit/s and 17 fps in a dim room. `webcam-network.timer` causes no restarts. No password on the phone's stream, by choice.
- **Web page login:** Caddy (`webcam-web.service`, port 1984) in front of go2rtc (now 127.0.0.1:1985) turns the login into a cookie, because browsers on
  iPhones don't send a login with a WebSocket. Tested with curl; watched live from an Android phone over Tailscale (WebRTC and MSE).
- **Own page** (`webcam-server/web/webcams.html`, served by Caddy at `/`; go2rtc's own at `/server`): layouts, names, order and sound choice, kept per browser. Camera
  names and microphones come from `/run/webcam-server/cameras.json`. Tested in headless Firefox (three cameras and sound at once); all three watched from an Android phone and a Linux computer over Tailscale.
- **Sound (C615):** `<camera>_sound` is a stream of its own (Opus and AAC), so the picture never restarts for it. A go2rtc source must not contain `{input}`: it is
  taken for a template and skipped. The built-in camera has no microphone in its USB device; the laptop's own (card PCH) recorded very loud and is not used.
- **Noise in that sound:** rumble below 120 Hz and hiss. `SOUND_FILTER` (built-in default) lowers it by 11-17 dB; a normal voice loses under 1 dB, a very quiet one about 5.
- **Turned cameras:** `TURN` in `server.env` (the C615 hangs sideways: 270). The page turns the picture, the stream is as recorded. "Full screen" lets the page go full
  screen with the camera filling it, because full screen of the camera alone loses the turning.
- **Talking** (the owner checks on their cats): browser microphone -> WebRTC -> go2rtc -> `webcam-speaker` -> the desktop's sound server through its own socket in
  `/run/webcam-speaker` (`50-webcam-speaker.conf`). Tested from headless Firefox into a silent test speaker, volume set and put back. The offer must also ask for
  video, or go2rtc takes the browser for a camera. Needs https: `tailscale serve --bg 1984` is on, with a valid certificate. The owner confirmed that it works.
- **Left alone for days** (`s_unattended`, 2026-12-29): `webcam-health.timer` repairs a hung server, lost Wi-Fi, stuck Tailscale and vanished USB cameras
  (`journalctl -t webcam-health`). Repairs simulated; the USB reset was run for real (`webcam-health --usb-reset`). Watchdog iTCO in use, `intel_oc_wdt` blacklisted.
  After a restart everything, also the sound server for talking, was up before anybody logged in. The owner watches over mobile data without Wi-Fi.
- **The Wi-Fi card's firmware crashed** (ath10k QCA6174, 2026-12-29 00:59, 1 s before a tablet was unplugged from USB-C; cause unknown). The driver said "recovered", but nothing got
  through until a restart. `webcam-health` now reloads the driver after about 2 minutes. `--wifi-reload` tested on the card: back after 7 s. A crash made with `simulate_fw_crash` recovers
  by itself, so the stuck state could not be reproduced. A USB Ethernet adapter was advised.
- **Xiaomi Mi Pad 2 (Android 5.1)** is a camera too, with the owner's app (1.3 or newer): 720p, because 1080p gives a pink strip on the right; no sound. Runs empty on the laptop's USB-C.
- **Autologin** is on (`AUTOLOGIN=1`; a re-run of the installer without it turns it off), with SDDM on `kwin_wayland`: its X server crashed on the switch to the desktop and
  took the session with it. Tested with a restart; the shell locks the screen at startup (`lock.launchOnStartup`, set by hand). The desktop then opens `~/.local/bin/claude-cats`, which resumes the
  owner's Claude conversation (local file, not in the repo).
- **Testing a second copy of the server:** let it take the pictures from the live one over RTSP. Only one program can open a camera, so a copy that opens them itself blocks the live one.
- **Data rate:** nothing limits it. In a dim, noisy picture about 20 Mbit/s (C615) and 17 (built-in): too much for mobile data.
- **Render nodes:** Intel is `renderD128`, NVIDIA `renderD129`; ffmpeg opens the Intel one.
- **NVIDIA 580 (AUR):** loads, `nvidia-smi` and CUDA video decoding work. NVENC doesn't: Arch's ffmpeg wants driver 610 or newer.
  `nvidia-prime` must be installed after it, or pacman pulls in Arch's `nvidia-utils`, which conflicts.
- **Desktop:** Hyprland 0.57 and the shell render, wallpaper colours are generated. Mesa rejected the bar's shader (GLSL 330/440 variants), so
  `desktop.sh` rebuilds it with `qsb --qt6`.
- **Speed at 4K** (fps while switching workspaces, from `debug.overlay`): blur with 2 or 1 passes 27, no blur 50, also no shadows 53, also
  `slide` instead of `fade` 58. So workspaces slide, and only the wallpaper is blurred behind windows (`xray`, 60 at
  1440p; blurring the bar and panels too: 51). The panel accepts lower modes and
  stretches them: with `slide`, 2880x1620 58 (blur 53), 2560x1440 59 (blur 55) with a third less GPU load than 4K: that is in use. Window opacity makes no difference. `render.new_render_scheduling` makes Hyprland 0.57.2 stop drawing here.
- **Firewall:** archinstall turned on ufw, which drops everything incoming. `s_firewall` lets private networks reach the webcam ports and SSH,
  and everything in from `tailscale0`.
- **Tailscale** (`TAILSCALE=1`): connected, MagicDNS works. The provider's DNS servers are in 100.64.0.0/10, which Tailscale blocks outside its own
  interface, so NetworkManager uses 1.1.1.1 and 9.9.9.9. The key expires after 180 days unless that is turned off in the admin console.
- **TPM units:** `systemd-tpm2-setup-early`, `systemd-pcrproduct` and `systemd-pcrlogin@` are masked: they need a systemd initramfs.
- Quickshell warns that it was built for Qt 6.12.0 (system: 6.12.1). It runs; if it starts crashing after a Qt update, look there first.

## Not verified

- **The web page on an iPhone** (Safari, Brave) with the cookie login: the owner has not confirmed it yet.
- **Talking without a desktop session** (`webcam-speaker` then uses ALSA directly).
- **Sound on a real phone**, above all an iPhone (it only plays sound that a tap started).
- **The phone's camera goes off** about 5 seconds after the last viewer; and the phone coming back after a new address or a reboot.
- **More than one USB camera** on one USB controller: "No space left on device" means USB bandwidth ran out. Lower `MAX_WIDTH`/`MAX_FPS`
  in `/etc/webcam-server/server.env`, or spread the cameras over the ports.
- **`prime-run <app>`** with a real application. Reports for this model describe hangs on `lspci` while the GPU is powered off, so
  nothing here powers it off.
- **Touch:** taps and scrolling should work; the on-screen keyboard types through the `ydotool` shim (`session/shims/ydotool`).

## Next (agreed or planned with the owner, 2026-12-28)

1. **Cap the bitrate** of the USB cameras (offered: about 4 Mbit/s at 1080p) in `webcam-server-config`; check that VA-API keeps to it.
2. **Wi-Fi cameras**, to be bought: need RTSP and H.264. They go in `extra.yaml`; the owner types the passwords there.
3. **Sound from the phone camera:** built (`android-ip-camera`, pull request 1: `/mic`, Opus, announced as `sound=/mic`), passes on an emulator. To do: install it on the
   Note 20, tick **Send sound**, and check that the server adds `<phone>_sound` by itself.
4. The Ubuntu laptop's shell settings (`~/.config/illogical-impulse/config.json`) are not in the repo; only the floating bar was copied by hand.

## Worth discussing with the owner

- Battery: this laptop stays plugged in. Limit charging in the BIOS (Power Management > Primary Battery Charge Configuration).
- "AC Recovery"/"Wake on AC" in the BIOS, so the server returns after a power cut.
- Recording or motion detection (Frigate). Never forward ports 1984 or 8554 on the router: Tailscale does remote access.
- Sound: everybody with the login can listen in. `SOUND=0` in `server.env` turns it off. A longer password than the present one was advised.

## Facts

- go2rtc is built from a pinned commit (`GO2RTC_COMMIT` in `install.sh`), because Microsoft Defender flagged the prebuilt binary (probably a false alarm).
- Web page: port 1984 (Caddy; go2rtc behind it on 127.0.0.1:1985), RTSP 8554, WebRTC 8555 (go2rtc). A camera is only opened while someone watches it.
- Login: `/etc/webcam-server/server.env` (root only). Don't print the password into logs or commit it.
- Own streams or network cameras: `/etc/webcam-server/extra.yaml`. The file in `/run` is generated at every start.
- Sleep is masked and the lid is ignored on purpose.
- The repo is public: no passwords, camera addresses or Wi-Fi names in commits.
