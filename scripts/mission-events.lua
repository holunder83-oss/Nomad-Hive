-- Zwischenfälle in Missionen (User 2026-12-07: „Missionen sollen spannend sein, bisschen mehr hergeben“).
-- Beim Öffnen würfelt jede Hive- und Fraktions-Mission (nicht Außenposten/Kolonien) 1–2 Zwischenfälle aus
-- config.MISSION_EVENTS. Sie hängen an einer Phase und laufen mit Uhr:
--   reinforce  Verstärkung: Phase nicht in der Zeit geschafft → ein Verband kommt in den Orbit (greift an).
--   escape     Fluchtschiff: zu Beginn der Phase startet ein Transporter mit Beute; abschießen, bevor er entkommt.
--   fuse       Selbstzerstörung: der Tresor der Phase fliegt in die Luft, wenn er nicht rechtzeitig eingenommen ist.
--   prisoners  Gefangene: ein zweiter Tresor mit befreiten Soldaten (nh-ally-soldier), freiwillig.
--   blitz      Blitzangriff: Mission in der Zeit geschafft → Zusatzbeute.
-- Dazu Countdown-Ziele aus missions.TYPES (kill mit `countdown`/`launch`, z. B. Startrampe): nicht rechtzeitig
-- zerstört → das Schiff startet und kommt in den Orbit.
-- Zustand je Mission in site.mission.events = {{kind, phase, at, state, platform, vault …}}.
local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local fleet = require("scripts.fleet")

local events = {}
events.M = nil  -- scripts/missions.lua (gesetzt am Ende von missions.lua, kein Kreis-require)

local function location(parent) return "nh-hive-" .. parent end
local function ticks(minutes) return config.ticks(minutes * 3600) end

