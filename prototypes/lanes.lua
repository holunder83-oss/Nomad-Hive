-- Schusslinien-Werkzeuge (scripts/lanes.lua, User 2026-12-05): kommen über die Gefechtsleiste in die Hand (Modus
-- „Fokus“/„Breitseite“). Ziehen = Linie dieser Art, Umschalt+ziehen = die andere Art, rechts ziehen = löschen.
local function tool(name, icons, color, order)
  return {
    type = "selection-tool",
    name = name,
    icons = icons,
    subgroup = "spawnables",
    order = "z[nomad-hive]-a[" .. order .. "]",
    stack_size = 1,
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    hidden = true,
    -- Factorio 2.1: Start (position) und Ende (cursor_position) der Ziehbewegung, Vorschau per pre-selection-Events
    send_pre_selection_events = true,
    select = {border_color = color, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {r = 1, g = 0.75, b = 0.2}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_reverse_select = {border_color = {r = 0.7, g = 0.7, b = 0.7}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    reverse_select = {border_color = {r = 0.7, g = 0.7, b = 0.7}, cursor_box_type = "not-allowed", mode = {"nothing"}}
  }
end
local focus = {
  {icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64},
  {icon = "__base__/graphics/icons/arrows/up-right-arrow.png", icon_size = 64, scale = 0.3, shift = {8, -8},
    tint = {r = 0.4, g = 0.9, b = 1}}
}
local broadside = {
  {icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64},
  {icon = "__base__/graphics/icons/arrows/signal-left-right-arrow.png", icon_size = 64, scale = 0.3, shift = {8, -8},
    tint = {r = 1, g = 0.75, b = 0.2}}
}
-- Sperrfeuer (Rechteck) und Schwenk (wandernder Punkt), User 2026-12-05
local zone = {
  {icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64},
  {icon = "__base__/graphics/icons/signal/signal-explosion.png", icon_size = 64, scale = 0.3, shift = {8, -8},
    tint = {r = 1, g = 0.45, b = 0.8}}
}
local sweep = {
  {icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64},
  {icon = "__base__/graphics/icons/arrows/signal-rightwards-leftwards-arrow.png", icon_size = 64, scale = 0.3,
    shift = {8, -8}, tint = {r = 0.5, g = 1, b = 0.4}}
}
data:extend{
  tool("nh-zone-tool", zone, {r = 1, g = 0.45, b = 0.8}, "lane-tool-c"),
  tool("nh-sweep-tool", sweep, {r = 0.5, g = 1, b = 0.4}, "lane-tool-d"),
}
data:extend{
  tool("nh-lane-tool", focus, {r = 0.3, g = 0.85, b = 1}, "lane-tool"),
  tool("nh-broadside-tool", broadside, {r = 1, g = 0.75, b = 0.2}, "lane-tool-b"),
  -- Schilde überladen (scripts/battle-bar.lua): eigene Schildgeneratoren anklicken/einrahmen
  tool("nh-overcharge-tool", {{icon = "__base__/graphics/icons/energy-shield-mk2-equipment.png", icon_size = 64,
    tint = {r = 0.7, g = 1, b = 1}}}, {r = 0.5, g = 1, b = 1}, "overcharge")
}

-- Enterkapsel (User 2026-12-06: „wie die Feuerlinien auch Enterkapseln“): Kapsel in der Gefechtsleiste wählen, dann
-- auf dem Feindschiff anklicken, wo sie landet (scripts/battle-bar.lua, scripts/pod-window.lua)
data:extend{
  tool("nh-board-tool", {{icon = "__base__/graphics/icons/cargo-pod.png", icon_size = 64},
    {icon = "__base__/graphics/icons/arrows/down-arrow.png", icon_size = 64, scale = 0.3, shift = {8, -8},
      tint = {r = 1, g = 0.45, b = 0.3}}}, {r = 1, g = 0.45, b = 0.3}, "board"),
}
