-- Verfolgung (User 2026-12-08): Fliegt ein Spielerschiff aus einem Kampf weg, nimmt das KI-Angreiferschiff mit
-- config.PURSUIT.chance die Verfolgung auf. Kommt das Spielerschiff an einem anderen Ort an, taucht der Verfolger
-- nach delay Sekunden dort auf (Plattform springt per space_location, wie beim Erzeugen) und greift über
-- combat.engage_all wieder mit Vorwarnung an. Schäden bleiben (dieselbe Plattform). Kehrt das Schiff an den alten
-- Ort zurück, endet die Verfolgung (der Verfolger ist ja noch dort). Nach give_up Minuten ohne Ankunft: Spur verloren.
local config = require("scripts.config")
local ships = require("scripts.hive-ships")

local pursuit = {}

local function cfg() return config.PURSUIT end
local function list()
  storage.nh_pursuit = storage.nh_pursuit or {}
  return storage.nh_pursuit
end
local function loc(p) return p and p.valid and p.space_location and p.space_location.name end
local function rnd(r) return type(r) == "table" and math.random(r[1], r[2]) or r end

-- Darf dieses Schiff verfolgen? (Angreifer, keine Station/Händler/Zivil/Wanderer, Hub steht, nicht schon auf Flucht)
local function can_chase(hive, entry)
  if not (entry and entry.attacker) or entry.station or entry.trader or entry.civil or entry.wanderer then return false end
  if not (hive.valid and hive.hub and hive.hub.valid) then return false end
  if storage.nh_hub_down and storage.nh_hub_down[hive.index] then return false end
  if ships.expired(entry) then return false end
  for _, rec in pairs(storage.nh_emg or {}) do
    if rec.hub == hive.hub and (rec.kind == "escape" or rec.kind == "ransom" or rec.kind == "surrender" or rec.kind == "scuttle") then
      return false
    end
  end
  return true
end

-- Aus combat: Kampf endete, weil `fled` den Ort `from` verlassen hat; `hive` blieb.
function pursuit.on_left(hive, fled, from)
  if not config.opt("pursuit") then return end
  if not (fled and fled.valid and ships.is_target_force(fled.force)) then return end
  local entry = ships.get(hive)
  if not can_chase(hive, entry) then return end
  if list()[hive.index] then return end  -- verfolgt schon jemanden
  local c = cfg()
  local chance = c.chance
  if storage.nh_rage and storage.nh_rage[hive.index] then chance = c.rage_chance end  -- Amok: verfolgt fast immer
  if entry.bounty then chance = c.bounty_chance end  -- Kopfgeldjäger lassen nicht locker
  if storage.nh_pursuit_always then chance = 1 end  -- Test (Remote pursuit_always)
  if math.random() >= chance then return end
  list()[hive.index] = {hive = hive, target = fled, from = from, until_tick = game.tick + c.give_up * 3600}
  config.tell(fled.force, {"nomad-hive.pursuit-start", hive.name})
end

local function arrive(rec)
  local hive, target = rec.hive, rec.target
  local entry = ships.get(hive)
  hive.space_location = rec.to
  hive.paused = true
  -- bleibt mindestens `stay` Minuten am neuen Ort
  local stay = game.tick + cfg().stay * 3600
  if entry and entry.ends_at and entry.ends_at < stay then entry.ends_at = stay end
  if entry then entry.pursued = (entry.pursued or 0) + 1 end
  config.tell(target.force, {"nomad-hive.pursuit-arrive", hive.name, config.loc_name(hive.space_location)})
end

-- Jede Sekunde aus combat.tick
function pursuit.tick()
  if not storage.nh_pursuit then return end
  for idx, rec in pairs(storage.nh_pursuit) do
    local hive, target = rec.hive, rec.target
    local entry = hive.valid and ships.get(hive)
    if not (target.valid and target.hub and entry and can_chase(hive, entry)) then
      storage.nh_pursuit[idx] = nil
    elseif loc(hive) ~= rec.from then
      storage.nh_pursuit[idx] = nil  -- Verfolger wurde anderweitig bewegt
    else
      local here = loc(target)
      if here == rec.from then
        storage.nh_pursuit[idx] = nil  -- zurückgekehrt: normaler Angriff am alten Ort
      elseif here then
        if rec.to ~= here then rec.to, rec.at = here, game.tick + rnd(cfg().delay) * 60 end
        if game.tick >= rec.at then
          storage.nh_pursuit[idx] = nil
          arrive(rec)
        end
      else
        rec.to, rec.at = nil, nil  -- unterwegs
        if game.tick >= rec.until_tick then
          storage.nh_pursuit[idx] = nil
          config.tell(target.force, {"nomad-hive.pursuit-lost", hive.name})
        end
      end
    end
  end
end

-- Remote/Test: laufende Verfolgungen
function pursuit.status()
  local out = {}
  for idx, rec in pairs(storage.nh_pursuit or {}) do
    out[#out + 1] = {hive = idx, target = rec.target.valid and rec.target.index or nil, from = rec.from, to = rec.to,
      in_s = rec.at and math.max(0, math.ceil((rec.at - game.tick) / 60)) or nil}
  end
  return out
end

return pursuit
