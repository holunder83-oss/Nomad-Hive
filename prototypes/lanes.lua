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

-- Linienarten als Forschungen (User 2026-12-10: „Linien in einzelne Forschungen packen, Breitseite von Anfang an“).
-- Parallel, keine Kette untereinander (User 2026-12-11: „selber wählen, was zuerst“).
-- Wirkung im Skript (lanes.TECH / lanes.unlocked): Knopf in der Gefechtsleiste, Umschalt+ziehen.
local function lane_icon(arrow, tint)
  return {
    {icon = "__base__/graphics/technology/gun-turret.png", icon_size = 256},
    {icon = arrow, icon_size = 64, scale = 1, shift = {40, -40}, tint = tint, floating = true}
  }
end
local RG = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"space-science-pack", 1}}
local RGB = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}, {"space-science-pack", 1}}
local LANE_TECHS = {
  {name = "nh-lanes-focus", arrow = "__base__/graphics/icons/arrows/up-right-arrow.png", tint = {r = 0.4, g = 0.9, b = 1},
    pre = {"military-2", "space-science-pack"}, count = 150, packs = RG, key = "focus"},
  {name = "nh-lanes-alternate", arrow = "__base__/graphics/icons/arrows/signal-shuffle.png", tint = {r = 1, g = 1, b = 0.5},
    pre = {"military-2", "space-science-pack"}, count = 300, packs = RG, key = "alternate"},
  {name = "nh-lanes-zone", arrow = "__base__/graphics/icons/signal/signal-explosion.png", tint = {r = 1, g = 0.45, b = 0.8},
    pre = {"military-2", "chemical-science-pack", "space-science-pack"}, count = 400, packs = RGB, key = "zone"},
  {name = "nh-lanes-sweep", arrow = "__base__/graphics/icons/arrows/signal-rightwards-leftwards-arrow.png",
    tint = {r = 0.5, g = 1, b = 0.4}, pre = {"military-2", "chemical-science-pack", "space-science-pack"}, count = 500, packs = RGB, key = "sweep"},
}
-- je Forschung genau HIVE_PACKS Hive-Pakete (User 2026-12-11): Einheiten = HIVE_PACKS, die übrigen Pakete je Einheit
-- × k, damit ihre Gesamtmenge (t.count) und die Forschungszeit gleich bleiben.
local HIVE_PACKS = 50
for _, t in ipairs(LANE_TECHS) do
  local k = math.max(1, math.floor(t.count / HIVE_PACKS + 0.5))
  local packs = {}
  for _, p in ipairs(t.packs) do packs[#packs + 1] = {p[1], p[2] * k} end
  packs[#packs + 1] = {"nh-hive-science-pack", 1}
  local pre = {}
  for _, n in ipairs(t.pre) do pre[#pre + 1] = n end
  if data.raw.technology["nh-hive-analysis"] then pre[#pre + 1] = "nh-hive-analysis" end
  data:extend{{
    type = "technology", name = t.name, icons = lane_icon(t.arrow, t.tint),
    effects = {{type = "nothing", effect_description = {"nomad-hive.effect-lanes-" .. t.key}}},
    prerequisites = pre,
    unit = {count = HIVE_PACKS, ingredients = packs, time = 30 * k},
  }}
end
