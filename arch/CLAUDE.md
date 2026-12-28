# This machine: Dell XPS 15 9560, Arch Linux, webcam server

You are probably running on the machine that `arch/install.sh` just set up, to finish and tune it with the owner. The rest of the
repo is for a different laptop (Lenovo Legion, Ubuntu 24.04): **don't run `setup.sh` or `maintenance/` here**, and don't change
files outside `arch/` to suit this machine. Exception: `arch/desktop.sh` calls phases 47, 48 and 89, which work here.

Goal: a webcam server first; the desktop should look and feel like the Ubuntu laptop's (`docs/hyprland-desktop.md`).

**Installed and checked on this machine on 2026-12-28:** every installer step passes, no failed units, desktop, NVIDIA driver and webcam
server work. What is still untested is listed below. Put each fix in `arch/` as well as on the system, and test before saying it works.

## Do now: connect the phone camera (delete this section when it works)

The owner's Galaxy Note 20 Ultra runs their IP Camera app and announces itself on the home network without a password. The server's side
is in this repo but not installed or tested here yet. No need for the whole installer:

```bash
cd ~/src/ubuntu-hyprland && git pull --ff-only && cd arch/webcam-server
sudo install -m755 webcam-server-config /usr/local/bin/
sudo install -m644 webcam-network.service webcam-network.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now webcam-network.timer
sudo systemctl restart webcam-server
```

Then check, in this order:

1. `avahi-browse -rptk _rtsp._tcp` shows a line starting with `=`, with `app=dev.aley.ipcamera` and the phone's address. Nothing there: is the app's
   server on (a notification says so; after a phone reboot it needs one tap), are both on the same network, does ufw let mDNS in (UDP 5353)?
2. `sudo webcam-server-config --list` shows the phone, expected as `galaxy_note20_ultra_5g`. It must also be in `/var/lib/webcam-server/phones.json`: that
   is written by the service as user `webcam`. If only root finds the phone, that user can't reach avahi over D-Bus.
3. `ffprobe rtsp://<phone>:8554/cam`: H.264, 1920x1080. Then watch the stream on the web page; the phone's camera must go off about 5 seconds after
   the last viewer.
4. `systemctl list-timers webcam-network.timer` runs every minute, and `journalctl -u webcam-server` shows no restart each time.

Fix what fails here in `arch/`, move the results to "Verified" below, and commit.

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
  encoded on the Intel GPU, without USB bandwidth trouble (15 fps in a dim room: `exposure_dynamic_framerate`). Not yet watched through go2rtc.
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

- **The web page from another device** (home network and Tailscale), and WebRTC (live view in the browser). Checks run on this machine
  itself bypass the firewall: only another device proves access.
- **More than one USB camera** on one USB controller: "No space left on device" means USB bandwidth ran out. Lower `MAX_WIDTH`/`MAX_FPS`
  in `/etc/webcam-server/server.env`, or spread the cameras over the ports.
- **`prime-run <app>`** with a real application. Reports for this model describe hangs on `lspci` while the GPU is powered off, so
  nothing here powers it off.
- **Touch:** taps and scrolling should work; the on-screen keyboard types through the `ydotool` shim (`session/shims/ydotool`).

## Next (agreed or planned with the owner, 2026-12-28)

1. **Android app for a Galaxy Note 20 Ultra 5G**: exists, in its own private repo (`Aleynikovich/android-ip-camera`). 1080p at 30 fps and about
   5 Mbit/s over Wi-Fi, measured from another PC. It announces itself (mDNS, no password: the owner wants no setup), and `webcam-network.timer`
   adds it here. **Not tested on this machine:** `systemctl start webcam-network; webcam-server-config --list`, then watch it on the web page.
2. **Cap the bitrate** of the USB cameras (offered: about 4 Mbit/s at 1080p) in `webcam-server-config`; check that VA-API keeps to it.
3. **Wi-Fi cameras**, to be bought: need RTSP and H.264. They go in `extra.yaml`; the owner types the passwords there.
4. **Open the web page from the phone** at home and over Tailscale: not confirmed yet.
5. The Ubuntu laptop's shell settings (`~/.config/illogical-impulse/config.json`) are not in the repo; only the floating bar was copied by hand.

## Worth discussing with the owner

- Battery: this laptop stays plugged in. Limit charging in the BIOS (Power Management > Primary Battery Charge Configuration).
- "AC Recovery"/"Wake on AC" in the BIOS, so the server returns after a power cut.
- Recording or motion detection (Frigate). Never forward ports 1984 or 8554 on the router: Tailscale does remote access.
- Audio from the cameras' microphones is off on purpose.

## Facts

- go2rtc is built from a pinned commit (`GO2RTC_COMMIT` in `install.sh`), because Microsoft Defender flagged the prebuilt binary (probably a false alarm).
- Web page: port 1984, RTSP 8554, WebRTC 8555 (go2rtc). A camera is only opened while someone watches it.
- Login: `/etc/webcam-server/server.env` (root only). Don't print the password into logs or commit it.
- Own streams or network cameras: `/etc/webcam-server/extra.yaml`. The file in `/run` is generated at every start.
- Sleep is masked and the lid is ignored on purpose.
- The repo is public: no passwords, camera addresses or Wi-Fi names in commits.
