-- Nomad Hive: feindliche Fabrik-Stationen, Hive-Schiffe, Drohnen und Soldaten.
-- Stufe 1: Force der Hive, Kaserne, Einheiten. Stufe 2 (grob): Schiffskampf zwischen Plattformen, Enterer, Startkampf.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local gui = require("scripts.gui")
local movers = require("scripts.movers")
local mortar = require("scripts.mortar")
local shields = require("scripts.shields")
local threat = require("scripts.threat")
local sites = require("scripts.hive-sites")
local sats = require("scripts.satellites")
local invasions = require("scripts.invasions")
local windows = require("scripts.windows")
local power = require("scripts.hive-power")
local allies = require("scripts.allies")
local allybar = require("scripts.ally-bar")
local lootfly = require("scripts.loot-fly")
local thudland = require("scripts.thud-land")
combat.on_won = function(force) sites.on_won(force) end

local function hive_force()
  local force = game.forces[config.FORCE]
  if not force then
    force = game.create_force(config.FORCE)
    force.ai_controllable = true
  end
  -- Beisser und Hive lassen sich in Ruhe (beide gegen den Spieler).
  local enemy = game.forces["enemy"]
  if enemy then
    force.set_cease_fire(enemy, true)
    enemy.set_cease_fire(force, true)
  end
  return force
end

script.on_init(hive_force)
script.on_configuration_changed(hive_force)

script.on_nth_tick(config.FIRE_TICKS, function(event)
  combat.tick()
  sats.move()
  windows.tick()
  allies.tick(event.tick)
  allybar.tick()
  thudland.tick()
  if event.tick % 300 == 0 then invasions.regroup() end
  threat.tick()
  if event.tick % 300 == 0 then
    sites.tick()
    sats.tick()
    invasions.tick()
  end
  if event.tick % 600 == 0 then ships.check_start() end
end)

script.on_event(defines.events.on_tick, function(event)
  movers.on_tick(event)
  lootfly.on_tick(event)
end)
script.on_event(defines.events.on_script_trigger_effect, function(event)
  mortar.on_trigger(event)
  invasions.on_trigger(event)
end)
script.on_event(defines.events.on_entity_damaged, combat.on_damaged)
script.on_event(defines.events.on_gui_opened, function(event)
  gui.on_opened(event)
  local player = game.get_player(event.player_index)
  if player then thudland.refresh(player) end
end)
script.on_event(defines.events.on_gui_click, function(event)
  if allybar.on_click(event) then return end
  if thudland.on_click(event) then return end
  if windows.on_click(event) then return end
  gui.on_click(event)
end)
script.on_event(defines.events.on_research_finished, function(event)
  threat.on_research_finished(event)
  sites.on_research_finished(event)
  invasions.on_research_finished(event)
end)
script.on_event(defines.events.on_space_platform_changed_state, ships.on_platform_state)
local died_filter = {}
for _, n in pairs(power.DIED_NAMES) do died_filter[#died_filter + 1] = {filter = "name", name = n} end
script.on_event(defines.events.on_entity_died, power.on_died, died_filter)
script.on_event(defines.events.on_robot_built_entity, power.on_robot_built, died_filter)
script.on_event({"nh-troops-click", "nh-troops-queue", "nh-troops-cancel"}, allybar.on_input)
script.on_event(defines.events.on_gui_location_changed, allybar.on_moved)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed},
  allybar.on_display)
script.on_event(defines.events.on_entity_cloned, allies.on_cloned, {{filter = "name", name = "nh-ally-barracks"}})

-- Zielwerkzeug: Rahmen = Ziele der Laser, Rahmen mit Umschalt = Markierung loeschen.
local function on_aim(event, clear)
  if event.item ~= "nh-targeting" then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local n = combat.set_aim(player, event.surface, clear and {} or event.entities)
  if n < 0 then player.print({"nomad-hive.aim-no-fight"})
  elseif n == 0 then player.print({"nomad-hive.aim-cleared"})
  else player.print({"nomad-hive.aim-set", n}) end
