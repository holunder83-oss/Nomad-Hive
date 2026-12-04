-- Fahrzeug-Depot der Hive (User: „Basen sollen Spawner für die Fahrzeuge bekommen“): 6x6, braucht Strom
-- (500 kW – fällt das Kraftwerk aus, ruht es). Spawnt in Abständen Hive-Fahrzeuge (scripts/hive-vehicles.lua).
-- Mit Item, damit die Baudrohnen es nachbauen können.

local RED = {r = 1, g = 0.35, b = 0.3, a = 1}
local port = data.raw.roboport["roboport"]

local function scaled(sprite, scale)
  local copy = table.deepcopy(sprite)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename or layer.filenames then
      layer.scale = (layer.scale or 1) * scale
      if layer.shift then layer.shift = {layer.shift[1] * scale, layer.shift[2] * scale} end
      if not (layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light) then layer.tint = RED end
    end
  end
  apply(copy)
  return copy
end

data:extend{
  {
    type = "electric-energy-interface",
    name = "nh-vehicle-depot",
    icons = {{icon = "__base__/graphics/icons/tank.png", tint = RED}},
    flags = {"placeable-player", "placeable-enemy", "player-creation"},
    minable = {mining_time = 1, result = "nh-vehicle-depot"},
    max_health = 3000,
    resistances = {{type = "physical", decrease = 1, percent = 30}, {type = "explosion", percent = 30}},  -- vorher decrease 10: Soldaten (4 Schaden) machten fast nichts
    collision_box = {{-2.9, -2.9}, {2.9, 2.9}},
    selection_box = {{-3, -3}, {3, 3}},
    corpse = "roboport-remnants",
    dying_explosion = "roboport-explosion",
    damaged_trigger_effect = port.damaged_trigger_effect,
    energy_source = {type = "electric", usage_priority = "secondary-input", buffer_capacity = "10MJ",
      input_flow_limit = "1MW", output_flow_limit = "0W"},
    energy_usage = "500kW",
    gui_mode = "none",
    picture = scaled(port.base, 1.5),
    is_military_target = true,
    subgroup = "enemies",
    order = "z[nomad-hive]-v[vehicle-depot]"
  },
  {
    type = "item",
    name = "nh-vehicle-depot",
    icons = {{icon = "__base__/graphics/icons/tank.png", tint = RED}},
    subgroup = "enemies",
    order = "z[nomad-hive]-v[vehicle-depot]",
    place_result = "nh-vehicle-depot",
    stack_size = 10,
    hidden = true
  }
}
