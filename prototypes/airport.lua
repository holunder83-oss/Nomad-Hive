-- Flughafen (User, 2026-12-04: „Aircraft einfügen mit einem neuen Gebäude: Airport, max 2–3 Flugzeuge pro Gebäude,
-- am Anfang nur 1, mit Forschung verbesserbar“). Läuft in data-final-fixes nach prototypes/ally-vehicles.lua, das aus
-- jedem Flugzeug (Fahrzeug ohne Kollisionsebene, z. B. Mod „Aircraft“) eine fliegende Truppe nh-aa-<flugzeug> samt
-- Rezept der Kategorie nh-ally-airfield macht. Gibt es keine Flugzeuge, entsteht auch kein Flughafen.
-- Das Skript (scripts/allies.lua) behandelt den Flughafen wie eine Kaserne mit Kapazität 1 (+1 je Stufe
-- nh-ally-airport-slots-1..2, prototypes/barracks-upgrades.lua).
local recipes = NH_AIR_RECIPES or {}
if #recipes == 0 then return end
table.sort(recipes, function(a, b) return a.recipe < b.recipe end)

local T = require("prototypes.tech-icons")
local BLUE = {r = 0.35, g = 0.6, b = 1, a = 1}
-- Bild: Signal Mast Mk2 aus CMA Graphics (CC0, vom User gewählt: Tower mit Radarkuppel = Flugsicherung), 6x6.
local TOWER = require("prototypes.cma").machine("signal-mast", {variant = "mk2", size = 6, glow = BLUE})
local ICONS = {{icon = TOWER.icon, icon_size = 64}}
local barracks = data.raw["assembling-machine"]["nh-ally-barracks"]

local airport = table.deepcopy(barracks)
airport.name = "nh-ally-airport"
airport.icons = ICONS
airport.icon = nil
airport.minable = {mining_time = 1.5, result = "nh-ally-airport"}
airport.max_health = 3000
airport.collision_box = {{-2.7, -2.7}, {2.7, 2.7}}
airport.selection_box = {{-3, -3}, {3, 3}}
airport.crafting_categories = {"nh-ally-airfield"}
airport.energy_usage = "1MW"
airport.module_slots = 0
airport.fast_replaceable_group = nil
airport.next_upgrade = nil
airport.placeable_by = nil
airport.graphics_set = {
  animation = {layers = {TOWER.base, TOWER.shadow}},
  working_visualisations = {{fadeout = true, animation = TOWER.emission}}
}
airport.icon_draw_specification = {scale = 1.6}
airport.map_color = {r = 0.3, g = 0.55, b = 1}

-- Munitionslager (User, 2026-12-04): Kiste in der Ecke unten links des Flughafens, vom Skript mit dem Flughafen gesetzt
-- und entfernt (scripts/air-weapons.lua). Nimmt jede Munition; die Flugzeuge laden daraus nach (MG-Schaden nach der
-- eingelegten Munition, Zweitwaffe mit deren echtem Geschoss). Liegt auf dem Flughafen (keine Kollision), wird beim
-- Anklicken der Ecke vor dem Flughafen gewählt.
local chest = table.deepcopy(data.raw.container["steel-chest"])
chest.name = "nh-airport-ammo"
chest.icons = {{icon = "__base__/graphics/icons/steel-chest.png", tint = BLUE},
  {icon = "__base__/graphics/icons/piercing-rounds-magazine.png", scale = 0.3, shift = {8, 8}}}
chest.icon = nil
chest.flags = {"placeable-player", "player-creation", "placeable-off-grid", "not-blueprintable", "not-deconstructable",
  "not-upgradable"}
chest.minable = nil
chest.placeable_by = nil
chest.inventory_size = 12
chest.collision_mask = {layers = {}}
chest.collision_box = {{-0.35, -0.35}, {0.35, 0.35}}
chest.selection_box = {{-0.5, -0.5}, {0.5, 0.5}}
chest.selection_priority = 60
chest.max_health = 3000
chest.hidden_in_factoriopedia = true
chest.inventory_type = "normal"
chest.circuit_connector = nil
chest.circuit_wire_max_distance = 0
chest.corpse = nil
chest.dying_explosion = nil
for _, l in pairs(chest.picture.layers or {chest.picture}) do
  if not l.draw_as_shadow then l.tint = BLUE end
  l.scale = (l.scale or 0.5) * 0.8
end
data:extend{chest}

-- Forschung, die das erste Flugzeug freischaltet (Aircraft: gunship), sonst Automobil
local function tech_for(item_name)
  for tname, t in pairs(data.raw.technology) do
    for _, e in pairs(t.effects or {}) do
      if e.type == "unlock-recipe" and e.recipe == item_name then return tname end
    end
  end
end
local plane_tech = tech_for("gunship") or "automobilism"

table.insert(recipes, 1, {type = "unlock-recipe", recipe = "nh-ally-airport"})

data:extend{
  {type = "recipe-category", name = "nh-ally-airfield"},
  {type = "item-subgroup", name = "nh-ally-aircraft", group = "combat", order = "z-nh-allies-w"},
  airport,
  {
    type = "item",
    name = "nh-ally-airport",
    icons = ICONS,
    subgroup = "nh-allies",
    order = "a[barracks]-b[airport]",
    place_result = "nh-ally-airport",
    stack_size = 5
  },
  {
    type = "recipe",
    name = "nh-ally-airport",
    enabled = false,
    energy_required = 20,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 100},
      {type = "item", name = "concrete", amount = 200},
      {type = "item", name = "advanced-circuit", amount = 40},
      {type = "item", name = "radar", amount = 2}
    },
    results = {{type = "item", name = "nh-ally-airport", amount = 1}}
  },
  {
    type = "technology",
    name = "nh-ally-airport",
    icons = T.big("__nomad-hive__/graphics/cma/icons/signal-mast-mk2-tech.png"),
    effects = recipes,
    prerequisites = {"nh-ally-barracks", plane_tech},
    unit = {count = 250, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1},
      {"military-science-pack", 1}, {"chemical-science-pack", 1}}, time = 30}
  }
}

-- Tipps & Tricks (nur mit Flughafen)
data:extend{{
  type = "tips-and-tricks-item",
  name = "nh-tip-airport",
  category = "nomad-hive",
  order = "m2",
  trigger = {type = "research", technology = "nh-ally-airport"},
  icons = ICONS,
  indent = 1,
  dependencies = {"nh-tip-intro"}
}}
