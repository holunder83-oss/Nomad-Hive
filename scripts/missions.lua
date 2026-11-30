-- Mehrstufige Missionen (User, 2026-11-30: „Missionen dürfen mehr als einen Schiffs- und einen Landkampf haben“).
-- Eine Mission (Hive-Signal auf einem Platz, Basis aus dem Generator mit `mission = <art>`) läuft in Phasen. Jede
-- Phase hat Ziele, die alle erfüllt sein müssen; danach kommt die nächste Phase (Meldung, Phasen-Beute).
-- Ziele:
--   orbit  Hive-Schiffe im Orbit besiegen. "@station" = eigene Wachstation (steht schon), "@type" = Wachstation einer
--          anderen Mission gleicher Art, sonst Liste für config.resolve ("class:frigate"). `delay` Minuten nach
--          Phasenbeginn (Zeitraffer gilt), dann als Station (bleibt bis besiegt).
--   kill   alle Gebäude mit diesen Namen in der Hauptbasis zerstören (Fortschritt x/y; einmal erfüllt bleibt erfüllt,
--          auch wenn die Baudrohnen nachbauen).
--   camps  Außenposten rund um die Basis (beim Öffnen gebaut, kleine Kolonie-Basen des Geländes) ausschalten.
--   hold   Minuten mit eigenen Leuten/gelandetem Hub auf dem Boden des Orts aushalten (die Basis schickt Wellen).
--   base   Basis ganz zerstören (alle Geschütze, Kasernen, Hangars, Depots, auch die der Außenposten).
--   seize  Hive-Tresor in der Basis einnehmen (User, 2026-11-30: Hive-Waffen nur als Fund): eigene Leute (Truppen,
--          Figur, besetzte Fahrzeuge) in SEIZE.near Feldern, keine Hive-Einheit/kein Geschütz in SEIZE.clear
--          Feldern → Fortschritt; nach `seconds` gehört der Tresor (Inhalt `vault`) dem Spieler. Zählt immer.
-- Ziele am Boden zählen auch vor ihrer Phase (wer früher zerstört, ist schneller). Ist alles erfüllt: Missions-Beute
-- (config.MISSION.loot + Entwurf `loot`), Ort wird gesperrt, nach der Sperrzeit wieder frei.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")

local missions = {}
missions.sites = nil  -- von hive-sites gesetzt (lay_base, location, Rückruf ohne Kreis-require)

local DEFENDERS = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}
local SEIZE = {near = 10, clear = 14, seconds = 45}
local TROOPS = {"unit", "character", "car", "spider-vehicle"}
local SPAWNERS = {"nh-barracks", "nh-hangar", "nh-vehicle-depot"}

