#!/usr/bin/env bash
# The desktop's look, as the normal user, without sudo: what phases 40-60 and 89 do on Ubuntu, with Arch's packages instead of a
# source build. install.sh runs it; safe to re-run (config folders that exist and non-empty custom files are kept).
# Rollback: delete the folders listed in ~/src/hypr/dots-installed.txt and ~/.local/opt/hyprland.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
export REPO PROTECTED_UNITS='' PROTECTED_PACKAGES='' PROTECTED_PATHS=''   # Ubuntu laptop only (config.env)
# shellcheck source=../lib/common.sh
source "$REPO/lib/common.sh"

# Newer dots than config.env's Ubuntu pin: Arch has Hyprland 0.57 (the old ones set a value it rejects), and these dots pin
# Quickshell 0.3.2, the version in Arch's repos. The overlays below were checked against this commit (2026-12-28).
DOTS_COMMIT=cbd6bd02
DOTS=$SRC/dots-hyprland; LOG=$SRC/dots-installed.txt; C=$HOME/.config; P=$PREFIX
mkdir -p "$SRC/dl" "$C" "$P/bin" "$P/session-bin"

step "Dots @ $DOTS_COMMIT"
[ -d "$DOTS/.git" ] || git clone -q "$DOTS_REPO" "$DOTS"
git -C "$DOTS" fetch -q origin
git -C "$DOTS" checkout -q "$DOTS_COMMIT"
git -C "$DOTS" submodule update -q --init --recursive
touch "$LOG"
for d in hypr quickshell fuzzel matugen fish xdg-desktop-portal kdeglobals; do
  if [ -e "$C/$d" ]; then echo "kept: ~/.config/$d"; continue; fi
  cp -a "$DOTS/dots/.config/$d" "$C/$d"; echo "$C/$d" >> "$LOG"; echo "copied: ~/.config/$d"
done
sed -i 's/^widgetStyle=Darkly$/widgetStyle=Breeze/' "$C/kdeglobals"   # Darkly is AUR-only
mkdir -p ~/.local/share/icons "$C/hypr/custom/scripts"
cp -n "$DOTS/dots/.local/share/icons/illogical-impulse.svg" ~/.local/share/icons/ || true
for t in "$REPO"/arch/hypr-custom/*.lua "$REPO"/templates/hypr-custom/keybinds.lua; do
  f=$C/hypr/custom/${t##*/}
  # Untouched dots files count as empty: their keybinds.lua has one line, and keeping it lost all of this repo's binds
  if [ -f "$f" ] && grep -q '[^[:space:]]' "$f" && ! cmp -s "$f" "$DOTS/dots/.config/hypr/custom/${t##*/}"; then echo "kept: $f"
  else install -m644 "$t" "$f"; echo "installed: $f"; fi
done

step "Fonts and cursor"
F=$HOME/.local/share/fonts/illogical-impulse; mkdir -p "$F"
for d in rubik readexpro spacegrotesk googlesansflex; do   # not in Arch's repos
  curl -fsSL "https://api.github.com/repos/google/fonts/contents/ofl/$d" | jq -r '.[] | select(.name | endswith(".ttf")) | [.name, .download_url] | @tsv' |
  while IFS=$'\t' read -r name url; do [ -s "$F/$name" ] || curl -fsSL -o "$F/$name" "$url"; done
done
fc-cache -f "$F"
if [ ! -d ~/.local/share/icons/Bibata-Modern-Classic ]; then
  curl -fsSL -o "$SRC/dl/bibata.txz" https://github.com/ful1e5/Bibata_Cursor/releases/latest/download/Bibata-Modern-Classic.tar.xz
  tar -xJf "$SRC/dl/bibata.txz" -C ~/.local/share/icons
fi

