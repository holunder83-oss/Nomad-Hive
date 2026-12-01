-- Fahrzeuge aus der Kaserne (User, 2026-12-01: „Kasernen auch für Fahrzeuge“). Läuft nach prototypes/hive-vehicles.lua
-- (data-final-fixes): Jede Hive-Fahrzeug-Einheit "nh-v-<auto>", deren Auto ein baubares Item hat, bekommt eine blaue
-- Truppen-Kopie "nh-av-<auto>" samt Ausbildungs-Item und Rezept (Kaserne: 1 Fahrzeug + Munition + Stahl). Das Skript
-- (scripts/allies.lua) macht aus dem Item die Einheit, wie bei Soldaten und Drohnen. Spinnen bleiben echte Fahrzeuge.
local T = require("prototypes.tech-icons")

local BLUE = {r = 0.35, g = 0.6, b = 1, a = 1}

local function is_effect_layer(layer)
  return layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light
end

local function recolor(anim)
  if type(anim) ~= "table" then return end
  if anim.layers then
    for _, l in pairs(anim.layers) do recolor(l) end
  elseif (anim.filename or anim.filenames or anim.stripes) and not is_effect_layer(anim) then
    anim.tint = BLUE
  end
end

-- Item, das das Auto baut (das Rezept verbraucht ein echtes Fahrzeug).
local function item_for(car_name)
  local item = data.raw["item-with-entity-data"] and data.raw["item-with-entity-data"][car_name]
  if item and item.place_result == car_name then return item end
  for _, kind in pairs{"item-with-entity-data", "item"} do
    for _, it in pairs(data.raw[kind] or {}) do
      if it.place_result == car_name and not it.hidden then return it end
    end
  end
end

local function ammo_of(category)
  if not category then return end
  for name, ammo in pairs(data.raw.ammo) do
    if ammo.ammo_category == category and not ammo.hidden and data.raw.recipe[name] then return name end
  end
end

local recipes = {}
local protos = {}
for car_name, car in pairs(data.raw.car) do
  local hive = data.raw.unit["nh-v-" .. car_name]
  local item = hive and item_for(car_name)
  if item then
    local name = "nh-av-" .. car_name
    local u = table.deepcopy(hive)
    u.name = name
    u.localised_name = {"entity-name.nh-ally-vehicle", car.localised_name or {"entity-name." .. car_name}}
    u.order = "z[nomad-hive]-y[ally]-v[" .. car_name .. "]"
    u.subgroup = "nh-ally-vehicles"
    u.flags = {"placeable-player", "placeable-off-grid", "not-repairable"}
    u.healing_per_tick = 0.03
    u.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false}
    u.distraction_cooldown = 120
    u.max_pursue_distance = 40
    u.map_color = {r = 0.3, g = 0.6, b = 1}
    recolor(u.run_animation)
    recolor(u.attack_parameters.animation)
    for _, i in pairs(u.icons or {}) do i.tint = BLUE end
    protos[#protos + 1] = u

    local icons = car.icons and table.deepcopy(car.icons) or {{icon = car.icon, icon_size = car.icon_size or 64}}
    for _, i in pairs(icons) do i.tint = BLUE end
    protos[#protos + 1] = {
      type = "item",
      name = name,
      localised_name = u.localised_name,
      icons = icons,
      subgroup = "nh-ally-vehicles",
      order = car_name,
      stack_size = 1,
      weight = 1000 * 1000
    }
    local cat = u.attack_parameters.ammo_category or (u.attack_parameters.ammo_type and u.attack_parameters.ammo_type.category)
    local ammo = ammo_of(cat)
    local ingredients = {{type = "item", name = item.name, amount = 1}, {type = "item", name = "steel-plate", amount = 10}}
    if ammo then ingredients[#ingredients + 1] = {type = "item", name = ammo, amount = 20} end
    protos[#protos + 1] = {
      type = "recipe",
      name = name,
      localised_name = u.localised_name,
      icons = icons,
      categories = {"nh-ally-training"},
      enabled = false,
      energy_required = 40,
      ingredients = ingredients,
      results = {{type = "item", name = name, amount = 1}},
      allow_productivity = false,
      allow_quality = false,
      hide_from_player_crafting = true
    }
    recipes[#recipes + 1] = {type = "unlock-recipe", recipe = name}
  end
end

if #protos > 0 then
  table.sort(recipes, function(a, b) return a.recipe < b.recipe end)
  data:extend{{type = "item-subgroup", name = "nh-ally-vehicles", group = "combat", order = "z-nh-allies-v"}}
  data:extend(protos)
  data:extend{{
    type = "technology",
    name = "nh-ally-vehicles",
    icons = T.item("__base__/graphics/icons/tank.png", BLUE),
    effects = recipes,
    prerequisites = {"nh-ally-barracks", "automobilism"},
    unit = {count = 150, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1},
      {"military-science-pack", 1}}, time = 30}
  }}
end
