-- Vorführung (User 2026-12-09: „ein Test, wo ich nur am Bildschirm sitze und mehrere Szenarien beobachte, für
-- möglichst viele Sachen“). /nh-show startet eine Folge von Szenen; jede baut sich selbst auf, die Kamera fährt hin
-- (Fernsicht), oben steht, was zu sehen ist. Nach der Zeit wird alles Erzeugte entfernt und die nächste Szene beginnt.
-- Nur für Test-Spielstände: Missionen werden auf Nauvis-Plätzen geöffnet und danach abgebrochen.
--   /nh-show            alle Szenen ab der ersten
--   /nh-show <n>        ab Szene n          /nh-show liste   Szenen auflisten
--   /nh-show weiter     nächste Szene       /nh-show stop    beenden
-- storage.nh_show = {i, started, ctx, player, saved = {Einstellung = Wert}, before = {Oberflächen-Index = true}}

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local fleet = require("scripts.fleet")
local sites = require("scripts.hive-sites")
local civil = require("scripts.civil")
local wanderer = require("scripts.wanderer")
local arena = require("scripts.arena")
local erm = require("scripts.erm-missions")
local troops = require("scripts.hive-troops")
local droppods = require("scripts.drop-pods")
local sats = require("scripts.satellites")

local show = {}
local FRAME = "nh_show"
local SURFACE = "nh-show"
local EYE = "nh-show-eye"
local PLANETS = {"vulcanus", "fulgora", "gleba", "aquilo", "nauvis"}
-- Schiffskampf: Kamerawechsel alle SWAP s (Salve = Abklingzeit 180–240 Ticks × COMBAT_PACE 2 → 6–8 s, also 2–3
-- Salven); Ungenauigkeit aller Schüsse × AIM_MULT (combat aim_error/SPREAD, User: „beides nicht allzu genau“).
local SWAP = 16
local SAT_BOMB = 40
local AIM_MULT = 1.4  -- 2026-12-10: Grundwerte gröber (AIM_WOBBLE 2,4), Vorführung etwa wie vorher
-- Während der Vorführung aus (sonst stören Zufalls-Angriffe/-Schiffe), am Ende zurück
local QUIET = {["ship-attacks"] = false, invasions = false, raids = false, missions = false, ["civil-ships"] = false,
  pursuit = false, emergency = false, ["plane-crashes"] = false, ["manual-fire"] = false}

local function st() return storage.nh_show end
local function player_force() return game.forces.player end

local function set_opt(name, value)
  local s = settings.global["nh-" .. name]
  if s == nil then return end
  local saved = st().saved
  if saved[name] == nil then saved[name] = s.value end
  settings.global["nh-" .. name] = {value = value}
end

