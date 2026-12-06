-- Hive-Schwarm (Bauplan docs/plan-zivil-intel.md Stufe 5, User 2026-12-05): Ein Missions-Platz bleibt nicht ewig.
-- Ab Gründung läuft eine Frist (Einstellung nh-swarm-hours, Standard 10 h), Warnungen bei 60/10/1 min. Nach
-- erledigter Aufgabe kann man den Schwarm selbst rufen (Hive-Fenster, zwei Klicks) → kurze Vorwarnung.
-- Kommt der Schwarm: Hive-Einheiten fallen über die Oberfläche her und greifen alles an, nach SWARM.duration hebt
-- jeder gelandete T.H.U.D ab, übrige Figuren werden ins Schiff im Orbit geholt, dann wird die Oberfläche gelöscht
-- (hive-sites cleanup_tick über site.wipe). Bodenbeute wird dabei nicht geborgen (außer Einstellung nh-swarm-salvage).
-- Laufende Mission → endet als gescheitert (ohne Racheschiff). Kolonien und Mütter sind ausgenommen.
-- Ersetzt bei aktiver Einstellung das stille Aufräumen fertiger Plätze (hive-sites cleanup_tick).
-- Zustand am Platz: site.swarm_at (Tick), site.swarm_warned{min}, site.swarm {phase, until_tick, units}.

local config = require("scripts.config")
local troops = require("scripts.hive-troops")
local sites = require("scripts.hive-sites")
local ships = require("scripts.hive-ships")

local swarm = {}

local function on() return config.opt("swarm") end

local function hours() return config.opt("swarm-hours") or config.SWARM.after end

local function applies(parent, site)
  return site and site.role == "mission" and not sites.is_mother(parent) and not site.wiped
    and site.surface and site.surface.valid
end

