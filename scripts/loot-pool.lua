-- Gemeinsamer Beute-Pool (User 2026-12-06: „check allen Loot, kein Schrott dabei, mehr Gebäude“).
-- Waren aus Rezepten, die die Force freigeschaltet hat, ohne Schrott:
--   Gebäude erst ab Rohwert config.LOOT_POOL.min_building (keine Holzkisten, Brennstoff-Bohrer, Bänder, Masten …),
--   sonstiges ab min_item (keine Platten, Zahnräder, Kabel, Steine, Kohle …), nie Böden, Verderbliches, Fässer,
--   Recycling, Platzhalter (spawnable), eigene nh-/ERM-Gegenstände, Liste config.LOOT_POOL.junk.
-- Rohwert: grobe Rohstoff-Kosten über die Rezepte (rekursiv, zwischengespeichert; auch vom Händler genutzt).
local config = require("scripts.config")

local pool = {}

local recipe_of, value_cache
local function index()
  if recipe_of then return end
  recipe_of, value_cache = {}, {}
  local function usable(name, r)
    return not r.hidden and not name:find("recycling", 1, true) and not name:find("barrel", 1, true)
  end
  -- erst Rezepte mit dem Namen des Gegenstands, dann alle anderen
  for name, r in pairs(prototypes.recipe) do
    if usable(name, r) then
      for _, p in pairs(r.products) do
        if p.type == "item" and p.name == name then recipe_of[name] = r end
      end
    end
  end
  for name, r in pairs(prototypes.recipe) do
    if usable(name, r) then
      for _, p in pairs(r.products) do
        if p.type == "item" and not recipe_of[p.name] then recipe_of[p.name] = r end
      end
    end
  end
end

function pool.value(name, depth, seen)
  index()
  if value_cache[name] then return value_cache[name] end
  depth, seen = depth or 0, seen or {}
  local r = recipe_of[name]
  if not r or depth > 12 or seen[name] then return 1 end
  seen[name] = true
  local sum = 0
  for _, ing in pairs(r.ingredients) do
    sum = sum + (ing.amount or 1) * (ing.type == "item" and pool.value(ing.name, depth + 1, seen) or 0.1)
  end
  local out = 0
  for _, p in pairs(r.products) do
    if p.type == "item" and p.name == name then
      out = out + (p.amount or ((p.amount_min or 1) + (p.amount_max or 1)) / 2) * (p.probability or 1)
    end
  end
  seen[name] = nil
  local v = math.max(0.5, (sum + (r.energy or 0.5) * 0.5) / math.max(0.01, out))
  value_cache[name] = v
  return v
end

local function spoils(item)
  local ok, t = pcall(function() return item.get_spoil_ticks() end)
  return ok and (t or 0) > 0
end

-- Taugt der Gegenstand als Beute?
function pool.good(item)
  local C = config.LOOT_POOL
  local name = item.name
  if item.hidden or (item.flags and item.flags.spawnable) or C.junk[name] then return false end
  if item.type == "space-platform-starter-pack" or item.place_as_tile_result or spoils(item) then return false end
  if name:find("^nh%-") or name:find("^enemy_erm_") or name:find("^erm") or name:find("barrel", 1, true)
    or name:find("^zerg_") or name:find("^protoss_") or name:find("^redarmy_") or name:find("^terran_")
    or name:find("--controllable--", 1, true) then return false end
  local v = pool.value(name)
  if item.place_result then return v >= C.min_building end
  return v >= C.min_item
end

-- Waren der Force: alle, Gebäude, sonstige (je sortiert). Jede Sekunde höchstens einmal neu je Force.
local cache = {}
function pool.of(force)
  local c = cache[force.index]
  if c and c.tick == game.tick then return c end
  c = pool.scan(force)
  -- ganz am Anfang ist alles Schrott → feste Start-Ware (config.LOOT_POOL.starter), damit frühe Überfälle etwas bringen
  if #c.all < config.LOOT_POOL.min_kinds then
    local have = {}
    for _, it in pairs(c.all) do have[it.name] = true end
    for _, name in pairs(config.LOOT_POOL.starter) do
      local item = prototypes.item[name]
      if item and not have[name] then
        have[name] = true
        c.all[#c.all + 1] = item
        if item.place_result then c.buildings[#c.buildings + 1] = item else c.other[#c.other + 1] = item end
      end
    end
  end
  cache[force.index] = c
  return c
end

function pool.scan(force)
  local all, buildings, other, seen = {}, {}, {}, {}
  for name, recipe in pairs(force.recipes) do
    if recipe.enabled and not recipe.prototype.hidden and not name:find("recycling", 1, true)
      and not name:find("barrel", 1, true) and not name:find("recombine", 1, true) then
      for _, p in pairs(recipe.products) do
        local item = p.type == "item" and prototypes.item[p.name]
        if item and not seen[p.name] then
          seen[p.name] = true
          if pool.good(item) then
            all[#all + 1] = item
            if item.place_result then buildings[#buildings + 1] = item else other[#other + 1] = item end
          end
        end
      end
    end
  end
  local by = function(a, b) return a.name < b.name end
  table.sort(all, by) table.sort(buildings, by) table.sort(other, by)
  return {tick = game.tick, all = all, buildings = buildings, other = other}
end

-- Ein Gegenstand: mit config.LOOT_POOL.building_share ein Gebäude, sonst aus `themed` (falls gegeben, mit
-- theme_chance) oder allem Übrigen.
-- Gefüllte Fässer (User 2026-12-06: „ziemlich lustig, in relativ großer Anzahl“): alle Fass-Gegenstände außer dem
-- leeren, unabhängig von der Forschung; mit barrel_share je Wurf, barrel_count Stück.
local barrels
function pool.barrels()
  if barrels then return barrels end
  barrels = {}
  for name, item in pairs(prototypes.item) do
    if name ~= "barrel" and name:find("%-barrel$") and not item.hidden then barrels[#barrels + 1] = item end
  end
  table.sort(barrels, function(a, b) return a.name < b.name end)
  return barrels
end

function pool.is_barrel(item)
  return item.name ~= "barrel" and item.name:find("%-barrel$") ~= nil
end

-- Stückzahl für Fässer/Gebäude (nil = sonstige Ware, Aufrufer bestimmt)
function pool.count(item)
  local C = config.LOOT_POOL
  if pool.is_barrel(item) then return math.random(C.barrel_count[1], C.barrel_count[2]) end
  if item.place_result then return math.random(C.building_count[1], C.building_count[2]) end
end

function pool.pick(force, themed, theme_chance)
  local b = pool.barrels()
  if #b > 0 and math.random() < config.LOOT_POOL.barrel_share then return b[math.random(#b)] end
  local p = pool.of(force)
  if #p.buildings > 0 and math.random() < config.LOOT_POOL.building_share then
    return p.buildings[math.random(#p.buildings)]
  end
  if themed and #themed > 0 and math.random() < (theme_chance or 0) then return themed[math.random(#themed)] end
  local from = #p.other > 0 and p.other or p.all
  if #from == 0 then return end
  return from[math.random(#from)]
end

-- Stückzahl eines Gebäudes
function pool.building_count()
  local r = config.LOOT_POOL.building_count
  return math.random(r[1], r[2])
end

return pool
