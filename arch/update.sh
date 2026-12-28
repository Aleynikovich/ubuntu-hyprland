#!/usr/bin/env bash
# System update, the shell's "update" button: Arch packages plus the AUR ones (NVIDIA 580, yay). Reboot after a kernel update.
# The dots and go2rtc are pinned (arch/desktop.sh, arch/install.sh) and don't change here.
set -euo pipefail
if command -v yay >/dev/null; then yay -Syu "$@"; else sudo pacman -Syu "$@"; fi
[ -d "/usr/lib/modules/$(uname -r)" ] || echo "The kernel was updated: reboot (USB cameras plugged in before that may not be found)."
