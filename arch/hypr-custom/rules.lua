-- XPS 15 9560: the parts of templates/hypr-custom/rules.lua (Ubuntu laptop) that matter here, with a cheaper blur.

-- Windows show the wallpaper blurred, not the windows under them (xray): Hyprland keeps that picture and reuses it, so text in the
-- translucent terminals stays readable at 60 fps. Off in the shell's game mode and power-saver, as on the laptop.
if not is_file_exists(HOME .. "/.local/state/hypr-gamemode") and not is_file_exists(HOME .. "/.local/state/hypr-powersave") then
    hl.window_rule({match = { class = ".*" }, no_blur = false, xray = true, opacity = 0.96})
end
-- No blur behind the bar and panels: it can't be reused and costs about 10 fps
hl.layer_rule({ match = { namespace = ".*" }, blur = false })

hl.window_rule({match = { class = "^floating-kitty$" }, float = true})
-- Keyring/password prompts once opened off-screen: keep them centred and on every workspace
hl.window_rule({match = { class = "^gcr-prompter$" }, float = true, center = true, pin = true})
-- Sidebars fade instead of sliding
hl.layer_rule({ match = { namespace = "sideleft.*" }, animation = "fade"})
hl.layer_rule({ match = { namespace = "sideright.*" }, animation = "fade"})
hl.layer_rule({ match = { namespace = "quickshell:sidebar(Left|Right)" }, animation = "fade"})
