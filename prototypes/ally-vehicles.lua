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

-- Original-Rezept eines Items (gleichnamig oder einziges Ergebnis), nur wenn alle Zutaten Items sind (der Flughafen
-- hat keine Rohranschlüsse). Recycling-Rezepte zählen nicht.
local function original_recipe(item_name)
  local function ok(r)
    if not (r and r.ingredients and #r.ingredients > 0) or (r.categories and r.categories[1] == "recycling")
      or r.category == "recycling" then return false end
    for _, ing in pairs(r.ingredients) do
      if ing.type ~= "item" then return false end
    end
    for _, res in pairs(r.results or {}) do
      if res.name == item_name then return true end
    end
    return false
  end
  if ok(data.raw.recipe[item_name]) then return data.raw.recipe[item_name] end
  for _, r in pairs(data.raw.recipe) do
    if ok(r) then return r end
  end
end

-- Munition fürs Kaserne-Rezept (User, 2026-12-03: „das normale Auto sollte rote Munition verwenden“): feste Wahl je
-- Kategorie, sonst die erste nach Namen (vorher zufällig nach pairs-Reihenfolge, z. B. Uran-Munition fürs Auto).
local PREFERRED_AMMO = {
  bullet = "piercing-rounds-magazine",
  ["shotgun-shell"] = "piercing-shotgun-shell",
  ["cannon-shell"] = "cannon-shell",
  rocket = "rocket",
  flamethrower = "flamethrower-ammo",
}
local function ammo_of(category)
  if not category then return end
  local function usable(name)
    local ammo = data.raw.ammo[name]
    return ammo and ammo.ammo_category == category and not ammo.hidden and data.raw.recipe[name]
  end
  if PREFERRED_AMMO[category] and usable(PREFERRED_AMMO[category]) then return PREFERRED_AMMO[category] end
  local names = {}
  for name in pairs(data.raw.ammo) do
    if usable(name) then names[#names + 1] = name end
  end
  table.sort(names)
  return names[1]
end

-- Einzelne Flugzeuge angepasst (User, 2026-12-05: „Flying Fortress mit 2000 Wolframplatten zu teuer, 500 und etwas
-- mehr Leben“). Gilt für die eigene Truppe (nh-aa-*), auch für die Kohlefaser-Variante.
local AIR_TWEAKS = {
  ["flying-fortress"] = {cap = {["tungsten-plate"] = 500, ["bob-copper-tungsten-alloy"] = 500}, health = 1.25},
}
local function tweak_of(car_name)
  return AIR_TWEAKS[car_name] or AIR_TWEAKS[(car_name:gsub("%-carbon%-fiber$", ""))]
end

-- Bobs Panzer 2/3 waren schwächer als der normale Panzer, wenn eine Mod dessen Leben erhöht (ERM × 4: 8000 gegen
-- 2500/5000). Mindestens so viel × Panzer (User 2026-12-17: 9000 bzw. 11000 mit ERM).
local MIN_TANK = {["bob-tank-2"] = 1.125, ["bob-tank-3"] = 1.375}

local recipes = {}
local air_recipes = {}  -- Flugzeuge (Flughafen, prototypes/airport.lua)
-- Forschung des Fahrzeugs selbst je Truppen-Rezept (User, 2026-12-03: „Fahrzeuge erst, wenn sie auch erforscht
-- sind“). Das Skript (allies.sync_vehicle_recipes) schaltet ein Rezept nur frei, wenn diese Forschung UND
-- „Kaserne: Fahrzeuge“ erforscht sind.
local vehicle_tech = {}
local function tech_for_item(item_name)
  local producing = {}
  for rname, r in pairs(data.raw.recipe) do
    -- Recycling zählt nicht (Bugfix 2026-12-10, User: „Panzer 2 und 3 sehr stark“): Panzer 3 recyceln ergibt
    -- Panzer 2 → Panzer 2 hing an der Forschung „Recycling“ statt an Bobs „Panzer 2“.
    local cats = r.categories or {r.category}
    local recycling = rname:find("%-recycling$") ~= nil
    for _, c in pairs(cats) do if c == "recycling" then recycling = true end end
    if not recycling then
      for _, res in pairs(r.results or {}) do
        if res.name == item_name then producing[rname] = true end
      end
    end
  end
  for tname, t in pairs(data.raw.technology) do
    for _, e in pairs(t.effects or {}) do
      if e.type == "unlock-recipe" and producing[e.recipe] then return tname end
    end
  end
end
local protos = {}
for car_name, car in pairs(data.raw.car) do
  local hive = data.raw.unit["nh-v-" .. car_name]
  local item = hive and item_for(car_name)
  -- Flugzeuge (Fahrzeuge ohne Kollisionsebene, z. B. Mod „Aircraft“; AircraftRealism-Kopien „-flying“ nicht)
  local air = car.collision_mask and not next(car.collision_mask.layers or {})
  if air and car_name:sub(-7) == "-flying" then item = nil end
  if item then
    local name = (air and "nh-aa-" or "nh-av-") .. car_name
    local u = table.deepcopy(hive)
    u.name = name
    u.localised_name = {"entity-name.nh-ally-vehicle", car.localised_name or {"entity-name." .. car_name}}
    u.localised_description = {air and "entity-description.nh-ally-aircraft" or "entity-description.nh-ally-vehicle"}
    u.order = "z[nomad-hive]-y[ally]-v[" .. car_name .. "]"
    u.subgroup = air and "nh-ally-aircraft" or "nh-ally-vehicles"
    u.flags = {"placeable-player", "placeable-off-grid", "not-repairable"}
    u.healing_per_tick = 0.03
    local tweak = tweak_of(car_name)
    if tweak and tweak.health and u.max_health then u.max_health = math.floor(u.max_health * tweak.health) end
    local tank = data.raw.car.tank
    if MIN_TANK[car_name] and tank and tank.max_health then
      u.max_health = math.max(u.max_health or 0, math.floor(tank.max_health * MIN_TANK[car_name]))
    end
    -- Kollision höchstens 1 x 1 Feld (User 2026-12-04: „Truppen bleiben am Schiff stecken“): Einheiten drehen ihre
    -- Box nicht mit, ein Panzer (1,8 x 2,6) kam durch keinen Gang zwischen Gebäuden. Das Bild bleibt gleich groß.
    local box = u.collision_box
    if box then
      local function clamp(v) return math.max(-0.5, math.min(0.5, v)) end
      local lt, rb = box[1] or box.left_top, box[2] or box.right_bottom
      u.collision_box = {{clamp(lt[1] or lt.x), clamp(lt[2] or lt.y)}, {clamp(rb[1] or rb.x), clamp(rb[2] or rb.y)}}
    end
    u.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false}
    u.distraction_cooldown = 120
    u.max_pursue_distance = 40
    u.map_color = {r = 0.3, g = 0.6, b = 1}
    recolor(u.run_animation)
    recolor(u.attack_parameters.animation)
    for _, i in pairs(u.icons or {}) do i.tint = BLUE end
    local own_icons = require("prototypes.vehicle-icons").for_car(car_name, BLUE)
    if own_icons then u.icons, u.icon = table.deepcopy(own_icons), nil end
    protos[#protos + 1] = u

    local icons = car.icons and table.deepcopy(car.icons) or {{icon = car.icon, icon_size = car.icon_size or 64}}
    for _, i in pairs(icons) do i.tint = BLUE end
    icons = own_icons or icons
    protos[#protos + 1] = {
      type = "item",
      name = name,
      localised_name = u.localised_name,
      localised_description = {air and "entity-description.nh-ally-aircraft" or "entity-description.nh-ally-vehicle"},
      icons = icons,
      subgroup = air and "nh-ally-aircraft" or "nh-ally-vehicles",
      order = car_name,
      stack_size = 1,
      weight = 1000 * 1000
    }
    local cat = u.attack_parameters.ammo_category or (u.attack_parameters.ammo_type and u.attack_parameters.ammo_type.category)
    local ammo = ammo_of(cat)
    local ingredients = {{type = "item", name = item.name, amount = 1}, {type = "item", name = "steel-plate", amount = 10}}
    -- Flugzeuge und Fahrzeuge (User, 2026-12-04: „komisch, dass man schon ein Flugzeug braucht – nimm die Originalteile“,
    -- „Auto und Panzer auch“): die Zutaten des Original-Rezepts statt eines fertigen Fahrzeugs (Rückfall: Fahrzeug +
    -- Stahl, wenn kein reines Item-Rezept da ist).
    local src = original_recipe(item.name)
    if src then
      ingredients = {}
      for _, ing in pairs(src.ingredients) do
        local cap = tweak and tweak.cap and tweak.cap[ing.name]
        ingredients[#ingredients + 1] = {type = "item", name = ing.name, amount = cap and math.min(cap, ing.amount) or ing.amount}
      end
    end
    local function add(n, amount)
      for _, ing in pairs(ingredients) do
        if ing.name == n then ing.amount = ing.amount + amount return end
      end
      ingredients[#ingredients + 1] = {type = "item", name = n, amount = amount}
    end
    if ammo then add(ammo, 20) end
    -- Flugzeuge: auch die Munition der Zweitwaffe (Raketen, Napalm, Granaten). Der Eingang des Flughafens ist zugleich
    -- der Nachlade-Vorrat (scripts/air-weapons.lua) – nur Rezept-Zutaten lassen sich einfüllen.
    local second = air and NH_AIR_WEAPONS and NH_AIR_WEAPONS["nh-v-" .. car_name]
    if second and data.raw.ammo[second.ammo] and second.ammo ~= ammo then add(second.ammo, 10) end
    protos[#protos + 1] = {
      type = "recipe",
      name = name,
      localised_name = u.localised_name,
      icons = icons,
      categories = {air and "nh-ally-airfield" or "nh-ally-training"},
      enabled = false,
      energy_required = math.max(air and 60 or 40, (src and src.energy_required or 0) + (air and 30 or 20)),
      ingredients = ingredients,
      results = {{type = "item", name = name, amount = 1}},
      allow_productivity = false,
      allow_quality = false,
      hide_from_player_crafting = true
    }
    if air and NH_AIR_WEAPONS then NH_AIR_WEAPONS[name] = NH_AIR_WEAPONS["nh-v-" .. car_name] end
    vehicle_tech[name] = tech_for_item(item.name) or false
    local list = air and air_recipes or recipes
    local own_tech = not air and vehicle_tech[name] and data.raw.technology[vehicle_tech[name]]
    if own_tech and vehicle_tech[name] ~= "automobilism" then
      -- In der Forschung des Fahrzeugs selbst anzeigen (User 2026-12-10: „warum sind alle Fahrzeuge in einer
      -- Forschung?“). Frei wird es weiter erst mit „Fahrzeug-Truppen“ (allies.sync_vehicle_recipes).
      own_tech.effects = own_tech.effects or {}
      table.insert(own_tech.effects, {type = "unlock-recipe", recipe = name})
    else
      list[#list + 1] = {type = "unlock-recipe", recipe = name}
    end
  end
end

-- Robot-Army-Droiden (User: „die Droiden fehlen noch in der Kaserne“): Item "nh-ad-<droide>", seit 2026-12-03
-- (User: „direkt in der Kaserne herstellen“) aus den Zutaten des Robot-Army-Rezepts statt aus einem fertigen Droiden
-- (Rückfall: 1 Droiden-Item, wenn das Rezept fehlt). Einheit ist der echte Droide (per Skript erzeugt → Robot Army führt ihn nicht als eigenen Trupp).
-- Freigeschaltet mit der Robot-Army-Forschung des Droiden (sonst mit der Kaserne).
local DROIDS = {"droid-rifle", "droid-smg", "droid-rocket", "droid-flame", "terminator"}
local droid_protos = {}
for _, d in pairs(DROIDS) do
  local unit = data.raw.unit[d]
  local item = data.raw.item[d] or data.raw.capsule[d]
  if unit and item then
    local name = "nh-ad-" .. d
    local src = data.raw.recipe[d]
    local ingredients = src and src.ingredients and #src.ingredients > 0 and table.deepcopy(src.ingredients)
      or {{type = "item", name = item.name, amount = 1}}
    local icons = item.icons and table.deepcopy(item.icons) or {{icon = item.icon, icon_size = item.icon_size or 64}}
    for _, i in pairs(icons) do i.tint = BLUE end
    droid_protos[#droid_protos + 1] = {type = "item", name = name, localised_name = {"entity-name.nh-ally-vehicle",
      unit.localised_name or {"entity-name." .. d}}, localised_description = {"entity-description.nh-ally-droid"},
      icons = icons, subgroup = "nh-ally-droids", order = d,
      stack_size = 10, weight = 100 * 1000}
    droid_protos[#droid_protos + 1] = {type = "recipe", name = name, localised_name = {"entity-name.nh-ally-vehicle",
      unit.localised_name or {"entity-name." .. d}}, icons = icons, categories = {"nh-ally-training"}, enabled = false,
      energy_required = (src and src.energy_required or 5) + 5, ingredients = ingredients,
      results = {{type = "item", name = name, amount = 1}}, allow_productivity = false, allow_quality = true,
      hide_from_player_crafting = true}
    -- Forschung, die das Droiden-Rezept von Robot Army freischaltet
    local tech
    for tname, t in pairs(data.raw.technology) do
      for _, e in pairs(t.effects or {}) do
        if e.type == "unlock-recipe" and e.recipe == d then tech = tname end
      end
    end
    local t = data.raw.technology[tech or "nh-ally-barracks"]
    t.effects = t.effects or {}
    table.insert(t.effects, {type = "unlock-recipe", recipe = name})
  end
end
if #droid_protos > 0 then
  data:extend{{type = "item-subgroup", name = "nh-ally-droids", group = "combat", order = "z-nh-allies-d"}}
  data:extend(droid_protos)
end

data:extend{{type = "mod-data", name = "nh-ally-vehicle-tech", data = vehicle_tech}}
data:extend{{type = "mod-data", name = "nh-air-weapons", data = NH_AIR_WEAPONS or {}}}
-- Für prototypes/airport.lua (gleicher data-final-fixes-Lauf)
NH_AIR_RECIPES = air_recipes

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
