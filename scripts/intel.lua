-- Spurenbuch / Intel (Bauplan docs/plan-zivil-intel.md Stufe 3, User 2026-12-05): „Intel schaltet einen Platz frei →
-- Satellit hinschicken → Aufgabe dort“. Eine Spur (Pin) zeigt auf einen Hive-Platz (Nauvis 1 …), der dafür reserviert
-- wird. Der Platz bleibt auf der Sternenkarte gesperrt, ist aber Ziel für Satelliten; kommt ein Satellit an, entsteht
-- dort die Mission (Basis, Station), der Platz wird freigeschaltet und T.H.U.D kann landen.
-- Quellen: Aufträge von Zivilschiffen, erster Auftrag (Bonus-Spur), abgefangener Funkspruch beim Abschuss eines
-- Hive-Schiffs, Logbuch eines geborgenen Wracks, Händler (kaufen), Sektor-Scan eines Satelliten über einem Planeten.
-- Je Force: storage.nh_intel[force.index] = {{slot, source, since, kind, tier, pay, state = "pin"|"open"}}.

local config = require("scripts.config")
local sites = require("scripts.hive-sites")
local progress = require("scripts.progress")

local intel = {}

local function list(force)
  storage.nh_intel = storage.nh_intel or {}
  local l = storage.nh_intel[force.index] or {}
  storage.nh_intel[force.index] = l
  return l
end

local function reserved()
  storage.nh_intel_reserved = storage.nh_intel_reserved or {}
  return storage.nh_intel_reserved
end

function intel.list(force) return list(force) end

-- Offene Spur (noch ohne Satellit) zum Ort `location` (nh-hive-<platz>).
function intel.pin_at(force, location)
  local slot = sites.parent_of(location)
  if not slot then return nil end
  for _, p in pairs(list(force)) do
    if p.slot == slot and p.state == "pin" then return p end
  end
end

-- Orte der offenen Spuren (Satelliten-Ziele).
function intel.targets(force)
  local out = {}
  for _, p in pairs(list(force)) do
    if p.state == "pin" then out[#out + 1] = sites.location(p.slot) end
  end
  return out
end

-- Neue Spur. opts: planet (bevorzugt), tier (sonst Fortschritt + Planeten-Aufschlag), pay (Bezahlung, Aufträge),
-- kind ("job"/"signal"). Gibt den Platz zurück oder nil, Grund.
function intel.add(force, source, opts)
  opts = opts or {}
  local slot = sites.pick_slot(force, opts.planet)
  if not slot then return nil, "no-slot" end
  reserved()[slot] = force.index
  local planet = sites.planet_of(slot)
  local tier = opts.tier or (progress.tier(force) + (config.MISSION.scale.planet_add[planet] or 0))
  local pin = {slot = slot, source = source, since = game.tick, kind = opts.kind or "signal",
    tier = math.max(0, math.min(8, tier)), pay = opts.pay, job = opts.job, state = "pin"}
  local l = list(force)
  l[#l + 1] = pin
  while #l > config.INTEL.keep do table.remove(l, 1) end
  config.tell(force, {"nomad-hive.intel-new", {"nomad-hive.intel-source-" .. source},
    config.loc_name(sites.location(slot)), pin.tier}, {sound_path = "utility/new_objective"})
  return slot
end

-- Satellit kommt an `location` an: Spur einlösen → Mission dort öffnen (vor dem Aussetzen des Satelliten, damit die
-- Oberfläche und die Basis schon stehen). true = es war eine Spur.
function intel.on_arrival(force, location)
  local pin = intel.pin_at(force, location)
  if not pin then return false end
  reserved()[pin.slot] = nil
  local ok = sites.open_job_at(pin.slot, pin.tier, pin.pay, pin.job)
  pin.state = "open"
  pin.opened = game.tick
  if ok then
    force.unlock_space_location(location)
    config.tell(force, {"nomad-hive.intel-opened", config.loc_name(location)}, {sound_path = "utility/new_objective"})
  else
    config.tell(force, {"nomad-hive.intel-empty", config.loc_name(location)})
  end
  return true
end

-- Ist der Platz für eine Spur reserviert? (hive-sites free_slots)
function intel.is_reserved(slot) return reserved()[slot] ~= nil end

-- ===== Quellen =====

local function chance(p) return math.random() < p end

-- Hive-Schiff von `force` besiegt: abgefangener Funkspruch.
function intel.on_hive_defeated(force)
  if chance(config.INTEL.radio) then intel.add(force, "radio") end
end

-- Wrack geborgen (erstes Gebäude): Logbuch.
function intel.on_wreck(force)
  if chance(config.INTEL.wreck) then intel.add(force, "wreck") end
end

-- Sektor-Scan über einem Planeten ohne Kolonie-Fund: Spur an diesem Planeten.
function intel.on_scan(force, planet)
  if chance(config.INTEL.scan) then intel.add(force, "scan", {planet = planet}) end
end

-- Händler: Spur kaufen (einmal je Besuch und Force). Preis config.INTEL.trader_price aus dem Hub `inv`.
function intel.buy(force, inv)
  local price = config.INTEL.trader_price
  if inv.get_item_count(price.name) < price.count then return false, "price" end
  local slot, why = intel.add(force, "trader")
  if not slot then return false, why end
  inv.remove{name = price.name, count = price.count}
  return true
end

return intel