local function races()
  local out = {}
  for _, r in pairs{"zerg", "toss", "redarmy"} do if erm.active(r) then out[#out + 1] = r end end
  return out
end

-- ===== Bausteine =====

-- Planet, an dem gerade am wenigsten Plattformen stehen (Szenen sollen sich nicht mit Spieler-Schiffen mischen)
local function free_location()
  local count = {}
  for _, name in pairs(PLANETS) do count[name] = game.planets[name] and 0 or nil end
  for _, f in pairs(game.forces) do
    for _, p in pairs(f.platforms) do
      local l = p.valid and p.space_location
      if l and count[l.name] then count[l.name] = count[l.name] + 1 end
    end
  end
  local best, bn
  for _, name in pairs(PLANETS) do
    if count[name] and (not bn or count[name] < bn) then best, bn = name, count[name] end
  end
  return best or "nauvis"
end

-- Eigene Schiffe voll bewaffnen: ships.build legt nur 10 Munition je Turm ein (die Hive schießt gratis, der Spieler
-- verbraucht echte Munition → eigene Schiffe verstummten nach ~1 min).
local function arm(p)
  for _, t in pairs(p.surface.find_entities_filtered{type = {"ammo-turret", "fluid-turret"}, force = p.force}) do
    if t.type == "fluid-turret" then
      pcall(t.insert_fluid, {name = "light-oil", amount = 1000})
    else
      local cats = t.prototype.attack_parameters and t.prototype.attack_parameters.ammo_categories
      local ammo = cats and config.HIVE_AMMO[cats[1]]
      if ammo then pcall(t.insert, {name = ammo, count = 200}) end
    end
  end
end

local function own_ship(kind, location, opts)
  local name = config.resolve(kind) or kind
  local p = config.SHIPS[name] and ships.spawn(name, location, nil, {force = player_force(), title = "Testschiff"})
  if p then
    -- Verband (Szene „Verband gegen Verband“): erweitern, solange das Schiff noch in ships.data steht
    if opts and opts.fleet then fleet.extend(p, opts.fleet) end
    arm(p)
    ships.data()[p.index] = nil
    -- frisch gebaut sind die Schild-Akkus leer: voll laden, sonst kämpft das eigene Schiff ohne Schilde
    for _, b in pairs(p.surface.find_entities_filtered{name = {"nh-shield-battery", "nh-shield-capacitor"}}) do
      b.energy = b.electric_buffer_size
    end
  end
  return p
end

local function hive_ship(kind, location)
  local name = config.resolve(kind) or kind
  return config.SHIPS[name] and ships.spawn(name, location)
end

local function cam(surface, position, zoom)
  local s = st()
  s.ctx.cam = {surface = surface, position = position, zoom = zoom}
  local player = s.player and game.get_player(s.player)
  if not (player and player.valid and player.connected and surface and surface.valid) then return end
  pcall(player.set_controller, {type = defines.controllers.remote, surface = surface, position = position})
  pcall(function() player.zoom = zoom or 0.5 end)
end

local function cam_ship(p, zoom)
  if not (p and p.valid) then return end
  local c = st().ctx
  c.zooms = c.zooms or {}
  if zoom then c.zooms[p.index] = zoom c.zoom_any = c.zoom_any or zoom end
  c.side = p
  cam(p.surface, {x = 0, y = 0}, zoom or c.zooms[p.index] or c.zoom_any)
end

local function kill(surface, filter, share)
  if not (surface and surface.valid) then return 0 end
  local n = 0
  for _, e in pairs(surface.find_entities_filtered(filter)) do
    if e.valid and math.random() < (share or 1) then
      e.die()
      n = n + 1
    end
  end
  return n
end

-- Schilde eines Schiffs abschalten (Generatoren zerstören) – damit der Hub in der Szenen-Zeit offen ist
local function drop_shields(p, share)
  return p and p.valid and kill(p.surface, {name = "nh-shield-generator", force = p.force}, share) or 0
end

-- Hub vorerst unverwundbar (sonst ist ein kleines Schiff nach Sekunden erledigt – zu kurz zum Zuschauen)
local function lock_hub(p, on)
  local hub = p and p.valid and p.hub
  if hub and hub.valid then hub.destructible = not on end
end

local function hurt_hub(p, frac)
  local hub = p and p.valid and p.hub
  if hub and hub.valid and hub.health > 0 then
    hub.damage(hub.max_health * frac, player_force(), "physical")
  end
end

-- Zuschauer-Force mit Radar (Fernsicht zeigt nur, was die eigene Force live sieht), Waffenruhe mit allen
local function eye_force()
  local f = game.forces[EYE] or game.create_force(EYE)
  f.share_chart = true
  for _, o in pairs(game.forces) do
    if o ~= f then
      if #o.players > 0 or o.name == "player" then
        f.set_friend(o, true) o.set_friend(f, true)
      else
        f.set_cease_fire(o, true) o.set_cease_fire(f, true)
      end
    end
  end
  return f
end

local function eye(surface, at)
  local f = eye_force()
  for _, spec in pairs{{"radar", 0, 0}, {"electric-energy-interface", 3, 0}, {"medium-electric-pole", 0, 2}} do
    local pos = surface.find_non_colliding_position(spec[1], {at.x + spec[2], at.y + spec[3]}, 12, 1)
    local e = pos and surface.create_entity{name = spec[1], position = pos, force = f}
    if e then
      e.destructible, e.minable_flag, e.operable = false, false, false
      if spec[1] == "electric-energy-interface" then
        e.electric_buffer_size = 1e9
        e.power_production = 1e7
      end
      local list = st().ctx.eyes
      list[#list + 1] = e
    end
  end
  player_force().chart(surface, {{at.x - 160, at.y - 160}, {at.x + 160, at.y + 160}})
end

-- Alle eigenen Bodentruppen-Arten (User 2026-12-09: „mehr Truppenvarianten bei allen Arten“): Soldaten, Drohnen,
-- Fahrzeuge (nh-av-*), Robot-Army-Droiden (Item nh-ad-<droide> → Einheit <droide>). Flugzeuge nur beim Entern.
local function ally_pool()
  local pool = {}
  for _, n in pairs{"nh-ally-soldier", "nh-ally-drone"} do
    if prototypes.entity[n] then pool[#pool + 1] = n end
  end
  for name, p in pairs(prototypes.get_entity_filtered{{filter = "type", type = "unit"}}) do
    if name:sub(1, 6) == "nh-av-" then pool[#pool + 1] = name end
  end
  for name in pairs(prototypes.item) do
    local unit = name:sub(1, 6) == "nh-ad-" and name:sub(7)
    if unit and prototypes.entity[unit] and prototypes.entity[unit].type == "unit" then pool[#pool + 1] = unit end
  end
  return pool
end

-- Eigene Bodentruppe: n Einheiten bei `from` (Hälfte Soldaten, Rest gemischt aus allen Arten), greifen `to` an
local function soldiers(surface, from, to, n)
  local list = {}
  local pool = ally_pool()
  for i = 1, n do
    local name = (i % 2 == 1 or #pool < 2) and "nh-ally-soldier" or pool[math.random(#pool)]
    local pos = surface.find_non_colliding_position(name, {from.x + math.random(-8, 8), from.y + math.random(-8, 8)}, 16, 0.5)
    local u = pos and surface.create_entity{name = name, position = pos, force = player_force()}
    if u and u.commandable then
      pcall(u.commandable.set_command, {type = defines.command.attack_area, destination = to, radius = 40,
        distraction = defines.distraction.by_enemy})
      list[#list + 1] = u
    end
  end
  return list
end

-- Mission auf Nauvis öffnen, Zuschauer-Radar und Angriffstrupp davor
local function mission(kind, tier, troops_n)
  local m
  for _, planet in pairs{"nauvis", "vulcanus", "gleba", "fulgora", "aquilo"} do
    m = game.planets[planet] and sites.open_mission(kind, tier, planet)
    if m then break end
  end
  local site = m and sites.get(m)
  if not (site and site.base_at and site.surface and site.surface.valid) then return nil end
  st().ctx.mission = m
  local at, s = site.base_at, site.surface
  local d = math.sqrt(at.x * at.x + at.y * at.y)
  local ux, uy = d > 1 and -at.x / d or 1, d > 1 and -at.y / d or 0
  local r = (site.no_land or 60) + 40
  local from = {x = at.x + ux * r, y = at.y + uy * r}
  eye(s, {x = at.x + ux * r * 0.5 + 6, y = at.y + uy * r * 0.5 + 6})
  eye(s, at)
  s.request_to_generate_chunks(from, 2)
  s.force_generate_chunk_requests()
  -- Satellit über dem Platz (User 2026-12-09: „überall Satellit“): Live-Sicht, fliegt zu den Truppen, wirft
  -- zur Sekunde SAT_BOMB eine Clusterbombe auf die Basis (show.tick)
  local loc = (game.planets[m] and m) or (game.planets[s.name] and s.name)  -- Platz "nauvis-1" → Planet "nh-hive-nauvis-1"
  if loc and sats.place(player_force(), loc, {x = (at.x + from.x) / 2, y = (at.y + from.y) / 2}, true) then
    st().ctx.sat, st().ctx.sat_at = loc, {x = at.x, y = at.y}
  end
  st().ctx.troops = {}
  if troops_n and troops_n > 0 then st().ctx.troops = soldiers(s, from, at, troops_n) end
  return site, from
end

-- Eigene Bühne (gepflastert, wie die Arena)
local function stage(w, h)
  local s = game.surfaces[SURFACE]
  if not (s and s.valid) then
    s = game.create_surface(SURFACE, {default_enable_all_autoplace_controls = false,
      autoplace_settings = {entity = {treat_missing_as_default = false, settings = {}},
        decorative = {treat_missing_as_default = false, settings = {}}}})
    s.always_day = true
  end
  s.request_to_generate_chunks({0, 0}, math.ceil(math.max(w, h) / 64) + 1)
  s.force_generate_chunk_requests()
  local tiles = {}
  for x = -w / 2, w / 2 do
    for y = -h / 2, h / 2 do tiles[#tiles + 1] = {name = "refined-concrete", position = {x, y}} end
  end
  s.set_tiles(tiles)
  return s
end

-- Kapseln der Vorführung: was aussteigt, greift den Posten an (ctx = {force, to})
droppods.handlers["nh-show"] = {
  spawn = function(rec, name, pos)
    local s = rec.surface
    if not (s and s.valid and name and prototypes.entity[name]) then return end
    local p = s.find_non_colliding_position(name, pos, 8, 0.5)
    local ok, u = pcall(s.create_entity, {name = name, position = p or pos, force = rec.ctx.force})
    if ok and u and u.valid and u.commandable then
      pcall(u.commandable.set_command, {type = defines.command.attack_area, destination = rec.ctx.to, radius = 30,
        distraction = defines.distraction.by_enemy})
    end
  end,
}

local function pods(surface, to, units_of, n, style, force)
  local delay = 0
  for _ = 1, n do
    local a, d = math.random() * 2 * math.pi, 26 + math.random() * 10
    local at = {x = to.x + math.cos(a) * d, y = to.y + math.sin(a) * d}
    local units = {}
    for k = 1, 4 do units[k] = units_of() end
    droppods.launch{kind = "nh-show", surface = surface, at = at, units = units, high = true, style = style,
      delay = delay, ctx = {force = force, to = to}}
    delay = delay + math.random(10, 35)
  end
end

local function outpost(s, c)
  local f = player_force()
  for x = -16, 16 do
    for _, y in pairs{-16, 16} do
      s.create_entity{name = "stone-wall", position = {c.x + x, c.y + y}, force = f}
      s.create_entity{name = "stone-wall", position = {c.x + y, c.y + x}, force = f}
    end
  end
  for i = 1, 8 do
    local a = (i - 0.5) / 8 * 2 * math.pi
    local pos = s.find_non_colliding_position("gun-turret", {c.x + math.cos(a) * 11, c.y + math.sin(a) * 11}, 4, 1)
    local t = pos and s.create_entity{name = "gun-turret", position = pos, force = f}
    if t then t.insert{name = "piercing-rounds-magazine", count = 100} end
  end
  local list = soldiers(s, c, c, 12)
  for _, u in pairs(list) do
    pcall(u.commandable.set_command, {type = defines.command.wander, radius = 8})
  end
end

-- ===== Szenen =====
-- {key, dur (s), need = function() → false = überspringen, setup = function(ctx), at = {[s] = function(ctx)},
--  each = function(ctx, s) (jede Sekunde), done = function(ctx) (Aufräumen außer Schiffen/Plattformen)}

-- Nachschub für Missions-Szenen (zur Sekunde sec n Soldaten)
local function more_troops(c, n)
  if not (c.site and c.site.surface and c.site.surface.valid and c.from) then return end
  for _, u in pairs(soldiers(c.site.surface, c.from, c.site.base_at, n)) do c.troops[#c.troops + 1] = u end
end

-- Waffen-Szene (User 2026-12-09: „Tests so, dass ich sie sehen kann“): eigenes Schiff bekommt je Geschützfamilie
-- zwei Türme (Kugeln je Familie anders, Laser/Plasma/Tesla fliegen als Blitz/Kugel, Tesla springt weiter).
local WEAPONS = {
  {"gun-turret", "piercing-rounds-magazine"}, {"w93-hmg-turret", "piercing-rounds-magazine"},
  {"w93-gatling-turret", "piercing-rounds-magazine"}, {"w93-scattergun-turret", "shotgun-shell"},
  {"scattergun-turret", "shotgun-shell"}, {"heavy-gun-turret", "piercing-rounds-magazine"},
  {"laser-turret"}, {"tesla-turret"}, {"bob-plasma-turret-1"}, {"rocket-turret", "explosive-rocket"}}
local function arm(p)
  local s, list = p.surface, {}
  for _, w in pairs(WEAPONS) do
    if prototypes.entity[w[1]] then
      for _ = 1, 2 do
        local pos
        for _ = 1, 30 do
          local q = s.find_non_colliding_position(w[1], {math.random(-20, 20), math.random(-25, 25)}, 25, 1)
          if q and s.get_tile(q).name ~= "empty-space" then pos = q break end
        end
        local t = pos and s.create_entity{name = w[1], position = pos, force = p.force}
        if t then
          if w[2] and prototypes.item[w[2]] then pcall(t.insert, {name = w[2], count = 200}) end
          list[#list + 1] = t
        end
      end
    end
  end
  return list
end

local SCENES = {
  {key = "weapons", dur = 90,
    setup = function(c)
      local L = free_location()
      c.own = own_ship("class:cruiser", L)
      c.foe = hive_ship("class:destroyer", L)
      if not (c.own and c.foe) then return false end
      lock_hub(c.foe, true)
      c.guns = arm(c.own)
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.5)
    end,
    -- Energie-Türme ohne eigenes Netz: jede Sekunde voll; Munition nachfüllen; Hub des Gegners bleibt zu
    each = function(c)
      for _, t in pairs(c.guns or {}) do
        if t.valid then
          if t.type == "electric-turret" then t.energy = 1e9 end
        end
      end
    end},

  {key = "duel", dur = 95,
    setup = function(c)
      local L = free_location()
      storage.nh_wreck_always = true
      c.own = own_ship("class:cruiser", L)
      c.foe = hive_ship("class:destroyer", L)
      if not (c.own and c.foe) then return false end
      lock_hub(c.foe, true)
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.5)
    end,
    at = {[20] = function(c) drop_shields(c.foe) end,
      [45] = function(c) lock_hub(c.foe, false) end,
      },
    each = function(c, s) if s >= 50 then hurt_hub(c.foe, 0.04) end end,
    done = function() storage.nh_wreck_always = nil end},

  {key = "emergency", dur = 80,
    setup = function(c)
      local L = free_location()
      set_opt("emergency", true)
      storage.nh_emg_force = "scuttle"
      c.own = own_ship("class:battleship", L)
      c.foe = hive_ship("class:cruiser", L)
      if not (c.own and c.foe) then return false end
      lock_hub(c.foe, true)
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.5)
    end,
    at = {[14] = function(c) drop_shields(c.foe) end, [20] = function(c) lock_hub(c.foe, false) end},
    each = function(c, s) if s >= 22 then hurt_hub(c.foe, 0.04) end end,
    done = function()
      storage.nh_emg_force = nil
      set_opt("emergency", false)
    end},

  {key = "fleet", dur = 110,
    setup = function(c)
      local L = free_location()
      c.own = own_ship("class:dreadnought", L) or own_ship("class:battleship", L)
      c.foe = hive_ship("class:destroyer", L)
      if not (c.own and c.foe) then return false end
      fleet.extend(c.foe, 4)
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.35)
    end,
    at = {[35] = function(c) drop_shields(c.foe, 0.6) end,
      }},

  -- Verband gegen Verband (User 2026-12-10: „zeige mir einen Kampf von 2 Flotten mit gleicher Stufe“): gleiche Klasse,
  -- gleich viele Schiffe auf beiden Seiten, eigener Verband mit Auto-Feuer.
  {key = "fleets", dur = 150,
    setup = function(c)
      local L = free_location()
      local cls = ({"class:destroyer", "class:cruiser"})[math.random(2)]
      c.own = own_ship(cls, L, {fleet = 4})
      c.foe = hive_ship(cls, L)
      if not (c.own and c.foe) then return false end
      fleet.extend(c.foe, 4)
      combat.engage(c.own, c.foe)
      c.zooms = {[c.own.index] = 0.3}
      cam_ship(c.foe, 0.3)
    end,
    },

  {key = "station", dur = 85,
    setup = function(c)
      local L = free_location()
      c.own = own_ship("class:battleship", L)
      c.foe = fleet.spawn_station("medium", L, nil, {station = true, title = "Wachstation", loot = config.STATION_LOOT})
      if not (c.own and c.foe) then return false end
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.4)
    end,
    at = {[40] = function(c) drop_shields(c.foe, 0.7) end}},

  {key = "fortress", dur = 85,
    need = function() return #races() > 0 end,
    setup = function(c)
      local L = free_location()
      local list = races()
      local race = list[math.random(#list)]
      c.own = own_ship("class:battleship", L)
      c.foe = fleet.spawn_station("medium", L, nil, {station = true, race = race, title = "Festung",
        loot = config.STATION_LOOT})
      if not (c.own and c.foe) then return false end
      combat.engage(c.own, c.foe)
      cam_ship(c.foe, 0.4)
    end,
    },

  {key = "wanderer", dur = 110,
    setup = function(c)
      local L = free_location()
      local w = wanderer.spawn(L)
      c.own = w
      c.foe = hive_ship("class:cruiser", L)
      if not (w and c.foe) then return false end
      fleet.extend(c.foe, 4)
      combat.engage(w, c.foe)
      c.zooms = {[w.index] = 0.25}
      cam_ship(c.foe, 0.35)
    end,
    },

  {key = "civil", dur = 65,
    setup = function(c)
      local L = free_location()
      c.own = civil.spawn(L, "freighter") or civil.spawn(L)
      c.foe = hive_ship("class:corvette", L)
      if not (c.own and c.foe) then return false end
      combat.engage(c.foe, c.own)
      cam_ship(c.own, 0.6)
    end,
    },

  {key = "pods", dur = 80,
    setup = function(c)
      local s = stage(120, 120)
      c.surface = s
      local mid = {x = 0, y = 0}
      outpost(s, mid)
      eye(s, {x = 0, y = -20})
      cam(s, mid, 0.55)
      local hive = game.forces[config.FORCE]
      pods(s, mid, function() return troops.pick(math.random(0, 8)) end, 4, nil, hive)
      c.race_at = 18
    end,
    each = function(c, sec)
      local list = races()
      for i, race in ipairs(list) do
        if sec == c.race_at + (i - 1) * 14 then
          local r = erm.RACES[race]
          local force = r and game.forces[r.force]
          if force then
            eye_force()
            pods(c.surface, {x = 0, y = 0}, function()
              local pool = r.units[math.random(#r.units)]
              return erm.name(race, pool[math.random(#pool)], math.random(1, 5))
            end, 3, race, force)
          end
        end
      end
    end,
    done = function(c) if c.surface and c.surface.valid then game.delete_surface(c.surface) end end},

  {key = "arena", dur = 75,
    setup = function(c)
      local player = st().player and game.get_player(st().player)
      local ok = arena.start(player, "hive", "biters", 60, 2)
      if not ok then return false end
      if player then pcall(function() player.zoom = 0.55 end) end
    end,
    done = function() arena.stop(true) end},

  {key = "ring", dur = 90,
    setup = function(c)
      local player = st().player and game.get_player(st().player)
      local ok = arena.ffa(player, 30, 3)
      if not ok then return false end
    end,
    done = function() arena.stop(true) end},

  {key = "mission", dur = 95,
    setup = function(c)
      local site, from = mission("werft", 4, 30)
      if not site then return false end
      c.site, c.from = site, from
      cam(site.surface, {x = (from.x + site.base_at.x) / 2, y = (from.y + site.base_at.y) / 2}, 0.35)
    end,
    at = {[30] = function(c) more_troops(c, 20) end, [50] = function(c) cam(c.site.surface, c.site.base_at, 0.4) end,
      [60] = function(c) more_troops(c, 20) end}},

  {key = "erm-mission", dur = 100,
    need = function() return #races() > 0 end,
    setup = function(c)
      local list = races()
      local site, from = mission("erm-" .. list[math.random(#list)], 4, 30)
      if not site then return false end
      c.site, c.from = site, from
      cam(site.surface, {x = (from.x + site.base_at.x) / 2, y = (from.y + site.base_at.y) / 2}, 0.35)
    end,
    at = {[30] = function(c) more_troops(c, 25) end, [55] = function(c) more_troops(c, 25) end,
      [80] = function(c) more_troops(c, 25) end}},

  {key = "town", dur = 80,
    setup = function(c)
      local site, from = mission("stadt", 5, 24)
      if not site then return false end
      c.site, c.from = site, from
      cam(site.surface, site.base_at, 0.35)
    end,
    at = {[40] = function(c) cam(c.site.surface, {x = (c.from.x + c.site.base_at.x) / 2,
      y = (c.from.y + c.site.base_at.y) / 2}, 0.45) end}},
}
show.SCENES = SCENES

-- ===== Ablauf =====

local function snapshot()
  local out = {}
  for _, f in pairs(game.forces) do
    for _, p in pairs(f.platforms) do if p.valid then out[p.surface.index] = true end end
  end
  return out
end

-- Alles weg, was die Szene erzeugt hat: neue Plattformen (KI zuerst, dann Spieler), Mission, Truppen, Radare
local function cleanup()
  local s = st()
  local c = s.ctx or {}
  local sc = SCENES[s.i]
  if sc and sc.done then pcall(sc.done, c) end
  if c.sat then pcall(sats.unplace, player_force(), c.sat) end
  if c.mission then pcall(sites.abort, c.mission, nil) end
  for _, u in pairs(c.troops or {}) do if u.valid then u.destroy() end end
  for _, e in pairs(c.eyes or {}) do if e.valid then e.destroy() end end
  local before = s.before or {}
  for pass = 1, 2 do
    for _, f in pairs(game.forces) do
      if (pass == 1) == (f ~= player_force()) then
        for _, p in pairs(f.platforms) do
          if p.valid and not before[p.surface.index] then pcall(ships.remove, p) end
        end
      end
    end
  end
  s.ctx = {eyes = {}}
end

local function begin(i)
  local s = st()
  while SCENES[i] do
    local sc = SCENES[i]
    s.i = i
    s.ctx = {eyes = {}}
    s.before = snapshot()
    s.started = game.tick
    if sc.need and not sc.need() then
      config.tell(game, {"nomad-hive.show-skip", {"nomad-hive.show-" .. sc.key}})
    else
      local ok, res = pcall(sc.setup, s.ctx)
      if ok and res ~= false then
        config.tell(game, {"nomad-hive.show-now", i, #SCENES, {"nomad-hive.show-" .. sc.key}})
        log("[nh-show] scene " .. i .. " " .. sc.key)
        return true
      end
      log("[nh-show] scene " .. i .. " " .. sc.key .. " failed: " .. tostring(res))
      config.tell(game, {"nomad-hive.show-skip", {"nomad-hive.show-" .. sc.key}})
      cleanup()
    end
    i = i + 1
  end
  show.stop()
  return false
end

function show.start(player, from)
  if st() then show.stop(true) end
  storage.nh_show = {player = player and player.index, saved = {}, ctx = {eyes = {}}}
  storage.nh_aim_mult = AIM_MULT
  for name, value in pairs(QUIET) do set_opt(name, value) end
  begin(math.max(1, math.min(#SCENES, from or 1)))
  for _, p in pairs(game.connected_players) do show.gui(p) end
end

function show.next()
  local s = st()
  if not s then return end
  cleanup()
  if begin(s.i + 1) then for _, p in pairs(game.connected_players) do show.gui(p) end end
end

function show.stop(quiet)
  local s = st()
  if not s then return end
  cleanup()
  for name, value in pairs(s.saved or {}) do
    if settings.global["nh-" .. name] then settings.global["nh-" .. name] = {value = value} end
  end
  storage.nh_show = nil
  storage.nh_aim_mult = nil
  for _, p in pairs(game.players) do
    local f = p.gui.screen[FRAME]
    if f then f.destroy() end
    if p.controller_type == defines.controllers.remote then pcall(p.exit_remote_view) end
  end
  if not quiet then config.tell(game, {"nomad-hive.show-end"}) end
  log("[nh-show] end")
end

-- Jede Sekunde (control.lua)
function show.tick()
  local s = st()
  if not s then return end
  local sc = SCENES[s.i]
  if not sc then show.stop() return end
  local sec = math.floor((game.tick - s.started) / 60)
  local c = s.ctx
  if sc.at and sc.at[sec] and not (c.fired or {})[sec] then
    c.fired = c.fired or {}
    c.fired[sec] = true
    local ok, err = pcall(sc.at[sec], c)
    if not ok then log("[nh-show] " .. sc.key .. " @" .. sec .. ": " .. tostring(err)) end
  end
  if sc.each then
    local ok, err = pcall(sc.each, c, sec)
    if not ok then log("[nh-show] " .. sc.key .. " each: " .. tostring(err)) end
  end
  -- Schiffskampf (User 2026-12-09: „abwechseln nach 2–3 Salven“): Kamera wechselt alle SWAP s zwischen den Schiffen
  if sec > 0 and sec % SWAP == 0 and c.own and c.foe and c.own.valid and c.foe.valid and c.own.surface
    and c.foe.surface and sec + 4 < sc.dur then
    cam_ship(c.side == c.foe and c.own or c.foe)
  end
  if c.sat and sec >= SAT_BOMB and c.sat_at and not c.sat_dropped then
    -- Basis außer Reichweite: Satellit fliegt hin, nächste Sekunde neu versuchen
    local ok, r = pcall(sats.drop_at, player_force(), c.sat, c.sat_at.x, c.sat_at.y)
    if ok and r == true then
      c.sat_dropped = true
      log("[nh-show] sat bomb " .. sec)
    else
      local e = sats.get(player_force(), c.sat)
      if e and not e.dest then e.dest = {x = c.sat_at.x, y = c.sat_at.y} end
      if not e then c.sat_dropped = true end
    end
  end
  -- Kamera-Ziel weg (Schiff explodiert/abgezogen): auf das andere Schiff
  local k = c.cam
  if k and not (k.surface and k.surface.valid) then
    if c.own and c.own.valid then cam_ship(c.own, 0.5) elseif c.foe and c.foe.valid then cam_ship(c.foe, 0.5) end
  end
  if sec >= sc.dur then
    show.next()
    return
  end
  for _, p in pairs(game.connected_players) do show.gui(p) end
end

-- Anzeige oben in der Mitte
function show.gui(player)
  local s = st()
  local old = player.gui.screen[FRAME]
  if not s or not SCENES[s.i] then
    if old then old.destroy() end
    return
  end
  local sc = SCENES[s.i]
  local left = math.max(0, sc.dur - math.floor((game.tick - s.started) / 60))
  if old and old.tags and old.tags.i == s.i then
    local t = old.head and old.head.time
    if t then t.caption = {"nomad-hive.show-left", left} end
    return
  end
  local loc = old and old.location
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = FRAME, direction = "vertical", tags = {i = s.i}}
  frame.style.padding = 6
  frame.style.maximal_width = 620
  local head = frame.add{type = "flow", name = "head", direction = "horizontal"}
  head.style.horizontal_spacing = 8
  head.style.vertical_align = "center"
  head.add{type = "label", style = "caption_label",
    caption = {"nomad-hive.show-title", s.i, #SCENES, {"nomad-hive.show-" .. sc.key}}}
  local push = head.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  push.style.minimal_width = 12
  head.add{type = "label", name = "time", caption = {"nomad-hive.show-left", left}}
  head.add{type = "button", caption = {"nomad-hive.show-next"}, tags = {nh = "show_next"}}
  head.add{type = "button", caption = {"nomad-hive.show-stop"}, tags = {nh = "show_stop"}}
  local text = frame.add{type = "label", caption = {"nomad-hive.show-" .. sc.key .. "-text"}}
  text.style.single_line = false
  text.style.maximal_width = 600
  if loc then
    frame.location = loc
  else
    local w = math.floor(620 * player.display_scale)
    frame.location = {x = math.max(0, math.floor((player.display_resolution.width - w) / 2)), y = math.floor(40 * player.display_scale)}
  end
end

function show.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  if tags.nh == "show_next" then show.next() return true end
  if tags.nh == "show_stop" then show.stop() return true end
  return false
end

function show.command(cmd)
  local player = cmd.player_index and game.get_player(cmd.player_index)
  local arg = (cmd.parameter or ""):match("%S+")
  if arg == "stop" then show.stop()
  elseif arg == "weiter" or arg == "next" then show.next()
  elseif arg == "liste" or arg == "list" then
    local target = player or game
    for i, sc in ipairs(SCENES) do target.print({"", i, ". ", {"nomad-hive.show-" .. sc.key}, " (", sc.dur, " s)"}) end
  else
    show.start(player, tonumber(arg))
  end
end

function show.status(detail)
  local s = st()
  if not s then return nil end
  local sc = SCENES[s.i]
  local c = s.ctx or {}
  local function hub(p) return p and p.valid and p.hub and p.hub.valid and math.floor(p.hub.health) or false end
  local out = {i = s.i, key = sc and sc.key, sec = math.floor((game.tick - s.started) / 60), own = hub(c.own), foe = hub(c.foe)}
  if c.troops then
    local n = 0
    for _, u in pairs(c.troops) do if u.valid then n = n + 1 end end
    out.troops = n
  end
  local site = c.site
  if site and site.surface and site.surface.valid then
    local at, r = site.base_at, (site.no_land or 60) + 80
    local area = {{at.x - r, at.y - r}, {at.x + r, at.y + r}}
    out.foes = site.surface.count_entities_filtered{type = "unit", area = area}
      - site.surface.count_entities_filtered{type = "unit", area = area, force = player_force()}
    if detail then
      local by = {}
      for _, u in pairs(site.surface.find_entities_filtered{type = "unit", area = {{at.x - r, at.y - r}, {at.x + r, at.y + r}}}) do
        local k = u.force.name .. ":" .. u.name
        by[k] = (by[k] or 0) + 1
      end
      out.by = by
      out.base_at, out.from, out.no_land, out.surface = at, c.from, site.no_land, site.surface.name
    end
  end
  return out
end

return show
