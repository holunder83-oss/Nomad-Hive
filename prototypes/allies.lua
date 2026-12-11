-- Eigene Truppen des Spielers (User, 2026-11-30): blaue Kaserne bildet mit Strom und Material Soldaten und
-- Kampfdrohnen aus. Das Rezept liefert ein Ausbildungs-Item, das Skript (scripts/allies.lua) macht daraus die Einheit.
local T = require("prototypes.tech-icons")

local BLUE = {r = 0.35, g = 0.6, b = 1, a = 1}

-- Alle Ebenen ausser Schatten blau (ersetzt auch das Rot der Hive-Vorlage).
local function blue(anim)
  local copy = table.deepcopy(anim)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename or layer.filenames or layer.stripes then
      if not (layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light) then layer.tint = BLUE end
    end
  end
  apply(copy)
  return copy
end

-- eigene Drohne: Farbton gedreht (tools/gfx/hue_icon.py), Tint allein machte das rote Bild nur dunkel (QoL 2026-12-06)
local DRONE_ICON = "__nomad-hive__/graphics/icons/ally-drone.png"

local function ally_unit(source, name, order)
  local u = table.deepcopy(data.raw.unit[source])
  u.name = name
  u.order = "z[nomad-hive]-y[ally]-" .. order
  u.subgroup = "nh-allies"
  u.flags = {"placeable-player", "placeable-off-grid", "not-repairable", "breaths-air"}
  u.max_health = u.max_health * 1.25
  u.healing_per_tick = 0.02
  u.attack_parameters.animation = blue(u.attack_parameters.animation)
  u.run_animation = blue(u.run_animation)
  u.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false}
  u.distraction_cooldown = 120
  u.max_pursue_distance = 40
  u.map_color = {r = 0.3, g = 0.6, b = 1}
  return u
end

local soldier = ally_unit("nh-soldier", "nh-ally-soldier", "a")
soldier.icon, soldier.icons = nil, {{icon = "__core__/graphics/icons/entity/character.png", icon_size = 64, tint = BLUE}}
local drone = ally_unit("nh-drone", "nh-ally-drone", "b")
drone.icon, drone.icons = nil, {{icon = DRONE_ICON, icon_size = 64}}
drone.flags = {"placeable-player", "placeable-off-grid", "not-repairable"}

local port = data.raw.roboport["roboport"]
-- Bild: Logistics Hub Mk1 aus CMA Graphics (CC0, User 2026-12-03: Bunker mit Funkmast und Luke), 4x4 wie im Original;
-- beim Ausbilden läuft die Luke, Leuchten blau.
local ARRAY = require("prototypes.cma").machine("logistics-hub", {variant = "mk1", size = 4, glow = BLUE})
local BARRACKS_ICON = {{icon = ARRAY.icon, icon_size = 64}}
local CHAR_ICON = "__core__/graphics/icons/entity/character.png"

local barracks = {
  type = "assembling-machine",
  name = "nh-ally-barracks",
  icons = BARRACKS_ICON,
  flags = {"placeable-player", "player-creation"},
  minable = {mining_time = 1, result = "nh-ally-barracks"},
  max_health = 1500,
  resistances = {{type = "physical", decrease = 5, percent = 20}, {type = "explosion", percent = 20},
    {type = "fire", percent = 50}},
  collision_box = {{-1.7, -1.7}, {1.7, 1.7}},
  selection_box = {{-2, -2}, {2, 2}},
  damaged_trigger_effect = port.damaged_trigger_effect,
  corpse = "roboport-remnants",
  dying_explosion = "roboport-explosion",
  crafting_categories = {"nh-ally-training"},
  crafting_speed = 1,
  energy_source = {type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = 2}},
  energy_usage = "400kW",
  graphics_set = {
    animation = {layers = {ARRAY.base, ARRAY.shadow}},
    working_visualisations = {{fadeout = true, animation = ARRAY.emission}}
  },
  show_recipe_icon = true,
  match_animation_speed_to_activity = false,
  icon_draw_specification = {scale = 1.2},
  open_sound = port.open_sound,
  close_sound = port.close_sound,
  working_sound = port.working_sound,
  is_military_target = true,
  map_color = {r = 0.3, g = 0.55, b = 1}
}

local function token(name, icon, order)
  return {
    type = "item",
    name = name,
    icons = {{icon = icon, tint = icon ~= DRONE_ICON and BLUE or nil}},
    subgroup = "nh-allies",
    order = order,
    stack_size = 10,
    weight = 100 * 1000
  }
end

