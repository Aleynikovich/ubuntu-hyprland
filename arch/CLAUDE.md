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
hyprctl configerrors; hyprctl monitors              # expect eDP-1 at 3840x2160, scale 2
cat ~/.local/share/sddm/wayland-session.log ~/.local/state/hyprland-ii/qs-ii.log
```

Re-running the installer is safe: `sudo env XPS_USER=$USER bash install.sh`. Only the look: `bash desktop.sh` (as the user).

## Verified (2026-12-28)

- **Webcam server, built-in camera (the owner has no other):** login, snapshot, MP4, RTSP, encode on the Intel GPU, and the stream going
  and coming back when the camera's driver is unbound and bound. 1280x720; 30 fps in good light, 10-15 in a dim room (the camera
  lengthens its exposure; not a fault). About 8-11 Mbit/s per stream. The camera sits below the screen and sees mostly keyboard.
- **Render nodes:** Intel is `renderD128`, NVIDIA `renderD129`; ffmpeg opens the Intel one.
- **NVIDIA 580 (AUR):** loads, `nvidia-smi` and CUDA video decoding work. NVENC doesn't: Arch's ffmpeg wants driver 610 or newer.
  `nvidia-prime` must be installed after it, or pacman pulls in Arch's `nvidia-utils`, which conflicts.
- **Desktop:** Hyprland 0.57 and the shell render, wallpaper colours are generated. Mesa rejected the bar's shader (GLSL 330/440 variants), so
  `desktop.sh` rebuilds it with `qsb --qt6`.
- **TPM units:** `systemd-tpm2-setup-early`, `systemd-pcrproduct` and `systemd-pcrlogin@` are masked: they need a systemd initramfs.
- Quickshell warns that it was built for Qt 6.12.0 (system: 6.12.1). It runs; if it starts crashing after a Qt update, look there first.

## Not verified

- **The web page from another device**, and WebRTC (live view in the browser).
- **External cameras.** Several on one USB controller: "No space left on device" means USB bandwidth ran out. Lower `MAX_WIDTH`/`MAX_FPS`
  in `/etc/webcam-server/server.env`, or spread the cameras over the ports.
- **`prime-run <app>`** with a real application. Reports for this model describe hangs on `lspci` while the GPU is powered off, so
  nothing here powers it off.
- **Speed at 4K:** the HD 630 draws the desktop and encodes video. If it stutters: blur `passes = 1` in `~/.config/hypr/custom/general.lua`.
- **Touch:** taps and scrolling should work; the on-screen keyboard types through the `ydotool` shim (`session/shims/ydotool`).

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
