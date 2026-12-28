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
    -- Blur only the wallpaper behind windows (xray; see rules.lua): 60 fps. The Ubuntu laptop's full blur took it down to 27 at 4K.
    -- Don't try render.new_render_scheduling here: Hyprland 0.57.2 stops drawing.
    decoration = { blur = { enabled = true, size = 8, passes = 3, xray = true, new_optimizations = true, noise = 0 } },
    misc = { session_lock_xray = false },
    cursor = { no_warps = true },
    dwindle = { smart_split = true, smart_resizing = true },
    input = {
        kb_layout = "eu", kb_variant = "", follow_mouse = 1,
        touchdevice = { output = "eDP-1" },   -- the touchscreen belongs to the built-in panel, also with an external monitor
    },
})

-- Built-in 4K panel, drawn at 2560x1440 and stretched to the panel by the display hardware (free for the GPU, which was too slow at 4K).
-- 1920x1080 logical. Sharper but slower: mode = "preferred", scale = 2, and Xft.dpi 192 below.
hl.monitor({ output = "eDP-1", mode = "2560x1440@60", position = "0x0", scale = 1.333333 })
-- Any other monitor: its own mode, above the laptop
hl.monitor({ output = "", mode = "preferred", position = "auto-up", scale = "auto" })
for i = 1, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1", default = (i == 1) })
end

-- X11 apps are not scaled by Hyprland (force_zero_scaling in the dots): 96 * 1.333 = 128
hl.on("hyprland.start", function ()
    hl.exec_cmd("sh -c 'echo \"Xft.dpi: 128\" | xrdb -merge'")
end)

-- Animations: same curves and speeds as the Ubuntu laptop
hl.curve("tileEase", { type = "bezier", points = {{0.25, 0.1}, {0.25, 1}} })
-- Workspaces slide here instead of fading: 59 fps instead of 49, since a fade draws both workspaces on top of each other
hl.animation({ leaf = "workspaces",  enabled = true, speed = 7,   bezier = "menu_decel", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4,   bezier = "tileEase", style = "slide" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 4,   bezier = "tileEase", style = "popin 30%" })
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 3,   bezier = "tileEase" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.5, bezier = "tileEase", style = "popin 80%" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.5, bezier = "tileEase" })
