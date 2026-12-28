#!/usr/bin/env bash
# Fresh Arch Linux -> webcam server with this repo's Hyprland desktop, for a Dell XPS 15 9560
# (7th gen Intel, GTX 1050, 4K touchscreen). Needs only what a base install has: bash, curl, pacman, a network connection.
#
#   curl -fsSL https://raw.githubusercontent.com/Aleynikovich/ubuntu-hyprland/main/arch/install.sh | bash
#
# Run it as root, or as a user who can sudo, on the installed system (not the live USB). Safe to re-run.
# Claude Code and the webcam server come first; a failed step is reported and the next ones still run.
# Options (environment, set after the pipe: `| XPS_USER=me bash`):
#   XPS_USER=name   the desktop user (default: whoever called sudo, else the only normal user, else it asks and creates one)
#   AUTOLOGIN=1     log straight into Hyprland at boot (default: SDDM asks for the password)
#   SSH=1           also install and enable the SSH server
#   TAILSCALE=1     also install Tailscale, to reach this machine from outside the home (log in afterwards: sudo tailscale up --operator=$USER)
#   BRANCH=name     branch of the repo to install from (default: main)
# Log: /var/log/xps-install.log. Details and rollback: arch/README.md.

REPO_SLUG=Aleynikovich/ubuntu-hyprland
BRANCH=${BRANCH:-main}
LOG=/var/log/xps-install.log
# go2rtc (webcam streaming): release v1.11.0, built from this commit. Not the prebuilt binary: Microsoft Defender flags that one
# (Wacatac.B!ml, a machine-learning guess, 2026-12-28).
GO2RTC_COMMIT=085d6ab6dbccc86b41f6416ff6dd072ed557ca72