local function weighted(list, ok)
  local total, pool = 0, {}
  for k, w in pairs(list) do if ok(k) then pool[#pool + 1] = {k, w}; total = total + w end end
  table.sort(pool, function(a, b) return a[1] < b[1] end)
  if total <= 0 then return nil end
  local r = math.random() * total
  for _, e in ipairs(pool) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return pool[#pool][1]
end

-- Phase mit einem Ziel der Art `k` (erste), sonst nil.
local function phase_with(types, k)
  for idx, phase in ipairs(types) do
    for _, obj in ipairs(phase) do if obj.k == k then return idx end end
  end
end

-- Passt Zwischenfall `kind` zur Mission (Art `t`)?
local function fits(t, kind)
  if kind == "fuse" then return phase_with(t, "seize") ~= nil end
  if kind == "escape" or kind == "reinforce" then return #t >= 2 end
  if kind == "prisoners" and phase_with(t, "defend") then return false end  -- keine Gefangenen bei Verbündeten
  return config.MISSION_EVENTS.weights[kind] ~= nil
end

-- Zwischenfall anlegen (Phase, Uhr); Gefangene setzen gleich ihren Tresor.
local function make(parent, site, kind)
  local m = site.mission
  local t = events.M.phases(m)
  local cfg = config.MISSION_EVENTS
  local tier = site.tier or 3
  local ev = {kind = kind}
  if kind == "reinforce" then
    -- nicht vor der aktuellen Phase (Test-Befehl mitten in der Mission)
    ev.phase = math.random(math.max(2, m.phase or 1), math.max(2, #t))
    ev.minutes = math.random(cfg.reinforce.minutes[1], cfg.reinforce.minutes[2])
  elseif kind == "escape" then
    ev.phase = phase_with(t, "base") or #t
    ev.minutes = math.random(cfg.escape.minutes[1], cfg.escape.minutes[2])
  elseif kind == "fuse" then
    ev.phase = phase_with(t, "seize")
    ev.minutes = math.random(cfg.fuse.minutes[1], cfg.fuse.minutes[2])
  elseif kind == "prisoners" then
    ev.phase = 1  -- gilt die ganze Mission
    local c = cfg.prisoners
    ev.count = math.random(c.soldiers[1], c.soldiers[2]) + math.floor(tier / 2)
    ev.obj = {k = "seize", vault = {{"nh-ally-soldier", ev.count}, {"nh-hive-data", c.data}}, prison = true}
    ev.o = {}
    events.M.place_vault(parent, site, ev.obj, ev.o, {18, -14}, "prison")
  elseif kind == "blitz" then
    ev.phase = 1
    ev.minutes = math.ceil(#t * cfg.blitz.minutes_per_phase * (1 + 0.1 * tier))
    ev.at = game.tick + ticks(ev.minutes)
  end
  m.events[#m.events + 1] = ev
  return ev
end

-- Würfeln beim Start der Mission (missions.start).
function events.roll(parent, site)
  local m = site.mission
  local t = m and events.M.phases(m)
  if not t or t.outpost or t.ground or m.type == "kolonie" or m.events then return end
  local cfg = config.MISSION_EVENTS
  m.events = {}
  if not config.opt("mission-events") then return end
  local tier = site.tier or 3
  local n = 1
  for _, e in ipairs(cfg.count) do if tier >= e[1] then n = e[2] end end
  if site.job and site.job.elite then n = n + config.WANDERER.extra_events end  -- Elite-Mission des Wanderers
  local taken = {}
  for _ = 1, n do
    local kind = weighted(cfg.weights, function(k)
      return not taken[k] and tier >= (cfg.from_tier[k] or 0) and fits(t, k)
    end)
    if not kind then break end
    taken[kind] = true
    make(parent, site, kind)
  end
end

-- Test/Befehl: Zwischenfall `kind` zur laufenden Mission hinzufügen. Gibt das Ereignis oder eine Fehlermeldung zurück.
function events.add(parent, site, kind)
  local m = site and site.mission
  if not m or m.done then return nil, "keine laufende Mission" end
  local t = events.M.phases(m)
  if not fits(t, kind) then return nil, "passt nicht zu dieser Mission" end
  m.events = m.events or {}
  local ev = make(parent, site, kind)
  if ev.phase and ev.phase <= m.phase then events.on_phase(parent, site, m.phase) end  -- schon dran: gleich scharf
  return ev
end

-- Schiff für Verstärkung/Flucht: Hive nach Missions-Stufe, Fraktions-Mission das Schiff der Rasse.
local function ship_for(site, list)
  if site.foe_race then list = {"faction:" .. site.foe_race} end
  return events.M.ship_kind(site, list)
end

-- Phase `idx` beginnt (missions begin_phase).
function events.on_phase(parent, site, idx)
  local m = site.mission
  local cfg = config.MISSION_EVENTS
  for _, ev in pairs(m.events or {}) do
    if ev.phase == idx and not ev.state then
      if ev.kind == "reinforce" then
        ev.at = game.tick + ticks(ev.minutes)
        ev.state = "armed"
        events.M.tell({"nomad-hive.mev-reinforce-warn", events.M.title(site), ev.minutes}, "utility/alert_destroyed")
      elseif ev.kind == "escape" then
        local kind = ship_for(site, cfg.escape.ships)
        local loot = {}
        for _, it in pairs(cfg.escape.loot) do loot[#loot + 1] = {name = it[1], count = it[2]} end
        if math.random() < cfg.escape.weapon then
          local w = config.random_hive_weapon()
          if w then loot[#loot + 1] = {name = w, count = 1, quality = config.hive_weapon_quality(site.tier)} end
        end
        loot = events.M.scaled_loot(site, loot)
        local p = kind and ships.spawn(kind, location(parent), nil, {title = "Fluchtschiff", loot = loot})
        if p then
          local entry = ships.data()[p.index]
          -- geht über die Uhr der Mission (events.tick); ends_at nur als Sicherung, falls die Mission wegfällt
          if entry then entry.ends_at = game.tick + ticks(ev.minutes + 2) end
          ev.platform = p
          ev.at = game.tick + ticks(ev.minutes)
          ev.state = "armed"
          events.M.tell({"nomad-hive.mev-escape-start", events.M.title(site), ev.minutes}, "utility/alert_destroyed")
        else
          ev.state = "skipped"
        end
      elseif ev.kind == "fuse" then
        ev.at = game.tick + ticks(ev.minutes)
        ev.state = "armed"
        events.M.tell({"nomad-hive.mev-fuse-warn", events.M.title(site), ev.minutes}, "utility/alert_destroyed")
      end
    end
  end
  -- Countdown-Ziele dieser Phase (missions.TYPES: kill mit countdown/launch)
  local phase = events.M.phases(m)[idx]
  for i, obj in ipairs(phase or {}) do
    if obj.countdown then
      local o = m.state[idx][i]
      o.launch_at = o.launch_at or game.tick + ticks(obj.countdown)
    end
  end
end

-- Ziel `i` der Phase `idx` erfüllt?
local function obj_done(m, idx, i)
  return m.state[idx] and m.state[idx][i] and m.state[idx][i].done
end

-- Alle 5 s (missions.tick).
function events.tick(parent, site)
  local m = site.mission
  if not m or m.done then return end
  local now = game.tick
  for _, ev in pairs(m.events or {}) do
    if ev.kind == "reinforce" and ev.state == "armed" then
      if m.phase > ev.phase then
        ev.state = "beaten"
        events.M.tell({"nomad-hive.mev-reinforce-beaten", events.M.title(site)}, "utility/new_objective")
      elseif now >= ev.at then
        local kind = ship_for(site, config.MISSION_EVENTS.reinforce.ships)
        local p = kind and fleet.spawn(kind, location(parent), nil, {title = "Verstärkung", loot = {}}, {mission = true})
        ev.state = "arrived"
        if p then
          events.M.tell({"nomad-hive.mev-reinforce-arrived", events.M.title(site), config.loc_name(location(parent))},
            "utility/alert_destroyed")
        end
      end
    elseif ev.kind == "escape" and ev.state == "armed" then
      local p = ev.platform
      local alive = p and p.valid and ships.data()[p.index]
      if not alive then
        ev.state = "caught"
        events.M.tell({"nomad-hive.mev-escape-caught", events.M.title(site)}, "utility/new_objective")
      elseif now >= ev.at then
        ev.state = "fled"
        ships.remove(p)
        events.M.tell({"nomad-hive.mev-escape-fled", events.M.title(site)})
      end
    elseif ev.kind == "fuse" and ev.state == "armed" then
      local phase = events.M.phases(m)[ev.phase]
      local idx_obj
      for i, obj in ipairs(phase) do if obj.k == "seize" then idx_obj = i end end
      local o = idx_obj and m.state[ev.phase] and m.state[ev.phase][idx_obj]
      if not o or o.done then
        ev.state = "defused"
      elseif now >= ev.at then
        ev.state = "blown"
        local v = o.vault
        if v and v.valid then
          local pos, s = v.position, v.surface
          if o.tag and o.tag.valid then o.tag.destroy() end
          if o.label_obj and o.label_obj.valid then o.label_obj.destroy() end
          v.destroy()
          s.create_entity{name = "big-explosion", position = pos}
        end
        o.done, o.lost = true, true
        events.M.tell({"nomad-hive.mev-fuse-blown", events.M.title(site)}, "utility/alert_destroyed")
      end
    elseif ev.kind == "prisoners" and not ev.state and ev.o then
      if not (ev.o.vault and ev.o.vault.valid) then
        ev.state = "skipped"  -- Tresor weg (Platz geräumt): niemand wurde befreit
      elseif not ev.o.done and events.M.seize_step(site, ev.o, "prison") then
        ev.o.done = true
        ev.state = "freed"
        local v = ev.o.vault
        if v and v.valid then events.M.vault_empty(v.force, v) end  -- Befreite fliegen gleich in den Hub
        events.M.tell({"nomad-hive.mev-prisoners-freed", events.M.title(site), ev.count or 0}, "utility/research_completed")
      end
    elseif ev.kind == "blitz" and not ev.state and now >= (ev.at or 0) then
      ev.state = "missed"
    end
  end
  -- Countdown-Ziele: nicht rechtzeitig zerstört → Start
  local phases = events.M.phases(m)
  for idx = m.phase, #phases do
    for i, obj in ipairs(phases[idx]) do
      local o = m.state[idx] and m.state[idx][i]
      if obj.countdown and o and o.launch_at and not o.launched and not o.done and now >= o.launch_at then
        o.launched = true
        local kind = events.M.ship_kind(site, obj.launch)
        local p = kind and fleet.spawn(kind, location(parent), nil, {title = "Gestartet", loot = {}}, {mission = true})
        if p then
          events.M.tell({"nomad-hive.mev-launched", events.M.title(site)}, "utility/alert_destroyed")
        end
      end
    end
  end
end

-- Mission fertig: Blitz-Bonus auf die Belohnung (Liste wird ergänzt).
-- Mission bzw. Kettenabschnitt endet (missions finish, vor der Belohnung): offene Zwischenfälle abschließen.
-- Fluchtschiff noch da → entkommt mit dem Fall der Basis; Blitz zählt nur am Ende der ganzen Mission (`leg`).
function events.close(site, leg)
  local now = game.tick
  for _, ev in pairs(site.mission.events or {}) do
    if ev.kind == "escape" and ev.state == "armed" then
      local p = ev.platform
      if p and p.valid and ships.data()[p.index] then
        ev.state = "fled"
        ships.remove(p)
      else
        ev.state = "caught"
      end
    elseif ev.kind == "blitz" and not ev.state then
      if leg then ev.state = "skipped" elseif now >= (ev.at or 0) then ev.state = "missed" end
    elseif not ev.state or ev.state == "armed" then
      ev.state = (ev.kind == "fuse" and ev.state == "armed") and "defused" or "skipped"
    end
  end
end

function events.on_finish(site, list)
  for _, ev in pairs(site.mission.events or {}) do
    if ev.kind == "blitz" and not ev.state then
      ev.state = "made"
      local f = config.MISSION_EVENTS.blitz.factor
      local extra = {}
      for _, it in pairs(list) do
        local name, count = it.name or it[1], it.count or it[2]
        if name == "nh-hive-core" or name == "nh-hive-data" then
          extra[#extra + 1] = {name = name, count = math.max(1, math.floor(count * f)), quality = it.quality}
        end
      end
      for _, it in pairs(config.MISSION_EVENTS.blitz.extra) do extra[#extra + 1] = {name = it[1], count = it[2]} end
      for _, it in pairs(extra) do list[#list + 1] = it end
      events.M.tell({"nomad-hive.mev-blitz-made", events.M.title(site)}, "utility/research_completed")
    end
  end
end

-- Für das Fenster: je Zwischenfall Art, Zustand, Restzeit (Ticks) und Phase.
function events.status(site)
  local out = {}
  local m = site and site.mission
  for _, ev in pairs(m and m.events or {}) do
    local e = {kind = ev.kind, state = ev.state or "waiting", phase = ev.phase, count = ev.count}
    if ev.at and (ev.state == "armed" or (ev.kind == "blitz" and not ev.state)) then
      e.left = math.max(0, ev.at - game.tick)
    end
    if ev.kind == "prisoners" and ev.o then
      e.have, e.need = ev.o.have or 0, events.M.SEIZE.seconds * 60
      e.contested, e.idle = ev.o.contested, ev.o.idle
    end
    out[#out + 1] = e
  end
  return out
end

-- Countdown eines Ziels (Fenster)
function events.countdown(o)
  if o and o.launch_at and not o.launched and not o.done then return math.max(0, o.launch_at - game.tick) end
end

return events
