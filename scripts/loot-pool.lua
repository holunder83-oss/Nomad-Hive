-- Gemeinsamer Beute-Pool (User 2026-12-06: „check allen Loot, kein Schrott dabei, mehr Gebäude“).
-- Waren aus Rezepten, die die Force freigeschaltet hat, ohne Schrott:
--   Gebäude erst ab Rohwert config.LOOT_POOL.min_building (keine Holzkisten, Brennstoff-Bohrer, Bänder, Masten …),
--   sonstiges ab min_item (keine Platten, Zahnräder, Kabel, Steine, Kohle …), nie Böden, Verderbliches, Fässer,
--   verpackte Ware (pool.is_packed), Recycling, Platzhalter (spawnable), eigene nh-/ERM-Gegenstände, Liste config.LOOT_POOL.junk.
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

-- Nur verpackte Ware (Paletten, Kisten, Stapel anderer Mods; Meldung KirroYellow 2026-12-29): es gibt ein Rezept
-- „mehrere Y → X“ und eines „nur X → genauso viele Y“. Je Ware ein solcher Gegenstand – sie verstopften den Pool, und
-- jeder enthält ein Vielfaches. Recycling zählt nicht.
local packed
local function expected(p)
  return (p.amount or ((p.amount_min or 1) + (p.amount_max or 1)) / 2) * (p.probability or 1)
end
function pool.is_packed(name)
  if not packed then
    packed = {}
    local unpack_to = {}  -- [X][Y] = Stück Y je X
    for rname, r in pairs(prototypes.recipe) do
      local ing = r.ingredients
      if #ing == 1 and ing[1].type == "item" and not rname:find("recycling", 1, true) then
        local x = ing[1]
        for _, p in pairs(r.products) do
          if p.type == "item" and p.name ~= x.name then
            unpack_to[x.name] = unpack_to[x.name] or {}
            unpack_to[x.name][p.name] = math.max(unpack_to[x.name][p.name] or 0, expected(p) / x.amount)
          end
        end
      end
    end
    for rname, r in pairs(prototypes.recipe) do
      if not rname:find("recycling", 1, true) then
        for _, p in pairs(r.products) do
          local back = p.type == "item" and unpack_to[p.name]
          if back then
            for _, y in pairs(r.ingredients) do
              local per = y.type == "item" and y.amount / expected(p) or 0
              if per > 1 and back[y.name] and math.abs(back[y.name] - per) < 0.01 then packed[p.name] = true end
            end
          end
        end
      end
    end
  end
  return packed[name] == true
end

-- ===== Einstellungen „Beute: …“ (settings.lua, User 2027-01-01) =====
-- Ausschlussliste nh-loot-exclude: Namen mit Komma oder Leerzeichen getrennt, * steht für beliebige Zeichen
local patterns, patterns_for
local function excluded(name)
  local text = config.opt("loot-exclude")
  if type(text) ~= "string" then text = "" end
  if text ~= patterns_for then
    patterns, patterns_for = {}, text
    for word in text:gmatch("[^%s,;]+") do
      patterns[#patterns + 1] = "^" .. word:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*") .. "$"
    end
  end
  for _, p in pairs(patterns) do if name:find(p) then return true end end
  return false
end

function pool.building_share() return config.opt("loot-buildings") / 100 end
function pool.barrel_share() return config.opt("loot-barrels") / 100 end

-- Stückzahl × Einstellung nh-loot-goods, zufällig gerundet, mindestens 1
function pool.scale(n)
  local x = n * config.opt("loot-goods")
  local out = math.floor(x)
  if math.random() < x - out then out = out + 1 end
  return math.max(1, out)
end

-- Lassen die Einstellungen diese Ware zu?
function pool.allowed(item)
  local name = item.name
  if excluded(name) then return false end
  if pool.is_barrel(item) then return pool.barrel_share() > 0 end
  if item.place_result then return pool.building_share() > 0 end
  if item.type == "module" then return config.opt("loot-modules") end
  if item.subgroup and item.subgroup.name == "science-pack" then return config.opt("loot-science") end
  if item.type == "ammo" or item.type == "gun" or item.type == "armor" or (item.group and item.group.name == "combat") then
    return config.opt("loot-combat")
  end
  return config.opt("loot-materials")
end

-- Taugt der Gegenstand als Beute? Unabhängig von den Einstellungen (wird zwischengespeichert, erm-missions.lua);
-- `packed_too` = auch verpackte Ware.
function pool.good(item, packed_too)
  local C = config.LOOT_POOL
  local name = item.name
  if item.hidden or (item.flags and item.flags.spawnable) or C.junk[name] then return false end
  if item.type == "space-platform-starter-pack" or item.place_as_tile_result or spoils(item) then return false end
  if name:find("^nh%-") or name:find("^enemy_erm_") or name:find("^erm") or name:find("barrel", 1, true)
    or name:find("^zerg_") or name:find("^protoss_") or name:find("^redarmy_") or name:find("^terran_")
    or name:find("--controllable--", 1, true) or (not packed_too and pool.is_packed(name)) then return false end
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
      if item and not have[name] and pool.allowed(item) then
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
  local packed_too = config.opt("loot-packed")
  for name, recipe in pairs(force.recipes) do
    if recipe.enabled and not recipe.prototype.hidden and not name:find("recycling", 1, true)
      and not name:find("barrel", 1, true) and not name:find("recombine", 1, true) then
      for _, p in pairs(recipe.products) do
        local item = p.type == "item" and prototypes.item[p.name]
        if item and not seen[p.name] then
          seen[p.name] = true
          if pool.good(item, packed_too) and pool.allowed(item) then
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

-- Ein Gegenstand: mit Anteil pool.building_share() (Einstellung) ein Gebäude, sonst aus `themed` (falls gegeben, mit
-- theme_chance) oder allem Übrigen.
-- Gefüllte Fässer (User 2026-12-06: „ziemlich lustig, in relativ großer Anzahl“): alle Fass-Gegenstände außer dem
-- leeren, unabhängig von der Forschung; mit Anteil pool.barrel_share() (Einstellung) je Wurf, barrel_count Stück.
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
  if math.random() < pool.barrel_share() then
    local b = {}
    for _, item in pairs(pool.barrels()) do if pool.allowed(item) then b[#b + 1] = item end end
    if #b > 0 then return b[math.random(#b)] end
  end
  local p = pool.of(force)
  if #p.buildings > 0 and math.random() < pool.building_share() then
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
