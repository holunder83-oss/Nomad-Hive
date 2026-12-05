-- Ruf bei Zivilen (Bauplan docs/plan-zivil-intel.md Stufe 2, User 2026-12-05: „sehr simpel“): ein Wert je Force,
-- −100 … +100, Start 0. Ziviles Schiff zerstört → kill, gerettet → rescue. Erholt sich von selbst Richtung 0.
-- Schlechter Ruf: Händler teurer, unter bounty_below kommen Kopfgeldjäger (scripts/civil.lua). Guter Ruf: kleiner
-- Rabatt beim Händler.

local config = require("scripts.config")

local rep = {}

local function data()
  storage.nh_rep = storage.nh_rep or {}
  return storage.nh_rep
end

function rep.get(force)
  return force and data()[force.index] or 0
end

function rep.add(force, delta)
  if not force then return 0 end
  local c = config.REPUTATION
  local v = math.max(c.min, math.min(c.max, rep.get(force) + delta))
  data()[force.index] = v
  return v
end

-- Preisfaktor beim Händler: schlechter Ruf bis × (1 + bad), guter bis × (1 − good).
function rep.price_factor(force)
  local c = config.REPUTATION
  local v = rep.get(force)
  if v < 0 then return 1 + c.price_bad * (-v / -c.min) end
  return 1 - c.price_good * (v / c.max)
end

-- Stufe für Anzeigen: "hated" (Kopfgeld) / "bad" / "neutral" / "good"
function rep.level(force)
  local v, c = rep.get(force), config.REPUTATION
  if v <= c.bounty_below then return "hated" end
  if v < -10 then return "bad" end
  if v > 10 then return "good" end
  return "neutral"
end

-- Zeile für Fenster: „Ruf bei Zivilen: +12 (gut)“
function rep.caption(force)
  local v = rep.get(force)
  return {"nomad-hive.rep-caption", (v > 0 and "+" or "") .. math.floor(v + 0.5), {"nomad-hive.rep-" .. rep.level(force)}}
end

-- Jede Minute (scripts/civil.lua): langsam Richtung 0.
function rep.tick()
  local c = config.REPUTATION
  local step = c.recover_per_hour / 60
  for i, v in pairs(data()) do
    if v > 0 then data()[i] = math.max(0, v - step) elseif v < 0 then data()[i] = math.min(0, v + step) end
  end
end

return rep
