-- Aufklärungssatelliten (prototypes/satellite.lua). User, 2026-12-03: „Satelliten, die man überall hinsenden kann;
-- es dauert eine Weile, wenn es weit weg ist, und kostet Treibstoff (mehr für längere Strecken). Wird ein Planet
-- gelöscht, ist auch der Satellit weg (die Hive räumt alles auf). Mit Logik-Anschluss zum Automatisieren.“
--
-- Das Satelliten-Silo (eine Kiste auf einem Schiff) startet einen Satelliten zu einem freigeschalteten Ort: Planet,
-- Platz (Nauvis 1 …) oder Hive-Mutter. Ziel im Silo-Fenster oder per Logik-Netz (Orts-Signal = Ziel, S > 0 = Start).
-- Treibstoff: Raketentreibstoff im Silo oder Triebwerks-Treibstoff + Oxidator in den beiden Rohranschlüssen
-- (unsichtbare Tanks unten links/rechts). Reisezeit und Treibstoff wachsen mit dem Abstand auf der Sternenkarte.
-- Angekommen gibt er dauerhafte Live-Sicht (verstecktes Radar), ortet Kolonien und meldet Hive-Schiffe. Keine
-- Lebensdauer; über einem Hive-Ort mit lebender Station wird er abgeschossen; Oberfläche gelöscht → verloren.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local sites = require("scripts.hive-sites")
local intel = require("scripts.intel")

local sats = {}

local LAUNCHER, ITEM, FUEL = "nh-satellite-launcher", "nh-recon-satellite", "rocket-fuel"
local PORTS = {{"nh-silo-port-fuel", -1, "thruster-fuel"}, {"nh-silo-port-oxidizer", 1, "thruster-oxidizer"}}
local TOOL = "nh-satellite-control"
local BOMB_ITEM, BOMB_TOOL, BOMB_TECH = "nh-recon-satellite-bomb", "nh-sat-bomb-target", "nh-sat-cluster-bomb"
local PANEL = "nh_silo_panel"
local SIGNAL_GO = {type = "virtual", name = "signal-S"}

-- Stufe einer Forschungsreihe (0 = nichts erforscht).
local function level(force, name, max)
  local l = 0
  for i = 1, max do
    local t = force.technologies[name .. "-" .. i]
    if t and t.researched then l = i end
  end
  return l
end

-- Auge passend zu den Forschungen der Force.
local function eye_name(force)
  return "nh-satellite-eye-" .. (1 + level(force, "nh-sat-optics", 3)) .. "-" .. (1 + level(force, "nh-sat-scan", 2))
end
local function speed(force) return config.SAT_SPEED[1 + level(force, "nh-sat-drive", 5)] end
local function travel_mult(force) return config.SAT_TRAVEL_MULT[1 + level(force, "nh-sat-drive", 5)] end
local function fuel_mult(force) return config.SAT_FUEL_MULT[1 + level(force, "nh-sat-fuel", 3)] end
local function bomb_unlocked(force)
  local t = force.technologies[BOMB_TECH]
  return t and t.researched
end
-- Live-Radius (Felder) aus der Optik-Stufe im Namen des Auges (nh-satellite-eye-<optik>-<scan>).
local function live_radius(eye)
  local optic = tonumber(eye.name:match("^nh%-satellite%-eye%-(%d)")) or 1
  return 32 * ({3, 4, 6, 8})[optic] + 16
end
function sats.signal_bonus(force) return level(force, "nh-sat-signal", 2) * config.SAT_SIGNAL_BONUS end

local function data()
  storage.nh_sats = storage.nh_sats or {}
  return storage.nh_sats
end
local function flights()
  storage.nh_sat_flights = storage.nh_sat_flights or {}
  return storage.nh_sat_flights
end
local function silos()
  storage.nh_silos = storage.nh_silos or {}
  return storage.nh_silos
end

local function key(force, location) return force.index .. "|" .. location end

-- Flüssigkeit an einem Rohranschluss: ganze Leitung (Fluid-Segment), sonst nur der Tank selbst.
local function port_amount(port)
  if not (port and port.valid) then return 0 end
  if port.has_fluid_segment(1) then
    local f = port.get_fluid_segment_fluid(1)
    return f and f.amount or 0
  end
  return port.get_fluid_count()
end
local function port_take(port, amount)
  if port.has_fluid_segment(1) then port.remove_fluid_segment_fluid(1, amount) else port.remove_fluid(1, amount) end