end
script.on_event(defines.events.on_player_selected_area, function(event)
  if sats.on_selected(event) then return end
  on_aim(event, false)
end)
script.on_event(defines.events.on_player_alt_selected_area, function(event) on_aim(event, true) end)

-- Konsole (Admins): /nh-ship <art> holt ein Hive-Schiff an den Ort des Schiffs, auf dem man steht.
local function ship_command(command, kind)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if not player.admin then player.print({"nomad-hive.command-admin"}) return end
  local platform = player.surface.platform
  if not (platform and platform.space_location) then player.print({"nomad-hive.command-no-platform"}) return end
  if not config.SHIPS[kind] then
    local names = {}
    for name in pairs(config.SHIPS) do names[#names + 1] = name end
    table.sort(names)
    player.print({"nomad-hive.command-kinds", table.concat(names, ", ")})
    return
  end
  if not ships.spawn(kind, platform.space_location.name, player.force) then player.print({"nomad-hive.command-failed"}) end
end

commands.add_command("nh-scout", {"nomad-hive.command-scout"}, function(command) ship_command(command, "scout") end)
commands.add_command("nh-ship", {"nomad-hive.command-ship"}, function(command)
  ship_command(command, command.parameter and command.parameter:match("%S+") or "")
end)
-- /nh-skip: laufende Angriffs-Countdowns auf 10 s; /nh-threat <forschung>: Angriff wie nach dieser Forschung.
local function admin(command)
  local player = command.player_index and game.get_player(command.player_index)
  if player and not player.admin then player.print({"nomad-hive.command-admin"}) return nil end
  return player
end
-- /nh-mission: sofort ein Hive-Signal (Mission) öffnen.
commands.add_command("nh-mission", {"nomad-hive.command-mission"}, function(command)
  local player = admin(command)
  if command.player_index and not player then return end
  -- /nh-mission [art] [stufe 0–8] [planet], z. B. „/nh-mission 3 nauvis“ oder „/nh-mission werft 5 fulgora“
  local kind, tier, planet
  for word in (command.parameter or ""):gmatch("%S+") do
    if tonumber(word) then tier = tonumber(word)
    elseif game.planets[word] then planet = word
    else kind = word end
  end
  local m = sites.open_mission(kind, tier, planet)
  local target = player and player.force or game
  if m then target.print({"nomad-hive.command-mission-ok", config.loc_name(sites.location(m))})
  else target.print({"nomad-hive.command-mission-none"}) end
end)
commands.add_command("nh-skip", {"nomad-hive.command-skip"}, function(command)
  if admin(command) then threat.skip() end
end)
commands.add_command("nh-threat", {"nomad-hive.command-threat"}, function(command)
  local player = admin(command)
  if not player then return end
  local tech = command.parameter and command.parameter:match("%S+") or ""
  if not threat.trigger(player.force, tech) then
    local names = {}
    for name in pairs(config.TRIGGERS) do names[#names + 1] = name end
    table.sort(names)
    player.print({"nomad-hive.command-kinds", table.concat(names, ", ")})
  end
end)

-- /nh-hive-unlock [planet]: Hive-Ort(e) auf der Sternenkarte freischalten (Test, bis es eine Forschung gibt).
commands.add_command("nh-hive-unlock", {"nomad-hive.command-hive-unlock"}, function(command)
  local player = admin(command)
  if not player then return end
  local wanted = command.parameter and command.parameter:match("%S+")
  for name in pairs(prototypes.space_location) do
    local parent = name:match("^nh%-hive%-(.+)$")
    if parent and (not wanted or wanted == parent) then
      player.force.unlock_space_location(name)
      player.print({"nomad-hive.hive-unlocked", {"space-location-name." .. name}})
      sites.ensure(parent)
    end
  end
end)

-- Test-Aufrufe (fuer Headless-Tests und Konsole).
remote.add_interface("nomad-hive", {
  force = function() return hive_force() end,

  -- Hive-Schiff der Art `kind` am Ort `location`; gibt die Plattform zurueck.
  spawn_ship = function(kind, location)
    return ships.spawn(config.resolve(kind or "scout") or kind, location or "nauvis")
  end,

  -- Angriff wie nach Forschung 	ech fuer orce_name.
  trigger = function(force_name, tech) return threat.trigger(game.forces[force_name], tech) end,
  pending = function(force_name) return threat.pending(game.forces[force_name]) end,
  -- Invasion sofort: art = "pods" | "crash" | "landing", auf `planet` (Hive dieses Planeten), Schiff `kind`.
  invade = function(force_name, art, planet, kind)
    local force = game.forces[force_name or "player"]
    if not force then error("Unbekannte Force " .. tostring(force_name)) end
    if art ~= "pods" and art ~= "crash" and art ~= "landing" then
      force.print({"nomad-hive.invasion-fail-kind"})
      return false
    end
    local ok, why = invasions.start(force, {invasion = art, planet = planet or "nauvis", hive = planet or "nauvis",
      kind = kind or "raider"})
    if not ok then force.print({"nomad-hive.invasion-fail-" .. (why or "no-site"), planet or "nauvis", kind or "raider"}) end
    return ok
  end,
  outposts = function() return invasions.status() end,
  open_mission = function(kind, tier, planet) return sites.open_mission(kind, tier, planet) end,
  skip = function() threat.skip() end,
  -- Zeitraffer setzen (Einstellungen darf nur der eigene Mod schreiben).
  unlock_hive = function(force, parent)
    game.forces[force].unlock_space_location("nh-hive-" .. parent)
    sites.ensure(parent)
  end,
  site_status = function(parent) return sites.status(parent) end,
  colony_status = function() return sites.colony_status() end,  -- Test: wache Mütter, Kolonieschiffe
  allies_status = function() return allies.status() end,
  -- Alle Kasernen der Force füllen: remote.call("nomad-hive", "fill_barracks", force_name, item?)
  fill_barracks = function(force, item) return allies.fill(game.forces[force or "player"], item) end,
  -- Tests: Beute fliegen lassen / im Orbit warten lassen (scripts/loot-fly.lua)
  loot_fly = function(target, items, side) return lootfly.send(target, items, nil, side) end,
  loot_wait = function(location, planet, items) lootfly.wait(location, planet, items) end,
  power_of = function(turret) return combat.power_of(turret) end,  -- Test: Stärke eines Turms im Schiffskampf
  -- Befehl wie aus der Truppen-Leiste an alle Truppen der Force auf `surface` (Tests).
  ally_order = function(force, surface, kind, pos, queue, sel)
    return allies.order({force = game.forces[force], surface = surface, index = 0}, sel or {all = true}, kind, pos, queue)
  end,
  sat_status = function(force) return sats.status(game.forces[force]) end,
  set_time_scale = function(value) settings.global["nh-time-scale"] = {value = value} end,

  -- Kampf zwischen zwei Plattformen starten.
  engage = function(a, b) combat.engage(a, b) end,

  -- Zustand fuer Tests: Anzahl Kaempfe, Hive-Schiffe, bewegte Einheiten.
  state = function()
    return {fights = table_size(storage.fights or {}), ships = table_size(storage.hive_ships or {}),
      movers = table_size(storage.movers or {})}
  end,

  -- Schildzustand einer Plattform (fuer Tests).
  shield_status = function(platform) return shields.status(platform) end,

  -- Kaserne der Hive setzen.
  spawn_barracks = function(surface, position)
    return surface.create_entity{name = "nh-barracks", position = position, force = hive_force()}
  end,

  -- `count` Einheiten `name` bei `position` erzeugen, optional Angriff auf `target`.
  spawn_units = function(surface, position, name, count, target)
    local units = {}
    for i = 1, count or 1 do
      local pos = surface.find_non_colliding_position(name, position, 10, 0.5) or position
      local unit = surface.create_entity{name = name, position = pos, force = hive_force()}
      if unit then
        if target then
          unit.commandable.set_command{type = defines.command.attack_area, destination = target, radius = 20,
            distraction = defines.distraction.by_anything}
        end
        movers.add(unit)
        units[#units + 1] = unit
      end
    end
    return units
  end
})
