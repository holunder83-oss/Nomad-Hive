-- Bergung (User, 2026-12-05): Was man von Hive-Gebäuden zurückbekommt, gilt für Wracks (scripts/wrecks.lua) und für
-- Hive-Basen am Boden (Beute-Vorschlag 7, „Bergung am Boden“). Ein zerlegtes Gebäude gibt entweder sich selbst zurück
-- (in seiner Qualität, nur was man auch bauen kann) oder einen Teil seiner Bauteile (Zutaten des Rezepts, gleiche
-- Qualität). Gebäude ohne Rezept (Hive-eigene) geben Bergungsgut. Kisten und Munition geben ihren Inhalt.
--
-- Am Boden: Zerstört eine Spieler-Force ein Hive-Gebäude auf einem Planeten, bleibt mit GROUND.chance eine
-- Bergungskiste (nh-salvage-crate) liegen – abbauen oder öffnen. Nahe Kisten werden zusammengelegt. Von Hive-Drohnen
-- wieder aufgebaute Gebäude geben nichts mehr (sonst ließe sich ein Platz endlos abernten): gemerkt wird jede Stelle,
-- an der schon etwas geborgen wurde. Beim Löschen eines Hive-Orts fliegen übrige Kisten mit der Bodenbeute heim.

local lootpool = require("scripts.loot-pool")
local config = require("scripts.config")
local progress = require("scripts.progress")
local loottab = require("scripts.loot-tab")

local salvage = {}

local CRATE = "nh-salvage-crate"
salvage.CRATE = CRATE

local HIVE_WEAPON
local function hive_weapons()
  if not HIVE_WEAPON then
    HIVE_WEAPON = {}
    for _, w in pairs(config.HIVE_WEAPONS) do HIVE_WEAPON[w[1]] = true end
  end
  return HIVE_WEAPON
end

local function area_of(e)
  local box = e.prototype.collision_box
  return math.max(1, math.floor((box.right_bottom.x - box.left_top.x + 0.5) * (box.right_bottom.y - box.left_top.y + 0.5)))
end

-- Gegenstand, der das Gebäude baut (nil = keins).
function salvage.item_of(e)
  local place = e.prototype.items_to_place_this
  return place and place[1] and place[1].name or nil
end

