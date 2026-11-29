-- Wachstum der Hive-Basen (Wunsch des Users): rote Baudrohnen bauen die Basis Stück für Stück größer.
-- Hive-Roboport (ohne Strom), Hive-Baudrohne (braucht keine Energie), Hive-Lager (füllt das Skript).

local RED = {r = 1, g = 0.35, b = 0.3, a = 1}

local function tint(sprite)
  local copy = table.deepcopy(sprite)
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

local function icons(path) return {{icon = path, tint = RED}} end

-- Roboport
local port = table.deepcopy(data.raw.roboport["roboport"])
port.name = "nh-hive-roboport"
port.icon = nil
port.icons = icons("__base__/graphics/icons/roboport.png")
port.minable = {mining_time = 0.5, result = "nh-hive-roboport"}
port.energy_source = {type = "void"}
port.energy_usage = "1W"
port.charging_energy = "10MW"
port.recharge_minimum = "1J"
port.logistics_radius = 32
port.construction_radius = 64
port.base = tint(port.base)
port.base_patch = tint(port.base_patch)
port.base_animation = tint(port.base_animation)
port.door_animation_up = tint(port.door_animation_up)
port.door_animation_down = tint(port.door_animation_down)
port.fast_replaceable_group = nil
port.next_upgrade = nil
port.max_health = 1500
port.heating_energy = nil

-- Baudrohne
local bot = table.deepcopy(data.raw["construction-robot"]["construction-robot"])
bot.name = "nh-hive-construction-robot"
bot.icon = nil
bot.icons = icons("__base__/graphics/icons/construction-robot.png")
bot.minable = {mining_time = 0.1, result = "nh-hive-construction-robot"}
bot.max_energy = "1J"
bot.energy_per_tick = "0J"
bot.energy_per_move = "0J"
bot.speed_multiplier_when_out_of_energy = 1
bot.speed = 0.08
bot.max_health = 150
for _, k in pairs{"idle", "in_motion", "working", "idle_with_cargo", "in_motion_with_cargo"} do
  if bot[k] then bot[k] = tint(bot[k]) end
end

-- Lager
local store = table.deepcopy(data.raw["logistic-container"]["storage-chest"])
store.name = "nh-hive-storage"
store.icon = nil
store.icons = icons("__base__/graphics/icons/storage-chest.png")
store.minable = {mining_time = 0.3, result = "nh-hive-storage"}
store.inventory_size = 96
store.fast_replaceable_group = nil
store.next_upgrade = nil
store.max_health = 800
store.animation = tint(store.animation)

local function item(name, icon_path, entity)
  return {
    type = "item", name = name, icons = icons(icon_path), subgroup = "enemies",
    order = "z[nomad-hive]-g[" .. name .. "]", place_result = entity, stack_size = 50, hidden = true
  }
end

data:extend{
  port, bot, store,
  item("nh-hive-roboport", "__base__/graphics/icons/roboport.png", "nh-hive-roboport"),
  item("nh-hive-construction-robot", "__base__/graphics/icons/construction-robot.png", "nh-hive-construction-robot"),
  item("nh-hive-storage", "__base__/graphics/icons/storage-chest.png", "nh-hive-storage")
}
