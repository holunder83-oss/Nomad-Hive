-- Hive-Waffen (User, 2026-11-30: „sollte nur gefunden werden können, cool wenn man Hive-Waffen finden kann“):
-- keine Rezepte. Sie liegen in Hive-Tresoren der Missionen (scripts/missions.lua, Ziel „seize“).
-- Dazu der Tresor selbst: rote Kiste, unzerstörbar, wird eingenommen statt zerstört.

local RED = {r = 1, g = 0.3, b = 0.25, a = 1}

-- Alle Bild-Ebenen ausser Schatten/Licht rot (Kopie).
local function red(anim)
  local copy = table.deepcopy(anim)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename or layer.filenames or layer.stripes then
      if not (layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light) then layer.tint = RED end
    else
      for _, v in pairs(layer) do apply(v) end
    end
  end
  apply(copy)
  return copy
end

local function scaled(sprite, k)
  local copy = table.deepcopy(sprite)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename then
      layer.scale = (layer.scale or 1) * k
      if layer.shift then layer.shift = {layer.shift[1] * k, layer.shift[2] * k} end
      if not layer.draw_as_shadow then layer.tint = RED end
    end
  end
  apply(copy)
  return copy
end

local function retint(e)
  for _, key in pairs{"graphics_set", "folded_animation", "preparing_animation", "prepared_animation",
    "attacking_animation", "folding_animation", "ending_attack_animation", "starting_attack_animation",
    "energy_glow_animation", "base_picture"} do
    if e[key] then e[key] = red(e[key]) end
  end
end

local function weapon(base_type, base_name, name, order, tune)
  local e = table.deepcopy(data.raw[base_type][base_name])
  e.name = name
  e.minable = {mining_time = 0.5, result = name}
  e.icons = {{icon = e.icon, icon_size = e.icon_size or 64, tint = RED}}
  e.icon = nil
  e.fast_replaceable_group = nil
  e.next_upgrade = nil
  e.map_color = {r = 0.85, g = 0.2, b = 0.15}
  retint(e)
  tune(e)
  return e, {
    type = "item",
    name = name,
    icons = e.icons,
    subgroup = "turret",
    order = "z[nomad-hive]-h[hive-weapon]-" .. order,
    place_result = name,
    stack_size = 10
  }
end

-- Hive-Gatling: doppelte Feuerrate (= doppelter Schaden), mehr Leben. Balance 2026-11-30: vorher zusätzlich
-- Schaden x1,5 und 1500 Leben (= 3-facher Schaden) – ein Tresor machte spätere Bodenmissionen zu leicht.
local gatling, gatling_item = weapon("ammo-turret", "gun-turret", "nh-hive-gatling", "a", function(e)
  e.max_health = 1000
  e.attack_parameters.cooldown = e.attack_parameters.cooldown / 2
  e.attack_parameters.range = e.attack_parameters.range + 4
end)

-- Hive-Laser: doppelter Schaden, grössere Reichweite (Balance 2026-11-30: vorher 2,5-fach, 1500 Leben).
local laser, laser_item = weapon("electric-turret", "laser-turret", "nh-hive-laser", "b", function(e)
  e.max_health = 1200
  e.attack_parameters.damage_modifier = 2 * (e.attack_parameters.damage_modifier or 1)
  e.attack_parameters.range = e.attack_parameters.range + 6
end)

local chest = data.raw.container["steel-chest"]

data:extend{
  gatling, gatling_item, laser, laser_item,
  {
    type = "container",
    name = "nh-hive-vault",
    icons = {{icon = chest.icon, icon_size = chest.icon_size or 64, tint = RED}},
    flags = {"placeable-player", "placeable-enemy", "player-creation", "not-deconstructable", "not-blueprintable",
      "no-copy-paste"},
    max_health = 5000,
    collision_box = {{-1.2, -1.2}, {1.2, 1.2}},
    selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    inventory_size = 20,
    picture = scaled(chest.picture, 2.6),
    corpse = "big-remnants",
    open_sound = chest.open_sound,
    close_sound = chest.close_sound,
    is_military_target = false,
    map_color = {r = 1, g = 0.75, b = 0.2},
    subgroup = "enemies",
    order = "z[nomad-hive]-v[vault]"
  }
}