local function forces_for(parent, site)
  local out = {}
  local loc = sites.location(parent)
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) then
      local here = false
      for _, p in pairs(f.players) do if p.physical_surface == site.surface then here = true end end
      if here or f.is_space_location_unlocked(loc) then out[#out + 1] = f end
    end
  end
  return out
end

local function tell_all(parent, site, msg, opts)
  for _, f in pairs(forces_for(parent, site)) do config.tell(f, msg, opts) end
end

-- Restzeit in Ticks (für Fenster/Leiste) oder nil.
function swarm.left(parent)
  local site = sites.get(parent)
  if not (on() and applies(parent, site) and site.swarm_at) or site.swarm then return nil end
  return math.max(0, site.swarm_at - game.tick)
end

-- Text „9 h 12 min“ / „4 min“ / „30 s“
function swarm.caption(ticks)
  local s = math.floor(ticks / 60)
  if s < 60 then return {"nomad-hive.swarm-sec", s} end
  local m = math.floor(s / 60)
  if m < 60 then return {"nomad-hive.swarm-min", m} end
  return {"nomad-hive.swarm-hmin", math.floor(m / 60), m % 60}
end

-- Schwarm rufen (Knopf, nach erledigter Aufgabe). Gibt "ok" oder einen Grund zurück.
function swarm.call(parent, force)
  local site = sites.get(parent)
  if not on() then return "off" end
  if not applies(parent, site) then return "none" end
  if not sites.finished(site) then return "running" end
  if site.swarm then return "coming" end
  local c = config.SWARM
  local delay = math.random(c.call_delay[1], c.call_delay[2]) * 60
  if site.swarm_at and site.swarm_at <= game.tick + delay then return "coming" end
  site.swarm_at = game.tick + delay
  site.swarm_warned = {}
  for _, m in pairs(c.warn) do if m * 3600 >= delay then site.swarm_warned[m] = true end end
  tell_all(parent, site, {"nomad-hive.swarm-called", config.loc_name(sites.location(parent)), math.floor(delay / 60)})
  return "ok"
end

-- ===== Ablauf =====

local function landed_hubs(surface)
  if not prototypes.entity["thud-landed-hub"] then return {} end
  local out = {}
  for _, e in pairs(surface.find_entities_filtered{name = "thud-landed-hub"}) do
    if ships.is_target_force(e.force) then out[#out + 1] = e end
  end
  return out
end

-- Wer ist am Boden? Figuren und T.H.U.D (Ziele des Schwarms)
local function anchors(surface)
  local out = {}
  for _, p in pairs(game.players) do
    if p.physical_surface == surface and p.character and p.character.valid then out[#out + 1] = p.character.position end
  end
  for _, h in pairs(landed_hubs(surface)) do out[#out + 1] = h.position end
  return out
end

local function arrive(parent, site)
  local c = config.SWARM
  local surface = site.surface
  local spots = anchors(surface)
  if #spots == 0 and site.base_at then spots = {site.base_at} end
  if #spots == 0 then spots = {{x = 0, y = 0}} end
  local units = {}
  for i = 1, c.units do
    local at = spots[(i - 1) % #spots + 1]
    local a, d = math.random() * 2 * math.pi, math.random(c.ring[1], c.ring[2])
    local pos = {x = at.x + math.cos(a) * d, y = at.y + math.sin(a) * d}
    local name = troops.pick(nil, (i % 3 == 0) and "drone" or "soldier")
    local p = surface.find_non_colliding_position(name, pos, 12, 1)
    local u = p and surface.create_entity{name = name, position = p, force = config.FORCE}
    if u then
      surface.create_entity{name = "big-explosion", position = p}
      u.commandable.set_command{type = defines.command.attack_area, destination = at, radius = 40,
        distraction = defines.distraction.by_anything}
      units[#units + 1] = u
    end
  end
  site.swarm = {phase = "attack", until_tick = game.tick + c.duration * 60, units = units}
  site.swarm_no_salvage = not config.opt("swarm-salvage")
  tell_all(parent, site, {"nomad-hive.swarm-arrived", config.loc_name(sites.location(parent)), c.duration},
    {sound_path = "utility/alert_destroyed"})
end

-- Schiff der Force im Orbit dieses Platzes (sonst irgendeins), für die Evakuierung
local function home_platform(force, location)
  local any
  for _, pf in pairs(force.platforms) do
    if pf.valid and pf.hub and pf.hub.valid then
      if pf.space_location and pf.space_location.name == location then return pf end
      any = any or pf
    end
  end
  return any
end

local function evacuate(parent, site)
  local surface = site.surface
  for _, h in pairs(landed_hubs(surface)) do
    pcall(remote.call, "thud", "take_off", h)
  end
  site.swarm.phase = "evac"
  site.swarm.until_tick = game.tick + config.SWARM.evac_wait * 60
  -- Mission läuft noch → gescheitert, sonst nur löschen
  if not sites.finished(site) then
    sites.abort(parent, nil, {swarm = true})
  end
  site.wipe = true
end

-- Wer nach dem Abheben noch unten steht, kommt aufs Schiff.
local function pull_up(parent, site)
  local surface = site.surface
  local loc = sites.location(parent)
  for _, p in pairs(game.players) do
    if p.physical_surface == surface then
      local pf = home_platform(p.force, loc)
      local target = pf and pf.surface or game.surfaces.nauvis
      local at = pf and pf.hub.position or p.force.get_spawn_position(target)
      local pos = target.find_non_colliding_position("character", at, 30, 1) or at
      if p.character and p.character.valid then
        p.teleport(pos, target)
      end
      p.print({"nomad-hive.swarm-pulled-up"})
    end
  end
end

local function step(parent, site)
  local c = config.SWARM
  local s = site.swarm
  if not s then
    if not site.swarm_at then
      -- ältere Plätze (vor dem Update) bekommen mindestens die erste Warnung
      site.swarm_at = math.max((site.founded_at or game.tick) + math.floor(hours() * 216000),
        game.tick + (c.warn[1] + 1) * 3600)
    end
    local left = site.swarm_at - game.tick
    site.swarm_warned = site.swarm_warned or {}
    for _, m in pairs(c.warn) do
      if left <= m * 3600 and not site.swarm_warned[m] then
        site.swarm_warned[m] = true
        if left > 0 then
          tell_all(parent, site, {"nomad-hive.swarm-warn", config.loc_name(sites.location(parent)), swarm.caption(left)},
            {sound_path = "utility/alert_destroyed"})
        end
      end
    end
    if left <= 0 then arrive(parent, site) end
  elseif s.phase == "attack" and game.tick >= s.until_tick then
    evacuate(parent, site)
  elseif s.phase == "evac" and game.tick >= s.until_tick then
    pull_up(parent, site)
    s.phase = "wipe"
  end
end

-- Alle 5 s (control.lua)
function swarm.tick()
  if not on() then return end
  for parent, site in pairs(storage.nh_sites or {}) do
    if applies(parent, site) then
      local ok, err = pcall(step, parent, site)
      if not ok then log("[nomad-hive] Schwarm " .. parent .. ": " .. tostring(err)) end
    end
  end
end

-- Test: Schwarm in `seconds` Sekunden (auch bei laufender Mission)
function swarm.now(parent, seconds)
  local site = sites.get(parent)
  if not site then return "none" end
  site.swarm_at = game.tick + math.floor((seconds or 0) * 60)
  site.swarm_warned = {}
  return "ok"
end

function swarm.status(parent)
  local site = sites.get(parent)
  if not site then return nil end
  local units = 0
  for _, u in pairs(site.swarm and site.swarm.units or {}) do if u.valid then units = units + 1 end end
  return {at = site.swarm_at, left = site.swarm_at and (site.swarm_at - game.tick), phase = site.swarm and site.swarm.phase,
    units = units, wiped = site.wiped, surface = site.surface and site.surface.valid}
end

return swarm