-- Phasen je Missions-Art. Phasen-Namen/Texte: Locale [nomad-hive-mphase] <art>-<n>, Ziele [nomad-hive-mobj].
-- loot = Beute beim Abschluss der Phase (in den Hub eines eigenen Schiffs im Orbit, sonst auf den Boden).
missions.TYPES = {
  werft = {
    icon = "item/cargo-bay",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "halls", names = {"assembling-machine-3", "chemical-plant"}}, {k = "camps", n = 1},
      loot = {{"low-density-structure", 20}}},
    {{k = "seize", label = "plans", vault = {{"nh-hive-gatling", 4}, {"nh-hive-data", 20}}}},
    {{k = "base"}},
    {{k = "orbit", label = "hull", ships = {"class:frigate", "@type"}, delay = 2}, loot = {{"nh-hive-core", 15}}},
  },
  artillerie = {
    icon = "item/artillery-shell",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "guns", names = {"nh-breaker-mortar", "railgun-turret"}}, loot = {{"explosives", 50}}},
    {{k = "hold", minutes = 3}},
    {{k = "base"}},
  },
  labor = {
    icon = "item/lab",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"@type", "class:corvette"}, delay = 4}},
    {{k = "kill", label = "labs", names = {"lab"}}, loot = {{"nh-hive-data", 20}}},
    {{k = "seize", label = "archive", vault = {{"nh-hive-data", 40}, {"nh-hive-laser", 2}}}},
    {{k = "base"}},
    {{k = "orbit", label = "flee", ships = {"class:corvette"}, delay = 1}, loot = {{"nh-hive-data", 30}}},
  },
  depot = {
    icon = "item/tank",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 2}, loot = {{"engine-unit", 20}}},
    {{k = "kill", label = "depots", names = {"nh-vehicle-depot"}}, loot = {{"steel-plate", 100}}},
    {{k = "seize", label = "armory", vault = {{"nh-hive-gatling", 6}, {"nh-hive-laser", 2}}}},
    {{k = "base"}},
  },
  brut = {
    icon = "entity/nh-barracks",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "hold", minutes = 4}, loot = {{"nh-hive-core", 10}}},
    {{k = "kill", label = "brood", names = {"nh-barracks", "nh-hangar"}}},
    {{k = "base"}},
  },
  schild = {
    icon = "item/nh-shield-generator",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "power", names = {"steam-turbine", "steam-engine", "fusion-generator"}},
      loot = {{"battery", 50}}},
    {{k = "kill", label = "shields", names = {"nh-shield-generator", "shield-generators-generator",
      "shield-generators-generator-advanced", "shield-generators-generator-elite", "shield-generators-generator-ultimate"}}},
    {{k = "base"}},
  },
  kraftwerk = {
    icon = "item/nuclear-reactor",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:corvette"}, delay = 3}},
    {{k = "kill", label = "reactors", names = {"nuclear-reactor", "fusion-reactor", "boiler"}},
      loot = {{"uranium-fuel-cell", 10}}},
    {{k = "base"}},
  },
  schmelze = {
    icon = "item/electric-furnace",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 2}, loot = {{"iron-plate", 200}}},
    {{k = "kill", label = "furnaces", names = {"electric-furnace"}}, loot = {{"copper-plate", 200}}},
    {{k = "base"}},
  },
  horchposten = {
    icon = "item/radar",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "radars", names = {"radar"}}, loot = {{"nh-hive-data", 15}}},
    {{k = "base"}},
    {{k = "orbit", label = "alarm", ships = {"@type", "class:frigate"}, delay = 2},
      {k = "orbit", label = "alarm", ships = {"class:corvette"}, delay = 3}, loot = {{"nh-hive-core", 20}}},
  },
  bunker = {
    icon = "item/stone-wall",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"@type", "class:corvette"}, delay = 5}},
    {{k = "hold", minutes = 3}, {k = "camps", n = 1}},
    {{k = "seize", label = "command", vault = {{"nh-hive-laser", 4}, {"nh-hive-data", 30}}}},
    {{k = "base"}},
    {{k = "orbit", label = "flagship", ships = {"class:destroyer", "class:frigate"}, delay = 2},
      loot = {{"low-density-structure", 30}, {"nh-hive-core", 20}}},
  },
}

local function location(parent) return "nh-hive-" .. parent end

local function forces()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

local function tell(msg, sound)
  for _, f in pairs(forces()) do
    f.print(msg)
    if sound then f.play_sound{path = sound} end
  end
end

-- Name der Mission (Locale aus dem Generator) für Meldungen.
local function title(site) return {"nomad-hive-mission." .. site.base_kind} end

