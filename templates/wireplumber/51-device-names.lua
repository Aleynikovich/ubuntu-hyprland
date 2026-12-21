-- Readable names for this laptop's audio devices (WirePlumber 0.4; installed to ~/.config/wireplumber/main.lua.d/ by phase 50).
-- The shell's audio menu shows node.nick ("ALC257 Analog", "HDMI 0"), pavucontrol node.description ("Built-in Audio Analogue Stereo").
-- The GPU's HDMI/DP output is named after the monitor by templates/scripts/monitor-audio.sh (52-monitor-audio-name.lua).
-- 0000:00:1f.3 is the laptop's own codec (ALC257); only its analog nodes, so HDMI on the same card in Hybrid mode keeps its own name.
local names = {
  { "alsa_output.pci-0000_00_1f.3.analog-*", "Laptop speakers / headphones" },
  { "alsa_input.pci-0000_00_1f.3.analog-*", "Laptop microphone" },
  { "alsa_input.usb-BLUE_MICROPHONE_Blue_Snowball_*", "Blue Snowball" },
}
for _, n in ipairs(names) do
  table.insert(alsa_monitor.rules, {
    matches = { { { "node.name", "matches", n[1] } } },
    apply_properties = { ["node.description"] = n[2], ["node.nick"] = n[2] },
  })
end