end
local function loc_name(location) return config.loc_name(location) end

function sats.get(force, location) return data()[key(force, location)] end

------------------------------------------------------------------------------------------------- Strecke

-- Lage auf der Sternenkarte; Schiffe unterwegs zwischen zwei Orten liegen anteilig dazwischen.
local function map_pos(name)
  local p = prototypes.space_location[name]
  return p and p.position
end

local function platform_pos(platform)
  if platform.space_location then return map_pos(platform.space_location.name) end
  local c = platform.space_connection
  if c and c.from and c.to then
    local a, b = map_pos(c.from.name), map_pos(c.to.name)
    if a and b then
      local t = platform.distance or 0
      return {x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t}
    end
  end
end

local function distance_km(platform, target)
  local a, b = platform_pos(platform), map_pos(target)
  if not (a and b) then return 0 end
  local dx, dy = a.x - b.x, a.y - b.y
  return math.floor(math.sqrt(dx * dx + dy * dy) * config.SAT_KM)
end

-- Items aller Qualitäten (get_item_count/remove ohne Qualität sehen in 2.1 nur „normal“ – vorher startete ein Silo
-- mit Qualitäts-Satelliten oder -Treibstoff nie).
local function inv_count(inv, name)
  local n = 0
  for _, it in pairs(inv.get_contents()) do
    if it.name == name then n = n + it.count end
  end
  return n
end

-- Beste vorhandene Qualität eines Items (Stufe, Name) oder nil.
local function best_quality(inv, name)
  local best
  for _, it in pairs(inv.get_contents()) do
    if it.name == name then
      local q = prototypes.quality[it.quality or "normal"]
      if q and (not best or q.level > best.level) then best = q end
    end
  end
  return best
end

