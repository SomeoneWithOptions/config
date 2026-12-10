-- Black top strip only; sides and bottom use the same gap as between windows.
hl.config({
  general = {
    gaps_out = 10,
    border_size = 0,
    resize_on_border = true,
  },
  decoration = {
    rounding = 18,
    rounding_power = 4.0,
  },
})

-- Omarchy disables workspace transitions by default.
hl.animation({
  leaf = "workspaces",
  enabled = true,
  speed = 5.5,
  bezier = "easeOutQuint",
  style = "slide",
})

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.

-- Frosted Pond bar pills: blur is on only so the bar layer rule in windows.lua
-- can use it. Windows stay opaque (windows.lua), popups are left alone, and
-- software rendering keeps blur off as Omarchy's glass toggles do.
if not o.software_rendering_defaults() then
  hl.config({
    decoration = {
      blur = {
        enabled = true,
        size = 5,
        passes = 2,
        new_optimizations = true,
        xray = false,
        popups = false,
        brightness = 0.85,
        vibrancy = 0.2,
      },
    },
  })
end
