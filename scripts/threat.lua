-- Angriffe nach Forschung (Wunsch des Users): Eine kritische Forschung macht die Hive aufmerksam.
-- Chat "Ein neues Hive-Schiff beginnt mit der Fertigung", Erinnerungen, nach dem Vorlauf kommt das Schiff
-- zum groessten Schiff der Force, das gerade im Orbit steht (sonst wartet es, bis eins haelt).
-- Ohne Nomad zaehlen Forschungen erst, wenn die Hive die Force entdeckt hat; vorher werden sie gemerkt.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")

local threat = {}

local function data()
  storage.threats = storage.threats or {}          -- Liste laufender Angriffe
  storage.threat_done = storage.threat_done or {}  -- force_index -> {tech = true}
  storage.threat_count = storage.threat_count or {} -- force_index -> Anzahl ausgeloester Angriffe
  storage.threat_waiting = storage.threat_waiting or {} -- force_index -> {tech, ...} vor der Entdeckung
  return storage
end

local function minutes_text(ticks)
  return tostring(math.max(1, math.floor(ticks / 3600 + 0.5)))
end

-- Angriff fuer `tech` der Force `force` einplanen.
local function schedule(force, tech)
  local trig = config.TRIGGERS[tech]
  local s = data()
  local count = s.threat_count[force.index] or 0
  local tier = trig.tier
  if not trig.fixed then tier = tier + math.floor(count / config.TIER_STEP_EVERY) end
  tier = math.min(tier, #config.TIERS)
  local kind = config.TIERS[tier]
  local prep = config.ticks(trig.prep * 3600)
  s.threat_count[force.index] = count + 1
  s.threats[#s.threats + 1] = {force = force.index, kind = kind, tech = tech, arrive = game.tick + prep,
    half = game.tick + math.floor(prep / 2), told_half = false, told_minute = prep <= 3600}
  force.print({"nomad-hive.threat-started", {"technology-name." .. tech}, {"nomad-hive-ship." .. kind},
    minutes_text(prep)})
  force.play_sound{path = "utility/alert_destroyed"}
end

function threat.on_research_finished(event)
  local tech = event.research
  if event.by_script or not (tech and config.TRIGGERS[tech.name]) then return end
  local force = tech.force
  if not ships.is_target_force(force) then return end
  local s = data()
  s.threat_done[force.index] = s.threat_done[force.index] or {}
  if s.threat_done[force.index][tech.name] then return end
  s.threat_done[force.index][tech.name] = true
  if ships.discovered(force) then
    schedule(force, tech.name)
  else
    s.threat_waiting[force.index] = s.threat_waiting[force.index] or {}
    table.insert(s.threat_waiting[force.index], tech.name)
  end
end

-- Groesstes Schiff der Force im Orbit (meiste Gebaeude).
local function target_platform(force)
  local best, size
  for _, p in pairs(force.platforms) do
    if p.valid and p.hub and p.space_location then
      local n = p.surface.count_entities_filtered{force = force}
      if not best or n > size then best, size = p, n end
    end
  end
  return best
end

-- Alle FIRE_TICKS: Erinnerungen, Ankunft, gemerkte Forschungen nach der Entdeckung.
function threat.tick()
  local s = data()
  for index, list in pairs(s.threat_waiting) do
    local force = game.forces[index]
    if force and ships.discovered(force) then
      for _, tech in pairs(list) do schedule(force, tech) end
      s.threat_waiting[index] = nil
    end
  end
  for i = #s.threats, 1, -1 do
    local t = s.threats[i]
    local force = game.forces[t.force]
    if not force then
      table.remove(s.threats, i)
    elseif game.tick >= t.arrive then
      local p = target_platform(force)
      if p then
        ships.spawn(t.kind, p.space_location.name, force)
        table.remove(s.threats, i)
      elseif not t.told_waiting then
        t.told_waiting = true
        force.print({"nomad-hive.threat-waiting", {"nomad-hive-ship." .. t.kind}})
      end
    else
      if not t.told_half and game.tick >= t.half then
        t.told_half = true
        force.print({"nomad-hive.threat-reminder", {"nomad-hive-ship." .. t.kind}, minutes_text(t.arrive - game.tick)})
      end
      if not t.told_minute and t.arrive - game.tick <= 3600 then
        t.told_minute = true
        force.print({"nomad-hive.threat-minute", {"nomad-hive-ship." .. t.kind}})
      end
    end
  end
end

-- Laufende Angriffe einer Force (fuer das Kampf-Fenster): Liste {kind, rest_ticks}.
function threat.pending(force)
  local list = {}
  for _, t in pairs(data().threats) do
    if t.force == force.index then list[#list + 1] = {kind = t.kind, rest = math.max(0, t.arrive - game.tick)} end
  end
  return list
end

-- Admin-Befehl /nh-skip: alle laufenden Countdowns auf 10 Sekunden.
function threat.skip()
  for _, t in pairs(data().threats) do
    t.arrive = math.min(t.arrive, game.tick + 600)
    t.told_half, t.told_minute = true, true
  end
end

-- Test: Angriff wie nach Forschung `tech` (ohne Pruefung, ob schon erlebt).
function threat.trigger(force, tech)
  if config.TRIGGERS[tech] then schedule(force, tech) return true end
  return false
end

return threat
