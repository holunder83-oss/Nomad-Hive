-- Angriffe nach Forschung (Wunsch des Users): Eine kritische Forschung macht die Hive aufmerksam.
-- Chat "Ein neues Hive-Schiff beginnt mit der Fertigung", Erinnerungen, nach dem Vorlauf kommt das Schiff
-- zum groessten Schiff der Force, das gerade im Orbit steht (sonst wartet es, bis eins haelt).
-- Ohne Nomad zaehlen Forschungen erst, wenn die Hive die Force entdeckt hat; vorher werden sie gemerkt.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local sites = require("scripts.hive-sites")
local fleet = require("scripts.fleet")
local inv = require("scripts.invasions")
local skills = require("scripts.hive-skills")
local menace = require("scripts.menace")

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

-- Welcher Hive baut das Schiff? Der Hive des Planeten, an dem das groesste Schiff der Force gerade ist (auch
-- wenn es am Hive-Ort selbst steht), sonst der schwaechste noch lebende Hive (Reihenfolge config.HIVE_ORDER).
local function producer(force)
  local p = target_platform(force)
  local here = p and p.space_location and p.space_location.name
  here = here and (sites.parent_of(here) or here)
  if here and sites.alive(here) and not sites.is_mother(here) and not sites.is_mission(here) then return here end
  local col = here and sites.colony_at(sites.planet_of(here))
  if col then return col end
  -- Sonst eine der lebenden Mütter (User: „von den zwei Haupt-Hives kommen die Schiffe am Anfang“).
  -- Nur wache Mütter (gestaffeltes Aufwachen); schläft noch jede, baut die erste (Gleba, mild).
  local mothers, awake = sites.mothers(), {}
  for _, m in pairs(mothers) do if sites.awake(m) then awake[#awake + 1] = m end end
  if #awake > 0 then return awake[math.random(#awake)] end
  if #mothers > 0 then return mothers[1] end
  for _, parent in ipairs(config.HIVE_ORDER) do
    if sites.alive(parent) then return parent end
  end
end

-- Anzeigename einer Schiffsart (Arten ohne Eintrag, z. B. sw-*, zeigen ihren internen Namen).
function threat.ship_name(kind)
  local def = config.SHIPS[kind]
  return {"?", {"nomad-hive-ship." .. kind}, def and def.title or kind}
end
local ship_name = threat.ship_name

-- Stufen extra für Schiffe dieses Hives (Mütter: prod_bonus, sonst tier_bonus). Eine Mutter, die die Force noch
-- nicht aufgedeckt hat, baut mild (0) – sonst schickte der Haupt-Hive schon am Anfang Kriegsschiffe.
local function prod_bonus(parent, force)
  local def = config.SITES[parent] or config.SITES[sites.planet_of(parent)] or {}
  if force and sites.is_mother(parent) and not force.is_space_location_unlocked(sites.location(parent)) then
    return 0
  end
  -- Bedrohung der angegriffenen Force (User 2026-12-06)
  return (def.prod_bonus or def.tier_bonus or 0) + config.colony_age_bonus(parent) + (force and menace.hive_tiers(force) or 0)
end

-- Name eines Hives in Meldungen: Mütter mit ihrem Ortsnamen, Kolonien „Hive (Nauvis 2)“.
local function hive_name(parent)
  if sites.is_mother(parent) then return config.loc_name(sites.location(parent)) end
  return {"nomad-hive.colony-at", config.loc_name(sites.location(parent))}
end

local function add_threat(force, t, prep)
  t.force = force.index
  t.arrive = game.tick + prep
  t.half = game.tick + math.floor(prep / 2)
  t.told_half = false
  t.told_minute = prep <= 3600
  local s = data()
  s.threats[#s.threats + 1] = t
end

-- Invasion einplanen: `kind` ist das Schiff (crash/landing) bzw. die Rueckfall-Art, wenn keine Landung geht.
local function schedule_invasion(force, invasion, hive, kind, prep, tech, idle, planet)
  planet = planet or hive
  local shown = invasion == "pods" and "nh-pods" or kind
  prep = math.floor(prep * config.INVASION.prep_factor)
  add_threat(force, {kind = kind, shown = shown, hive = hive, invasion = invasion, planet = planet, tech = tech,
    idle = idle}, prep)
  config.tell(force, {"nomad-hive.threat-invasion", hive_name(hive), config.loc_name(planet),
    {"nomad-hive.invasion-kind-" .. invasion}, minutes_text(prep)})
  force.play_sound{path = "utility/alert_destroyed"}
end

-- Name einer Forschung (Stufen-Forschungen wie „…-3“ haben keinen eigenen Locale-Schlüssel).
local function tech_name(tech)
  local p = prototypes.technology[tech]
  return p and p.localised_name or tech
end

-- Angriff fuer `tech` der Force `force` einplanen.
local function schedule(force, tech)
  local trig = config.TRIGGERS[tech]
  local s = data()
  -- Einstellungen: Invasionen aus → stattdessen ein Schiff; Schiffs-Angriffe aus → nichts.
  if trig.invasion and config.opt("invasions") then
    local planet = inv.target_planet(force)
    -- Kolonie auf dem Planeten greift selbst an, sonst die erste lebende Mutter.
    local hive = planet and (sites.colony_at(planet) or sites.mothers()[1])
    if planet and hive then
      local count = s.threat_count[force.index] or 0
      s.threat_count[force.index] = count + 1
      local tier = config.tier(trig.tier + math.floor(count / config.TIER_STEP_EVERY) + prod_bonus(hive, force))
      schedule_invasion(force, trig.invasion, hive, config.resolve(config.TIERS[tier]), config.ticks(trig.prep * 3600), tech, nil, planet)
      return
    end
  end
  if not config.opt("ship-attacks") then return end
  local hive = producer(force)
  if not hive then
    config.tell(force, {"nomad-hive.threat-no-hive", tech_name(tech)})
    return
  end
  local count = s.threat_count[force.index] or 0
  local tier = trig.tier
  if not trig.fixed then
    tier = tier + math.floor(count / config.TIER_STEP_EVERY) + prod_bonus(hive, force)
  end
  tier = config.tier(tier)
  local kind = config.resolve(config.TIERS[tier])
  local prep = config.ticks(trig.prep * 3600)
  s.threat_count[force.index] = count + 1
  s.threats[#s.threats + 1] = {force = force.index, kind = kind, tech = tech, hive = hive, arrive = game.tick + prep,
    half = game.tick + math.floor(prep / 2), told_half = false, told_minute = prep <= 3600}
  config.tell(force, {"nomad-hive.threat-started", tech_name(tech), ship_name(kind),
    minutes_text(prep), hive_name(hive)})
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

-- Schiff einer Force an diesem Planeten oder am Hive-Ort davor (fuer die eigene Fertigung eines Hives).
local function platform_near(force, parent)
  local best, size
  for _, loc in pairs{sites.planet_of(parent), sites.location(parent)} do
    if prototypes.space_location[loc] then
      for _, p in pairs(force.get_space_platforms(loc)) do
        if p.valid and p.hub then
          local n = p.surface.count_entities_filtered{force = force}
          if not best or n > size then best, size = p, n end
        end
      end
    end
  end
  return best
end

local function rand_minutes(range) return math.random(range[1], range[2]) * 3600 end

-- Eigene Fertigung (Wunsch des Users): Jeder lebende Hive baut von sich aus Schiffe, sobald er die Force kennt
-- (entdeckt, Startkampf vorbei) und sie ihn aufgedeckt hat oder ein Schiff an seinem Planeten hat. Immer nur eins
-- zur Zeit; nach der Ankunft eine Pause. Je laenger er aktiv ist, desto staerker die Schiffe.
local function idle_tick()
  storage.nh_idle = storage.nh_idle or {}
  local cfg = config.IDLE
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) and ships.discovered(force) and storage.start_fight
      and storage.start_fight[force.index] then
      local per = storage.nh_idle[force.index] or {}
      storage.nh_idle[force.index] = per
      for _, parent in ipairs(sites.producers()) do
        do
          local st = per[parent]
          if not st then
            local location = sites.location(parent)
            if sites.is_mother(parent) or force.is_space_location_unlocked(location) or platform_near(force, parent) then
              local bonus = prod_bonus(parent, force)
              st = {since = game.tick,
                next_at = game.tick + math.floor(config.often(config.ticks(rand_minutes(cfg.first))) * (1 - cfg.faster * bonus))}
              per[parent] = st
            end
          end
          if st and not st.busy and game.tick >= st.next_at then
            local bonus = prod_bonus(parent, force)
            local age = math.min(cfg.age_max, math.floor((game.tick - st.since) / config.ticks(cfg.age_step)))
            local tier = config.tier(1 + bonus + age)
            local kind = config.resolve(config.TIERS[tier])
            local prep = math.floor(config.ticks(rand_minutes(cfg.prep)) * skills.build_mult())
            local icfg = config.INVASION
            -- Kolonien und der Gleba-Hive greifen ihren eigenen Planeten an, der Haupt-Hive den mit den meisten Gebäuden.
            local pl = sites.planet_of(parent)
            local target = (game.planets[pl] and pl ~= "prime") and pl or inv.target_planet(force)
            local n = (st.n or 0) + 1
            local invade = n % icfg.every_nth == 0 and target and config.opt("invasions")
              and inv.ground_count(force, target) >= icfg.min_buildings
            if not invade and not config.opt("ship-attacks") then
              -- Einstellungen: diese Fertigung fällt aus, nächster Versuch nach der üblichen Pause.
              st.next_at = game.tick + config.often(config.ticks(rand_minutes(cfg.pause)))
            else
            st.busy = true
            st.n = n
            if invade then
              local kinds = icfg.kinds[math.min(bonus, 2)]
              schedule_invasion(force, kinds[math.random(#kinds)], parent, kind, prep, nil, true, target)
            else
              add_threat(force, {kind = kind, idle = true, hive = parent, quiet = not force.is_space_location_unlocked(sites.location(parent))}, prep)
              -- Unbekannte Hives bauen leise (nur im Kampf-Fenster); bekannte melden sich.
              if force.is_space_location_unlocked(sites.location(parent)) then
                config.tell(force, {"nomad-hive.threat-idle-started", hive_name(parent), ship_name(kind), minutes_text(prep)})
                force.play_sound{path = "utility/alert_destroyed"}
              end
            end
            end
          end
        end
      end
    end
  end
end

-- Eigene Fertigung fertig oder abgebrochen: Pause bis zur naechsten.
local function idle_done(t)
  local per = storage.nh_idle and storage.nh_idle[t.force]
  local st = per and per[t.hive]
  if not st then return end
  st.busy = false
  local bonus = ((config.SITES[t.hive] or {}).tier_bonus or 0) + config.colony_age_bonus(t.hive)
  st.next_at = game.tick + math.floor(config.often(config.ticks(rand_minutes(config.IDLE.pause))) * (1 - config.IDLE.faster * bonus) * skills.build_mult())
end

-- Alle FIRE_TICKS: Erinnerungen, Ankunft, gemerkte Forschungen nach der Entdeckung.
function threat.tick()
  if game.tick % 600 == 0 then idle_tick() end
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
    elseif t.hive and not sites.alive(t.hive) then
      -- Hive zerstoert: was dort in Fertigung war, kommt nie.
      config.tell(force, {"nomad-hive.threat-cancelled", ship_name(t.shown or t.kind), hive_name(t.hive)})
      table.remove(s.threats, i)
    elseif t.invasion and game.tick >= t.arrive then
      if inv.start(force, t) then
        table.remove(s.threats, i)
        if t.idle then idle_done(t) end
      else
        -- Kein Landeplatz: wird ein normaler Angriff aufs Schiff.
        t.invasion, t.shown = nil, nil
      end
    elseif game.tick >= t.arrive then
      local p = (t.near and platform_near(force, t.near)) or (t.idle and platform_near(force, t.hive))
        or target_platform(force)
      if p then
        fleet.spawn(t.kind, p.space_location.name, force, {}, {})  -- als Verband (scripts/fleet.lua)
        table.remove(s.threats, i)
        if t.idle then idle_done(t) end
      elseif not t.told_waiting then
        t.told_waiting = true
        config.tell(force, {"nomad-hive.threat-waiting", ship_name(t.shown or t.kind)})
      end
    else
      if not t.told_half and game.tick >= t.half then
        t.told_half = true
        if not t.quiet then config.tell(force, {"nomad-hive.threat-reminder", ship_name(t.shown or t.kind), minutes_text(t.arrive - game.tick)}) end
      end
      if not t.told_minute and t.arrive - game.tick <= 3600 then
        t.told_minute = true
        config.tell(force, {"nomad-hive.threat-minute", ship_name(t.shown or t.kind)})
      end
    end
  end
end

-- Laufende Angriffe einer Force (fuer das Kampf-Fenster): Liste {kind, rest_ticks}.
function threat.pending(force)
  local list = {}
  for _, t in pairs(data().threats) do
    if t.force == force.index then
      list[#list + 1] = {kind = t.shown or t.kind, hive = t.hive, idle = t.idle, invasion = t.invasion,
        rest = math.max(0, t.arrive - game.tick)}
    end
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

-- Mission abgebrochen (User, 2026-12-03: „Hive rächt sich“): Ein Hive-Schiff passend zur Missions-Stufe kommt nach
-- kurzem Vorlauf (config.MISSION.revenge) zum Schiff am Missions-Planeten, sonst zum größten Schiff.
function threat.revenge(force, mission_tier, parent)
  local hive = producer(force) or sites.mothers()[1]
  local cfg = config.MISSION.revenge
  local tier = math.max(1, math.min(#config.TIERS, cfg.tier_base + math.floor((mission_tier or 0) * cfg.tier_per)))
  local kind = config.resolve(config.TIERS[tier])
  if not kind then return end
  local prep = config.ticks(cfg.prep * 3600)
  add_threat(force, {kind = kind, hive = hive, near = parent}, prep)
  config.tell(force, {"nomad-hive.mission-revenge", ship_name(kind), minutes_text(prep)})
  force.play_sound{path = "utility/alert_destroyed"}
end
sites.on_abort = threat.revenge

-- Test: Angriff wie nach Forschung `tech` (ohne Pruefung, ob schon erlebt).
function threat.trigger(force, tech)
  if config.TRIGGERS[tech] then schedule(force, tech) return true end
  return false
end

return threat
