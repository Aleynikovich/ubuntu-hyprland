-- Personal binds (phase 50 installs this when the file is empty; phases 55/96/98 append their own blocks)
hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

hl.bind("SUPER + SHIFT + E",
	hl.dsp.exec_cmd("dolphin --new-window",
		{ floating = true, size = { "1200", "800" }, move = { "(cursor_x-window_w*.5)", "(cursor_y-window_h*.5)" } }),
	{ description = "App: Floating Dolphin" })
hl.bind("SUPER + SHIFT + Return",
	hl.dsp.exec_cmd(
		HOME .. "/.local/kitty.app/bin/kitty --class floating-kitty --override initial_window_width=160c --override initial_window_height=40c",
		{ floating = true, move = { "(cursor_x-window_w*.5)", "(cursor_y-window_h*.5)" } }),
	{ description = "App: Floating Kitty" })

-- Send window to workspace n: SUPER+SHIFT+n instead of the dots' SUPER+ALT+n (moved from hyprland/keybinds.lua, which dots updates overwrite)
for i = 1, 10 do
    hl.unbind("SUPER + ALT + " .. (i % 10))
    hl.bind("SUPER + SHIFT + " .. (i % 10), function()
        hl.dispatch(hl.dsp.window.move({ workspace = workspace_in_group(i), follow = false }))
    end, { description = "Window: Send to workspace " .. i })
end

-- Per-workspace scratchpads: workspace 2 owns special:workspace-2, workspace 12 owns special:workspace-12, etc.
-- Use the regular workspace beneath an open scratchpad, and target the monitor under the pointer.
hl.config({ binds = { hide_special_on_workspace_change = true } })
function workspace_scratchpad_target()
    local monitor = hl.get_monitor_at_cursor() or hl.get_active_monitor()
    local workspace = monitor and hl.get_active_workspace(monitor)
    if not workspace or workspace.id <= 0 then return nil end
    return monitor, "workspace-" .. workspace.id
end

function toggle_workspace_scratchpad()
    local monitor, name = workspace_scratchpad_target()
    if not monitor then return end
    hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    hl.dispatch(hl.dsp.workspace.toggle_special(name))
end

for _, key in ipairs({ "SUPER + S", "CTRL + SUPER + S", "SUPER + mouse:275" }) do
    hl.unbind(key)
    hl.bind(key, toggle_workspace_scratchpad, { description = "Workspace: Toggle this workspace's scratchpad" })
end
hl.unbind("SUPER + ALT + S")
hl.bind("SUPER + ALT + S", function()
    local _, name = workspace_scratchpad_target()
    if name then
        hl.dispatch(hl.dsp.window.move({ workspace = "special:" .. name, follow = false }))
    end
end, { description = "Window: Send to this workspace's scratchpad" })
