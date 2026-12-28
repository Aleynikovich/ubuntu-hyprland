# Arch Linux webcam server on a Dell XPS 15 9560

[← Back to the README](../README.md)

Turns a fresh Arch install on a Dell XPS 15 9560 (7th gen Intel, GTX 1050, 4K touchscreen) into a webcam server with the same Hyprland desktop as the Ubuntu laptop.

**Status (2026-12-28): installed and working on the real machine**, with its built-in camera. Not tested yet: external cameras. [CLAUDE.md](CLAUDE.md) has the details.

## Install

1. Install Arch from the live USB, for example with `archinstall`: a minimal profile is enough. Create a user with sudo rights and include a network setup (NetworkManager is the simplest). Leave the chroot if `archinstall` offers one, and reboot into the new system.
2. Log in as that user (or root) and run:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/Aleynikovich/ubuntu-hyprland/main/arch/install.sh | bash
   ```

3. Reboot, log in, press Super+Enter for a terminal, then:

   ```bash
   cd ~/src/ubuntu-hyprland/arch && claude
   ```

   [CLAUDE.md](CLAUDE.md) tells that session what was installed, what is untested and what to check.

A step that fails is listed at the end and doesn't stop the others. Running the command again is safe. The log is `/var/log/xps-install.log`.

Options go after the pipe, for example `... | AUTOLOGIN=1 bash`:

| Option | Effect |
|---|---|
| `XPS_USER=name` | Desktop user; created if missing |
| `AUTOLOGIN=1` | Boot straight into the desktop, without a password |
| `SSH=1` | Install and enable the SSH server |
| `TAILSCALE=1` | Install Tailscale, for access from outside the home; then log in with `sudo tailscale up --operator=$USER` |

## Webcams

Open `http://<hostname>.local:1984` from any computer or phone on the network. The user and password are in `/etc/webcam-server/server.env`:

```bash
sudo grep '^WEBCAM' /etc/webcam-server/server.env
```

- Every connected camera, the built-in one included, gets a stream. Cameras can be plugged in and out while it runs. Names stay the same per USB port.
- The page asks for the login once per browser and remembers it with a cookie (`webcam-web.service`, Caddy). Browsers on iPhones need that: they don't send a login with live video.
- The page (`webcam-server/web/webcams.html`) shows one camera big and the others small, all in a grid, or only one. Tap a small one to make it big.
  Settings: names, order, hiding, turning, mirroring, colour, and playing only the big camera to save data. Each browser remembers its own. go2rtc's own page is at `/server`.
- A camera is on only while someone watches it. **Sound** (USB cameras with a microphone, and the phone app) is off until you choose a camera under the sound button, and the
  microphone is only open while someone listens. `SOUND=0` in `/etc/webcam-server/server.env` turns it off for everybody.
  Rumble and hiss are filtered out (`SOUND_FILTER`). A phone sends sound when **Send sound** is ticked in its app.
- **Talk** sends your voice to this computer's speakers (`SPEAKER`, `SPEAKER_VOLUME` in `server.env`). Browsers only allow the microphone over https, which Tailscale
  provides: turn on HTTPS certificates in its admin console (DNS), run `tailscale serve --bg 1984` and use `https://<machine>.<tailnet>.ts.net`. Only your own
  Tailscale devices can open it, but the machine's name ends up in the public list of certificates.
- **Nobody there for days:** `webcam-health` looks every minute and repairs what has been broken for minutes: a hung server, lost Wi-Fi (at last by restarting the
  computer, at most every 6 hours), Tailscale, and USB cameras that vanished. A frozen system restarts by itself. What it did: `journalctl -t webcam-health`.
- A camera that hangs sideways: `TURN="name:270"` in `server.env` turns it for everybody, the turn button on the page only in that browser.
- Other programs (VLC, Home Assistant, Frigate): `rtsp://webcam:<password>@<hostname>.local:8554/<stream name>`.
- A phone with the [IP Camera app](https://github.com/Aleynikovich/android-ip-camera) on the same network gets a stream by itself within a minute, also after its address changed. To forget it, delete `/var/lib/webcam-server/phones.json` and restart the server.
- `webcam-server-config --list` shows the cameras and the picture size chosen for each. Limits are in `server.env`; network cameras go in `/etc/webcam-server/extra.yaml`.
- The server runs without anyone logged in, with the lid closed, and the machine never suspends.
- Traffic is not encrypted. Keep it on the home network; don't forward these ports on the router.

## What is different from the Ubuntu laptop

- Hyprland, Quickshell and Qt come from Arch's packages, not from a source build. Hyprland is 0.57 and the end-4 dots are a newer commit that supports it.
- The 4K screen is drawn at 2560x1440 and stretched by the display hardware, workspaces slide, and only the wallpaper is blurred behind windows: full blur at 4K ran at 27 fps on the Intel GPU, this runs at 60.
- Not included: the monitor, dock, Windows VM and sleep fixes, VS Code, Wallpaper Engine and the desk apps.
- Arch's current NVIDIA driver no longer supports the GTX 1050, so the 580 driver is built from the AUR. The Intel GPU draws the desktop; `prime-run <app>` uses the NVIDIA one.
- Updates: the shell's update button, or `arch/update.sh`.

## Files

| File | What it does |
|---|---|
| `install.sh` | The whole installation; runs as root |
| `desktop.sh` | The desktop's look; runs as the user |
| `packages.txt` | Desktop packages |
| `webcam-server/` | Camera detection, services, settings |
| `hypr-custom/` | Hyprland settings for this screen |

## Rollback

- Webcam server: `sudo systemctl disable --now webcam-web webcam-server webcam-network.timer`, then delete `/etc/webcam-server`, `/etc/systemd/system/webcam-*.{service,timer}`, `/etc/udev/rules.d/99-webcam-server.rules`, `/usr/local/bin/{go2rtc,webcam-server-config,webcam-web}`.
- Sleep: `sudo systemctl unmask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target`, delete `/etc/systemd/logind.conf.d/10-webcam-server.conf`.
- NVIDIA: `sudo pacman -Rns nvidia-prime nvidia-580xx-dkms nvidia-580xx-utils`, delete `/etc/modprobe.d/nouveau-off.conf`, `sudo mkinitcpio -P`.
- Firewall: `sudo ufw status numbered`, then `sudo ufw delete <number>`.
- Tailscale: `sudo tailscale logout; sudo pacman -Rns tailscale`, delete `/etc/NetworkManager/conf.d/20-dns-for-tailscale.conf`.
- TPM measurement units: `sudo systemctl unmask systemd-tpm2-setup-early.service systemd-pcrproduct.service systemd-pcrlogin@.service`.
- `.local` names on this machine: remove `mdns_minimal [NOTFOUND=return]` from `/etc/nsswitch.conf`.
- Desktop: delete the folders listed in `~/src/hypr/dots-installed.txt` and `~/.local/opt/hyprland`; `sudo systemctl disable sddm`.
