-- Nomad Hive: feindliche Fabrik-Stationen, Hive-Schiffe, Drohnen und Soldaten.
-- Stufe 1: Force der Hive, Kaserne, Einheiten. Stufe 2 (grob): Schiffskampf zwischen Plattformen, Enterer, Startkampf.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local gui = require("scripts.gui")
local battlebar = require("scripts.battle-bar")
local movers = require("scripts.movers")
local mortar = require("scripts.mortar")
local shields = require("scripts.shields")
local sr = require("scripts.ship-repair")
local shipstatus = require("scripts.ship-status")
local threat = require("scripts.threat")
local sites = require("scripts.hive-sites")
local turretassist = require("scripts.turret-assist")
local sats = require("scripts.satellites")
local invasions = require("scripts.invasions")
local windows = require("scripts.windows")
local slotbar = require("scripts.slot-bar")
local power = require("scripts.hive-power")
local allies = require("scripts.allies")
local air_weapons = require("scripts.air-weapons")
local counter = require("scripts.counter-strike")
local hiveweapons = require("scripts.hive-weapons")
local vaultgui = require("scripts.vault-gui")
local missions_mod = require("scripts.missions")
local allybar = require("scripts.ally-bar")
local lootfly = require("scripts.loot-fly")
local thudland = require("scripts.thud-land")
local progress_mod = require("scripts.progress")
local shieldnet = require("scripts.shield-net")
local trader = require("scripts.trader")
local start = require("scripts.start")
local hivelabs = require("scripts.hive-labs")
local skills = require("scripts.hive-skills")
local wrecks = require("scripts.wrecks")
local salvage = require("scripts.salvage")
local raceplans = require("scripts.race-plans")
local terranbase = require("scripts.terran-base")
local loottab = require("scripts.loot-tab")
local lanes = require("scripts.lanes")
local lanewin = require("scripts.lane-window")
local autofire = require("scripts.auto-fire")
local podwin = require("scripts.pod-window")
local droppods = require("scripts.drop-pods")
local grounddrop = require("scripts.ground-drop")
local podst = require("scripts.pod-stations")
local cc = require("scripts.command-center")
local ermshortcuts = require("scripts.erm-shortcuts")
local civil = require("scripts.civil")
local emergency = require("scripts.emergency")
local shipdeath = require("scripts.ship-death")
local pursuit = require("scripts.pursuit")
local cbonus = require("scripts.combat-bonus")
local startship = require("scripts.start-ship")
local ownfleet = require("scripts.own-fleet")
local wanderer = require("scripts.wanderer")
local intel = require("scripts.intel")
local finds = require("scripts.finds")
local planes = require("scripts.plane-crash")
local swarm = require("scripts.swarm")
local groundops = require("scripts.ground-ops")  -- leichte Bodeneinsätze (Einsatzzentrale Teil C)
local fleet = require("scripts.fleet")
local menace = require("scripts.menace")
local arena = require("scripts.arena")
local showcase = require("scripts.showcase")
local troops = require("scripts.hive-troops")
local rebuild_supply = require("scripts.rebuild-supply")
local massrepair = require("scripts.mass-repair")
local test_erm = require("scripts.erm-missions")
local ride = require("scripts.command-ride")  -- Einsatzzentrale: selbst mitfliegen
ride.attach(cc)  -- setzt cc.ride und hängt den Fenster-Abschnitt an
script.on_event(defines.events.on_entity_spawned, troops.on_spawned)
-- Entern (scripts/allies.lua): Kampfstand und Zurückholen vor dem Löschen eines Feindschiffs
allies.fight_of = combat.fight_of
ships.on_remove = allies.recall
combat.on_wreck = wrecks.start
civil.on_jobs_changed = function(player) windows.open(player, "missions") end
sites.on_opened = finds.roll
groundops.on_change = function(player) windows.refresh(player, "missions") end
groundops.cc = cc
cc.sections[#cc.sections + 1] = groundops.section
wrecks.on_first_salvage = function(force) if force then intel.on_wreck(force) end end
combat.on_won = function(force, entry, platform)
  if entry and entry.trader then trader.on_won(force, entry) return end
  -- Zivile/Kopfgeldjäger/Rettung (scripts/civil.lua); vom Skript gesteuerter Sieger → keine Hive-Sieg-Folgen
  if civil.on_won(force, entry, platform) then return end
  intel.on_hive_defeated(force)  -- abgefangener Funkspruch → vielleicht eine Spur
  sites.on_won(force)
end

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

-- Schilde von Anfang an (Einstellung nh-shields-start): Schild-Forschung für alle Spieler-Forces erforscht.
local function shields_start(force)
  if not (settings.startup["nh-shields-start"] and settings.startup["nh-shields-start"].value) then return end
  local t = force.technologies["nh-shield-generator"]
  if t and not t.researched and force.name ~= config.FORCE and force.name ~= "enemy" and force.name ~= "neutral" then
    t.researched = true
  end
end

-- Immer von Anfang an erforscht (User 2026-12-10: „Raumanzug soll von Anfang an erforscht sein, immer bei Nomad
-- Hive“): Nomads Raumanzug (aussteigen im Orbit). Fehlt die Forschung (ohne Nomad), passiert nichts.
local START_TECHS = {"ncs-spacesuit"}
local function start_techs(force)
  if force.name == config.FORCE or force.name == "enemy" or force.name == "neutral" then return end
  for _, name in pairs(START_TECHS) do
    local t = force.technologies[name]
    if t and not t.researched then t.researched = true end
  end
end

script.on_init(function()
  hive_force()
  civil.setup()
  start.on_init()
  for _, f in pairs(game.forces) do shields_start(f) start_techs(f) end
end)
script.on_event(defines.events.on_force_created, function(event)
  shields_start(event.force)
  start_techs(event.force)
  civil.on_force_created(event.force)
  terranbase.on_force_created(event.force)
  wanderer.on_force_created(event.force)
end)
script.on_event(defines.events.on_forces_merged, function(event)
  cc.on_forces_merged(event)
  groundops.on_forces_merged(event)
end)
script.on_event(defines.events.on_player_created, function(event)
  start.on_player_created(event)
  ermshortcuts.on_player(event)
end)
script.on_event(defines.events.on_player_joined_game, function(event)
  ermshortcuts.on_player(event)
  loottab.on_joined(event)
end)
script.on_event(defines.events.on_pre_player_died, ride.on_pre_died)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  ermshortcuts.on_setting(event)
  start.on_setting(event)
end)
script.on_configuration_changed(function()
  hive_force()
  civil.setup()
  -- nach einer neuen Version einmal alle Oberflächen nach Kasernen absuchen (allies.rescan)
  if storage.nh_allies then storage.nh_allies.scanned = nil end
  for _, f in pairs(game.forces) do allies.sync_vehicle_recipes(f) end
  if storage.nh_allies then
    for _, f in pairs(game.forces) do pcall(allies.sync_barracks, f) end
  end
  sites.clear_all_demolishers()
  hiveweapons.rescan()
  for _, f in pairs(game.forces) do shields_start(f) start_techs(f) end
  ermshortcuts.apply_all()
  cbonus.reset()
  raceplans.restore()
end)

-- Messung (remote profile): Skriptzeit je Teil, ins Log (factorio-current.log). Nur Diagnose, nicht deterministisch.
-- Je Teil wird aufsummiert und alle 10 s als Summe und Aufrufzahl ausgegeben (alle Teile, nicht nur Kampf).
local dmg_prof, dmg_count
local prof = require("scripts.prof")
local timed, prof_dump = prof.timed, prof.dump