step(){ printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
ok(){ printf '\033[1;32m%s\033[0m\n' "$*"; }
warn(){ printf '\033[1;33mWARN: %s\033[0m\n' "$*" >&2; }
die(){ printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }
ask(){ local a; read -r -p "$1" a </dev/tty; printf '%s' "$a"; }   # stdin is the script itself under `curl | bash`
as_user(){ runuser -u "$U" -- env -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS -u SUDO_USER HOME="$UH" USER="$U" LOGNAME="$U" "$@"; }

pac(){ # install packages, leaving out names the repos don't have (one renamed package must not block the other hundred)
  local p have=() all; all=$(pacman -Slq)
  for p; do if grep -qxF -- "$p" <<<"$all"; then have+=("$p"); else warn "not in Arch's repos (renamed?): $p"; fi; done
  [ ${#have[@]} -eq 0 ] || pacman -S --needed --noconfirm "${have[@]}"
}

aur(){ # aur <pkgbase> <package>...: build as the user (-C: without leftovers of an earlier build), install as root. Repo dependencies must be installed already.
  local base=$1 dir="$UH/.cache/xps-setup/aur/$1" p f files=(); shift
  as_user mkdir -p "${dir%/*}"
  if [ -d "$dir/.git" ]; then as_user git -C "$dir" pull -q --ff-only
  else as_user git clone -q "https://aur.archlinux.org/$base.git" "$dir"; fi
  as_user bash -c 'cd "$1" && makepkg -Cf --noconfirm' _ "$dir"
  while read -r f; do
    for p; do [[ ${f##*/} =~ ^$p-[^-]+-[^-]+-[^-]+$ ]] && files+=("$f"); done
  done < <(as_user bash -c 'cd "$1" && makepkg --packagelist' _ "$dir")
  [ ${#files[@]} -eq $# ] || die "AUR $base: built packages not found"
  pacman -U --needed --noconfirm "${files[@]}"
}

# ---------------- steps ----------------
s_base(){ # current system + tools for the rest
  pacman -Sy --noconfirm --needed archlinux-keyring
  pacman -Su --noconfirm
  pac base-devel git sudo curl rsync python networkmanager usbutils pciutils linux-firmware intel-ucode vim
  # A UTF-8 locale: without one the terminal's icons and box drawing break
  grep -qs '^LANG=.*UTF-8' /etc/locale.conf || { echo 'LANG=C.UTF-8' >> /etc/locale.conf; echo "locale: C.UTF-8"; }
}

s_user(){ # the user can sudo (Claude Code and the update button need it)
  if ! grep -q ALL < <(sudo -l -U "$U" 2>/dev/null); then
    usermod -aG wheel "$U"
    grep -qsE '^%wheel[[:space:]]+ALL' /etc/sudoers /etc/sudoers.d/* || {
      printf '%%wheel ALL=(ALL:ALL) ALL\n' > /etc/sudoers.d/10-wheel; chmod 440 /etc/sudoers.d/10-wheel; visudo -c >/dev/null; }
  fi
  # ~/.local/bin (claude) in PATH for TTY, SSH and the desktop session
  # shellcheck disable=SC2016  # expanded at login
  printf '%s\n' '[ -d "$HOME/.local/bin" ] && case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac' > /etc/profile.d/home-local-bin.sh
}

s_repo(){
  if [ -d "$R/.git" ]; then as_user git -C "$R" pull --ff-only || warn "could not update $R (local changes?); using it as it is"
  else as_user mkdir -p "${R%/*}"; as_user git clone -b "$BRANCH" "https://github.com/$REPO_SLUG.git" "$R"; fi
  [ -f "$R/arch/packages.txt" ] || die "$R has no arch/ folder (branch $BRANCH)"
}

s_claude(){
  [ -x "$UH/.local/bin/claude" ] || as_user bash -c 'set -o pipefail; curl -fsSL https://claude.ai/install.sh | bash'
  as_user "$UH/.local/bin/claude" --version
}

s_webcam(){
  local W="$R/arch/webcam-server" E=/etc/webcam-server B="$UH/.cache/xps-setup/go2rtc"
  pac ffmpeg libpulse v4l-utils intel-media-driver avahi nss-mdns caddy
  if [ "$(cat /usr/local/share/go2rtc.commit 2>/dev/null)" != "$GO2RTC_COMMIT" ]; then
    pac go
    as_user mkdir -p "$B"
    as_user git init -q "$B"
    as_user git -C "$B" fetch -q --depth 1 https://github.com/AlexxIT/go2rtc "$GO2RTC_COMMIT"
    as_user git -C "$B" checkout -q -f FETCH_HEAD
    as_user env CGO_ENABLED=0 GOTOOLCHAIN=local go build -C "$B" -trimpath -ldflags '-s -w' -o go2rtc-built .
    install -m755 "$B/go2rtc-built" /usr/local/bin/go2rtc
    install -d /usr/local/share; echo "$GO2RTC_COMMIT" > /usr/local/share/go2rtc.commit
  fi
  install -m755 "$W/webcam-server-config" "$W/webcam-web" "$W/webcam-speaker" /usr/local/bin/
  install -Dm644 "$W/web/webcams.html" /usr/local/share/webcam-web/webcams.html
  install -Dm644 "$W/sysusers.conf" /etc/sysusers.d/webcam-server.conf
  systemd-sysusers /etc/sysusers.d/webcam-server.conf
  # Talking through the speakers: the desktop's sound server listens in a directory that only the webcam server can enter
  sed "s/@USER@/$U/" "$W/webcam-speaker.tmpfiles" > /etc/tmpfiles.d/webcam-speaker.conf; systemd-tmpfiles --create /etc/tmpfiles.d/webcam-speaker.conf
  install -Dm644 "$W/50-webcam-speaker.conf" /etc/pipewire/pipewire-pulse.conf.d/50-webcam-speaker.conf
  install -d "$E"
  install -m644 "$W/Caddyfile" "$E/Caddyfile"
  if [ ! -e "$E/server.env" ]; then   # once: a re-run keeps the password and your settings
    ( umask 077; sed "s/@PASSWORD@/$(python3 -c 'import secrets,string; print("".join(secrets.choice(string.ascii_letters+string.digits) for _ in range(16)))')/" "$W/server.env" > "$E/server.env" )
  fi
  [ -e "$E/extra.yaml" ] || install -m640 -g webcam "$W/extra.yaml" "$E/extra.yaml"
  install -m644 "$W/webcam-server.service" "$W/webcam-web.service" "$W/webcam-rescan.service" "$W/webcam-network.service" "$W/webcam-network.timer" /etc/systemd/system/
  install -m644 "$W/99-webcam-server.rules" /etc/udev/rules.d/
  # http://<hostname>.local from other machines, and .local names (this one, network cameras) from here
  grep -qE '^hosts:.*mdns' /etc/nsswitch.conf || sed -i -E '/^hosts:/ s/ (resolve|files|dns)( |$)/ mdns_minimal [NOTFOUND=return] \1\2/' /etc/nsswitch.conf
  systemctl daemon-reload; udevadm control --reload
  systemctl enable --now avahi-daemon.service
  systemctl enable webcam-server.service webcam-web.service; systemctl restart webcam-server.service webcam-web.service
  systemctl enable --now webcam-network.timer
}

s_power(){ # a server stays awake: lid, idle and the power menu never suspend it
  install -d /etc/systemd/logind.conf.d
  printf '[Login]\nHandleLidSwitch=ignore\nHandleLidSwitchExternalPower=ignore\nHandleLidSwitchDocked=ignore\nIdleAction=ignore\n' > /etc/systemd/logind.conf.d/10-webcam-server.conf
  systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
}

s_unattended(){ # days without anybody near: repair, restart and come back alone
  local W="$R/arch/webcam-server"
  install -m755 "$W/webcam-health" /usr/local/bin/
  install -m644 "$W/webcam-health.service" "$W/webcam-health.timer" /etc/systemd/system/
  # A frozen system or crashed kernel restarts. iTCO is the chipset's own watchdog; intel_oc_wdt would come first and is meant for overclocking
  install -d /etc/systemd/system.conf.d /etc/systemd/system/tailscaled.service.d /etc/UPower/UPower.conf.d
  printf '[Manager]\nRuntimeWatchdogSec=60\nRebootWatchdogSec=5min\n' > /etc/systemd/system.conf.d/10-webcam-server.conf
  echo 'blacklist intel_oc_wdt' > /etc/modprobe.d/webcam-server-watchdog.conf
  echo 'kernel.panic = 15' > /etc/sysctl.d/60-webcam-server.conf; sysctl -q -p /etc/sysctl.d/60-webcam-server.conf
  printf '[Unit]\nStartLimitIntervalSec=0\n[Service]\nRestart=always\nRestartSec=5\n' > /etc/systemd/system/tailscaled.service.d/10-webcam-server.conf
  # Battery empty during a power cut: switch off cleanly. The default is a kind of sleep, which is masked here
  printf '[UPower]\nCriticalPowerAction=PowerOff\n' > /etc/UPower/UPower.conf.d/10-webcam-server.conf
  # The speakers work for the web page before anybody logs in: the user's sound server starts at boot and may use the sound card
  loginctl enable-linger "$U"; gpasswd -a "$U" audio >/dev/null
  install -d -o "$U" -g "$U" "$UH/.config/systemd/user/default.target.wants"
  ln -sfn /usr/lib/systemd/user/pipewire-pulse.service "$UH/.config/systemd/user/default.target.wants/pipewire-pulse.service"
  systemctl daemon-reload; systemctl enable --now webcam-health.timer
}

s_tpm(){ # systemd's TPM measurements must start in a systemd initramfs; with mkinitcpio's udev one these units fail at every boot
  if grep -qE '^HOOKS=.*[( ]systemd[ )]' /etc/mkinitcpio.conf; then echo "systemd initramfs: nothing to do"; return; fi
  systemctl mask systemd-tpm2-setup-early.service systemd-pcrproduct.service systemd-pcrlogin@.service
}

s_network(){ # the shell's Wi-Fi/network panels need NetworkManager. Everything takes effect at the reboot: this run keeps its connection
  local u
  install -d /etc/NetworkManager/conf.d
  printf '[connection]\nwifi.powersave=2\n' > /etc/NetworkManager/conf.d/10-webcam-server.conf
  systemctl is-active -q NetworkManager && { systemctl enable NetworkManager; return; }
  python3 "$R/arch/iwd-to-nm.py"   # Wi-Fi networks saved by iwd (iwctl, archinstall)
  grep -lsE '^(Address|Gateway)=' /etc/systemd/network/*.network && warn "static addresses in the files above are NOT carried over: set them again with nmtui"
  compgen -G '/etc/wpa_supplicant/wpa_supplicant-*.conf' >/dev/null && warn "Wi-Fi set up through wpa_supplicant is NOT carried over: join it again with nmtui"
  for u in iwd systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online dhcpcd; do
    if systemctl is-enabled -q "$u" 2>/dev/null; then systemctl disable "$u"; fi
  done
  systemctl enable NetworkManager
}

s_packages(){
  local pkgs; mapfile -t pkgs < <(grep -vE '^[[:space:]]*(#|$)' "$R/arch/packages.txt")
  pacman -Qq jack2 >/dev/null 2>&1 || pkgs+=(pipewire-jack)
  pac "${pkgs[@]}"
  systemctl enable bluetooth.service power-profiles-daemon.service
  systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
}

s_look(){ as_user bash "$R/arch/desktop.sh"; }

s_session(){ # login entry, SDDM
  local dm
  install -d /usr/share/wayland-sessions
  cat > /usr/share/wayland-sessions/hyprland-ii.desktop <<EOD
[Desktop Entry]
Name=Hyprland (illogical-impulse)
Comment=Hyprland + Quickshell, configured by ubuntu-hyprland/arch
Exec=$UH/.local/opt/hyprland/session-bin/hyprland-ii-session
Type=Application
DesktopNames=Hyprland
EOD
  install -d /etc/sddm.conf.d
  if [ "${AUTOLOGIN:-0}" = 1 ]; then
    # Not SDDM's default X server: it starts that also for an automatic login, and when it crashes on the switch to the desktop (seen
    # 2026-12-29, segfault in RRTellChanged) SDDM ends the new session. Relogin: a desktop that ended comes back
    pac kwin layer-shell-qt
    cat > /etc/sddm.conf.d/hyprland-ii-autologin.conf <<EOD
[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell

[Wayland]
CompositorCommand=kwin_wayland --drm --no-lockscreen --no-global-shortcuts --locale1

[Autologin]
User=$U
Session=hyprland-ii
Relogin=true
EOD
  else rm -f /etc/sddm.conf.d/hyprland-ii-autologin.conf; fi
  # Preselect this session (SDDM remembers the last one; Arch's plain "Hyprland" entry lacks the wrapper)
  [ -s /var/lib/sddm/state.conf ] || { install -d -o sddm -g sddm /var/lib/sddm
    printf '[Last]\nSession=/usr/share/wayland-sessions/hyprland-ii.desktop\nUser=%s\n' "$U" > /var/lib/sddm/state.conf; chown sddm:sddm /var/lib/sddm/state.conf; }
  dm=$(basename "$(readlink /etc/systemd/system/display-manager.service)" .service)
  case $dm in ''|sddm) ;; *) warn "login screen changed from $dm to sddm" ;; esac
  systemctl enable --force sddm.service
  systemctl set-default graphical.target
}

s_yay(){ aur yay-bin yay-bin; }   # updates (AUR included): arch/update.sh

s_nvidia(){ # GTX 1050 (Pascal): dropped from Arch's own driver at 590, so the 580 branch from the AUR
  local b p old=() hdr=() gpus status; gpus=$(lspci -nn)
  if ! grep -qiE '10de:1c(8[cdf]|9[0126])' <<<"$gpus"; then warn "no GTX 1050 found; NVIDIA driver skipped"; return; fi
  for b in /usr/lib/modules/*/pkgbase; do hdr+=("$(cat "$b")-headers"); done   # DKMS builds against every installed kernel
  pac dkms "${hdr[@]}" libglvnd egl-wayland egl-wayland2 egl-gbm egl-x11
  # Arch's nvidia-utils (current branch, no GTX 1050) conflicts with the 580 one, and nvidia-prime pulls it in unless 580 is there first
  if pacman -Qq | grep -x nvidia-utils >/dev/null; then
    for p in nvidia-prime nvidia-utils; do if pacman -Qq | grep -x "$p" >/dev/null; then old+=("$p"); fi; done
    pacman -R --noconfirm "${old[@]}"
  fi
  aur nvidia-580xx-utils nvidia-580xx-utils nvidia-580xx-dkms
  pac nvidia-prime
  status=$(dkms status); echo "$status"
  grep -q '^nvidia.*installed' <<<"$status" || die "the NVIDIA module did not build (log under /var/lib/dkms/nvidia)"
  # nouveau can't reclock this GPU; keep it out of the initramfs too
  printf 'blacklist nouveau\noptions nouveau modeset=0\n' > /etc/modprobe.d/nouveau-off.conf
  mkinitcpio -P
}

s_ssh(){ pac openssh; systemctl enable --now sshd.service; }

s_firewall(){ # archinstall can turn on ufw, which drops everything incoming: let the home network and Tailscale in, nothing else
  local net ports=1984,8554,8555
  if ! command -v ufw >/dev/null || ! grep -q '^ENABLED=yes' /etc/ufw/ufw.conf; then echo "ufw is not in use: nothing to do"; return; fi
  if systemctl is-enabled -q sshd.service 2>/dev/null; then ports+=,22; fi
  for net in 192.168.0.0/16 10.0.0.0/8 172.16.0.0/12 fe80::/10; do
    ufw allow proto tcp from "$net" to any port "$ports" comment 'webcam server'
    ufw allow proto udp from "$net" to any port 8555 comment 'webcam server (WebRTC)'
  done
  ufw allow in on tailscale0 comment Tailscale
}

s_tailscale(){
  # Tailscale owns 100.64.0.0/10 and drops that range on other interfaces. Some providers (Digi) have their DNS servers in it.
  if grep -qE '^nameserver 100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.' /etc/resolv.conf; then
    printf '[global-dns-domain-*]\nservers=1.1.1.1,9.9.9.9\n' > /etc/NetworkManager/conf.d/20-dns-for-tailscale.conf
    systemctl reload NetworkManager
    echo "DNS: 1.1.1.1 and 9.9.9.9 instead of the provider's, which Tailscale would block"
  fi
  pac tailscale
  systemctl enable --now tailscaled.service
}

# ---------------- driver ----------------
FAILED=(); RC=0
# run <function> <title>, result in RC. Always call it as a plain command: under `if`, `&&` or `||` bash ignores errexit
# inside the step, and a failure halfway through would go unnoticed.
run(){
  step "$2"
  ( set -euo pipefail; "$1" ); RC=$?
  if [ $RC -ne 0 ]; then warn "step failed (rc $RC): $2"; FAILED+=("$1  $2"); fi
}

pick_user(){
  local users
  U=${XPS_USER:-${SUDO_USER:-}}; [ "$U" = root ] && U=
  if [ -z "$U" ]; then
    mapfile -t users < <(awk -F: '$3>=1000 && $3<60000 && $7 !~ /(nologin|false)$/ {print $1}' /etc/passwd)
    case ${#users[@]} in
      1) U=${users[0]} ;;
      0) U=$(ask 'Name for your user (lowercase): ') ;;
      *) U=$(ask "Which user gets the desktop (${users[*]})? ") ;;
    esac
  fi
  [[ $U =~ ^[a-z_][a-z0-9_-]*$ ]] || die "not a valid user name: '$U'"
  if ! id "$U" >/dev/null 2>&1; then
    useradd -m -s /bin/bash "$U"
    echo "Password for $U:"; until passwd "$U" </dev/tty; do echo "Try again."; done
  fi
  UH=$(getent passwd "$U" | cut -d: -f6); R="$UH/src/ubuntu-hyprland"
}

main(){
  [ -f /etc/arch-release ] || die "This is for Arch Linux."
  [ ! -d /run/archiso ] || die "This is the live USB. Install Arch first (archinstall), boot into it, then run this again."
  ! systemd-detect-virt -q --chroot || die "This is a chroot, where services can't start. Type exit, reboot into the installed system, then run this again."
  if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null || die "No sudo here yet: log in as root (or run: su -) and use the same command."
    exec sudo env XPS_USER="${XPS_USER:-}" AUTOLOGIN="${AUTOLOGIN:-}" SSH="${SSH:-}" TAILSCALE="${TAILSCALE:-}" BRANCH="$BRANCH" \
      bash -c "$(curl -fsSL "https://raw.githubusercontent.com/$REPO_SLUG/$BRANCH/arch/install.sh")"
  fi
  local hw free f; hw=$(cat /sys/class/dmi/id/product_name 2>/dev/null)
  case $hw in *'XPS 15 9560'*) ok "Hardware: $hw" ;; *) warn "written for the XPS 15 9560, this is '$hw'; continuing" ;; esac
  free=$(df --output=avail -BG / | tail -1 | tr -dc 0-9); [ "$free" -ge 20 ] || warn "only ${free} GB free on /; 20 GB recommended"
  curl -fsI -m 15 https://archlinux.org >/dev/null || die "No internet connection."
  pick_user
  touch "$LOG"; exec > >(tee -a "$LOG") 2>&1
  echo "--- $(date -Is) user=$U branch=$BRANCH"

  run s_base     'System update and base tools'
  [ $RC -eq 0 ] || die "The rest needs this step. See above, then run the command again."
  run s_user     "Permissions for $U"
  run s_repo     "Repo -> $R"
  [ $RC -eq 0 ] || die "The rest needs the repo. Run the command again."
  run s_claude   'Claude Code'
  run s_webcam   'Webcam server'
  run s_power    'Stay awake with the lid closed'
  run s_unattended 'Repairs itself while nobody is there'
  run s_tpm      'TPM measurements'
  run s_network  'NetworkManager'
  if [ "${SSH:-0}" = 1 ]; then run s_ssh 'SSH server'; fi
  run s_firewall 'Firewall'
  if [ "${TAILSCALE:-0}" = 1 ]; then run s_tailscale 'Tailscale'; fi
  run s_packages 'Desktop packages'
  if [ $RC -eq 0 ]; then
    run s_look     'Hyprland desktop (dots, theme, bar)'
    run s_session  'Login screen'
  fi
  run s_yay      'yay (AUR updates)'
  run s_nvidia   'NVIDIA driver for the GTX 1050'

  step "Summary"
  if [ ${#FAILED[@]} -eq 0 ]; then ok "All steps finished."
  else warn "Failed steps (Claude Code can fix these; log: $LOG):"; for f in "${FAILED[@]}"; do echo "  $f"; done; fi
  cat <<EOD

Webcams:  http://$(uname -n).local:1984   user and password: sudo grep '^WEBCAM' /etc/webcam-server/server.env
Next:     1. reboot
          2. log in, press Super+Enter for a terminal (or Ctrl+Alt+F3 for a text login if the desktop fails)
          3. cd ~/src/ubuntu-hyprland/arch && claude
             It reads arch/CLAUDE.md there and knows what to check and tune.
EOD
}

main </dev/null