data:extend{
  {type = "recipe-category", name = "nh-ally-training"},
  {type = "item-subgroup", name = "nh-allies", group = "combat", order = "z-nh-allies"},
  soldier, drone, barracks,
  {
    type = "item",
    name = "nh-ally-barracks",
    icons = BARRACKS_ICON,
    subgroup = "nh-allies",
    order = "a[barracks]",
    place_result = "nh-ally-barracks",
    stack_size = 10
  },
  token("nh-ally-soldier", CHAR_ICON, "b[soldier]"),
  token("nh-ally-drone", DRONE_ICON, "c[drone]"),
  {
    type = "recipe",
    name = "nh-ally-barracks",
    enabled = false,
    energy_required = 10,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 50},
      {type = "item", name = "electronic-circuit", amount = 30},
      {type = "item", name = "iron-gear-wheel", amount = 30},
      {type = "item", name = "stone-brick", amount = 50}
    },
    results = {{type = "item", name = "nh-ally-barracks", amount = 1}}
  },
  {
    -- Ausbildung: Ausruestung rein, Soldat raus (das Item wird sofort zur Einheit neben der Kaserne).
    type = "recipe",
    name = "nh-ally-soldier",
    categories = {"nh-ally-training"},
    enabled = false,
    energy_required = 20,
    ingredients = {
      {type = "item", name = "firearm-magazine", amount = 10},
      {type = "item", name = "steel-plate", amount = 5},
      {type = "item", name = "electronic-circuit", amount = 2}
    },
    results = {{type = "item", name = "nh-ally-soldier", amount = 1}},
    allow_productivity = false,
    allow_quality = false,
    hide_from_player_crafting = true
  },
  {
    type = "recipe",
    name = "nh-ally-drone",
    categories = {"nh-ally-training"},
    enabled = false,
    energy_required = 30,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 5},
      {type = "item", name = "advanced-circuit", amount = 3},
      {type = "item", name = "battery", amount = 4}
    },
    results = {{type = "item", name = "nh-ally-drone", amount = 1}},
    allow_productivity = false,
    allow_quality = false,
    hide_from_player_crafting = true
  },
  {
    type = "technology",
    name = "nh-ally-barracks",
    icons = T.item(CHAR_ICON, BLUE),
    effects = {
      {type = "unlock-recipe", recipe = "nh-ally-barracks"},
      {type = "unlock-recipe", recipe = "nh-ally-soldier"}
    },
    prerequisites = {"military-2", "steel-processing"},
    unit = {count = 100, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}, time = 30}
  },
  {
    type = "technology",
    name = "nh-ally-drone",
    icons = T.item(DRONE_ICON),
    effects = {{type = "unlock-recipe", recipe = "nh-ally-drone"}},
    prerequisites = {"nh-ally-barracks", "laser", "battery"},
    unit = {count = 200, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1},
      {"military-science-pack", 1}, {"chemical-science-pack", 1}}, time = 30}
  }
}

-- Angriffs-Werkzeug der Truppen-Leiste (User, 2026-12-04: „Angreifen wie im Weltraum – Gebäude markieren“):
-- Klick = das Ziel unter der Maus, Rahmen = jedes Ziel darin, ins Leere = Gebiet angreifen; Umschalt = anhängen.
data:extend{{
  type = "selection-tool",
  name = "nh-troop-attack",
  icons = {{icon = "__base__/graphics/icons/submachine-gun.png", icon_size = 64, tint = {r = 0.55, g = 0.75, b = 1}}},
  subgroup = "spawnables",
  order = "z[nomad-hive]-b[troop-attack]",
  stack_size = 1,
  flags = {"only-in-cursor", "not-stackable", "spawnable"},
  hidden = true,
  select = {border_color = {r = 1, g = 0.25, b = 0.1}, cursor_box_type = "entity", mode = {"enemy"}},
  alt_select = {border_color = {r = 1, g = 0.6, b = 0.1}, cursor_box_type = "entity", mode = {"enemy"}}
}}

-- Maus-Eingaben der Truppen-Leiste (scripts/ally-bar.lua): wirken nur, wenn dort Angriff/Patrouille gewählt ist,
-- und blockieren sonst nichts.
data:extend{
  {type = "custom-input", name = "nh-troops-click", key_sequence = "mouse-button-1", consuming = "none"},
  {type = "custom-input", name = "nh-troops-queue", key_sequence = "SHIFT + mouse-button-1", consuming = "none"},
  {type = "custom-input", name = "nh-troops-cancel", key_sequence = "mouse-button-2", consuming = "none"}
}
