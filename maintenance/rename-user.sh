#!/usr/bin/env bash
# Rename a login (user, personal group, home folder) and leave a symlink at the old home path so
# configs with the old path hard-coded keep working. UID/GID stay the same, so file ownership and
# group memberships (sudo, docker, libvirt...) carry over.
#
# The user being renamed must be fully logged out, so run this from another admin account
# (e.g. a temporary one on a text console). The home folder is usually 750, so the other account
# can't read this repo: copy the script out first, as the user being renamed:
#   sudo install -m 755 maintenance/rename-user.sh /usr/local/sbin/rename-user
# then, logged in as the other admin:
#   sudo rename-user                # alex-kalis -> aley (from a text console, Ctrl+Alt+F3: SDDM autologin is fine)
#   sudo rename-user OLD NEW
set -euo pipefail

OLD=${1:-alex-kalis}
NEW=${2:-aley}

die() { echo "error: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root: sudo $0 $*"
getent passwd "$OLD" >/dev/null || die "no user $OLD"
! getent passwd "$NEW" >/dev/null || die "user $NEW already exists"
! getent group "$NEW" >/dev/null || die "group $NEW already exists"
[ "${SUDO_USER:-}" != "$OLD" ] || die "you are $OLD: log in as another admin account instead"

OLD_HOME=$(getent passwd "$OLD" | cut -d: -f6)
NEW_HOME=/home/$NEW
[ ! -e "$NEW_HOME" ] || die "$NEW_HOME already exists"

echo "Rename $OLD -> $NEW, move $OLD_HOME -> $NEW_HOME, symlink $OLD_HOME -> $NEW_HOME"
read -rp "Continue? [y/N] " ok
[ "$ok" = y ] || [ "$ok" = Y ] || exit 1

# 1. Make sure nothing of the old user is still running. Stop SDDM first: with autologin it would
#    log the old user straight back in. With linger on, systemd restarts the user's services
#    (syncthing, pipewire...) as soon as they are killed, so switch linger off for the rename.
#    Docker containers whose processes run as the user's UID are stopped too. All of these come
#    back at the end, also if this script fails.
SDDM_WAS_ACTIVE=0
LINGER=0
RENAMED=0
CONTAINERS=()
cleanup() {
  if [ $LINGER = 1 ]; then
    if [ $RENAMED = 1 ]; then u=$NEW; else u=$OLD; fi
    loginctl enable-linger "$u" && echo "linger on again for $u"
  fi
  for c in "${CONTAINERS[@]}"; do docker start "$c" >/dev/null && echo "started container $c again"; done
  if [ $SDDM_WAS_ACTIVE = 1 ]; then echo "starting SDDM again"; systemctl start sddm; fi
}
trap cleanup EXIT
if systemctl is-active -q sddm; then
  SDDM_WAS_ACTIVE=1
  systemctl stop sddm
fi
if [ -e /var/lib/systemd/linger/"$OLD" ]; then
  LINGER=1
  loginctl disable-linger "$OLD"
fi
OLD_UID=$(id -u "$OLD")
loginctl terminate-user "$OLD" 2>/dev/null || true
systemctl stop "user@$OLD_UID.service" 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -u "$OLD" >/dev/null || break; sleep 1; done
# Containers show up as processes of the UID; their cgroup names the container.
for c in $(for p in $(pgrep -u "$OLD"); do sed -n 's#.*/docker-\([0-9a-f]\{12\}\).*\.scope$#\1#p' "/proc/$p/cgroup" 2>/dev/null; done | sort -u); do
  name=$(docker inspect -f '{{.Name}}' "$c" | tr -d /)
  docker stop -t 20 "$c" >/dev/null && CONTAINERS+=("$name") && echo "stopped container $name (runs as $OLD's UID)"
done
for _ in 1 2 3 4 5; do pgrep -u "$OLD" >/dev/null || break; sleep 1; done
if pgrep -u "$OLD" >/dev/null; then
  pgrep -a -u "$OLD"
  die "$OLD still has processes (above): log out everywhere, or reboot and run this first thing"
fi

# 2. User, group, home.
usermod -l "$NEW" -d "$NEW_HOME" -m "$OLD"
RENAMED=1
getent group "$OLD" >/dev/null && groupmod -n "$NEW" "$OLD"

# 3. Files keyed by user name that usermod doesn't touch.
sed -i "s/^$OLD:/$NEW:/" /etc/subuid /etc/subgid
for f in /var/spool/cron/crontabs/"$OLD" /var/lib/AccountsService/users/"$OLD"; do
  if [ -e "$f" ]; then mv "$f" "$(dirname "$f")/$NEW"; echo "moved $f"; fi
done

# SDDM autologin (phase 80) names the user.
for f in /etc/sddm.conf /etc/sddm.conf.d/*.conf; do
  [ -f "$f" ] && grep -q "^User=$OLD\$" "$f" || continue
  sed -i "s/^User=$OLD\$/User=$NEW/" "$f" && echo "autologin now $NEW in $f"
done

# Looking Glass shared memory (phase 94) is owned by the user: with an unknown user tmpfiles
# creates it as root and the client can't open it.
f=/etc/tmpfiles.d/10-looking-glass.conf
if [ -f "$f" ] && grep -q " $OLD " "$f"; then
  sed -i "s/ $OLD / $NEW /" "$f" && echo "Looking Glass shm now owned by $NEW"
  rm -f /dev/shm/looking-glass && systemd-tmpfiles --create "$f"
fi

# 4. Keep old absolute paths working.
ln -s "$NEW_HOME" "$OLD_HOME"

# 5. Claude Code keys project memory by path: point the new path names at the old folders.
P=$NEW_HOME/.claude/projects
OLD_KEY=$(echo "$OLD_HOME" | tr / -)
NEW_KEY=$(echo "$NEW_HOME" | tr / -)
if [ -d "$P" ]; then
  for d in "$P/$OLD_KEY"*; do
    [ -d "$d" ] || continue
    n=$P/$NEW_KEY${d#"$P/$OLD_KEY"}
    # The names start with "-": without "--" basename and ln read them as options and set -e aborts.
    [ -e "$n" ] || { ln -s -- "$(basename -- "$d")" "$n"; chown -h "$NEW:$NEW" "$n"; }
  done
fi

# 6. Configs that only take absolute paths (the rest use $HOME, ~ or %h): rewrite as the new user,
#    so ownership is kept. Missing files are skipped.
cd "$NEW_HOME"
ABS_FILES=(
  .config/illogical-impulse/config.json
  .config/hypr/xdph.conf
  .config/hypr/hyprlock/colors.conf
  .config/gtk-3.0/bookmarks
  .config/remmina/remmina.pref
  .config/we-manager/config.json
  .config/Code/User/settings.json
  .config/Code/User/profiles/*/settings.json
  repos/ubuntu-hyprland/templates/libvirt-win11.xml
  repos/ubuntu-hyprland/templates/libvirt-win11-qxl.xml
)
for f in "${ABS_FILES[@]}"; do
  [ -f "$f" ] && grep -q "$OLD_HOME/" "$f" || continue
  runuser -u "$NEW" -- sed -i "s#$OLD_HOME/#$NEW_HOME/#g" "$f" && echo "rewrote ~/$f"
done
cd /

# 7. libvirt VMs whose definition points into the old home (e.g. a shared Downloads folder).
if command -v virsh >/dev/null; then
  for d in $(virsh -c qemu:///system list --all --name); do
    x=$(virsh -c qemu:///system dumpxml --inactive "$d")
    if grep -q "$OLD_HOME/" <<<"$x"; then
      sed "s#$OLD_HOME/#$NEW_HOME/#g" <<<"$x" | virsh -c qemu:///system define /dev/stdin >/dev/null && echo "updated VM $d"
    fi
  done
fi

# Leftover references, for information.
left=$(grep -l "\b$OLD\b" /etc/passwd /etc/group /etc/shadow /etc/gshadow /etc/subuid /etc/subgid /etc/sudoers /etc/sudoers.d/* 2>/dev/null || true)
[ -z "$left" ] || echo "note: $OLD still mentioned in: $left"

echo
echo "Done: $(id "$NEW")"
[ $SDDM_WAS_ACTIVE = 1 ] && echo "SDDM starts again now and logs $NEW in (back on Ctrl+Alt+F1 if it doesn't switch)."
echo "Once all is well, remove the temporary admin: sudo deluser --remove-home <name>"
