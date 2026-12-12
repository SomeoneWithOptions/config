-- Keep every window fully opaque; overrides Omarchy's default-opacity rule.
o.window(".*", { opacity = "1.0 override 1.0 override" })

-- Give btop enough room at fractional display scaling.
o.window([=[^org\.omarchy\.btop$]=], { size = { 1200, 800 }, center = true })

-- Keep 1Password tiled while retaining Omarchy's no-screen-share rule.
-- Match both the legacy class and the app id introduced in 1Password 8.12.
o.window([=[^(1[Pp]assword|com\.onepassword\.OnePassword)$]=], { tag = "-floating-window", tile = true })

-- Movable Zen picture-in-picture.
o.window({ class = "^zen$", title = "^Picture-in-Picture$" }, {
  pin = false,
  border_size = 1,
  move = { "cursor_x-(window_w*0.5)", "cursor_y-(window_h*0.5)" },
})

-- Flicko picker must unmap instantly; layersOut fade leaves ropes/dots ghosted
-- in the grim capture that follows.
hl.layer_rule({
  name = "flicko-picker-no-anim",
  match = { namespace = "^flicko-region-picker$" },
  no_anim = true,
})

-- Keep Zoom outside the tiling/group layout.
o.window([=[^([Zz]oom|zoom\.real)$]=], {
  float = true,
  group = "deny",
})

-- Pond bar pills: blur the wallpaper behind them. Only pixels above the alpha
-- cut blur, so a clear bar stays clear and just the pills turn frosted.
hl.layer_rule({
  name = "pond-bar-pill-blur",
  match = { namespace = "^omarchy-bar$" },
  blur = true,
  ignore_alpha = 0.5,
})

-- Pond Glass launcher card: frost the wallpaper behind its thin slate fill.
-- Cards draw no shadow; the cut sits under the ~0.5 glass alpha so the whole
-- card blurs and only antialiased corner pixels are skipped.
hl.layer_rule({
  name = "pond-menu-blur",
  match = { namespace = "^omarchy-menu$" },
  blur = true,
  ignore_alpha = 0.3,
})

-- Pond panels (Wi-Fi, Bluetooth, audio, tray, ...): same frosted card.
hl.layer_rule({
  name = "pond-panel-blur",
  match = { namespace = "^omarchy-keyboard-panel$" },
  blur = true,
  ignore_alpha = 0.3,
})

-- Volume/brightness OSD shares the translucent [popups] slate.
hl.layer_rule({
  name = "pond-osd-blur",
  match = { namespace = "^omarchy-osd$" },
  blur = true,
  ignore_alpha = 0.3,
})

-- Pond notification cards: glass like the launcher. The empty room around
-- the deck stays under the alpha cut.
hl.layer_rule({
  name = "pond-notifications-blur",
  match = { namespace = "^omarchy-notifications$" },
  blur = true,
  ignore_alpha = 0.3,
})
