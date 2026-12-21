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

-- Home desk (2026-12-21): laptop panel on the left at 0x0, BenQ ZOWIE XL to its right (tops level), Samsung Odyssey G93SC (49" OLED, 5120x1440;
-- 60 Hz over HDMI (FRL drops at 120), 120 Hz alone on the USB-C dock, at most 3840x1080 when it shares the dock with the ZOWIE) above both, centred on the ZOWIE.
-- These rules are the first placement; custom/scripts/desk-layout.sh (run after every hotplug and reload) re-places from the real sizes,
-- which depend on the link, and centres the Odyssey on the panel when the ZOWIE is absent. auto-center-up, not fixed coordinates, for the
-- Odyssey: a fixed -1280x-1440 once left a 360 px gap above a degraded 3840x1080 Odyssey that the pointer could not cross.
-- Explicit mode, not highres: that would pick 3840x2160.
-- The laptop panel is pinned to 0x0 too, otherwise "auto" places it to the right of whatever was connected first.
-- Matched by description, not port (HDMI-A-1 can change). Scale 1: at 5120x1440 that is the native size. VRR stays off (flicker on OLED).
-- Mode: the best 5120x1440 the link offers up to 120 Hz (enough, Aley 2026-12-21; desk-layout.sh ODYSSEY_MAX_HZ), else the preferred mode.
-- On HDMI only up to 60 Hz (ODYSSEY_HDMI_MAX_HZ): above 60 the link needs HDMI 2.1 FRL, and a failed FRL training dropped the signal for
-- ~3 s (2026-12-21). 5120x1440@60 fits plain HDMI 2.0 (TMDS). Back to 120 once a cable proves stable. Never an unoffered one: through the USB-C dock a 240 request is applied
-- as an unadvertised mode and the screen stays black (2026-12-01), and when the Odyssey shares the dock with the ZOWIE a reload that asked
-- for 5120x1440 got the commit refused and a dark Odyssey until desk-layout.sh stepped in (2026-12-21). Not connected yet (login): 120.
local function odyssey_mode()
    for _, m in ipairs(hl.get_monitors()) do
        if m.description:find("Samsung Electric Company Odyssey G93SC", 1, true) == 1 then
            local best, cap = nil, (m.name:find("HDMI", 1, true) == 1) and 60 or 120
            for _, md in ipairs(m.available_modes) do
                if md.width == 5120 and md.height == 1440 and md.refresh_rate <= cap + 0.5 and (not best or md.refresh_rate > best) then best = md.refresh_rate end
            end
            return best and string.format("5120x1440@%.2f", best) or "preferred"
        end
    end
    return "5120x1440@120"
end
-- Scale: a 5120x1440 workspace on any link (desk-layout.sh does the same). 1 at 5120x1440; 0.75 when the link only allows its preferred
-- 3840x1080 (sharing the dock), where scale 1 made everything even larger than on the ZOWIE (2026-12-21).
local function odyssey_scale()
    if odyssey_mode() ~= "preferred" then return 1 end
    for _, m in ipairs(hl.get_monitors()) do
        if m.description:find("Samsung Electric Company Odyssey G93SC", 1, true) == 1 then
            for _, md in ipairs(m.available_modes) do
                if md.preferred and md.width < 5120 and md.width / 5120 >= 0.75 then return md.width / 5120 end
            end
        end
    end
    return 1
end
hl.monitor({
    output = "desc:Samsung Electric Company Odyssey G93SC",
    mode = odyssey_mode(),
    position = "auto-center-up",
    scale = odyssey_scale(),
})
hl.monitor({
    output = "desc:California Institute of Technology 0x1626 0x00006002",   -- by description: the connector is eDP-1 in dGPU-only mode but eDP-2 in Hybrid, and a name that doesn't match falls through to the auto-scale rule
    mode = "3200x2000@165",
    position = "0x0",
    vrr = 0,   -- VRR on the LCD panel flickers (host and Looking Glass), keep it off
    scale = 1.6,   -- 2000x1250 logical. Was 1.33, with most sites zoomed 120-150% in Firefox to compensate; the zoom then also blew pages up on the externals (2026-12-21)
})

-- BenQ ZOWIE XL (24.5", 1920x1080 up to 240 Hz; its EDID prefers 60). By serial: another ZOWIE XL model has other modes. 2000 = the panel's
-- logical width (3200 px at scale 1.6). 240 Hz also fits next to a 3840x1080@120 Odyssey on the shared dock link (tested 2026-12-21).
-- Scale 0.8 (2400x1350 logical): at 1 everything looked twice the laptop's size. Apps with fractional scaling (Firefox, kitty, the shell)
-- stay sharp; X11 apps are not scaled (force_zero_scaling) and use the laptop's Xft.dpi, so they look large here. desk-layout.sh uses the same scale.
hl.monitor({
    output = "desc:BNQ ZOWIE XL LCD EBXCN01008SL0",
    mode = "1920x1080@240",
    position = "2000x0",
    scale = 0.8,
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
-- through Xft.dpi instead: 96 * 1.6 = 154. GTK and Qt X11 apps read it for fonts/UI; set again whenever XWayland (re)starts.
hl.on("hyprland.start", function ()
    hl.exec_cmd("sh -c 'echo \"Xft.dpi: 154\" | xrdb -merge'")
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