-- Zutaten des Rezepts für `item` (nur Gegenstände), Anteil `share` (zufällig zwischen share[1] und share[2]).
local function parts_of(item, quality, share)
  local recipe = prototypes.recipe[item]
  if not recipe then return nil end
  local out = {}
  for _, ing in pairs(recipe.ingredients) do
    -- Schrott (Platten, Zahnräder, Kabel …) gibt es nicht (User 2026-12-06), dafür Bergungsgut, wenn sonst nichts
    if ing.type == "item" and prototypes.item[ing.name] and lootpool.good(prototypes.item[ing.name]) then
      local x = ing.amount * (share[1] + math.random() * (share[2] - share[1]))
      local n = math.floor(x)
      if math.random() < x - n then n = n + 1 end
      if n > 0 then out[#out + 1] = {name = ing.name, count = n, quality = quality} end
    end
  end
  if #out == 0 and #recipe.ingredients > 0 and math.random() < 0.5 then out[1] = {name = "nh-ship-salvage", count = 1} end
  return out
end

-- Was ein zerlegtes Gebäude hergibt. opts: keep (Chance, Gebäude bleibt heil; × Lebensanteil, wenn opts.wear),
-- hive_weapon (Chance für Hive-Waffen), share {min, max} (Anteil der Bauteile), contents (Inhalt mitnehmen),
-- tier (Fortschritt für die Qualität von Hive-Waffen). Gibt items, „heil?“ zurück.
function salvage.yield(e, opts)
  local items = {}
  if opts.contents then
    for i = 1, e.get_max_inventory_index() do
      local inv = e.get_inventory(i)
      if inv then
        for _, it in pairs(inv.get_contents()) do
          items[#items + 1] = {name = it.name, count = it.count, quality = it.quality}
        end
      end
    end
  end
  local item = salvage.item_of(e)
  local quality = e.quality and e.quality.name or "normal"
  local health = (e.max_health or 0) > 0 and e.health / e.max_health or 1
  if item and hive_weapons()[item] then
    if math.random() < (opts.hive_weapon or 0) then
      items[#items + 1] = {name = item, count = 1, quality = config.hive_weapon_quality(opts.tier)}
      return items, true
    end
    items[#items + 1] = {name = "nh-ship-salvage", count = math.max(1, math.floor(area_of(e) / 2))}
    return items, false
  end
  if item and prototypes.recipe[item] then
    local keep = (opts.keep or 0) * (opts.wear and (0.25 + 0.75 * health) or 1)
    if math.random() < keep then
      items[#items + 1] = {name = item, count = 1, quality = quality}
      return items, true
    end
    for _, it in pairs(parts_of(item, quality, opts.share) or {}) do items[#items + 1] = it end
    return items, false
  end
  -- Hive-eigenes Gebäude ohne Rezept: Bergungsgut nach Größe
  local n = math.floor(area_of(e) / 6)
  if n == 0 and math.random() < 0.3 then n = 1 end
  if n > 0 then items[#items + 1] = {name = "nh-ship-salvage", count = n} end
  return items, false
end

-- ===== Am Boden =====

-- Gebäudearten, die beim Tod etwas hergeben können (Ereignis-Filter in control.lua). Keine Mauern, Rohre, Bänder,
-- Masten – davon hat jede Basis Hunderte.
salvage.DIED_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "assembling-machine",
  "furnace", "container", "logistic-container", "roboport", "radar", "accumulator", "generator", "boiler", "reactor",
  "heat-interface", "beacon", "storage-tank", "solar-panel", "lab", "rocket-silo", "mining-drill", "lamp",
  "electric-energy-interface", "fusion-reactor", "fusion-generator", "agricultural-tower", "asteroid-collector",
  "thruster", "cargo-bay", "unit-spawner", "inserter"}

local function looted()
  storage.nh_ground_looted = storage.nh_ground_looted or {}
  return storage.nh_ground_looted
end

local function spot(e)
  return string.format("%s@%d,%d", e.name, math.floor(e.position.x), math.floor(e.position.y))
end

local function put_in_crate(surface, pos, items)
  local crate = surface.find_entities_filtered{name = CRATE, position = pos, radius = config.GROUND_SALVAGE.merge,
    limit = 1}[1]
  if not crate then
    local at = surface.find_non_colliding_position(CRATE, pos, 4, 0.5) or pos
    crate = surface.create_entity{name = CRATE, position = at, force = "neutral"}
    if not crate then return false end
  end
  local inv = crate.get_inventory(defines.inventory.chest)
  for _, it in pairs(items) do
    local left = it.count - inv.insert(it)
    if left > 0 then
      surface.spill_item_stack{position = crate.position, stack = {name = it.name, count = left, quality = it.quality},
        enable_looted = true}
    end
  end
  return true
end

-- on_entity_died (gefiltert nach DIED_TYPES): Hive-Gebäude auf einem Planeten, getötet von einer Spieler-Force.
function salvage.on_died(event, is_target_force)
  local e = event.entity
  if not (e and e.valid and e.force.name == config.FORCE) then return end
  local killer = event.force
  if not (killer and is_target_force(killer)) then return end
  local surface = e.surface
  if surface.platform or not config.opt("ground-salvage") then return end
  local c = config.GROUND_SALVAGE
  local by_surface = looted()[surface.index] or {}
  looted()[surface.index] = by_surface
  local key = spot(e)
  if by_surface[key] then return end  -- schon einmal geborgen: Wiederaufbau der Drohnen gibt nichts
  if math.random() >= c.chance then return end
  by_surface[key] = true
  local items = salvage.yield(e, {keep = c.keep, share = c.share, contents = c.contents, wear = false,
    hive_weapon = c.hive_weapon, tier = progress.tier(killer)})
  if #items == 0 then return end
  -- Beute-Lager an: direkt hinein (User 2026-12-06), sonst Bergungskiste
  if loottab.drop(killer, surface, e.position, items) then return end
  put_in_crate(surface, e.position, loottab.resolve(killer, items))
end

-- Kisten einer Oberfläche leeren (beim Löschen eines Hive-Orts, scripts/loot-fly.lua fly.salvage): Inhalt als Liste.
function salvage.collect_crates(surface)
  local out = {}
  for _, crate in pairs(surface.find_entities_filtered{name = CRATE}) do
    local inv = crate.get_inventory(defines.inventory.chest)
    if inv then
      for _, it in pairs(inv.get_contents()) do out[#out + 1] = {name = it.name, count = it.count, quality = it.quality} end
    end
    crate.destroy()
  end
  return out
end

-- Gelöschte Oberflächen vergessen.
function salvage.forget(surface_index)
  if storage.nh_ground_looted then storage.nh_ground_looted[surface_index] = nil end
end

return salvage
