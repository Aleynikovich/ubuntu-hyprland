-- XPS 15 9560: the look of templates/hypr-custom/general.lua (Ubuntu laptop) without its monitors. Keep the shared parts in step.

-- Window borders: mauve -> blue -> teal on the focused window
hl.config({
    general = {
        gaps_in = 5, gaps_out = 9,
        border_size = 2,
        col = {
            active_border   = { colors = { "rgba(c6a0f6ff)", "rgba(8aadf4ff)", "rgba(8bd5caff)" }, angle = 45 },
            inactive_border = "rgba(494d6455)",
        },
    },
    -- 2 blur passes, as on the Ubuntu laptop. The HD 630 draws 3840x2160 and encodes the webcams: try passes = 1 if animations stutter.
    decoration = { blur = { size = 6, passes = 2, xray = false, noise = 0 } },
    misc = { session_lock_xray = false },
    cursor = { no_warps = true },
    dwindle = { smart_split = true, smart_resizing = true },
    input = {
        kb_layout = "eu", kb_variant = "", follow_mouse = 1,
        touchdevice = { output = "eDP-1" },   -- the touchscreen belongs to the built-in panel, also with an external monitor
    },
})

-- Built-in 4K panel at scale 2: 1920x1080 logical, and whole-number scaling keeps everything sharp
hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = 2 })
-- Any other monitor: its own mode, above the laptop
hl.monitor({ output = "", mode = "preferred", position = "auto-up", scale = "auto" })
for i = 1, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1", default = (i == 1) })
end

-- X11 apps are not scaled by Hyprland (force_zero_scaling in the dots): 96 * 2 = 192
hl.on("hyprland.start", function ()
    hl.exec_cmd("sh -c 'echo \"Xft.dpi: 192\" | xrdb -merge'")
end)

-- Animations: same curves and speeds as the Ubuntu laptop
hl.curve("tileEase", { type = "bezier", points = {{0.25, 0.1}, {0.25, 1}} })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 7,   bezier = "menu_decel", style = "fade" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4,   bezier = "tileEase", style = "slide" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 4,   bezier = "tileEase", style = "popin 30%" })
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 3,   bezier = "tileEase" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.5, bezier = "tileEase", style = "popin 80%" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.5, bezier = "tileEase" })