script.on_nth_tick(config.FIRE_TICKS, function(event)
  -- Schusslinien früherer Versionen wegräumen (Striche auf beiden Schiffen), einmal je Spielstand
  if storage.nh_lane_migrated ~= 3 then lanes.migrate() storage.nh_lane_migrated = 3 end
  timed("combat", combat.tick)
  -- Schadens-Forschung: andere Mods setzen Modifikatoren auch ohne Forschung → jede Minute neu lesen
  if event.tick % 3600 < config.FIRE_TICKS then cbonus.reset() end
  timed("lane-vis", lanes.visibility_tick)
  if storage.nh_prof and event.tick % 600 == 0 then
    if dmg_prof then log({"", "[nh-prof] damaged x", dmg_count, " sum ", dmg_prof}) end
    dmg_prof, dmg_count = nil, 0
    prof_dump()
  end
  timed("sats.move", sats.move)
  timed("windows", windows.tick)
  timed("allies", allies.tick, event.tick)
  timed("allybar", allybar.tick)
  timed("thudland", thudland.tick)
  timed("trader", trader.tick)
  timed("trader.gui", trader.gui_tick)
  if event.tick % 60 < config.FIRE_TICKS then timed("civil", civil.tick) end
  if event.tick % 60 < config.FIRE_TICKS then timed("wanderer", wanderer.tick) end
  timed("wrecks", wrecks.tick)
  timed("wrecks.gui", wrecks.gui_tick)
  timed("loottab", loottab.tick)
  timed("grounddrop", grounddrop.tick)
  timed("command-center", cc.tick, event.tick)
  timed("ride", ride.tick)
  arena.tick()
  showcase.tick()
  timed("rebuild-supply", rebuild_supply.tick)
  timed("mass-repair", massrepair.tick)
  timed("shipstatus", shipstatus.tick)
  timed("start", start.tick)
  -- Die 5-Sekunden-Aufgaben laufen in verschiedenen Ticks (Leistung, User 2026-12-02: vorher alle im selben Tick).
  local phase = event.tick % 300
  if phase == 0 then timed("regroup", invasions.regroup) else timed("dispatch", invasions.dispatch) end
  timed("threat", threat.tick)
  -- Hive-Orte auf 5 Sekunden verteilt (Platz 0 = phase 120 mit den gemeinsamen Teilen)
  timed("sites", sites.tick, math.floor((phase - 120) / 60) % 5)
  if phase == 120 then
    timed("finds", finds.tick)
    timed("planes", planes.tick)
    timed("swarm", swarm.tick)
    timed("sats", sats.tick)
  end
  if phase == 180 then timed("invasions", invasions.tick) end
  if phase == 240 then timed("groundops", groundops.tick) end
  if phase == 60 then timed("hiveweapons", hiveweapons.tick) end
  -- Geschütze gegen Hive-Gebäude (nicht-militärische Ziele) alle 2 s, versetzt zu den 5-s-Aufgaben
  if event.tick % 120 == 60 then timed("turrets", turretassist.tick) end
  if event.tick % 600 == 0 then ships.check_start() end
end)

