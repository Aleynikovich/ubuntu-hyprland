-- XPS 15: only what a single-screen machine needs (the Ubuntu laptop's version also handles its docks, monitors and VM)
hl.on("hyprland.start", function ()
    hl.exec_cmd("hypr-sync-workspaces")   -- workspaces 1-10 on the laptop, 11-20 on an external monitor
    hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")   -- password dialogs for admin actions
end)
