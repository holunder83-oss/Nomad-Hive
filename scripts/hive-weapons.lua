-- Hive-Waffen mit Selbstversorgung (User, 2026-12-04: „mach sie noch ein bisschen spezieller“):
--   Glutspeier (nh-hive-flamer) – Brennstoffkern füllt alle 5 s Leichtöl nach (nur wenn leer oder schon Leichtöl drin)
--   Erdbrecher (nh-hive-mortar) – lädt alle 15 s eine Mauerbrecher-Granate nach, bis 5 im Turm
-- Die Türme kommen über Bau-/Klon-Ereignisse in die Liste (control.lua), einmal nach Versionswechsel wird gesucht.

local hw = {}

hw.SELF_FED = {["nh-hive-flamer"] = true, ["nh-hive-mortar"] = true}
hw.NAMES = {"nh-hive-flamer", "nh-hive-mortar"}

local FUEL, FUEL_AMOUNT = "light-oil", 100
local SHELL, SHELL_MAX, SHELL_EVERY = "nh-breaker-shell", 5, 900

local function state()
  storage.nh_hive_weapons = storage.nh_hive_weapons or {list = {}}
  return storage.nh_hive_weapons
end

function hw.track(e)
  if not (e and e.valid and hw.SELF_FED[e.name]) then return end
  state().list[e.unit_number] = {entity = e, next_shell = game.tick + SHELL_EVERY}
end

function hw.on_built(event)
  hw.track(event.entity or event.destination)
end

-- Einmal nach Versionswechsel (on_configuration_changed): alle Oberflächen absuchen.
function hw.rescan()
  local s = state()
  for _, surface in pairs(game.surfaces) do
    for _, e in pairs(surface.find_entities_filtered{name = hw.NAMES}) do
      if not s.list[e.unit_number] then hw.track(e) end
    end
  end
end

-- Qualität (User, 2026-12-04): je Stufe lädt der Erdbrecher 20 % schneller nach, der Glutspeier hält 30 % mehr Öl vor.
local function qlevel(e) return (e.quality and e.quality.level) or 0 end

local function refuel(e)
  local want = FUEL_AMOUNT * (1 + 0.3 * qlevel(e))
  local ok, cur = pcall(e.get_fluid, 1)  -- 2.1: kein entity.fluidbox mehr
  if not ok then return end
  if cur and cur.name ~= FUEL then return end
  if cur and cur.amount >= want then return end
  pcall(e.insert_fluid, {name = FUEL, amount = want - (cur and cur.amount or 0)})
end

local function reload(w)
  if game.tick < w.next_shell then return end
  w.next_shell = game.tick + math.floor(SHELL_EVERY / (1 + 0.2 * qlevel(w.entity)))
  local inv = w.entity.get_inventory(defines.inventory.turret_ammo)
  if not inv then return end
  local have = 0
  for _, it in pairs(inv.get_contents()) do have = have + it.count end
  if have < SHELL_MAX then inv.insert{name = SHELL, count = 1} end
end

-- Alle 5 s (control.lua)
function hw.tick()
  local s = state()
  for id, w in pairs(s.list) do
    local e = w.entity
    if not e.valid then
      s.list[id] = nil
    elseif e.name == "nh-hive-flamer" then
      refuel(e)
    elseif e.name == "nh-hive-mortar" then
      reload(w)
    end
  end
end

return hw