script.on_event(defines.events.on_tick, function(event)
  if not storage.nh_prof then
    movers.on_tick(event)
    lootfly.on_tick(event)
    droppods.on_tick(event)
    ride.on_tick()
    combat.on_tick(event)
    shields.fx_tick(event.tick)
    thudland.on_tick()
    shipdeath.on_tick()
    planes.on_tick()
    ownfleet.tick()
    return
  end
  timed("t:movers", movers.on_tick, event)
  timed("t:lootfly", lootfly.on_tick, event)
  timed("t:droppods", droppods.on_tick, event)
  timed("t:ride", ride.on_tick)
  timed("t:combat", combat.on_tick, event)
  timed("t:shields.fx", shields.fx_tick, event.tick)
  timed("t:thudland", thudland.on_tick)
  timed("t:shipdeath", shipdeath.on_tick)
  timed("t:planes", planes.on_tick)
  timed("t:ownfleet", ownfleet.tick)
end)
script.on_event(defines.events.on_script_trigger_effect, function(event)
  mortar.on_trigger(event)
  combat.on_trigger(event)
  invasions.on_trigger(event)
  trader.on_trigger(event)
end)
-- Schadens-Ereignisse beim Messen aufsummieren (dmg_prof/dmg_count oben bei timed).
script.on_event(defines.events.on_entity_damaged, function(event)
  counter.on_damaged(event)
  massrepair.on_damaged(event)
  air_weapons.on_damaged(event)
  terranbase.on_damaged(event)
  if not storage.nh_prof then return combat.on_damaged(event) end
  local p = helpers.create_profiler()
  combat.on_damaged(event)
  p.stop()
  if dmg_prof then dmg_prof.add(p) else dmg_prof = p end
  dmg_count = (dmg_count or 0) + 1
end)
script.on_event(defines.events.on_gui_opened, function(event)
  gui.on_opened(event)
  vaultgui.on_opened(event)
  cc.on_gui_opened(event)
  planes.on_opened(event)
  local player = game.get_player(event.player_index)
  if player then
    thudland.refresh(player)
    shieldnet.refresh_anchor(player)
    sats.on_gui_opened(player)
  end
end)
script.on_event(defines.events.on_gui_closed, function(event)
  loottab.on_closed(event)
  lanewin.on_closed(event)
  autofire.on_closed(event)
  ownfleet.on_closed(event)
  podwin.on_closed(event)
  shieldnet.on_closed(event)
  thudland.on_closed(event)
  windows.on_closed(event)
  trader.on_closed(event)
end)
script.on_event(defines.events.on_gui_selected_tab_changed, windows.on_tab_changed)
script.on_event(defines.events.on_string_translated, loottab.on_translated)
script.on_event(defines.events.on_gui_text_changed, function(event)
  if lanewin.on_value(event) then return end
  if podwin.on_value(event) then return end
  loottab.on_text_changed(event)
end)
script.on_event(defines.events.on_gui_value_changed, function(event)
  if lanewin.on_value(event) then return end
  podwin.on_value(event)
end)
script.on_event(defines.events.on_gui_selection_state_changed, function(event)
  autofire.on_selection(event)
end)
script.on_event(defines.events.on_gui_click, function(event)
  if autofire.on_click(event) then return end
  if ownfleet.on_click(event) then return end
  if lanewin.on_click(event) then return end
  if podwin.on_click(event) then return end
  if grounddrop.on_click(event) then return end
  if cc.on_click(event) then return end
  if ride.on_click(event) then return end
  if arena.on_click(event) then return end
  if showcase.on_click(event) then return end
  if allybar.on_click(event) then return end
  if wrecks.on_click(event) then return end
  if civil.on_click(event) then return end
  if emergency.on_click(event) then return end
  if wanderer.on_click(event) then return end
  if loottab.on_click(event) then return end
  if vaultgui.on_click(event) then return end
  if groundops.on_click(event) then return end
  if thudland.on_click(event) then return end
  if sats.on_click(event) then return end
  if windows.on_click(event) then return end
  gui.on_click(event)
end)
script.on_event(defines.events.on_research_finished, function(event)
  cbonus.reset(event.research.force)  -- Schadens-Forschung im Schiffskampf neu lesen
  threat.on_research_finished(event)
  menace.on_research_finished(event)
  sites.on_research_finished(event)
  invasions.on_research_finished(event)
  allies.sync_vehicle_recipes(event.research.force)
  if event.research.name:find("^nh%-ally%-") then allies.sync_barracks(event.research.force) end
end)
script.on_event(defines.events.on_research_reversed, function(event)
  cbonus.reset(event.research.force)
  allies.sync_vehicle_recipes(event.research.force)
  allies.sync_barracks(event.research.force)
end)
script.on_event(defines.events.on_space_platform_changed_state, function(event)
  ships.on_platform_state(event)
  slotbar.on_platform_state(event)
end)
local died_filter = {}
for _, n in pairs(power.DIED_NAMES) do died_filter[#died_filter + 1] = {filter = "name", name = n} end
died_filter[#died_filter + 1] = {filter = "type", type = "space-platform-hub"}
local died_events = {{filter = "type", type = "lab"}}  -- Hive-Labore (nicht für Roboter-Bau, s. robot_filter)
for _, f in pairs(died_filter) do died_events[#died_events + 1] = f end
-- Bergung am Boden (scripts/salvage.lua): weitere Gebäudearten
local power_names = {}
for _, n in pairs(power.DIED_NAMES) do power_names[n] = true end
for _, t in pairs(salvage.DIED_TYPES) do
  if t ~= "lab" then died_events[#died_events + 1] = {filter = "type", type = t} end
end
died_events[#died_events + 1] = {filter = "type", type = "cargo-landing-pad"}  -- gelandetes Startschiff (start.lua)
-- Geister im Schiffskampf (combat.REBUILD_TYPES)
for _, t in pairs(combat.REBUILD_TYPES) do died_events[#died_events + 1] = {filter = "type", type = t} end
script.on_event(defines.events.on_entity_died, function(event)
  local e = event.entity
  if not e.valid then return end
  if e.type == "space-platform-hub" then start.on_hub_died(event) return end
  if e.type == "cargo-landing-pad" then start.on_hub_died(event) end
  combat.on_died_rebuild(e)
  salvage.on_died(event, ships.is_target_force)  -- vor den Laboren: deren Beute leert das Labor
  if not e.valid then return end
  if e.type == "lab" then hivelabs.on_died(event) return end
  if power_names[e.name] then power.on_died(event) end
end, died_events)
script.on_event(defines.events.on_surface_deleted, function(event)
  salvage.forget(event.surface_index)
  power.forget(event.surface_index)
  if storage.nh_zerg_heal then storage.nh_zerg_heal[event.surface_index] = nil end
end)
-- Hive-Labore: kein leerer Wiederaufbau durch Hive-Drohnen
script.on_event(defines.events.on_post_entity_died, hivelabs.on_post_died, {{filter = "type", type = "lab"}})
-- Bau-Ereignisse: Kraftwerks-Kerne (Hive-Drohnen bauen nach) und eigene Kasernen/Droiden (statt alle 5 s jeden
-- Planeten abzusuchen – Leistung, User 2026-12-02).
local built_filter = {{filter = "type", type = "unit"}, {filter = "name", name = "nh-ship-status"},
  {filter = "type", type = "cargo-landing-pad"}}  -- gelandeter Hub (start.on_landed)
local robot_filter = {}
for _, n in pairs(allies.BARRACKS_NAMES) do
  built_filter[#built_filter + 1] = {filter = "name", name = n}
  robot_filter[#robot_filter + 1] = {filter = "name", name = n}
end
for _, n in pairs(hiveweapons.NAMES) do
  built_filter[#built_filter + 1] = {filter = "name", name = n}
  robot_filter[#robot_filter + 1] = {filter = "name", name = n}
end
for _, f in pairs(died_filter) do robot_filter[#robot_filter + 1] = f end
robot_filter[#robot_filter + 1] = {filter = "name", name = "nh-ship-status"}
built_filter[#built_filter + 1] = {filter = "name", name = podst.NAME}
for _, n in pairs{"nh-shield-generator", "nh-hive-shield"} do  -- Schilde am Boden (scripts/shields.lua note_built)
  built_filter[#built_filter + 1] = {filter = "name", name = n}
  robot_filter[#robot_filter + 1] = {filter = "name", name = n}
end
robot_filter[#robot_filter + 1] = {filter = "name", name = podst.NAME}
local function on_built(event)
  if event.entity.type == "cargo-landing-pad" then start.on_landed(event.entity) return end
  podst.on_built(event, function(force) return (allies.pod_limits(force)) end)
  if not (event.entity and event.entity.valid) then return end
  shipstatus.on_built(event)
  shields.note_built(event.entity)
  allies.on_built(event)
  cc.on_built(event)
  hiveweapons.on_built(event)
end
script.on_event(defines.events.on_robot_built_entity, function(event)
  power.on_robot_built(event)
  on_built(event)
end, robot_filter)
-- Filter gehen nur bei einzeln angemeldeten Ereignissen.
for _, ev in pairs({defines.events.script_raised_built, defines.events.script_raised_revive,
  defines.events.on_space_platform_built_entity}) do
  script.on_event(ev, on_built, built_filter)
end
-- Spieler baut: dazu Geister (Lager-Symbol in der Hand, scripts/loot-tab.lua)
local player_built_filter = {}
for _, f in pairs(built_filter) do player_built_filter[#player_built_filter + 1] = f end
player_built_filter[#player_built_filter + 1] = {filter = "type", type = "entity-ghost"}
script.on_event(defines.events.on_built_entity, function(event)
  if event.entity and event.entity.valid and event.entity.type == "entity-ghost" then
    loottab.on_ghost_built(event)
    return
  end
  on_built(event)
end, player_built_filter)
script.on_event({"nh-troops-click", "nh-troops-queue", "nh-troops-cancel"}, function(event)
  allybar.on_input(event)
  if event.input_name == "nh-troops-click" then loottab.on_world_click(event) end
end)
script.on_event(defines.events.on_gui_location_changed, function(event)
  allybar.on_moved(event)
  thudland.on_moved(event)
end)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed},
  allybar.on_display)
local cloned_filter = {}
for _, n in pairs(allies.BARRACKS_NAMES) do cloned_filter[#cloned_filter + 1] = {filter = "name", name = n} end
for _, n in pairs(hiveweapons.NAMES) do cloned_filter[#cloned_filter + 1] = {filter = "name", name = n} end
-- Wegsuche der Kasernen auf gelandeten Schiffen (Ausgang durchs Tor oder Rampe, scripts/allies.lua)
script.on_event(defines.events.on_script_path_request_finished, function(event) allies.on_path(event) end)

cloned_filter[#cloned_filter + 1] = {filter = "name", name = "nh-ship-status"}
script.on_event(defines.events.on_entity_cloned, function(event)
  shipstatus.on_built(event)
  allies.on_cloned(event)
  cc.on_built(event)
  hiveweapons.on_built(event)
end, cloned_filter)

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
  if lanes.on_selected(event, "select") then return end
  if thudland.on_selected(event, false) then return end
  if grounddrop.on_selected(event) then return end
  if cc.on_selected(event) then return end
  if battlebar.on_selected(event, false) then return end
  if wrecks.on_selected(event, false) then return end
  if allybar.on_selected(event, false) then return end
  if sats.on_selected(event) then return end
  on_aim(event, false)
end)
script.on_event(defines.events.on_player_alt_selected_area, function(event)
  if lanes.on_selected(event, "alt") then return end
  if cc.on_selected(event) then return end
  if thudland.on_selected(event, true) then return end
  if battlebar.on_selected(event, true) then return end
  if wrecks.on_selected(event, true) then return end
  if allybar.on_selected(event, true) then return end
  on_aim(event, true)
end)

-- Konsole (Admins): /nh-ship <art> holt ein Hive-Schiff an den Ort des Schiffs, auf dem man steht.
-- /nh-ship <art|class:klasse> [anzahl 1–3]; class: wählt je Schiff zufällig einen Generator-Entwurf.
local MAX_SHIPS = 3
local function ship_command(command, kind, count)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if not player.admin then player.print({"nomad-hive.command-admin"}) return end
  local platform = player.surface.platform
  if not (platform and platform.space_location) then player.print({"nomad-hive.command-no-platform"}) return end
  if not config.resolve(kind) then
    -- Liste: Klassen + feste Arten (Generator-Entwürfe einzeln wären Hunderte)
    local names, classes = {}, {}
    for name, def in pairs(config.SHIPS) do
      if def.class == nil then names[#names + 1] = name
      elseif def.class ~= "base" and def.class ~= "module" then classes["class:" .. def.class] = true end
    end
    for c in pairs(classes) do names[#names + 1] = c end
    table.sort(names)
    player.print({"nomad-hive.command-kinds", table.concat(names, ", ")})
    return
  end
  count = math.max(1, math.min(MAX_SHIPS, math.floor(count or 1)))
  for _ = 1, count do
    if not ships.spawn(config.resolve(kind), platform.space_location.name, player.force) then
      player.print({"nomad-hive.command-failed"})
      return
    end
  end
end

-- Balance-Arena (scripts/arena.lua): /nh-arena alle|ring [n] [stufe] | <a> <b> [n] [stufe] | stop
commands.add_command("nh-arena", {"nomad-hive.command-arena"}, function(command) arena.command(command) end)
-- Vorführung (scripts/showcase.lua): /nh-show [n|liste|weiter|stop] – Szenen zum Zuschauen
commands.add_command("nh-show", {"nomad-hive.command-show"}, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if player and not player.admin then player.print({"nomad-hive.command-admin"}) return end
  showcase.command(command)
end)
commands.add_command("nh-scout", {"nomad-hive.command-scout"}, function(command) ship_command(command, "scout") end)
commands.add_command("nh-ship", {"nomad-hive.command-ship"}, function(command)
  local kind, count = (command.parameter or ""):match("^%s*(%S*)%s*(%d*)")
  ship_command(command, kind or "", tonumber(count))
end)
-- /nh-skip: laufende Angriffs-Countdowns auf 10 s; /nh-threat <forschung>: Angriff wie nach dieser Forschung.
local function admin(command)
  local player = command.player_index and game.get_player(command.player_index)
  if player and not player.admin then player.print({"nomad-hive.command-admin"}) return nil end
  return player
end
-- /nh-fleet [klasse] [anzahl]: Verband sofort an den Ort deines Schiffs (Test), z. B. „/nh-fleet destroyer 4“; ohne
-- Anzahl zufällig wie im Spiel.
commands.add_command("nh-fleet", {"nomad-hive.command-fleet"}, function(command)
  local player = admin(command)
  if not player then return end
  local platform = player.surface.platform
  if not (platform and platform.space_location) then player.print({"nomad-hive.command-no-platform"}) return end
  local cls, count = (command.parameter or ""):match("^%s*(%S*)%s*(%d*)")
  cls = (cls ~= "" and cls) or "corvette"
  local kind = config.resolve(cls:find(":") and cls or ("class:" .. cls)) or config.resolve(cls)
  if not kind then player.print({"nomad-hive.command-fleet-bad", cls}) return end
  local p = ships.spawn(kind, platform.space_location.name, player.force)
  -- ohne Anzahl: Zusammensetzung wie im Spiel (fleet.size)
  if p then fleet.extend(p, math.max(1, math.min(tonumber(count) or fleet.size(kind, {}), 12))) end
end)
-- /nh-trader: Händler sofort an den Ort deines Schiffs holen (Test).
commands.add_command("nh-trader", {"nomad-hive.command-trader"}, function(command)
  local player = admin(command)
  if not player then return end
  local platform = player.surface.platform
  if not (platform and platform.space_location) then player.print({"nomad-hive.command-no-platform"}) return end
  local ok, why = trader.spawn(platform.space_location.name, player.force)
  if not ok then player.print({"nomad-hive.trader-cmd-" .. (why or "failed")}) end
end)
-- /nh-mission: sofort ein Hive-Signal (Mission) öffnen.
commands.add_command("nh-mission", {"nomad-hive.command-mission"}, function(command)
  local player = admin(command)
  if command.player_index and not player then return end
  -- /nh-mission [art] [stufe 0–8] [planet] [kette:n], z. B. „/nh-mission werft 5 fulgora kette:3“
  local kind, tier, planet, legs
  for word in (command.parameter or ""):gmatch("%S+") do
    local k = word:match("^kette:(%d)$") or word:match("^chain:(%d)$")
    if k then legs = tonumber(k)
    elseif tonumber(word) then tier = tonumber(word)
    elseif game.planets[word] then planet = word
    else kind = word end
  end
  local m = sites.open_mission(kind, tier, planet, legs)
  local target = player and player.force or game
  if m then target.print({"nomad-hive.command-mission-ok", config.loc_name(sites.location(m))})
  else target.print({"nomad-hive.command-mission-none"}) end
end)
-- /nh-hive-skill [knoten] – Hive entwickelt sofort eine Stufe (Test)
commands.add_command("nh-hive-skill", {"nomad-hive.command-hive-skill"}, function(command)
  local player = admin(command)
  if command.player_index and not player then return end
  local id = command.parameter
  if id == "next" or id == "" then id = nil end
  local n = skills.learn(id)
  local target = player or game
  if n then target.print({"nomad-hive.hive-skill-cheat", skills.name_text(n, skills.level(n.id))})
  else target.print({"nomad-hive.hive-skill-none"}) end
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
      player.print({"nomad-hive.hive-unlocked", config.loc_name(name)})
      sites.ensure(parent)
    end
  end
end)

-- Test-Aufrufe (fuer Headless-Tests und Konsole).
remote.add_interface("nomad-hive", {
  -- Wracks (Test): Zustand, Gebäude vormerken
  wrecks = function() return wrecks.status() end,
  wreck_always = function(on) storage.nh_wreck_always = on or nil end,
  loot_tab = function(force) return loottab.report(game.forces[force or "player"]) end,
  -- Grafik-Test im Spiel: Fenster öffnen (what = loot|civil|wanderer|trader|hive|lanes|pods)
  test_gui = function(player_index, what, a, b)
    local player = game.get_player(player_index or 1)
    if what == "loot" then loottab.test_open(player, a, b)
    elseif what == "civil" then civil.open(player, a)
    elseif what == "wanderer" then wanderer.open(player)
    elseif what == "trader" then trader.open(player)
    elseif what == "hive" then windows.open(player, a)
    elseif what == "lanes" then lanewin.open(player, a)
    elseif what == "pods" then podwin.open(player, a)
    elseif what == "close" then
      for _, el in pairs(player.gui.screen.children) do if el.get_mod() == "nomad-hive" then el.destroy() end end
    end
  end,
  -- Einsatzzentrale, selbst mitfliegen (scripts/command-ride.lua). ride_board(spieler, kapsel|nil) steigt in die Kapsel
  -- ein, ride_board(spieler, "leave") wieder aus, ride_board(spieler, "call") fordert eine an.
  ride_status = function() return ride.status() end,
  ride_board = function(player_index, pod)
    local player = game.get_player(player_index or 1)
    if not player then return false, "gone" end
    if pod == "leave" then return ride.leave(player) end
    if pod == "call" then return ride.call(player) end
    return ride.board(player, pod)
  end,
  loot_ask_delete = function(player_index, key) loottab.ask_delete(game.get_player(player_index), key) end,
  wreck_mark = function(id, max) return wrecks.mark_some(id, max) end,
  force = function() return hive_force() end,

  -- Hive-Schiff der Art `kind` am Ort `location`; gibt die Plattform zurueck.
  spawn_ship = function(kind, location)
    return ships.spawn(config.resolve(kind or "scout") or kind, location or "nauvis")
  end,

  -- Angriff wie nach Forschung `tech` für `force_name`.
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
  -- Händler (Tests): spawn an `location`, Zustand, Kauf eines Angebots für eine Force ohne Spieler
  trader_spawn = function(location, force) return trader.spawn(location, game.forces[force or "player"]) end,
  trader_status = function() return trader.status() end,
  -- Ruf wie nach einer gewonnenen Mission (Test): Händler kommt nach TRADER.call_delay
  trader_call = function(location) storage.nh_trader_call = {location = location, tick = game.tick} end,
  trader_dismiss = function(force) return trader.dismiss(game.forces[force or "player"]) end,
  trader_return_in = function() return trader.return_in() end,
  trader_sample = function(force) return trader.sample(game.forces[force or "player"]) end,
  trader_buy = function(force, i) return trader.buy_for_test(game.forces[force or "player"], i) end,
  trader_faction = function(force, kind, all) return trader.faction_for_test(game.forces[force or "player"], kind, all) end,
  open_mission = function(kind, tier, planet, legs) return sites.open_mission(kind, tier, planet, legs) end,
  open_outpost = function(force, diff, planet) return sites.open_outpost(game.forces[force], diff, planet) end,
  outpost_slots = function(force) return sites.outpost_slots(game.forces[force]) end,
  outpost_state = function() return sites.outpost_state() end,
  -- Test: Hive-Entwicklung (eine Stufe lernen, Stand lesen)
  hive_skill = function(id) local n = skills.learn(id) return n and n.id end,
  hive_skills = function()
    local hive = game.forces[config.FORCE]
    return {levels = storage.nh_skills and storage.nh_skills.levels, next_at = storage.nh_skills and storage.nh_skills.next_at,
      cap = shields.capacity(hive), radius = shields.radius(hive), cooldown = skills.cooldown_mult(),
      ground = hive.get_turret_attack_modifier("gun-turret"), wave = skills.wave_add(), build = skills.build_mult()}
  end,
  -- Test: Qualität eines Hive-Waffen-Funds würfeln
  roll_hive_quality = function(tier, bonus) return config.hive_weapon_quality(tier, bonus) end,
  -- Test: Tresor auf dem Platz `slot` einnehmen lassen bzw. leeren (Beute in den Hub)
  vault_send = function(force, slot)
    local s = game.surfaces["nh-hive-" .. slot]
    local v = s and s.find_entities_filtered{name = "nh-hive-vault", limit = 1}[1]
    if v then return missions_mod.vault_empty(game.forces[force], v) end
  end,
  -- Test: Fortschrittsstufe einer Force (fresh = Zwischenspeicher verwerfen)
  progress_tier = function(force, fresh)
    local f = game.forces[force]
    if fresh and storage.nh_progress then storage.nh_progress[f.index] = nil end
    return progress_mod.tier(f)
  end,
  abort_mission = function(parent, force) return sites.abort(parent, game.forces[force or "player"]) end,
  wipe_slot = function(parent, force) return sites.wipe(parent, game.forces[force or "player"]) end,
  finish_phase = function(parent) return sites.debug_finish_phase(parent) end,
  mission_event = function(parent, kind) return sites.debug_mission_event(parent, kind) end,  -- Zwischenfall (Test)
  skip = function() threat.skip() end,
  -- Zeitraffer setzen (Einstellungen darf nur der eigene Mod schreiben).
  unlock_hive = function(force, parent)
    game.forces[force].unlock_space_location("nh-hive-" .. parent)
    sites.ensure(parent)
  end,
  site_status = function(parent) return sites.status(parent) end,
  colony_status = function() return sites.colony_status() end,
  colony_age = function(parent) return {age = config.colony_age_bonus(parent), bonus = sites.bonus(parent)} end,  -- Stufe 6
  found_colony = function(parent, mother) return sites.found_colony(parent, mother) end,  -- Test: wache Mütter, Kolonieschiffe
  allies_status = function() return allies.status() end,
  battle_bar = function(force) return battlebar.report(game.forces[force or "player"]) end,  -- Test: Gefechtsleiste
  -- Test: Schusslinie ziehen – Geschütze `turrets` von Plattform `own` feuern auf `enemy` von {x,y} nach {x,y}
  lane = function(own, enemy, from, to, turrets, mode, group)
    if group then turrets = lanes.group_turrets(own)[group] or {} end
    return lanes.add(own.force, own, enemy, from, to, turrets, mode, nil, group)
  end,
  -- Test: Kampflinien setzen ({{label, counts = {Art = n}}}), Rückgabe: Anzahl Geschütze je Kampflinie
  lane_groups = function(own, list)
    lanes.set_groups(own.index, list)
    local out = {}
    for id, l in pairs(lanes.group_turrets(own)) do out[id] = #l end
    return out
  end,
  -- Test: Wechselfeuer für Geschützarten `names` auf Plattform `own` an/aus
  lane_alternate = function(own, names, on) lanes.set_alternate(own.index, names, on) end,
  lanes = function()
    local out = {}
    for _, l in pairs(storage.nh_plines or {}) do
      local n = 0
      for _ in pairs(l.turrets) do n = n + 1 end
      out[#out + 1] = l.name .. ":" .. l.mode .. (l.auto and "(auto)" or "") .. "×" .. n
    end
    for k, set in pairs(storage.nh_alines or {}) do
      for name, l in pairs(set) do
        out[#out + 1] = "KI" .. k .. ":" .. name .. ":" .. l.mode .. "@" .. math.floor(math.deg(math.atan2(l.origin.x, -l.origin.y)))
      end
    end
    for k, t in pairs(storage.nh_atactic or {}) do out[#out + 1] = "Taktik" .. k .. "=" .. t.kind end
    table.sort(out)
    return table.concat(out, " ")
  end,
  -- Test: Schusslinien-Vorlage von `own` gegen `enemy` speichern (clear = löschen); gibt Anzahl Linien zurück
  -- Test: Schilde von `platform` im Umkreis r um (x, y) überladen → überladen, wartend, Wartezeit, ohne Energie
  overcharge = function(platform, x, y, r)
    return shields.overcharge(platform.surface, {x = x, y = y}, r or 3, platform.force)
  end,
  lane_template = function(own, enemy, clear)
    if clear then lanes.clear_template(own) return 0 end
    return lanes.save_template(own, enemy)
  end,
  -- Test: Klick auf ein Feld der Gefechtsleiste (names = Liste von Turm-Namen)
  fire = function(platform, names, target) combat.fire(platform, names, target and (target.object_name and {target} or target)) end,
  -- Leistung messen: remote.call("nomad-hive", "profile", true) → je Sekunde Skriptzeit von Kampf/Invasionen im Log
  profile = function(on) storage.nh_prof = on or nil end,
  msg_log = function(on) storage.nh_msglog = on or nil end,  -- jede Chat-Meldung ins Log ("[nh-msg] Stufe Schlüssel")
  -- Alle Kasernen der Force füllen: remote.call("nomad-hive", "fill_barracks", force_name, item?)
  fill_barracks = function(force, item) return allies.fill(game.forces[force or "player"], item) end,
  -- Test: Besatzung von `own` entert `enemy` (Knopf in der Gefechtsleiste); Kampflinien-Fenster öffnen
  board = function(own, enemy) return allies.board(own, enemy, {all = true}) end,
  boarders = function() return table_size(storage.nh_boarders or {}) end,
  lane_window = function(player_index, own) lanewin.open(game.get_player(player_index), own) end,
  -- Auto-Feuer testen: Einstellung setzen (key "rest" oder "g<id>", field "mode"/"aim") und KI-Linien des Schiffs lesen
  auto_fire_set = function(pidx, key, field, value)
    storage.nh_autofire = storage.nh_autofire or {}
    storage.nh_autofire[pidx] = storage.nh_autofire[pidx] or {}
    local r = storage.nh_autofire[pidx][key] or {mode = "auto", aim = "any"}
    r[field] = value
    storage.nh_autofire[pidx][key] = r
    lanes.ai_reset(pidx)
  end,
  auto_fire_lines = function(pidx)
    local out = {}
    for k, set in pairs(storage.nh_alines or {}) do
      if k:match("^" .. pidx .. ">") then
        for name, l in pairs(set) do
          out[#out + 1] = {name = name, mode = l.mode, aim = l.aim_ent and l.aim_ent.valid and l.aim_ent.name or nil}
        end
      end
    end
    return out
  end,
  pod_window = function(player_index, own) podwin.open(game.get_player(player_index), own) end,
  set_pods = function(own, list) podwin.set_pods(own.index, list) end,
  board_kinds = function(own) return allies.board_kinds(own) end,
  -- Bodenabwurf (Test): Leiste öffnen bzw. sofort abwerfen (counts nil = alle bereiten Stationen)
  ground_open = function(player_index, own) grounddrop.open(game.get_player(player_index), own) end,
  ground_drop = function(own, x, y, counts)
    local surface = grounddrop.planet_of(own)
    if not surface then return 0, 0, "no-planet" end
    return allies.board(own, nil, {ground = surface, at = {x = x, y = y}, counts = counts, all = counts == nil})
  end,
  -- Einsatzzentrale (Test, scripts/command-center.lua): Stand aller Zentralen; aus der ersten, die das Ziel erreicht,
  -- starten (counts nil = alle, rider = Spieler-Index); Truppen und Treibstoff hineinlegen; Rückhol-Kapsel rufen;
  -- Truppen der Umgebung holen ("fetch") bzw. aussteigen lassen ("unload")
  cc_status = function(force) return cc.status(game.forces[force or "player"]) end,
  cc_launch = function(force, surface, x, y, counts, rider)
    return cc.launch_any(game.forces[force or "player"], game.surfaces[surface], {x = x, y = y}, counts, rider)
  end,
  cc_launch_all = function(force, surface, x, y, counts, spread)
    return cc.launch_all(game.forces[force or "player"], game.surfaces[surface], {x = x, y = y}, counts, spread)
  end,
  -- Nachschub aller Zentralen an/aus (zur letzten Landestelle)
  cc_supply = function(force, on) cc.set_supply(cc.list(game.forces[force or "player"]), on) end,
  cc_fill = function(force, item, n, fuel) return cc.fill(game.forces[force or "player"], item, n, fuel) end,
  cc_call_pod = function(force, surface, x, y, player_index)
    return cc.call_pod(game.forces[force or "player"], game.surfaces[surface], {x = x, y = y}, player_index)
  end,
  cc_troops = function(force, what)
    local n = 0
    for _, e in pairs(cc.list(game.forces[force or "player"])) do
      n = n + (what == "unload" and allies.center_unload(e) or what == "fetch" and allies.center_fetch(e) or 0)
    end
    return n
  end,
  ground_pods = function() return table_size(storage.nh_ground_pods or {}) end,
  pods_count = function() return droppods.count() end,
  -- Test: Kapseln im Anflug (Stil, Art, Ziel)
  pod_styles = function() local o = {} for _, r in pairs(storage.nh_drop_pods or {}) do o[#o + 1] = {style = r.style, kind = r.kind, x = r.at and r.at.x, y = r.at and r.at.y} end return o end,
  -- alle abgeworfenen Truppen auf `surface_name` „Einsteigen“ lassen (Test der Rückholung)
  ground_recall = function(surface_name)
    local n = 0
    for _, u in pairs(storage.nh_allies and storage.nh_allies.units or {}) do
      if u.entity.valid and u.entity.surface.name == surface_name then
        u.order = {kind = "board"}
        u.issued = nil
        n = n + 1
      end
    end
    return n
  end,
  board_pod = function(own, enemy, counts, at) return allies.board(own, enemy, {counts = counts, at = at}) end,
  -- Zerstörtrupp sofort gegen eine Entität (Test): counter_strike(entity, x, y)
  counter_strike = function(shooter, x, y) return counter.strike(shooter.surface, shooter, {x = x, y = y}) end,
  -- Diagnose: Kasernen einer Force (Besatzung, Truppen, Ausgang, Grenzen)
  ally_debug = function(force) return allies.debug(game.forces[force or "player"]) end,
  -- Munition eigener Flugzeuge (Test): {name, mg, sec, rearm, x, y}
  -- Test: Munition aller eigenen Flugzeuge auf 0 (Nachladen auslösen)
  ally_air_drain = function()
    for _, u in pairs((storage.nh_allies or {}).units or {}) do
      if u.entity.valid then air_weapons.drain(u.entity) end
    end
  end,
  ally_air = function(force)
    local out = {}
    for id, u in pairs((storage.nh_allies or {}).units or {}) do
      local a = u.entity.valid and air_weapons.ammo(u.entity)
      if a and u.entity.force.name == (force or "player") then
        out[#out + 1] = {name = u.entity.name, mg = a.mg, sec = a.sec, rearm = u.rearm or false,
          mg_item = a.mg_item, mg_mult = a.mg_mult, sec_item = a.sec_item,
          x = u.entity.position.x, y = u.entity.position.y}
      end
    end
    return out
  end,
  -- Test: Truppenarten der Leiste auf einer Oberfläche
  ally_groups = function(force, surface)
    return allies.groups(game.forces[force or "player"], type(surface) == "string" and game.surfaces[surface] or surface)
  end,
  -- Tests: Beute fliegen lassen / im Orbit warten lassen (scripts/loot-fly.lua)
  loot_fly = function(target, items, side) return lootfly.send(target, items, nil, side) end,
  loot_wait = function(location, planet, items) lootfly.wait(location, planet, items) end,
  power_of = function(turret) return combat.power_of(turret) end,
  weapon_stats = function() return combat.weapon_stats() end,  -- Test: wie oft jede Waffen-Rolle auslöste  -- Test: Stärke eines Turms im Schiffskampf
  -- Test: per Skript erzeugte Truppen-Einheiten der Force auf `surface` als eigene Truppen anmelden
  ally_adopt = function(force, surface)
    if type(surface) == "string" then surface = game.surfaces[surface] end
    return allies.adopt_all(game.forces[force or "player"], surface)
  end,
  -- Befehl wie aus der Truppen-Leiste an alle Truppen der Force auf `surface` (Tests).
  ally_order = function(force, surface, kind, pos, queue, sel, targets)
    if type(surface) == "string" then surface = game.surfaces[surface] end
    return allies.order({force = game.forces[force], surface = surface, index = 0}, sel or {all = true}, kind, pos, queue,
      targets)
  end,
  sat_status = function(force) return sats.status(game.forces[force]) end,
  sat_launch = function(force, target, bomb) return sats.launch_from(game.forces[force], target, bomb) end,
  sat_bomb = function(force, location, x, y) return sats.drop_at(game.forces[force], location, x, y) end,
  -- Test: Satellit sofort über `location` (unzerstörbar, wird nicht abgeschossen)
  sat_place = function(force, location) return sats.place(game.forces[force], location) ~= nil end,
  set_time_scale = function(value) settings.global["nh-time-scale"] = {value = value} end,
  -- Spielweise-Einstellung setzen (Tests; andere Mods dürfen nh-* nicht selbst schreiben): set_option("raids", false)
  -- Test: Überfall sofort (race = zerg/toss/redarmy/"hive", nil = würfeln)
  raid_now = function(force_name, race) invasions.raid_now(game.forces[force_name or "player"], race) end,
  raid_status = function() return invasions.raid_status() end,
  -- Test: Hive-Flugzeug abstürzen lassen (kind = "fighter"/"transport", armed = true/false, nil = würfeln)
  plane_crash = function(force_name, kind, armed)
    return planes.launch(game.forces[force_name or "player"], {kind = kind, armed = armed})
  end,
  plane_start_wreck = function(force_name) return planes.start_wreck(game.forces[force_name or "player"]) end,
  plane_status = function() return planes.status() end,
  -- Test: Beute würfeln ("raid" | "salvage" | "zerg") für die Force des Spielers 1 bzw. „player“
  test_course = function(index, location)
    for _, f in pairs(game.forces) do
      local p = f.platforms[index]
      if p and p.valid then return slotbar.send(p, location) end
    end
  end,
  test_loot_add = function(name, count, quality) loottab.add(game.forces.player, name, count, quality) end,
  test_loot_hand = function(name, quality, entity) return loottab.test_hand(game.get_player(1), name, quality, entity) end,
  test_loot = function(kind)
    local f = game.forces.player
    if kind == "salvage" then return lootfly.normalize({{"nh-ship-salvage", 6}}, f) end
    if kind == "zerg" then return test_erm.roll_buildings(f, 6) end
    if kind == "plan" then return lootfly.deliver(game.surfaces.nauvis, {x = 0, y = 0}, nil, nil,
      {{"nh-race-plan-zerg", 1}, {"nh-race-plan-toss", 1}, {"nh-race-plan-redarmy", 1}}, function(x) return x == f end, {force = f}) end
    return invasions.early_loot(f, nil)
  end,
  -- Balance-Arena: arena(a, b, n, stufe), arena_all(n, stufe), arena_ffa(n, stufe), arena_stop(), arena_status()
  arena = function(a, b, n, band, player) return arena.start(game.get_player(player or 1), a, b, n, band) end,
  arena_all = function(n, band, player) return arena.all(game.get_player(player or 1), n, band) end,
  arena_ffa = function(n, band, player) return arena.ffa(game.get_player(player or 1), n, band) end,
  arena_stop = function() arena.stop() end,
  arena_status = function() return arena.status() end,
  show = function(from, player) showcase.start(player and game.get_player(player), from) end,  -- Vorführung
  show_next = function() showcase.next() end,
  show_stop = function() showcase.stop() end,
  show_status = function(detail) return showcase.status(detail) end,
  set_option = function(name, value) settings.global["nh-" .. name] = {value = value} end,

  -- Kampf zwischen zwei Plattformen starten.
  engage = function(a, b) combat.engage(a, b) end,
  -- Zivilschiffe (scripts/civil.lua): spawn_civil(ort?, art?), spawn_random(ort?) = Zivil/Händler/Hive, civil_status
  spawn_civil = function(location, kind) return civil.spawn(location, kind) end,
  spawn_random = function(location) return civil.spawn_random(location) end,
  civil_status = function() return civil.status() end,
  -- Wanderer: wanderer_spawn(ort?), wanderer_status(), wanderer_take(force, angebot)
  wanderer_spawn = function(location) local p, why = wanderer.spawn(location) return p and p.index or why end,
  wanderer_status = function() return wanderer.status() end,
  wanderer_take = function(force, i) return wanderer.take(game.forces[force or "player"], i or 1) end,
  -- Kopfgeldjäger: spawn_bounty(force?, "civil"|"hive"), bounty_buy(index der Plattform, eigene Oberfläche, force?)
  spawn_bounty = function(force, by) local p = civil.spawn_bounty(game.forces[force or "player"], by) return p and p.index end,
  bounty_buy = function(index, surface, force)
    for _, s in pairs(game.surfaces) do
      if s.platform and s.platform.index == index then
        local own = game.surfaces[surface]
        return civil.bounty_buy(game.forces[force or "player"], s.platform, own and own.platform)
      end
    end
    return false
  end,
  -- Sonderhandel: civil_deals(force?) = Angebote aller Zivilschiffe, civil_deal_buy(index, eigene Plattform-Oberfläche)
  civil_deals = function(force, fresh) return civil.debug_deals(game.forces[force or "player"], fresh) end,
  civil_deal_buy = function(index, surface, force, i)
    local s = game.surfaces[surface]
    return civil.deal_buy(game.forces[force or "player"], index, s and s.platform, nil, i)
  end,
  -- Stufe 2: Ruf setzen/lesen, Kopfgeldjäger sofort, Auftrag annehmen (Test)
  rep = function(force, value) local f = game.forces[force or "player"] if value then storage.nh_rep = storage.nh_rep or {} storage.nh_rep[f.index] = value end return storage.nh_rep and storage.nh_rep[f.index] or 0 end,
  -- Annehmen ohne Spieler (Headless): Stellvertreter mit Force, Name, print, surface
  accept_job = function(force, platform_index, i)
    local stub = {force = game.forces[force or "player"], name = "Test", print = function(m) log(serpent.line(m)) end}
    return civil.accept(stub, platform_index, i)
  end,
  accept_first = function(force)
    local f = game.forces[force or "player"]
    storage.nh_first_job = storage.nh_first_job or {}
    storage.nh_first_job[f.index] = storage.nh_first_job[f.index] or {state = "offered"}
    local stub = {force = f, name = "Test", surface = game.surfaces.nauvis, print = function(m) log(serpent.line(m)) end}
    return civil.accept_first(stub)
  end,
  -- erster Auftrag: Stand lesen / als erfüllt setzen (danach bringen Zivilschiffe Aufträge)
  first_job = function(force) return storage.nh_first_job and storage.nh_first_job[game.forces[force or "player"].index] end,
  first_job_done = function(force)
    storage.nh_first_job = storage.nh_first_job or {}
    storage.nh_first_job[game.forces[force or "player"].index] = {state = "done", done = game.tick}
  end,
  intel = function(force) return storage.nh_intel and storage.nh_intel[game.forces[force or "player"].index] end,
  -- Stufe 3: Spur von Hand (quelle: civil/radio/wreck/trader/scan/first), Ankunft eines Satelliten simulieren
  intel_add = function(force, source, planet) return intel.add(game.forces[force or "player"], source or "radio", {planet = planet}) end,
  finds = function(parent) return finds.status(parent) end,  -- Stufe 4: Funde eines Platzes
  -- Flottenkampf testen: Verband aus n Schiffen (Hauptschiff `kind`) an `location`
  -- Ort weggelassen: wo ein Schiff der Force `force_name` (Standard player) im Orbit steht, sonst Nauvis.
  spawn_fleet = function(kind, location, n, force_name)
    local force = game.forces[force_name or "player"]
    if not location and force then
      for _, pf in pairs(force.platforms) do
        if pf.valid and pf.space_location then location = pf.space_location.name break end
      end
    end
    local p = ships.spawn(config.resolve(kind or "class:corvette") or kind, location or "nauvis", force)
    n = n or fleet.size(p and ships.get(p) and ships.get(p).kind or "", {})  -- ohne n wie im Spiel
    if p and n > 1 then fleet.extend(p, n) end
    return p and p.index
  end,
  -- Raumstation (Test): Größe small|medium|large oder Entwurfsname, an den Ort des Spieler-Schiffs
  spawn_station = function(size, location, force_name)
    local force = game.forces[force_name or "player"]
    if not location and force then
      for _, pf in pairs(force.platforms) do
        if pf.valid and pf.space_location then location = pf.space_location.name break end
      end
    end
    local opts = {station = true, title = "Wachstation", loot = config.STATION_LOOT}
    local p
    if config.SHIPS[size or ""] then
      p = ships.spawn(size, location or "nauvis", force, opts)
      if p then fleet.station_pods(p) end
    else
      -- "zerg:large" = ERM-Festung der Rasse
      local race, sz = (size or ""):match("^(%w+):(%w+)$")
      opts.race = race
      p = fleet.spawn_station(sz or size or "medium", location or "nauvis", force, opts)
    end
    return p and p.index
  end,
  -- Bedrohung (scripts/menace.lua): ohne Wert Stand lesen, sonst Punkte setzen
  menace = function(points, force)
    local f = game.forces[force or "player"]
    if points then menace.set(f, points) end
    return {level = menace.level(f), points = menace.points(f), max = menace.max(), hive_tiers = menace.hive_tiers(f),
      erm_levels = menace.erm_levels(), brood = menace.brood_extra(), gun = menace.gun_mult(), packs = menace.packs(f)}
  end,
  -- Notprotokoll (scripts/emergency.lua): emergency(art) erzwingt die nächste Variante (nil = Zufall), emergency_status
  -- listet je Kampf die Varianten an den Hubs; test_player_ship(art, ort) baut ein Schiff der Spieler-Force (Test)
  emergency = function(kind) storage.nh_emg_force = kind end,
  ship_dying = function() return shipdeath.count() end,  -- laufende Schiffs-Explosionen (scripts/ship-death.lua)
  pursuit_status = function() return pursuit.status() end,  -- laufende Verfolgungen (scripts/pursuit.lua)
  -- Schadens-Forschung im Schiffskampf (scripts/combat-bonus.lua): Faktoren je Schadensart einer Force
  damage_bonus = function(force) return cbonus.all(game.forces[force or "player"]) end,
  -- Eigene Flotte (scripts/own-fleet.lua): fleet_join(Führung, Begleiter) per Plattform-Index → true oder Grund
  own_fleet_join = function(force, leader, member)
    local f = game.forces[force or "player"]
    return ownfleet.join(f.platforms[leader], f.platforms[member])
  end,
  own_fleet_leave = function(force, member) return ownfleet.leave(game.forces[force or "player"].platforms[member]) end,
  own_fleet_status = function() return ownfleet.status() end,
  -- Start-Schiff (scripts/start-ship.lua) zum Test bauen: test_start_ship("destroyer", force?) → Plattform
  test_start_ship = function(key, force)
    local p, why = startship.build(game.forces[force or "player"], key or "destroyer", "Test " .. (key or "destroyer"))
    return p or why
  end,
  -- Startschiff (Hardcore-Einstellung, scripts/start.lua): merken, markieren, Auskunft
  start_ship = function(force) return start.status(game.forces[force or "player"]) end,
  pursuit_always = function(on) storage.nh_pursuit_always = on ~= false or nil end,  -- Test: Verfolgung immer
  emergency_status = function()
    local out = {}
    for k, f in pairs(storage.fights or {}) do
      for id, rec in pairs(f.emg or {}) do
        if rec.kind then out[#out + 1] = {fight = k, hub = id, kind = rec.kind, done = rec.done or false, open = (f.open or {})[id],
          left = rec.until_tick and math.ceil((rec.until_tick - game.tick) / 60) or nil} end
      end
    end
    return out
  end,
  emergency_answer = function(fight, hub, yes, player_index) return emergency.answer(fight, hub, yes, player_index) end,
  test_player_ship = function(kind, location, force_name)
    local p = ships.spawn(config.resolve(kind or "class:cruiser") or kind, location or "nauvis", nil,
      {force = game.forces[force_name or "player"]})
    if p then ships.data()[p.index] = nil end
    return p
  end,
  fleet_status = function(index)
    for _, e in pairs(ships.data()) do
      if e.platform.valid and e.platform.index == index then
        local out = {}
        for _, m in pairs(e.fleet and e.fleet.members or {}) do
          out[#out + 1] = {kind = m.kind, at = m.at, down = m.down, hub = m.hub and m.hub.valid and m.hub.health}
        end
        return out
      end
    end
  end,
  -- Bodeneinsätze (scripts/ground-ops.lua): Angebote, annehmen (Platz, Grund), Stand
  ground_op_offers = function(force, planet) return groundops.offers(game.forces[force or "player"], planet or "nauvis") end,
  ground_op_accept = function(force, planet, i) return groundops.accept(game.forces[force or "player"], planet or "nauvis", i or 1) end,
  ground_op_status = function(parent) return groundops.status(parent) end,
  ground_op_test = function(force, planet, kind, tier, size) return groundops.test_offer(game.forces[force or "player"], planet or "nauvis", kind, tier, size) end,
  swarm_now = function(parent, seconds) return swarm.now(parent, seconds) end,  -- Stufe 5: Schwarm in n s
  swarm_call = function(parent, force) return swarm.call(parent, game.forces[force or "player"]) end,
  swarm_status = function(parent) return swarm.status(parent) end,
  -- kind (Test): alle noch ungebauten Funde des Platzes werden zu dieser Art
  find_reveal = function(parent, force, kind)
    local site = sites.get(parent)
    if kind and site then for _, f in pairs(site.finds or {}) do if not f.built then f.kind = kind end end end
    finds.reveal_all(parent, game.forces[force or "player"])
  end,
  intel_arrive = function(force, location) return intel.on_arrival(game.forces[force or "player"], location) end,

  -- Zustand fuer Tests: Anzahl Kaempfe, Hive-Schiffe, bewegte Einheiten.
  state = function()
    return {fights = table_size(storage.fights or {}), ships = table_size(storage.hive_ships or {}),
      movers = table_size(storage.movers or {})}
  end,

  -- Schildzustand einer Plattform (fuer Tests).
  shield_status = function(platform) return shields.status(platform) end,
  shield_gens = function(platform) return shields.generator_list(platform) end,  -- Test: Generatoren einzeln
  -- Test: Schilde am Boden (angemeldete Oberflächen, Generatoren mit Speicher/Strom)
  shield_ground = function(surface)
    local r = storage.nh_gshield and storage.nh_gshield[game.surfaces[surface].index]
    local out = {registered = r ~= nil, areas = r and #r.areas or 0, gens = {}}
    for _, g in pairs(storage.shield_gens or {}) do
      if g.entity.valid and g.entity.surface.name == surface then
        out.gens[#out.gens + 1] = {name = g.entity.name, buf = g.buf, failed = g.failed, pw = g.pw, energy = g.entity.energy}
      end
    end
    return out
  end,
  -- Test: Reparaturknopf (scripts/ship-repair.lua): run = false → Plan und Kosten, sonst reparieren
  ship_repair = function(platform, run)
    if run then return sr.run(platform) end
    local plan = sr.plan(platform)
    return {n = plan.n, hp = math.floor(plan.hp), costs = sr.costs(plan), in_fight = combat.in_fight(platform)}
  end,
  -- Test: Schwimmfundament unter `platform` am Landeplatz `origin` auf `ground` auslegen
  thud_pave = function(platform, ground, origin) return thudland.pave(platform, ground, origin) end,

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

-- Landeplatz wählen wie Thud (scripts/thud-land.lua): Klick mit der Vorschau, Zeiger geleert, Fernansicht verlassen
script.on_event(defines.events.on_pre_build, thudland.on_pre_build)
script.on_event(defines.events.on_player_cursor_stack_changed, function(event)
  thudland.on_cursor_changed(event)
  lanes.visibility_tick()
end)
-- Schusslinien ziehen (scripts/lanes.lua): Rechts ziehen = löschen, Vorschau während des Ziehens
script.on_event(defines.events.on_player_reverse_selected_area, function(event) lanes.on_selected(event, "delete") end)
script.on_event(defines.events.on_player_alt_reverse_selected_area, function(event) lanes.on_selected(event, "delete") end)
script.on_event(defines.events.on_player_start_selected_area, lanes.on_preview)
script.on_event(defines.events.on_player_change_selected_area, lanes.on_preview)
script.on_event(defines.events.on_player_cancel_selected_area, lanes.on_cancel)
script.on_event(defines.events.on_player_controller_changed, thudland.on_controller_changed)
