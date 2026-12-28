# This machine: Dell XPS 15 9560, Arch Linux, webcam server

You are probably running on the machine that `arch/install.sh` just set up, to finish and tune it with the owner. The rest of the
repo is for a different laptop (Lenovo Legion, Ubuntu 24.04): **don't run `setup.sh` or `maintenance/` here**, and don't change
files outside `arch/` to suit this machine. Exception: `arch/desktop.sh` calls phases 47, 48 and 89, which work here.

Goal: a webcam server first; the desktop should look and feel like the Ubuntu laptop's (`docs/hyprland-desktop.md`).

**The installer was written on 2026-12-28 without this hardware: scripts were linted and parts were tested, but nothing was run on Arch.**
Expect to fix things. Put each fix in `arch/` as well as on the system, and test before saying it works.

## Check first

```bash
less /var/log/xps-install.log                       # its Summary lists failed steps; steps are the s_* functions in install.sh
systemctl --failed; journalctl -b -p err
systemctl status webcam-server; webcam-server-config --list
lspci -nnk | grep -iA3 -E 'vga|3d'; nvidia-smi; vainfo
hyprctl configerrors; hyprctl monitors              # expect eDP-1 at 3840x2160, scale 2
cat ~/.local/share/sddm/wayland-session.log ~/.local/state/hyprland-ii/qs-ii.log
```

Re-running the installer is safe: `sudo env XPS_USER=$USER bash install.sh`. Only the look: `bash desktop.sh` (as the user).

## Not verified, in order of doubt

- **Webcam streams:** real cameras, the MJPEG -> H.264 encode on the Intel GPU (`#hardware=vaapi` in `/run/webcam-server/go2rtc.yaml`;
  without it the CPU encodes), and plugging a camera in or out. ffmpeg opens the first render node: it must be Intel's, not NVIDIA's.
- **Several cameras on one USB controller:** "No space left on device" means USB bandwidth ran out. Lower `MAX_WIDTH`/`MAX_FPS` in
  `/etc/webcam-server/server.env`, or spread the cameras over the ports.
- **NVIDIA 580 (AUR, `nvidia-580xx-dkms`):** Arch's own driver dropped the GTX 1050. The desktop runs on Intel, so the machine works without it.
  `prime-run <app>` uses it. Reports for this model describe hangs on `lspci` while the GPU is powered off, so nothing here powers it off.
- **Dots on Hyprland 0.57 / Quickshell 0.3.2:** overlays applied cleanly to dots `cbd6bd02`, but were never rendered. The Ubuntu laptop
  runs an older dots commit and Hyprland 0.56.
- **First login:** the shell sets the default wallpaper and generates its colours. `~/.config/illogical-impulse/config.json` was seeded
  with a few keys; the shell should fill in the rest.
- **Speed at 4K:** the HD 630 draws the desktop and encodes video. If it stutters: blur `passes = 1` in `~/.config/hypr/custom/general.lua`.
- **Touch:** taps and scrolling should work; the on-screen keyboard types through the `ydotool` shim (`session/shims/ydotool`).
- **Wi-Fi after the switch to NetworkManager:** networks saved by iwd are copied; others need `nmtui`.

## Worth discussing with the owner

- Battery: this laptop stays plugged in. Limit charging in the BIOS (Power Management > Primary Battery Charge Configuration).
- "AC Recovery"/"Wake on AC" in the BIOS, so the server returns after a power cut.
- Recording or motion detection (Frigate), and access from outside the home (Tailscale; never forward ports 1984 or 8554).
- Audio from the cameras' microphones is off on purpose.

## Facts

- go2rtc is built from a pinned commit (`GO2RTC_COMMIT` in `install.sh`), because Microsoft Defender flagged the prebuilt binary (probably a false alarm).
- Web page: port 1984, RTSP 8554, WebRTC 8555 (go2rtc). A camera is only opened while someone watches it.
- Login: `/etc/webcam-server/server.env` (root only). Don't print the password into logs or commit it.
- Own streams or network cameras: `/etc/webcam-server/extra.yaml`. The file in `/run` is generated at every start.
- Sleep is masked and the lid is ignored on purpose.
- The repo is public: no passwords, camera addresses or Wi-Fi names in commits.
