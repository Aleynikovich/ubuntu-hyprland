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
