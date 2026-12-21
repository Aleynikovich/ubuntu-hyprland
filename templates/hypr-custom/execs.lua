-- Follow WE Manager's selected preview with end-4's shell and terminal palette.
hl.on("hyprland.start", function ()
    hl.exec_cmd("test -f $HOME/.config/we-manager/config.json && $HOME/.local/bin/ii-wallpaper-colors --watch")
    hl.exec_cmd("test -f $HOME/.config/we-manager/config.json && sleep 3 && $HOME/.local/bin/ii-wallpaper-start")
end)

-- Independent workspace groups and hotplug placement (session-bin/hypr-sync-workspaces)
hl.on("hyprland.start", function ()
    hl.exec_cmd("hypr-sync-workspaces")
end)

-- After a session switch (bin/hii-session): reopen the windows that were open and start the Windows VM when the button asked for it.
-- Does nothing on a normal login. Absolute path: Hyprland's PATH has no ~/.local/bin.
hl.on("hyprland.start", function ()
    hl.exec_cmd("$HOME/.local/bin/hii-session after-login")
end)

-- Remoter (if installed): hand the Wayland session to the user service after login, so remote mouse and keyboard work
hl.on("hyprland.start", function ()
    hl.exec_cmd("systemctl --user cat remoter.service >/dev/null 2>&1 && dbus-update-activation-environment --systemd WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP DISPLAY && systemctl --user restart remoter.service")
end)

-- 1Password (if installed) in the tray, so its SSH agent (~/.1password/agent.sock) is up after login.
-- Hyprland does not run ~/.config/autostart, so the app's own "start at login" entry never fires here.
hl.on("hyprland.start", function ()
    hl.exec_cmd("test -x /opt/1Password/1password && /opt/1Password/1password --silent")
end)

-- Bluetooth pairing agent: asks Pair/Reject in a notification (bin/bt-pair-agent, installed by phase 87). Without one, BlueZ refuses Xbox controllers' pairing.
hl.on("hyprland.start", function ()
    hl.exec_cmd("test -x $HOME/.local/bin/bt-pair-agent && systemd-cat -t bt-pair-agent $HOME/.local/bin/bt-pair-agent")
end)

-- Home desk monitors: retrain a degraded Odyssey dock link (custom/scripts/dock-link-check.sh), then pick modes and place the monitors
-- (custom/scripts/desk-layout.sh, which dock-link-check.sh runs last)
hl.on("hyprland.start", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/dock-link-check.sh")
end)
hl.on("monitor.added", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/dock-link-check.sh")
end)
-- A reload re-applies the config's rules (the Odyssey auto-center-up); desk-layout.sh places the monitors again
hl.on("config.reloaded", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/dock-link-check.sh")
end)
-- Unplug (or the Odyssey in DPMS standby): re-centre what is left
hl.on("monitor.removed", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/desk-layout.sh")
end)
-- Monitor audio: play on the Odyssey, not the speakerless ZOWIE, and name the output after the monitor (custom/scripts/monitor-audio.sh;
-- it follows PipeWire card events, since monitor audio also comes and goes with DPMS)
hl.on("hyprland.start", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/monitor-audio.sh --watch")
end)

-- Wallpaper Engine does not follow new outputs (e.g. Odyssey DP-1 on the dock -> HDMI-A-1): restart WE Manager when one appears (custom/scripts/wallpaper-follow-outputs.sh)
hl.on("monitor.added", function ()
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/wallpaper-follow-outputs.sh")
end)
