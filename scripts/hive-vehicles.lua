-- Hive-Fahrzeuge zur Laufzeit (Liste aus prototypes/hive-vehicles.lua, mod-data "nh-vehicles", nach Stärke sortiert).
-- Einheiten (aus Autos/Panzern aller Mods, Droiden) laufen mit der Gegner-KI und werden von invasions.regroup /
-- sites.defend mitgeschickt. Spinnen sind echte Fahrzeuge der Hive: Autopilot zum nächsten Ziel, zielen selbst,
-- Munition und Brennstoff füllt das Skript nach. Mit `home` bleiben sie an der Leine (Wachen einer Hive-Basis).

local prof = require("scripts.prof")
local config = require("scripts.config")
local air = require("scripts.air-weapons")

local veh = {}

local function list()
  local md = prototypes.mod_data["nh-vehicles"]
  return md and md.data.list or {}
end

-- Fahrzeug-Stile der Basen (Generator, def.vehicles): Auswahl aus der ganzen Liste (nach Stärke sortiert).
--   leicht = schwächere Hälfte, panzer = stärkere Hälfte (ohne Spinnen), flammen = Flammenwerfer,
--   droiden = Robot-Army-Droiden/Terminator, spinnen = Spinnen und die stärksten Einheiten.
local STYLES = {
  leicht = function(v, i, n) return v.kind ~= "spider" and i <= math.ceil(n / 2) end,
  panzer = function(v, i, n) return v.kind ~= "spider" and i > math.floor(n / 2) end,
  flammen = function(v) return v.cat == "flamethrower" end,
  droiden = function(v) return v.source ~= nil and (v.source:find("^droid") ~= nil or v.source == "terminator") end,
  spinnen = function(v, i, n) return v.kind == "spider" or i > math.floor(n * 0.75) end,
}

