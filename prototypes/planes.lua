-- Abstürzende Hive-Flugzeuge und ihre Wracks (scripts/plane-crash.lua, Bilder tools/gfx/planes.py).
-- Wracks sind Behälter mit Beute: öffnen (Logbuch rechts daneben) oder abbauen (Inhalt geht ins Inventar).
local DIR = "__nomad-hive__/graphics/planes/"
local ICON = {{icon = DIR .. "icon.png", icon_size = 64}}

local FLYERS = {fighter = 256, transport = 320, scout = 512}
for name, size in pairs(FLYERS) do
  data:extend{
    {type = "sprite", name = "nh-plane-" .. name, filename = DIR .. name .. ".png", size = size, scale = 0.5},
    {type = "sprite", name = "nh-plane-" .. name .. "-shadow", filename = DIR .. name .. "-shadow.png", size = size,
      scale = 0.5}
  }
end

-- Name, Bild, Bildgröße, halbe Kollisionsbox, Plätze, Leben, Textschlüssel
local WRECKS = {
  {"fighter-1", "fighter-wreck-1", 345, 282, 1.7, 1.0, 15, 300, "fighter"},
  {"fighter-2", "fighter-wreck-2", 345, 282, 1.7, 1.0, 15, 300, "fighter"},
  {"transport-1", "transport-wreck-1", 432, 354, 2.2, 1.4, 30, 500, "transport"},
  {"transport-2", "transport-wreck-2", 432, 354, 2.2, 1.4, 30, 500, "transport"},
  {"scout", "scout-wreck-1", 691, 566, 3.6, 2.4, 40, 1500, "scout"}
}
local chest = data.raw.container["crash-site-chest-1"]
for i, w in ipairs(WRECKS) do
  local hx, hy = w[5], w[6]
  data:extend{{
    type = "container",
    name = "nh-plane-wreck-" .. w[1],
    localised_name = {"entity-name.nh-plane-wreck-" .. w[9]},
    localised_description = {"entity-description.nh-plane-wreck"},
    icons = ICON,
    flags = {"placeable-neutral", "placeable-off-grid", "not-blueprintable", "not-upgradable", "not-rotatable"},
    subgroup = "enemies",
    order = "z[nomad-hive]-w[plane-" .. i .. "]",
    max_health = w[8],
    resistances = {{type = "fire", percent = 100}, {type = "physical", decrease = 3, percent = 30}},
    minable = {mining_time = 1.5, results = {{type = "item", name = "steel-plate", amount = hx > 3 and 20 or 6}}},
    collision_box = {{-hx, -hy}, {hx, hy}},
    selection_box = {{-hx - 0.3, -hy - 0.3}, {hx + 0.3, hy + 0.3}},
    inventory_size = w[7],
    picture = {filename = DIR .. w[2] .. ".png", width = w[3], height = w[4], scale = 0.5},
    impact_category = "metal",
    dying_explosion = "big-explosion",
    open_sound = chest.open_sound,
    close_sound = chest.close_sound,
    map_color = {r = 1, g = 0.55, b = 0.2}
  }}
end

-- Feuer am Wrack: brennt nur, steckt keine Bäume an und verletzt niemanden
local fire = table.deepcopy(data.raw.fire["crash-site-fire-flame"])
fire.name = "nh-plane-fire"
fire.damage_per_tick = {amount = 0, type = "fire"}
fire.maximum_spread_count = 0
fire.spread_delay = 1000000
fire.spread_delay_deviation = 0
fire.on_damage_tick_effect = nil
fire.on_fuel_added_action = nil
fire.initial_lifetime = 2 * 60 * 60
fire.maximum_lifetime = 2 * 60 * 60

local smoke = table.deepcopy(data.raw["trivial-smoke"]["train-smoke"])
smoke.name = "nh-plane-smoke"
smoke.duration = 260
smoke.fade_in_duration = 4
smoke.fade_away_duration = 220
smoke.spread_duration = 260
smoke.start_scale = 0.5
smoke.end_scale = 2.8
smoke.affected_by_wind = true
smoke.color = {r = 0.1, g = 0.095, b = 0.09, a = 0.55}
smoke.render_layer = "air-object"
data:extend{fire, smoke}
