-- Rice: window borders. Overrides the wallpaper-generated colors (hyprland/colors.lua, rewritten whenever the wallpaper changes).
hl.config({
    general = {
        border_size = 2,
        col = {
            -- focused: mauve -> blue -> teal gradient at 45deg; unfocused: faint, so only the focused window pops
            active_border   = { colors = { "rgba(c6a0f6ff)", "rgba(8aadf4ff)", "rgba(8bd5caff)" }, angle = 45 },
            inactive_border = "rgba(494d6455)",
        },
    },
})

-- Rice: blur at 2 passes (the dots use 3). The iGPU draws everything at 3200x2000@165 in Hybrid mode; 3 passes at size 6 did not fit in one
-- 6 ms frame even at the iGPU's maximum clock, so animating windows got every second frame (Vivaldi measured ~87 Hz windowed, 165 only in
-- fullscreen, where the compositor is bypassed). 2 passes at the default size is the heaviest blur that is fast enough. Shadows are cheap.
-- Floating windows blur the windows directly underneath; upstream xray=true shows the wallpaper instead.
-- Smooth blur: upstream noise=0.05 adds visible grain, especially over dark panels.
hl.config({ decoration = { blur = { passes = 2, xray = false, noise = 0 } } })
hl.config({ misc = { session_lock_xray = false } })

-- Optional: slowly spinning gradient on the focused border (keeps the GPU redrawing, so it costs battery). Uncomment to try.
-- hl.animation({ leaf = "borderangle", enabled = true, speed = 60, bezier = "linear", style = "loop" })

-- Home desk: Samsung Odyssey G93SC (49" OLED, 5120x1440; 240 Hz over HDMI, 120 Hz through the USB-C dock), directly above the laptop panel, centred on it.
-- auto-center-up instead of fixed coordinates: when the dock's link comes up degraded (3840x1080 only, see custom/scripts/dock-link-check.sh),
-- a fixed -1280x-1440 left a 360 px gap above the panel that the pointer could not cross. Explicit mode, not highres: that would pick 3840x2160.
-- The laptop panel is pinned to 0x0 too, otherwise "auto" places it to the right of whatever was connected first.
-- Matched by description, not port (HDMI-A-1 can change). Scale 1: at 5120x1440 that is the native size. VRR stays off (flicker on OLED).
hl.monitor({
    output = "desc:Samsung Electric Company Odyssey G93SC",
    mode = "5120x1440@120",   -- 120, not 240: through the USB-C dock a 240 request is applied as an unadvertised mode and the screen stays black (2026-12-01). On HDMI 2.1 alone 240 works.
    position = "auto-center-up",
    scale = 1,
})
hl.monitor({
    output = "desc:California Institute of Technology 0x1626 0x00006002",   -- by description: the connector is eDP-1 in dGPU-only mode but eDP-2 in Hybrid, and a name that doesn't match falls through to the auto-scale rule
    mode = "3200x2000@165",
    position = "0x0",
    vrr = 0,   -- VRR on the LCD panel flickers (host and Looking Glass), keep it off
    scale = 1.33,
})

-- Any other monitor (office, projector; HDMI or USB-C): its own preferred mode, automatic scale, above the laptop like the desk at home.
-- Replaces the dots' fallback in hyprland/general.lua, which forced the laptop panel's 3200x2000@165 and scale 1.25 onto every monitor.
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto-left",
    scale = "auto",
})

-- Independent workspace groups (session-bin/hypr-sync-workspaces): the laptop panel always owns workspaces 1-10, so they are right from the first
-- frame however the monitors come up (booting with the Odyssey plugged in once gave it workspace 1). The helper places 11-20, 21-30, ...
-- on the other monitors itself (sorted by description), so there are no per-monitor rules to keep in sync here.
for i = 1, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "desc:California Institute of Technology 0x1626 0x00006002", default = (i == 1) })
end

-- XWayland apps stay unscaled by the compositor (force_zero_scaling = true in the dots, keeps them crisp), so scale them
-- through Xft.dpi instead: 96 * 1.33 = 128. GTK and Qt X11 apps read it for fonts/UI; set again whenever XWayland (re)starts.
hl.on("hyprland.start", function ()
    hl.exec_cmd("sh -c 'echo \"Xft.dpi: 128\" | xrdb -merge'")
end)

-- The pointer stays where it is: no jump to the focused window's centre on a workspace switch, a jump key or a new window
hl.config({ cursor = { no_warps = true } })

-- Moved from hyprland/general.lua, which a dots update overwrites: gaps, lighter blur, fading workspace switches, EU keyboard layout
hl.config({
    general = { gaps_in = 5, gaps_out = 9 },
    decoration = { blur = { size = 6 } },
    input = { kb_layout = "eu", kb_variant = "", follow_mouse = 1 },
})
hl.animation({ leaf = "workspaces", enabled = true, speed = 7, bezier = "menu_decel", style = "fade" })

-- Tiling animations (2026-12-04). When a window opens or closes, the neighbours change size. The app draws one new frame at the final size,
-- and Hyprland stretches that frame to the animated box until the animation ends. The dots used emphasizedDecel at 300 ms: about 70% of
-- the movement happens in the first ~5 frames (big jumps), then a long crawl with the content visibly stretched or squashed. That read as
-- low FPS. tileEase (CSS "ease") starts gently and glides into place, so no frame jumps far.
-- New windows grow from 30% size over 400 ms, the same time the neighbours take to make room, so the new window visibly grows into its
-- slot. (At 200 ms from 90% it just appeared: the app's first frame often arrives when the animation is already half over.) The fade is
-- shorter so the window is opaque for the end of its growth; closing is a bit quicker than opening.
hl.curve("tileEase", { type = "bezier", points = {{0.25, 0.1}, {0.25, 1}} })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4,   bezier = "tileEase", style = "slide" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 4,   bezier = "tileEase", style = "popin 30%" })
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 3,   bezier = "tileEase" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.5, bezier = "tileEase", style = "popin 80%" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.5, bezier = "tileEase" })

-- Dwindle: smart split (new window goes to the side of the cursor) and smart resizing. A tweak to the dots' defaults, kept here so a dots update doesn't lose it.
hl.config({ dwindle = { smart_split = true, smart_resizing = true } })