-- Beute: in den Hub eines eigenen Schiffs im Orbit, sonst auf den Boden in der Basis-Mitte.
local function deliver(parent, site, list)
  local items = {}
  for _, it in pairs(list or {}) do
    local name, count = it.name or it[1], it.count or it[2]
    if prototypes.item[name] then items[#items + 1] = {name = name, count = count} end
  end
  if #items == 0 then return end
  for _, f in pairs(forces()) do
    for _, p in pairs(f.get_space_platforms(location(parent))) do
      local inv = p.valid and p.hub and p.hub.get_inventory(defines.inventory.hub_main)
      if inv then
        for _, it in pairs(items) do
          local n = inv.insert(it)
          if n < it.count and site.surface and site.surface.valid then
            site.surface.spill_item_stack{position = site.base_at, stack = {name = it.name, count = it.count - n},
              enable_looted = true, allow_belts = false}
          end
        end
        return "hub"
      end
    end
  end
  if site.surface and site.surface.valid and site.base_at then
    for _, it in pairs(items) do
      site.surface.spill_item_stack{position = site.base_at, stack = it, enable_looted = true, allow_belts = false}
    end
    return "ground"
  end
end

-- Schiffsart für ein orbit-Ziel.
local function ship_kind(site, list)
  for _, e in ipairs(list) do
    if e == "@station" then return nil end
    if e == "@type" then
      local pool = {}
      local own = config.SHIPS[site.base_kind] and config.SHIPS[site.base_kind].station
      for name, def in pairs(config.SHIPS) do
        if def.class == "mission" and def.mission == site.mission.type and name ~= own then pool[#pool + 1] = name end
      end
      table.sort(pool)
      if #pool > 0 then return pool[math.random(#pool)] end
    else
      local r = config.resolve(e)
      if r then return r end
    end
  end
end

-- Gebäude mit diesen Namen in der Hauptbasis (ohne Außenposten).
local function count_in_base(site, names)
  local s = site.surface
  if not (s and s.valid and site.base_at) then return 0 end
  local r = (site.no_land or 60)
  local present = {}
  for _, n in pairs(names) do if prototypes.entity[n] then present[#present + 1] = n end end
  if #present == 0 then return 0 end
  return s.count_entities_filtered{name = present, force = config.FORCE,
    area = {{site.base_at.x - r, site.base_at.y - r}, {site.base_at.x + r, site.base_at.y + r}}}
end

local function camp_alive(site, camp)
  local s = site.surface
  if not (s and s.valid) then return false end
  local r = camp.r
  local area = {{camp.x - r, camp.y - r}, {camp.x + r, camp.y + r}}
  return s.count_entities_filtered{type = DEFENDERS, force = config.FORCE, area = area}
    + s.count_entities_filtered{name = SPAWNERS, force = config.FORCE, area = area} > 0
end

-- Eigene Leute am Boden des Orts? (Figur, gelandeter T.H.U.D-Hub oder Gebäude in der Nähe der Basis)
local function present(site)
  local s = site.surface
  if not (s and s.valid) then return false end
  for _, f in pairs(forces()) do
    if s.count_entities_filtered{force = f, type = {"character", "unit"}, limit = 1} > 0 then return true end
    if prototypes.entity["thud-landed-hub"] and s.count_entities_filtered{force = f, name = "thud-landed-hub", limit = 1} > 0 then
      return true
    end
  end
  return false
end

-- Außenposten bauen: kleine Kolonie-Basen des Geländes im Ring um die Basis.
local function build_camps(parent, site, n)
  local look = config.LOOK[parent] or missions.sites.planet_of(parent)
  local pool = {}
  for name, def in pairs(config.SHIPS) do
    if def.class == "base" and def.role == "colony" and (not def.planet or def.planet == look) then pool[#pool + 1] = name end
  end
  table.sort(pool)
  site.mission.camps = site.mission.camps or {}
  if #pool == 0 then return end
  local a0 = math.random() * 2 * math.pi
  for i = 1, n do
    local kind = pool[math.random(#pool)]
    local def = config.SHIPS[kind]
    local ext = ships.extent(def)
    local d = (site.no_land or 60) + 60 + ext
    local a = a0 + (i - 1) / n * 2 * math.pi
    local at = {x = math.floor(site.base_at.x + math.cos(a) * d), y = math.floor(site.base_at.y + math.sin(a) * d)}
    local ok, err = pcall(missions.sites.lay_base, site.surface, def, at)
    if ok then
      local c = site.surface.find_non_colliding_position("nh-barracks", at, ext + 8, 1)
      if c then site.surface.create_entity{name = "nh-barracks", position = c, force = config.FORCE} end
      table.insert(site.mission.camps, {x = at.x, y = at.y, r = ext + 6, kind = kind})
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(location(parent)) then
          f.add_chart_tag(site.surface, {position = at, icon = {type = "virtual", name = "signal-red"},
            text = "Hive"})
        end
      end
    else
      log("[nomad-hive] Außenposten nicht gebaut: " .. tostring(err))
    end
  end
end

-- Hive-Tresor in die Basis stellen (Inhalt = vault des Ziels), auf der Karte markieren.
local function place_vault(parent, site, obj, o)
  local s = site.surface
  if not (s and s.valid and site.base_at) then return end
  local at = {site.base_at.x, site.base_at.y + 7}
  local pos = s.find_non_colliding_position("nh-hive-vault", at, 30, 1)
  local v = pos and s.create_entity{name = "nh-hive-vault", position = pos, force = config.FORCE}
  if not v then return end
  v.destructible = false
  v.minable_flag = false
  local inv = v.get_inventory(defines.inventory.chest)
  for _, it in pairs(obj.vault or {}) do
    if prototypes.item[it[1]] then inv.insert{name = it[1], count = it[2]} end
  end
  o.vault, o.have = v, 0
  for _, f in pairs(forces()) do
    if f.is_space_location_unlocked(location(parent)) then
      o.tag = f.add_chart_tag(s, {position = v.position, icon = {type = "item", name = "nh-hive-gatling"},
        text = "Hive-Tresor"})
    end
  end
end

-- Einnehmen: eigene Leute nah dran, keine Hive-Verteidiger in der Nähe.
local function seize_step(site, o)
  local v = o.vault
  if not (v and v.valid) then return true end
  local s, p = v.surface, v.position
  local mine
  for _, f in pairs(forces()) do
    for _, e in pairs(s.find_entities_filtered{position = p, radius = SEIZE.near, force = f, type = TROOPS, limit = 20}) do
      if (e.type ~= "car" and e.type ~= "spider-vehicle") or e.get_driver() or e.get_passenger() then mine = f break end
    end
    if mine then break end
  end
  o.contested = nil
  if not mine then return false end
  local foes = s.count_entities_filtered{position = p, radius = SEIZE.clear, force = config.FORCE,
    type = {"unit", "ammo-turret", "electric-turret", "fluid-turret", "car", "spider-vehicle"}, limit = 1}
  if foes > 0 then o.contested = true return false end
  o.have = (o.have or 0) + 300
  if o.have < SEIZE.seconds * 60 then return false end
  v.force = mine
  v.destructible = true
  v.minable_flag = false
  mine.print({"nomad-hive.mission-vault-taken", string.format("[gps=%d,%d,%s]", p.x, p.y, s.name)})
  mine.play_sound{path = "utility/research_completed"}
  if o.tag and o.tag.valid then o.tag.destroy() end
  return true
end

-- Ziele der aktuellen Phase anlegen (Zeitpunkte, Zählstände).
local function begin_phase(parent, site)
  local m = site.mission
  local phase = missions.TYPES[m.type][m.phase]
  if not phase then return end
  m.state[m.phase] = m.state[m.phase] or {}
  local st = m.state[m.phase]
  st.started = game.tick
  for i, obj in ipairs(phase) do
    local o = st[i] or {}
    st[i] = o
    if obj.k == "orbit" then
      if obj.ships[1] == "@station" then
        o.platforms = {site.station}
        o.spawned = true
      else
        o.spawn_at = game.tick + config.ticks((obj.delay or 0) * 3600)
        o.platforms = {}
      end
    elseif obj.k == "kill" then
      o.total = o.total or math.max(m.kill_totals[obj.label or i] or 0, count_in_base(site, obj.names))
      if o.total == 0 then o.done = true end
    elseif obj.k == "hold" then
      o.have = o.have or 0
    end
  end
end

-- Mission starten (nach dem Gründen des Orts). def.mission = Art.
function missions.start(parent, site)
  local def = config.SHIPS[site.base_kind or ""]
  if not (def and def.mission and missions.TYPES[def.mission]) or site.mission then return end
  site.mission = {type = def.mission, phase = 1, state = {}, started = game.tick, kill_totals = {}}
  -- Zählstände der Gebäude-Ziele beim Öffnen merken (die Drohnen bauen nach, das Ziel bleibt die Anfangszahl).
  for _, phase in ipairs(missions.TYPES[def.mission]) do
    for i, obj in ipairs(phase) do
      if obj.k == "kill" then site.mission.kill_totals[obj.label or i] = count_in_base(site, obj.names) end
    end
  end
  local n = 0
  for _, phase in ipairs(missions.TYPES[def.mission]) do
    for _, obj in ipairs(phase) do if obj.k == "camps" then n = n + obj.n end end
  end
  if n > 0 and site.surface and site.surface.valid then build_camps(parent, site, n) end
  -- Tresore gleich beim Öffnen (Ziel zählt schon vor seiner Phase).
  for idx, phase in ipairs(missions.TYPES[def.mission]) do
    for i, obj in ipairs(phase) do
      if obj.k == "seize" then
        site.mission.state[idx] = site.mission.state[idx] or {}
        site.mission.state[idx][i] = site.mission.state[idx][i] or {}
        place_vault(parent, site, obj, site.mission.state[idx][i])
      end
    end
  end
  begin_phase(parent, site)
end

-- Erfüllt? (aktualisiert Zählstände für das Fenster)
local function check(parent, site, obj, o, active)
  if o.done then return true end
  local m = site.mission
  if obj.k == "orbit" then
    if not active then return false end
    if not o.spawned then
      if game.tick < (o.spawn_at or 0) then return false end
      o.spawned = true
      local count = obj.count or 1
      for _ = 1, count do
        local kind = ship_kind(site, obj.ships)
        local p = kind and ships.spawn(kind, location(parent), nil,
          {station = true, name = "Hive " .. (config.SHIPS[kind].title or kind), loot = {}})
        if p then o.platforms[#o.platforms + 1] = p end
      end
      if #o.platforms > 0 then
        tell({"nomad-hive.mission-ships-arrived", title(site), {"space-location-name." .. location(parent)}},
          "utility/alert_destroyed")
      end
    end
    for _, p in pairs(o.platforms or {}) do
      if p and p.valid and ships.data()[p.index] then return false end
    end
    o.done = true
  elseif obj.k == "kill" then
    o.left = count_in_base(site, obj.names)
    if o.left == 0 or site.destroyed then o.done = true end
  elseif obj.k == "camps" then
    local alive = 0
    for _, c in pairs(m.camps or {}) do if camp_alive(site, c) then alive = alive + 1 end end
    o.alive = alive
    o.total = #(m.camps or {})
    if alive == 0 or site.destroyed then o.done = true end
  elseif obj.k == "hold" then
    if not active then return false end
    if present(site) then o.have = (o.have or 0) + 300 end
    if o.have >= config.ticks(obj.minutes * 3600) then o.done = true end
  elseif obj.k == "base" then
    if site.destroyed then o.done = true end
  elseif obj.k == "seize" then
    if seize_step(site, o) then o.done = true end
  end
  return o.done == true
end

local function finish(parent, site)
  local m = site.mission
  m.done = game.tick
  local def = config.SHIPS[site.base_kind] or {}
  local list = {}
  for _, it in pairs(config.MISSION.loot) do list[#list + 1] = it end
  for _, it in pairs(def.loot or {}) do list[#list + 1] = it end
  deliver(parent, site, list)
  tell({"nomad-hive.mission-complete", title(site)}, "utility/game_won")
  site.lock_pending = true
  site.free_at = game.tick + config.ticks(config.MISSION.cooldown)
  storage.nh_mission_log = storage.nh_mission_log or {}
  table.insert(storage.nh_mission_log, 1, {kind = site.base_kind, parent = parent, done = game.tick,
    took = game.tick - (m.started or game.tick), loot = list})
  while #storage.nh_mission_log > 12 do table.remove(storage.nh_mission_log) end
end

-- Alle 5 s (aus sites.tick) je Missions-Ort.
function missions.tick(parent, site)
  local m = site.mission
  if not m or m.done then return end
  local phases = missions.TYPES[m.type]
  -- Ziele aller Phasen prüfen (Boden zählt auch vorher), die aktuelle entscheidet.
  for idx, phase in ipairs(phases) do
    m.state[idx] = m.state[idx] or {}
    for i, obj in ipairs(phase) do
      m.state[idx][i] = m.state[idx][i] or {}
      if idx >= m.phase and obj.k ~= "orbit" and obj.k ~= "hold" then check(parent, site, obj, m.state[idx][i], false) end
    end
  end
  local phase = phases[m.phase]
  local all = true
  for i, obj in ipairs(phase) do
    if not check(parent, site, obj, m.state[m.phase][i], true) then all = false end
  end
  if not all then return end
  deliver(parent, site, phase.loot)
  tell({"nomad-hive.mission-phase-done", title(site), {"nomad-hive-mphase." .. m.type .. "-" .. m.phase}},
    "utility/new_objective")
  m.phase = m.phase + 1
  if m.phase > #phases then
    finish(parent, site)
    return
  end
  begin_phase(parent, site)
  tell({"nomad-hive.mission-phase-start", title(site), m.phase, #phases,
    {"nomad-hive-mphase." .. m.type .. "-" .. m.phase}, {"nomad-hive-mphase-text." .. m.type .. "-" .. m.phase}})
end

-- Für das Fenster: Phasen mit Zielen und Fortschritt.
function missions.status(site)
  local m = site and site.mission
  if not m then return nil end
  local phases = missions.TYPES[m.type]
  local out = {type = m.type, icon = phases.icon, phase = m.phase, count = #phases, done = m.done, started = m.started,
    phases = {}}
  for idx, phase in ipairs(phases) do
    local st = m.state[idx] or {}
    local p = {key = m.type .. "-" .. idx, state = (m.done or idx < m.phase) and "done" or (idx == m.phase and "active" or "todo"),
      loot = phase.loot, objectives = {}}
    for i, obj in ipairs(phase) do
      local o = st[i] or {}
      local e = {k = obj.k, label = obj.label, done = o.done or p.state == "done"}
      if obj.k == "orbit" then
        local alive = 0
        for _, pl in pairs(o.platforms or {}) do if pl and pl.valid and ships.data()[pl.index] then alive = alive + 1 end end
        e.alive = alive
        e.eta = (not o.spawned and o.spawn_at) and math.max(0, o.spawn_at - game.tick) or nil
        e.station = obj.ships[1] == "@station"
      elseif obj.k == "kill" then
        e.total = o.total or m.kill_totals[obj.label or i] or 0
        e.left = o.left or e.total
        e.names = obj.names
      elseif obj.k == "camps" then
        e.total = o.total or #(m.camps or {})
        e.alive = o.alive or e.total
      elseif obj.k == "hold" then
        e.have = o.have or 0
        e.need = config.ticks(obj.minutes * 3600)
      elseif obj.k == "seize" then
        e.have = o.have or 0
        e.need = SEIZE.seconds * 60
        e.contested = o.contested
        e.vault = obj.vault
      end
      p.objectives[#p.objectives + 1] = e
    end
    out.phases[idx] = p
  end
  return out
end

-- Abgeschlossene Missionen (neueste zuerst).
function missions.log() return storage.nh_mission_log or {} end

return missions