step "Terminal"
bash "$REPO/phases/48-kitty.sh"   # same kitty build and config as on Ubuntu, in ~/.local/kitty.app
mkdir -p "$C/fish/conf.d"
install -m644 "$REPO/templates/fish-rice.fish" "$C/fish/conf.d/rice.fish"
install -m644 "$REPO/arch/rice-arch.fish" "$C/fish/conf.d/rice-arch.fish"
install -m644 "$REPO/templates/starship.toml" "$C/starship.toml"
install -Dm644 "$REPO/templates/foot.ini" "$C/foot/foot.ini"
install -Dm755 "$REPO/templates/kitty-fetch" ~/.local/bin/kitty-fetch
# Translucent terminals under the wallpaper theme, and the terminator the last colour sequence lacks (see phase 50)
Q=$C/quickshell/ii/scripts/colors
sed -i -E 's/^term_alpha=[0-9]+/term_alpha=72/' "$Q/applycolor.sh"
# shellcheck disable=SC2016  # $alpha is the template's own placeholder
sed -i 's/\[100\]/[$alpha]/g' "$Q/terminal/sequences.txt"
[ "$(tail -c1 "$Q/terminal/sequences.txt" | od -An -tx1 | tr -d ' ')" != 1b ] || printf '\\' >> "$Q/terminal/sequences.txt"

step "Shell: this repo's sidebar, workspaces and music-reactive bar"
"$BASH" "$REPO/templates/quickshell-ii/install.sh"
# Its updates button and pc-update are for apt and would run the Ubuntu laptop's maintenance/update.sh: keep the dots' own versions
for f in services/Updates.qml modules/ii/bar/UtilButtons.qml; do install -m644 "$DOTS/dots/.config/quickshell/ii/$f" "$C/quickshell/ii/$f"; done
ln -sfn "$REPO/arch/update.sh" ~/.local/bin/pc-update
# The repo's shader also carries GLSL 330/440, which Mesa refuses to link with Qt's own vertex shader (made for 150 at most): the bar
# then isn't drawn. Same shader, built with the versions Qt Quick uses; install_bar.sh takes it from its own folder.
bt=$(mktemp -d); at_exit 'rm -rf "$bt"'
cp -r "$REPO/bar/." "$bt/"
/usr/lib/qt6/bin/qsb --qt6 -o "$bt/shaders/bar_morph.frag.qsb" "$bt/shaders/bar_morph.frag"
"$BASH" "$bt/install_bar.sh"
"$BASH" "$REPO/bar/fix_activewindow.sh"
CJ=$C/illogical-impulse/config.json   # the shell fills in every key that is missing here
if [ ! -e "$CJ" ]; then
  mkdir -p "${CJ%/*}"
  jq -n --arg kitty "$HOME/.local/kitty.app/bin/kitty" --arg repo "$REPO" '{
    apps: { terminal: "\($kitty) -1", update: "\($kitty) --hold bash \($repo)/arch/update.sh",
            changePassword: "\($kitty) --hold fish -i -c passwd" },
    bar: { cornerStyle: 1 },   # floating
    appearance: { wallpaperTheming: { enableTerminal: true } },
    dock: { pinnedApps: ["org.kde.dolphin", "kitty"] },
    launcher: { pinnedApps: ["firefox", "org.kde.dolphin", "kitty"] } }' > "$CJ"
fi

step "Session wrapper"
# The Ubuntu wrapper and shims expect Hyprland in $PREFIX/bin; here that folder links to Arch's packages.
for b in Hyprland start-hyprland quickshell; do ln -sfn "/usr/bin/$b" "$P/bin/$b"; done
install -m755 "$REPO/session/hyprland-ii-session" "$REPO/session/shims/"{qs,ydotool,hypr-sync-workspaces} "$P/session-bin/"

step "Clipboard and idle (dim, then screen off; never lock or suspend by itself)"
bash "$REPO/phases/47-clip-persist.sh"
bash "$REPO/phases/89-idle.sh"

step "Dark GTK theme"
G=org.gnome.desktop.interface
dbus-run-session -- sh -c "gsettings set $G color-scheme prefer-dark; gsettings set $G gtk-theme adw-gtk3-dark; gsettings set $G cursor-theme Bibata-Modern-Classic; gsettings set $G font-name 'Google Sans Flex Medium 11'"

step "Python environment for the shell's colour scripts"
V=$HOME/.local/state/quickshell/.venv
[ -x "$V/bin/python" ] || uv venv -q --prompt .venv "$V" -p 3.12
VIRTUAL_ENV=$V uv pip install -q -r "$DOTS/sdata/uv/requirements.txt"
"$V/bin/python" -c 'import PIL, gi, cv2, materialyoucolor, pywayland; print("venv ok")'

step "Config check"
rt=$(mktemp -d); at_exit 'rm -rf "$rt"'
XDG_RUNTIME_DIR=$rt Hyprland --verify-config -c "$C/hypr/hyprland.lua" 2>&1 | tail -5
ok "Desktop ready."