-- `n` Stück nehmen; Satelliten die beste Qualität zuerst, Treibstoff die schlechteste.
local function inv_take(inv, name, n, best_first)
  local list = {}
  for _, it in pairs(inv.get_contents()) do
    if it.name == name then list[#list + 1] = it end
  end
  table.sort(list, function(a, b)
    local la, lb = prototypes.quality[a.quality or "normal"].level, prototypes.quality[b.quality or "normal"].level
    if best_first then return la > lb end
    return la < lb
  end)
  for _, it in ipairs(list) do
    if n <= 0 then break end
    n = n - inv.remove{name = name, quality = it.quality, count = math.min(n, it.count)}
  end
end

local function qlevel(e) return (e and e.valid and e.quality and e.quality.level) or 0 end

-- Kosten und Reisezeit (Sekunden) eines Starts über km. Qualität (User, 2026-12-03): Silo −8 % Treibstoff je Stufe,
-- Satellit +10 % Reisetempo je Stufe.
local function cost(force, km, silo_level, sat_level)
  local f = config.SAT_FUEL
  local k = math.ceil(km / 1000)
  local seconds = math.ceil((config.SAT_TRAVEL.base + config.SAT_TRAVEL.per_1000km * k) / travel_mult(force)
    / (1 + 0.1 * (sat_level or 0)))
  local m = fuel_mult(force) * (1 - 0.08 * (silo_level or 0))
  return math.max(1, math.ceil((f.rocket.base + f.rocket.per_1000km * k) * m)),
    math.ceil((f.fluid.base + f.fluid.per_1000km * k) * m), seconds
end

------------------------------------------------------------------------------------------------- Ziele

-- Orte, zu denen die Force Satelliten schicken kann: freigeschaltete Planeten (auch Plätze und Mütter).
local function targets(force)
  local list, pins = {}, {}
  for name in pairs(game.planets) do
    if prototypes.space_location[name] and force.is_space_location_unlocked(name) then list[#list + 1] = name end
  end
  -- Spuren (scripts/intel.lua): gesperrte Plätze, die man per Satellit aufdecken kann – zuerst
  for _, name in pairs(intel.targets(force)) do
    if game.planets[name] and not force.is_space_location_unlocked(name) then pins[#pins + 1] = name end
  end
  table.sort(pins)
  table.sort(list, function(a, b)
    local pa, pb = prototypes.space_location[a], prototypes.space_location[b]
    if pa.order ~= pb.order then return pa.order < pb.order end
    return a < b
  end)
  for i = #pins, 1, -1 do table.insert(list, 1, pins[i]) end
  return list
end

local function in_flight(force, location)
  for _, fl in pairs(flights()) do
    if fl.force == force.index and fl.location == location then return fl end
  end
end

-- Warum ein Start (noch) nicht geht, sonst nil. Liefert dazu Kosten, Reisezeit, km und Bezahlart.
-- with_bomb: Satellit mit Clusterbombe (eigenes Item) statt eines normalen.
local function check(silo, target, with_bomb)
  local force = silo.force
  local platform = silo.surface.platform
  if not (platform and platform.valid) then return "nomad-hive.silo-no-platform" end
  if not (game.planets[target] and (force.is_space_location_unlocked(target) or intel.pin_at(force, target))) then
    return "nomad-hive.silo-bad-target"
  end
  local inv = silo.get_inventory(defines.inventory.chest)
  if not inv then return "nomad-hive.silo-no-sat" end
  if data()[key(force, target)] then return "nomad-hive.silo-has-sat" end
  if in_flight(force, target) then return "nomad-hive.silo-in-flight" end
  local km = distance_km(platform, target)
  local sat_q = best_quality(inv, with_bomb and BOMB_ITEM or ITEM)
  local rocket, fluid, seconds = cost(force, km, qlevel(silo), sat_q and sat_q.level or 0)
  -- Ziel ist der Ort, an dem das Schiff gerade steht (User, 2026-12-03: „sollte sehr schnell gehen“): nur hinunter
  if platform.space_location and platform.space_location.name == target then
    km, rocket, fluid, seconds = 0, 1, 50, config.SAT_TRAVEL.here or 10
  end
  if not sat_q then
    return with_bomb and "nomad-hive.silo-no-bomb-sat" or "nomad-hive.silo-no-sat", rocket, fluid, seconds, km
  end
  if inv_count(inv, FUEL) >= rocket then return nil, rocket, fluid, seconds, km, "rocket" end
  local s = silos()[silo.unit_number]
  local ok = s ~= nil
  for _, port in pairs(s and s.ports or {}) do
    if port_amount(port) < fluid then ok = false end
  end
  if ok then return nil, rocket, fluid, seconds, km, "fluid" end
  return "nomad-hive.silo-no-fuel", rocket, fluid, seconds, km
end

------------------------------------------------------------------------------------------------- Aussetzen

local function deploy(force, location, quality)
  local planet = game.planets[location]
  if not planet then return false end
  -- Spur: erst die Mission dort entstehen lassen (Basis, Station), dann den Satelliten über die Basis setzen
  intel.on_arrival(force, location)
  local surface = planet.surface or planet.create_surface()
  local parent = sites.parent_of(location)
  -- Auge: auf Planeten bei (0, 0), über einem Hive-Ort genau über der Basis (unzerstörbar, kein militärisches Ziel).
  local pos = {x = 0, y = 0}
  local site = parent and sites.get(parent)
  if site and site.base_at then pos = {x = site.base_at.x, y = site.base_at.y} end
  surface.request_to_generate_chunks(pos, 4)
  local eye = surface.create_entity{name = eye_name(force), position = pos, force = force}
  if not eye then return false end
  eye.destructible = false
  local s = {
    force = force.index, location = location, eye = eye, launched = game.tick,
    scan_at = not parent and game.tick + config.ticks(config.SAT_SCAN) or nil,
    -- Qualität des Satelliten: je Stufe 30 % länger, bis die Wachstation ihn abschießt
    shoot_at = parent and sites.station_alive(parent)
      and game.tick + math.floor(config.SAT_SHOT_DOWN * (1 + config.QUALITY_BONUS * (quality or 0))) or nil,
    quality = quality
  }
  data()[key(force, location)] = s
  -- Sofort aufdecken (das Radar allein deckt nur fertig erzeugte Chunks und erst nach und nach auf).
  force.chart(surface, {{pos.x - 160, pos.y - 160}, {pos.x + 160, pos.y + 160}})
  config.tell(force, {"nomad-hive.sat-arrived", loc_name(location)})
  if s.shoot_at then
    config.tell(force, {"nomad-hive.sat-in-danger", loc_name(location), string.format("%.1f", (s.shoot_at - game.tick) / 3600)})
  end
  return true
end

-- Start: Satellit und Treibstoff nehmen, Flug eintragen, Rakete steigt aus dem Silo.
local function launch(silo, target, with_bomb)
  local why, rocket, fluid, seconds, km, pay = check(silo, target, with_bomb)
  if why then return false, why end
  local inv = silo.get_inventory(defines.inventory.chest)
  local force = silo.force
  local bomb = with_bomb and true or false
  local sat_q = best_quality(inv, bomb and BOMB_ITEM or ITEM)
  inv_take(inv, bomb and BOMB_ITEM or ITEM, 1, true)
  if pay == "rocket" then
    inv_take(inv, FUEL, rocket)
  else
    for _, port in pairs(silos()[silo.unit_number].ports) do port_take(port, fluid) end
  end
  local fl = {force = force.index, location = target, arrive_at = game.tick + seconds * 60, from = silo.surface.platform.name,
    bomb = bomb, quality = sat_q and sat_q.level or 0}
  table.insert(flights(), fl)
  local p = silo.position
  pcall(silo.surface.create_entity, {name = "nh-fx-rocket", position = {p.x, p.y - 0.5}, target = {p.x, p.y - 80},
    speed = 0.6, force = force})
  silo.surface.play_sound{path = "utility/build_large", position = p}
  config.tell(force, {bomb and "nomad-hive.sat-launched-bomb" or "nomad-hive.sat-launched", silo.surface.platform.name, loc_name(target), tostring(km),
    string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)})
  return true
end

local function lose(k, s, message)
  data()[k] = nil
  if s.eye and s.eye.valid then s.eye.destroy() end
  local force = game.forces[s.force]
  if force and message then
    config.tell(force, {message, loc_name(s.location)})
    force.play_sound{path = "utility/alert_destroyed"}
  end
end

-- Auge an eine neue Stelle setzen (neu erzeugen; Radare lassen sich nicht zuverlässig teleportieren).
local function place_eye(s, pos, name)
  local old = s.eye
  local surface = old.surface
  local force = old.force
  surface.request_to_generate_chunks(pos, 2)
  local eye = surface.create_entity{name = name or old.name, position = pos, force = force}
  if not eye then return false end
  eye.destructible = false
  old.destroy()
  s.eye = eye
  return true
end

------------------------------------------------------------------------------------------------- Silos

-- Rohranschlüsse (unsichtbare Tanks) in den unteren Ecken setzen, falls sie fehlen.
local function ensure_ports(silo)
  local s = silos()[silo.unit_number]
  if not s then
    s = {entity = silo, ports = {}}
    silos()[silo.unit_number] = s
  end
  for i, def in ipairs(PORTS) do
    local port = s.ports[i]
    if not (port and port.valid) then
      local p = silo.position
      port = silo.surface.create_entity{name = def[1], position = {p.x + def[2], p.y + 1}, force = silo.force,
        create_build_effect_smoke = false}
      if port then port.destructible = false end
      s.ports[i] = port
    end
  end
  return s
end

-- Logik-Netz lesen: Ziel = Orts-Signal mit dem größten Wert, Start bei S > 0.
local function circuit_target(silo)
  local ok, signals = pcall(silo.get_signals, defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
  if not (ok and signals) then return end
  local go, bomb, best, best_v = false, false, nil, 0
  for _, sig in pairs(signals) do
    local id = sig.signal
    if id.type == "virtual" and id.name == SIGNAL_GO.name and sig.count > 0 then go = true end
    if id.type == "virtual" and id.name == "signal-B" and sig.count > 0 then bomb = true end
    if id.type == "space-location" and sig.count > best_v then best, best_v = id.name, sig.count end
  end
  if go then return best, bomb end
end

-- Alle 5 s: Silos finden (nur auf Schiffen möglich), Anschlüsse setzen, Logik-Starts.
local function silo_tick()
  local seen = {}
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, platform in pairs(force.platforms) do
        if platform.valid and platform.surface then
          for _, silo in pairs(platform.surface.find_entities_filtered{name = LAUNCHER, force = force}) do
            seen[silo.unit_number] = true
            ensure_ports(silo)
            local target, bomb = circuit_target(silo)
            if target then launch(silo, target, bomb) end
          end
        end
      end
    end
  end
  for unit, s in pairs(silos()) do
    if not seen[unit] then
      for _, port in pairs(s.ports) do if port.valid then port.destroy() end end
      silos()[unit] = nil
    end
  end
end

------------------------------------------------------------------------------------------------- Ticks

-- Jede Sekunde (control.lua): gesteuerte Satelliten fliegen ein Stück, Flüge kommen an, Silo-Fenster.
function sats.move()
  for _, s in pairs(data()) do
    if s.dest and s.eye and s.eye.valid then
      local p = s.eye.position
      local dx, dy = s.dest.x - p.x, s.dest.y - p.y
      local d = math.sqrt(dx * dx + dy * dy)
      local step = speed(s.eye.force)
      if d <= step then
        place_eye(s, s.dest)
        s.dest = nil
      else
        place_eye(s, {x = p.x + dx / d * step, y = p.y + dy / d * step})
      end
    end
  end
  local list = flights()
  for i = #list, 1, -1 do
    local fl = list[i]
    if game.tick >= fl.arrive_at then
      table.remove(list, i)
      local force = game.forces[fl.force]
      local sat = force and data()[key(force, fl.location)]
      if force and sat then
        config.tell(force, {"nomad-hive.sat-lost-in-space", loc_name(fl.location)})  -- dort ist schon einer (sollte nicht vorkommen)
      elseif force then
        if game.planets[fl.location] and deploy(force, fl.location, fl.quality) then
          if fl.bomb then data()[key(force, fl.location)].bomb = true end
        else
          config.tell(force, {"nomad-hive.sat-lost-in-space", loc_name(fl.location)})
        end
      end
    end
  end
  sats.gui_tick()
end

-- Steuer-Werkzeug: Klick/Ziehen auf der Karte → der Satellit über diesem Planeten fliegt dorthin.
-- Clusterbombe vom Satelliten `s` auf `pos` (im Live-Radius). Liefert true oder einen Grund.
local function drop(force, s, pos)
  local eye = s.eye
  if not (eye and eye.valid and s.bomb) then return "nomad-hive.sat-no-bomb" end
  local p = eye.position
  if math.sqrt((pos.x - p.x) ^ 2 + (pos.y - p.y) ^ 2) > live_radius(eye) then return "nomad-hive.sat-bomb-out-of-range" end
  eye.surface.create_entity{name = "nh-sat-cluster-shell", position = {pos.x, pos.y - config.SAT_BOMB.fall},
    target = pos, speed = 1, force = force}
  s.bomb = nil
  config.tell(force, {"nomad-hive.sat-bomb-dropped", loc_name(s.location),
    string.format("[gps=%d,%d,%s]", math.floor(pos.x), math.floor(pos.y), eye.surface.name)})
  return true
end

local function drop_bomb(player, s, pos)
  local r = drop(player.force, s, pos)
  if r == true then
    player.clear_cursor()
  else
    player.create_local_flying_text{text = {r}, create_at_cursor = true}
  end
end

-- Zum Test: Bombe des Satelliten über `location` auf (x, y).
function sats.drop_at(force, location, x, y)
  local s = data()[key(force, location)]
  if not s then return "no satellite" end
  return drop(force, s, {x = x, y = y})
end

function sats.on_selected(event)
  if event.item == BOMB_TOOL then
    local player = game.get_player(event.player_index)
    local surface = event.surface
    local planet = surface and surface.planet and surface.planet.name or (surface and surface.name)
    local s = player and planet and data()[key(player.force, planet)]
    if not (s and s.eye and s.eye.valid and s.bomb) then
      if player then player.print({"nomad-hive.sat-no-bomb"}) end
      return true
    end
    local a = event.area
    drop_bomb(player, s, {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2})
    return true
  end
  if event.item ~= TOOL then return false end
  local player = game.get_player(event.player_index)
  local surface = event.surface
  local planet = surface and surface.planet and surface.planet.name or (surface and surface.name)
  local s = player and planet and data()[key(player.force, planet)]
  if not (s and s.eye and s.eye.valid) then
    if player then player.print({"nomad-hive.sat-no-satellite"}) end
    return true
  end
  local a = event.area
  s.dest = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  player.print({"nomad-hive.sat-moving", loc_name(s.location),
    string.format("%d, %d", math.floor(s.dest.x), math.floor(s.dest.y))})
  return true
end

-- Knopf im Fenster: Fernansicht über dem Satelliten, Steuer-Werkzeug (bzw. Bomben-Zielwerkzeug) in die Hand.
function sats.take_control(player, location, bomb)
  local s = data()[key(player.force, location)]
  if not (s and s.eye and s.eye.valid) then return end
  if bomb and not s.bomb then return end
  -- Satelliten-Auswahl schließen, sobald man steuert (User, 2026-12-04)
  local win = player.gui.screen["nh_sat_win"]
  if win then win.destroy() end
  player.set_controller{type = defines.controllers.remote, surface = s.eye.surface, position = s.eye.position}
  player.clear_cursor()
  if player.cursor_stack then player.cursor_stack.set_stack{name = bomb and BOMB_TOOL or TOOL} end
  if bomb then
    player.create_local_flying_text{text = {"nomad-hive.sat-bomb-aim", tostring(live_radius(s.eye))},
      position = s.eye.position, surface = s.eye.surface}
  end
end

-- Alle 5 s: Silos, Scan, Abschuss, verlorene Augen (Oberfläche gelöscht), Auge nach Forschung tauschen.
function sats.tick()
  silo_tick()
  for k, s in pairs(data()) do
    local force = game.forces[s.force]
    if not force then
      lose(k, s, nil)
    elseif not (s.eye and s.eye.valid) then
      -- Die Hive hat die Oberfläche geräumt (Platz zurückgesetzt/gelöscht): Satellit verloren.
      lose(k, s, "nomad-hive.sat-cleared")
    elseif s.shoot_at and game.tick >= s.shoot_at then
      local parent = sites.parent_of(s.location)
      if parent and sites.station_alive(parent) then
        lose(k, s, "nomad-hive.sat-shot-down")
      else
        s.shoot_at = nil
      end
    else
      local want = eye_name(force)
      if s.eye.name ~= want then place_eye(s, s.eye.position, want) end
      local live = live_radius(s.eye)
      local p = s.eye.position
      s.eye.surface.request_to_generate_chunks(p, math.ceil(live / 32))
      force.chart(s.eye.surface, {{p.x - live, p.y - live}, {p.x + live, p.y + live}})
      if s.scan_at and game.tick >= s.scan_at then
        s.scan_at = nil
        if sites.reveal_planet(force, s.location) == 0 then
          if not sites.parent_of(s.location) then intel.on_scan(force, s.location) end
          local site = sites.get(s.location)
          if not (prototypes.space_location[sites.location(s.location)]) then
            config.tell(force, {"nomad-hive.sat-no-hive", loc_name(s.location)})
          elseif site and site.destroyed then
            config.tell(force, {"nomad-hive.sat-hive-destroyed", loc_name(s.location)})
          end
        end
      end
    end
  end
end

------------------------------------------------------------------------------------------------- Silo-Fenster

local function silo_open(player)
  local o = player.opened
  return o and player.opened_gui_type == defines.gui_type.entity and o.object_name == "LuaEntity" and o.valid
    and o.name == LAUNCHER and o or nil
end

local function fmt_time(seconds) return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60) end

-- Fenster neben dem Silo: Treibstoff, Ziele mit Entfernung, Kosten, Reisezeit und „Starten“, Hinweis Logik-Netz.
-- Neu aufgebaut nur, wenn sich Ziele/Zustände ändern (sonst gingen Klicks verloren); Countdown und Vorrat in place.
local function rows(player, silo)
  local out, sig = {}, {}
  for _, name in pairs(targets(player.force)) do
    local why, rocket, fluid, seconds, km = check(silo, name)
    -- "-" = Bombe nicht erforscht (Knopf fehlt); nil = Start möglich (nicht per and/or: check liefert dann nil)
    local why_b = "-"
    if bomb_unlocked(player.force) then why_b = (check(silo, name, true)) end
    local sat = data()[key(player.force, name)]
    local r = {name = name, why = why, why_b = why_b, rocket = rocket, fluid = fluid, seconds = seconds, km = km,
      sat = sat ~= nil, bomb = sat and sat.bomb or false, flight = in_flight(player.force, name),
      pin = intel.pin_at(player.force, name)}
    out[#out + 1] = r
    sig[#sig + 1] = table.concat({name, tostring(why), tostring(why_b), tostring(r.sat), tostring(r.bomb),
      tostring(r.flight ~= nil), tostring(km), tostring(rocket)}, ":")
  end
  return out, table.concat(sig, "|")
end

local function stock_caption(silo, s)
  local inv = silo.get_inventory(defines.inventory.chest)
  local function fl(i) return math.floor(port_amount(s.ports[i])) end
  local text = {"nomad-hive.silo-stock", inv_count(inv, ITEM), inv_count(inv, FUEL), fl(1), fl(2)}
  if bomb_unlocked(silo.force) then text = {"", text, "   ", {"nomad-hive.silo-stock-bombs", inv_count(inv, BOMB_ITEM)}} end
  return text
end

local function fill_panel(player, silo)
  local s = ensure_ports(silo)
  local list, sig = rows(player, silo)
  local rel = player.gui.relative
  local frame = rel[PANEL]
  if frame and frame.valid and frame.tags.sig == sig and frame.tags.silo == silo.unit_number then
    frame.inner.stock.caption = stock_caption(silo, s)
    for _, r in pairs(list) do
      local l = r.flight and frame.scroll.tbl["t_" .. r.name]
      if l then
        l.caption = {"nomad-hive.silo-state-flight", fmt_time(math.max(0, math.ceil((r.flight.arrive_at - game.tick) / 60)))}
      end
    end
    return
  end
  if frame and frame.valid then frame.destroy() end
  frame = rel.add{type = "frame", name = PANEL, direction = "vertical", caption = {"nomad-hive.silo-title"},
    anchor = {gui = defines.relative_gui_type.container_gui, position = defines.relative_gui_position.right,
      name = LAUNCHER}, tags = {sig = sig, silo = silo.unit_number}}
  local inner = frame.add{type = "frame", name = "inner", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.add{type = "label", name = "stock", caption = stock_caption(silo, s)}
  local hint = inner.add{type = "label", caption = {"nomad-hive.silo-circuit-hint"}}
  hint.style.single_line = false
  hint.style.maximal_width = 380
  hint.style.font_color = {r = 0.7, g = 0.7, b = 0.7}

  local scroll = frame.add{type = "scroll-pane", name = "scroll", direction = "vertical"}
  scroll.style.maximal_height = 420
  local tbl = scroll.add{type = "table", name = "tbl", column_count = 4}
  tbl.style.horizontal_spacing = 10
  tbl.style.vertical_spacing = 4
  tbl.style.top_padding = 6
  if #list == 0 then inner.add{type = "label", caption = {"nomad-hive.silo-no-targets"}} end
  for _, r in pairs(list) do
    local name = r.name
    local icon = tbl.add{type = "sprite", sprite = "space-location/" .. name}
    icon.style.size = 32
    icon.style.stretch_image_to_widget_size = true
    local col = tbl.add{type = "flow", direction = "vertical"}
    col.style.vertical_spacing = 0
    col.style.minimal_width = 230
    col.add{type = "label", caption = r.pin and {"nomad-hive.silo-pin", loc_name(name), {"nomad-hive.intel-source-" .. r.pin.source},
      r.pin.tier or 0} or loc_name(name), style = "caption_label"}
    local state
    if r.sat then
      state = r.bomb and {"nomad-hive.silo-state-sat-bomb"} or {"nomad-hive.silo-state-sat"}
    elseif r.flight then
      state = {"nomad-hive.silo-state-flight", fmt_time(math.max(0, math.ceil((r.flight.arrive_at - game.tick) / 60)))}
    elseif r.km then
      state = {"nomad-hive.silo-state-cost", tostring(r.km), tostring(r.rocket), tostring(r.fluid), fmt_time(r.seconds)}
    end
    if state then
      local l = col.add{type = "label", name = r.flight and ("t_" .. name) or nil, caption = state}
      l.style.font_color = {r = 0.75, g = 0.75, b = 0.75}
    end
    -- Spalte 3: Starten bzw. Steuern; Spalte 4: Mit Bombe starten bzw. Bombe abwerfen
    if r.sat then
      tbl.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
        tags = {nh = "sat_control", location = name}}.style.minimal_width = 100
      if r.bomb then
        tbl.add{type = "button", caption = {"nomad-hive.sat-bomb-button"}, style = "red_button",
          tooltip = {"nomad-hive.sat-bomb-button-tooltip"}, tags = {nh = "sat_bomb", location = name}}.style.minimal_width = 120
      else
        tbl.add{type = "empty-widget"}
      end
    else
      tbl.add{type = "button", caption = {"nomad-hive.silo-launch"}, style = "confirm_button",
        tags = {nh = "silo_launch", target = name}, enabled = r.why == nil,
        tooltip = r.why and {r.why} or {"nomad-hive.silo-launch-tooltip"}}.style.minimal_width = 100
      if r.why_b ~= "-" then
        tbl.add{type = "button", caption = {"nomad-hive.silo-launch-bomb"}, style = "red_button",
          tags = {nh = "silo_launch", target = name, bomb = true}, enabled = r.why_b == nil,
          tooltip = r.why_b and {r.why_b} or {"nomad-hive.silo-launch-bomb-tooltip"}}.style.minimal_width = 120
      else
        tbl.add{type = "empty-widget"}
      end
    end
  end
end

-- Silo-Fenster geöffnet (on_gui_opened) bzw. jede Sekunde, solange offen.
function sats.on_gui_opened(player)
  local silo = silo_open(player)
  if silo then fill_panel(player, silo) end
end

function sats.gui_tick()
  for _, player in pairs(game.connected_players) do
    local silo = silo_open(player)
    if silo then fill_panel(player, silo) end
  end
end

function sats.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "silo_launch" then
    local silo = silo_open(player)
    if silo then
      local ok, why = launch(silo, tags.target, tags.bomb)
      if not ok then player.print({why}) end
      fill_panel(player, silo)
    end
    return true
  elseif tags.nh == "sat_control" then
    sats.take_control(player, tags.location)
    return true
  elseif tags.nh == "sat_bomb" then
    sats.take_control(player, tags.location, true)
    return true
  end
  return false
end

------------------------------------------------------------------------------------------------- Berichte

-- Für die Fenster: Satelliten der Force mit Ort, Hive-Schiffen am Ort, und Flüge (unterwegs, Ankunft in s).
function sats.report(force)
  local list = {}
  for _, s in pairs(data()) do
    if s.force == force.index and s.eye and s.eye.valid then
      local hive_ships = {}
      for _, entry in pairs(ships.data()) do
        local p = entry.platform
        if p and p.valid and not entry.trader and not entry.civil and p.space_location and p.space_location.name == s.location then
          hive_ships[#hive_ships + 1] = p.name
        end
      end
      list[#list + 1] = {location = s.location, scanning = s.scan_at ~= nil, ships = hive_ships, danger = s.shoot_at ~= nil,
        bomb = s.bomb}
    end
  end
  for _, fl in pairs(flights()) do
    if fl.force == force.index then
      list[#list + 1] = {location = fl.location, flight = math.max(0, math.ceil((fl.arrive_at - game.tick) / 60)),
        ships = {}}
    end
  end
  table.sort(list, function(a, b) return a.location < b.location end)
  return list
end

-- Zum Test.
function sats.status(force)
  local out = {}
  for _, s in pairs(data()) do
    if s.force == force.index then out[s.location] = {valid = s.eye and s.eye.valid, scan = s.scan_at, shoot = s.shoot_at, bomb = s.bomb} end
  end
  for _, fl in pairs(flights()) do
    if fl.force == force.index then out[fl.location] = {flight = fl.arrive_at - game.tick} end
  end
  return out
end

-- Zum Test: Start aus dem ersten Silo der Force zu `target`.
-- Vorführung/Test (scripts/showcase.lua): Satellit sofort über `location` (ohne Silo/Flug), nicht abschießbar,
-- optional mit Clusterbombe und Ziel `dest`. Liefert den Eintrag.
function sats.place(force, location, dest, bomb)
  local k = key(force, location)
  if not data()[k] and not deploy(force, location, 0) then return nil end
  local s = data()[k]
  s.shoot_at, s.scan_at = nil, nil
  if bomb then s.bomb = true end
  if dest then s.dest = dest end
  return s
end

function sats.unplace(force, location)
  local k = key(force, location)
  local s = data()[k]
  if s then lose(k, s, nil) end
end

-- Spurenbuch-Knopf (User 2026-12-10): Satellit aus irgendeinem Silo der Force zu `target` starten, das Schiff des
-- Spielers zuerst. Gibt true bzw. false und den Grund des ersten Silos zurück ("nomad-hive.silo-none" ohne Silo).
function sats.send(player, target)
  local force = player.force
  local here = player.surface.platform
  local list = {}
  for _, platform in pairs(force.platforms) do
    if platform.valid and platform.surface then
      for _, silo in pairs(platform.surface.find_entities_filtered{name = LAUNCHER, force = force}) do
        if platform == here then table.insert(list, 1, silo) else list[#list + 1] = silo end
      end
    end
  end
  local first
  for _, silo in ipairs(list) do
    ensure_ports(silo)
    local why = check(silo, target)
    if not why then return launch(silo, target) end
    first = first or why
  end
  return false, first or "nomad-hive.silo-none"
end

-- Restflugzeit in Sekunden, wenn ein Satellit der Force nach `target` unterwegs ist.
function sats.flight_left(force, target)
  local fl = in_flight(force, target)
  return fl and math.max(0, math.ceil((fl.arrive_at - game.tick) / 60)) or nil
end

function sats.launch_from(force, target, with_bomb)
  for _, platform in pairs(force.platforms) do
    for _, silo in pairs(platform.surface.find_entities_filtered{name = LAUNCHER, force = force}) do
      ensure_ports(silo)
      return launch(silo, target, with_bomb)
    end
  end
  return false, "no silo"
end

return sats