-- Ein Fahrzeug passend zur Stärke des Hives (tier_bonus): schwache Hives die schwächeren, starke die stärkeren.
-- `style` (optional): Fahrzeug-Stil der Basis; passt nichts (Mod fehlt), gilt die ganze Liste.
function veh.pick(bonus, style)
  local all = list()
  local cfg = config.VEHICLES
  local pool = {}
  local filter = style and STYLES[style]
  if filter then
    for i, v in ipairs(all) do
      -- Spinnen auch hier erst ab spider_min_bonus (sonst wären frühe Kolonien zu stark)
      if filter(v, i, #all) and (v.kind ~= "spider" or bonus >= cfg.spider_min_bonus) then
        pool[#pool + 1] = v
      end
    end
    -- Stil-Auswahl ist schon eng: nur bei langen Listen zusätzlich nach Stärke, sonst zufällig daraus
    if #pool > 0 and #pool < 4 then return pool[math.random(#pool)] end
    if #pool == 0 then pool = {} filter = nil end
  end
  if not filter then
    for _, v in ipairs(all) do
      if v.kind ~= "spider" or bonus >= cfg.spider_min_bonus then pool[#pool + 1] = v end
    end
  end
  local n = #pool
  if n == 0 then return nil end
  local band = cfg.bands[math.min(bonus, #cfg.bands - 1)] or cfg.bands[#cfg.bands - 1]
  local lo = math.max(1, math.ceil(n * band[1]))
  local hi = math.max(lo, math.ceil(n * band[2]))
  return pool[math.random(lo, hi)]
end

-- Ein Flugzeug passend zur Stärke (mod-data-Eintrag air = true), nil ohne Flugzeug-Mod.
function veh.pick_air(bonus)
  local pool = {}
  for _, v in ipairs(list()) do if v.air then pool[#pool + 1] = v end end
  local n = #pool
  if n == 0 then return nil end
  local band = config.VEHICLES.bands[math.min(bonus, 4)] or {0, 1}
  local lo = math.max(1, math.ceil(n * band[1]))
  local hi = math.max(lo, math.ceil(n * band[2]))
  return pool[math.random(lo, hi)]
end

local ammo_cache = {}  -- Kategorie → Munitions-Item (nicht in storage, nach dem Laden neu)
local function ammo_items(categories)
  local out = {}
  for _, cat in pairs(categories) do
    if ammo_cache[cat] == nil then
      ammo_cache[cat] = false
      for name, item in pairs(prototypes.get_item_filtered{{filter = "type", type = "ammo"}}) do
        if item.ammo_category and item.ammo_category.name == cat then ammo_cache[cat] = name break end
      end
    end
    if ammo_cache[cat] then out[#out + 1] = ammo_cache[cat] end
  end
  return out
end

local function refill(spider)
  local inv = spider.get_inventory(defines.inventory.spider_ammo)
  if inv then
    for _, gun in pairs(spider.prototype.guns or {}) do
      local ap = gun.attack_parameters
      for _, ammo in pairs(ammo_items(ap and ap.ammo_categories or {})) do
        if inv.get_item_count(ammo) < 20 and inv.can_insert{name = ammo, count = 20} then
          inv.insert{name = ammo, count = 20}
        end
      end
    end
  end
  local burner = spider.burner
  if burner and burner.inventory and burner.inventory.is_empty() then
    for _, fuel in pairs{"nuclear-fuel", "rocket-fuel", "solid-fuel", "coal"} do
      if prototypes.item[fuel] and burner.inventory.can_insert{name = fuel, count = 5} then
        burner.inventory.insert{name = fuel, count = 5}
        break
      end
    end
  end
end

local function spiders()
  storage.nh_spiders = storage.nh_spiders or {}
  return storage.nh_spiders
end

-- Fahrzeug `v` (aus pick) bei `pos` erzeugen. `home`/`leash`: Wache, die nicht weiter als `leash` weg jagt.
-- Gibt die Entität und true zurück, wenn es eine Einheit ist (dann darf invasions sie in Trupps stecken).
function veh.spawn(surface, pos, v, home, leash)
  if not v then return nil end
  local p = surface.find_non_colliding_position(v.name, pos, 20, 1)
    or (home and surface.find_non_colliding_position(v.name, home, 80, 1))
  if not p then return nil end
  local e = surface.create_entity{name = v.name, position = p, force = config.FORCE}
  if not e then return nil end
  if v.kind == "spider" then
    pcall(function()
      e.vehicle_automatic_targeting_parameters = {auto_target_without_gunner = true, auto_target_with_gunner = true}
    end)
    refill(e)
    spiders()[#spiders() + 1] = {entity = e, home = home, leash = leash}
    return e, false
  end
  air.track(e)
  return e, true
end

-- Ein paar Fahrzeuge auf einmal (Wachen einer Basis, Ausladen am Vorposten). Gibt die Einheiten zurück.
-- Gibt es Fahrzeuge in diesem Stil (Mod vorhanden)?
function veh.has_style(style)
  local filter = STYLES[style]
  if not filter then return false end
  local all = list()
  for i, v in ipairs(all) do if filter(v, i, #all) and v.kind ~= "spider" then return true end end
  return false
end

function veh.spawn_many(surface, pos, count, bonus, home, leash, style)
  local units = {}
  for _ = 1, count do
    local e, is_unit = veh.spawn(surface, pos, veh.pick(bonus, style), home, leash)
    if e and is_unit then units[#units + 1] = e end
  end
  return units
end

-- Alle 5 s: Spinnen nachfüllen und zum nächsten Ziel schicken. `find(surface, pos)` liefert ein Ziel.
function veh.tick(find)
  local list_ = spiders()
  for i = #list_, 1, -1 do
    local s = list_[i]
    local e = s.entity
    if not (e and e.valid) then
      table.remove(list_, i)
    else
      prof.timed("vh:refill", refill, e)
      local target = s.target
      if (not (target and target.valid) or not e.autopilot_destination) and (s.search_at or 0) <= game.tick then
        -- Wachen suchen nur im Umkreis ihrer Leine (von der Spinne aus: Leine + Abstand zur Basis).
        local max
        if s.home then
          local hx, hy = e.position.x - s.home.x, e.position.y - s.home.y
          max = s.leash + math.sqrt(hx * hx + hy * hy)
        end
        target = prof.timed("vh:find", find, e.surface, e.position, max)
        if target and s.home then
          local dx, dy = target.position.x - s.home.x, target.position.y - s.home.y
          if dx * dx + dy * dy > s.leash * s.leash then target = nil end
        end
        -- Leistung (2026-12-06: bis 12 ms je Durchlauf): nichts (Brauchbares) gefunden → 15 s Pause; mit Ziel erst
        -- nach 10 s wieder suchen (vorher jede 5 s, sobald die Spinne angekommen war, auch mit lebendem Ziel)
        s.search_at = game.tick + (target and 600 or 900)
        s.target = target
        if target then
          -- Nicht auf das Ziel, sondern davor stehen bleiben (Waffenreichweite).
          local dx, dy = e.position.x - target.position.x, e.position.y - target.position.y
          local d = math.sqrt(dx * dx + dy * dy)
          local keep = math.min(config.VEHICLES.spider_keep, d)
          local dest = d > 0 and {x = target.position.x + dx / d * keep, y = target.position.y + dy / d * keep}
            or target.position
          e.autopilot_destination = dest
        elseif s.home then
          local dx, dy = e.position.x - s.home.x, e.position.y - s.home.y
          if dx * dx + dy * dy > 400 then e.autopilot_destination = s.home end
        end
      end
    end
  end
end

-- Fahrzeug-Depots (nh-vehicle-depot): je Depot in Abständen ein Fahrzeug, solange es Strom hat und weniger als
-- `depot_max` (+ Bonus/2) seiner Fahrzeuge leben. `home`/`leash` wie bei Wachen; gibt neue Einheiten zurück.
local function depots_state()
  storage.nh_depots = storage.nh_depots or {}
  return storage.nh_depots
end

-- `area` (optional): nur dort suchen. Auf Spieler-Planeten nötig – die ganze Oberfläche abzusuchen kostete je
-- Vorposten ~1 ms (Leistung, User 2026-12-02).
function veh.depot_tick(surface, bonus, home, leash, style, area)
  local cfg = config.VEHICLES
  local out = {}
  local st = depots_state()
  for _, d in pairs(surface.find_entities_filtered{name = "nh-vehicle-depot", force = config.FORCE, area = area}) do
    local id = d.unit_number
    local ds = st[id]
    if not ds then
      ds = {next_at = game.tick + config.ticks(cfg.depot_every), spawned = {}}
      st[id] = ds
    end
    if game.tick >= ds.next_at then
      ds.next_at = game.tick + config.ticks(cfg.depot_every)
      local alive = {}
      for _, e in pairs(ds.spawned) do if e.valid then alive[#alive + 1] = e end end
      ds.spawned = alive
      local powered = d.energy >= d.electric_buffer_size * 0.5
      if powered and #alive < cfg.depot_max + math.floor(bonus / 2) then
        local e, is_unit = veh.spawn(surface, {x = d.position.x, y = d.position.y + 5}, veh.pick(bonus, style), home, leash)
        if e then
          alive[#alive + 1] = e
          if is_unit then out[#out + 1] = e end
        end
      end
    end
  end
  -- Einträge zerstörter Depots aufräumen (gelegentlich).
  if game.tick % 18000 < 300 then
    for id, _ in pairs(st) do
      if not game.get_entity_by_unit_number(id) then st[id] = nil end
    end
  end
  return out
end

-- Zum Test.
function veh.status()
  local out = {}
  for _, s in pairs(spiders()) do
    if s.entity.valid then
      out[#out + 1] = {name = s.entity.name, pos = s.entity.position, dest = s.entity.autopilot_destination,
        target = s.target and s.target.valid and s.target.name, health = s.entity.health}
    end
  end
  return out
end

return veh
