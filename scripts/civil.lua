-- Zivilschiffe (Bauplan docs/plan-zivil-intel.md, Stufe 1 „Friedliche Begegnungen“, User 2026-12-05):
-- Nicht jedes Schiff ist feindlich. Zivilschiffe gehören der Force nh-civil (Waffenruhe mit allen Spielern, die Hive
-- ist ihr Feind), kommen selten an einen Ort mit einem Spielerschiff, melden sich per Funk (Kontakt-Fenster) und
-- fliegen nach einigen Minuten weiter. Sie kämpfen nur, wenn man sie angreift; Hive-Schiffe greifen sie immer an
-- (combat.tick). Abschuss → ihre Ladung als Beute. Handel, Aufträge und Ruf folgen in Stufe 2.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local inv = require("scripts.invasions")
local trader = require("scripts.trader")

local civil = {}

local WIN = "nh_contact"
-- Titel vor dem Eigennamen (Plattform-Namen sind fester Text, wie „Händler“)
local TITLE = {freighter = "Frachter", liner = "Linienschiff", explorer = "Forschungsschiff", salvager = "Bergungsschiff"}
-- Ladung nach Art (Item-Gruppe, wie die Themen der Überfälle)
local CARGO_GROUP = {freighter = "intermediate-products", liner = "logistics", explorer = "production",
  salvager = "combat"}

local function state()
  storage.nh_civil = storage.nh_civil or {ships = {}}
  return storage.nh_civil
end

-- Force anlegen, Waffenruhe mit allen außer der Hive (auch Beißer: im Orbit egal, am Boden kein Ärger).
function civil.setup()
  local c = game.forces[config.CIVIL_FORCE] or game.create_force(config.CIVIL_FORCE)
  local hive = game.forces[config.FORCE]
  for _, f in pairs(game.forces) do
    if f ~= c and f ~= hive then
      c.set_cease_fire(f, true)
      f.set_cease_fire(c, true)
    end
  end
  if hive then
    c.set_cease_fire(hive, false)
    hive.set_cease_fire(c, false)
  end
  return c
end

function civil.on_force_created(force)
  local c = game.forces[config.CIVIL_FORCE]
  if c and force ~= c and force.name ~= config.FORCE then
    c.set_cease_fire(force, true)
    force.set_cease_fire(c, true)
  end
end

local function minutes(range) return config.ticks(math.random(range[1], range[2]) * 3600) end

-- Spieler-Forces mit einem Schiff (Hub) an `location`.
local function forces_at(location)
  local out = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      for _, p in pairs(f.get_space_platforms(location)) do
        if p.valid and p.hub then out[#out + 1] = f break end
      end
    end
  end
  return out
end

-- Orte, an denen ein Spielerschiff im Orbit steht (nicht an Hive-Orten).
local function spots()
  local out = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      for _, p in pairs(f.platforms) do
        local loc = p.valid and p.hub and p.space_location and p.space_location.name
        if loc and not loc:find("^nh%-hive") then out[#out + 1] = {location = loc, force = f} end
      end
    end
  end
  return out
end

-- Kleiner Entwurf (Platzhalter aus den vorhandenen Klassen, bis der Generator eigene Zivil-Entwürfe liefert).
local function pick_design()
  return config.resolve(config.CIVIL.classes[math.random(#config.CIVIL.classes)]) or config.resolve("class:scout")
end

local function cargo(force, kind)
  local ok, out = pcall(inv.early_loot, force, CARGO_GROUP[kind])
  return ok and out or {}
end

-- Zivilschiff an `location` erscheinen lassen (nil = Ort mit einem Spielerschiff). `kind` = Art (sonst zufällig).
function civil.spawn(location, kind)
  local st = state()
  local for_force
  if not location then
    local list = spots()
    if #list == 0 then return nil, "no-ship" end
    local s = list[math.random(#list)]
    location, for_force = s.location, s.force
  end
  local c = config.CIVIL
  kind = kind or c.kinds[math.random(#c.kinds)]
  local design = pick_design()
  if not design then return nil, "no-design" end
  local force = civil.setup()
  local platform = ships.spawn(design, location, nil, {title = TITLE[kind] or "Frachter", invader = true, force = force})
  if not platform then return nil, "failed" end
  local entry = ships.get(platform)
  entry.civil = true
  entry.civil_kind = kind
  entry.attacker = false
  local stay = minutes(c.stay)
  entry.ends_at = game.tick + stay
  entry.loot = cargo(for_force or forces_at(location)[1] or game.forces.player, kind)
  st.ships[platform.index] = {platform = platform, kind = kind, location = location, told = {}}
  for _, f in pairs(forces_at(location)) do
    config.tell(f, {"nomad-hive.civil-arrived", platform.name, config.loc_name(location),
      math.ceil(stay / 3600)}, {sound_path = "utility/new_objective"})
    for _, player in pairs(f.connected_players) do civil.open(player, platform) end
  end
  return platform
end

-- Zufälliges Schiff jeder Art am Ort (Test-Knopf/Remote): Zivil, Händler oder Hive-Angreifer.
function civil.spawn_random(location)
  local r = math.random(3)
  if r == 1 then return civil.spawn(location) end
  if r == 2 then return trader.spawn(location) end
  local list = spots()
  location = location or (list[1] and list[1].location)
  if not location then return nil, "no-ship" end
  local cls = ({"scout", "corvette", "frigate", "destroyer"})[math.random(4)]
  local kind = config.resolve("class:" .. cls)
  return kind and ships.spawn(kind, location, forces_at(location)[1])
end

-- ===== Kontakt-Fenster (Funkspruch) =====

local GREET = 4  -- Zahl der Grußtexte civil-greet-1..n

function civil.close(player)
  local w = player.gui.screen[WIN]
  if w then w.destroy() end
end

function civil.open(player, platform)
  civil.close(player)
  if not (platform and platform.valid) then return end
  local s = state().ships[platform.index]
  local kind = s and s.kind or "freighter"
  local frame = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical", caption = {"nomad-hive.civil-title"},
    tags = {platform = platform.index}}
  frame.auto_center = true
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.maximal_width = 420
  local who = inner.add{type = "label", caption = {"nomad-hive.civil-who", platform.name, {"nomad-hive.civil-kind-" .. kind}},
    style = "caption_label"}
  who.style.single_line = false
  local msg = inner.add{type = "label", caption = {"nomad-hive.civil-greet-" .. math.random(GREET)}}
  msg.style.single_line = false
  local entry = ships.get(platform)
  if entry and entry.ends_at then
    inner.add{type = "label", caption = {"nomad-hive.civil-stays", math.max(1, math.ceil((entry.ends_at - game.tick) / 3600))}}
  end
  local note = inner.add{type = "label", caption = {"nomad-hive.civil-peaceful"}}
  note.style.single_line = false
  note.style.font_color = {0.7, 0.7, 0.7}
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  row.style.top_padding = 4
  row.add{type = "button", caption = {"nomad-hive.civil-view"}, tags = {nh = "civil_view", platform = platform.index}}
  row.add{type = "button", caption = {"nomad-hive.civil-ignore"}, tags = {nh = "civil_ignore"}}
  local push = row.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  row.add{type = "button", style = "red_button", caption = {"nomad-hive.civil-attack"},
    tooltip = {"nomad-hive.civil-attack-tooltip"}, tags = {nh = "civil_attack", platform = platform.index}}
end

local function platform_by_index(index)
  for _, s in pairs(game.surfaces) do
    local p = s.platform
    if p and p.index == index then return p end
  end
end

-- Eigenes Schiff von `player` am Ort von `enemy` (das, auf dem er steht, sonst irgendeins der Force).
local function own_ship(player, enemy)
  local loc = enemy.space_location and enemy.space_location.name
  local here = player.surface.platform
  if here and here.valid and here.force == player.force and here.space_location and here.space_location.name == loc then
    return here
  end
  for _, p in pairs(player.force.get_space_platforms(loc)) do if p.valid and p.hub then return p end end
end

-- Angriff durch `player` (Kontakt-Fenster oder Kampf-Fenster).
function civil.attack(player, enemy)
  local own = enemy and enemy.valid and own_ship(player, enemy)
  if not own then
    player.create_local_flying_text{text = {"nomad-hive.civil-no-ship"}, create_at_cursor = true}
    return false
  end
  combat.engage(own, enemy)
  return true
end

function civil.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  local nh = tags and tags.nh
  if not (nh == "civil_view" or nh == "civil_ignore" or nh == "civil_attack") then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if nh == "civil_ignore" then civil.close(player) return true end
  local enemy = platform_by_index(tags.platform)
  if not (enemy and enemy.valid) then civil.close(player) return true end
  if nh == "civil_view" then
    player.force.chart_all(enemy.surface)
    player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = {0, 0}}
  elseif nh == "civil_attack" then
    if civil.attack(player, enemy) then civil.close(player) end
  end
  return true
end

-- ===== Ablauf (jede Sekunde) =====

local function close_all(index)
  for _, player in pairs(game.connected_players) do
    local w = player.gui.screen[WIN]
    if w and w.tags and w.tags.platform == index then w.destroy() end
  end
end

-- Hive greift ein Zivilschiff an, während ein Spieler am Ort ist: einmal je Force melden.
local function watch_fights(index, s)
  local p = s.platform
  for _, f in pairs(combat.list()) do
    local other = (f.a == p and f.b) or (f.b == p and f.a)
    if other and other.valid then
      if other.force.name == config.FORCE and not s.hive_told then
        s.hive_told = true
        for _, force in pairs(forces_at(s.location)) do
          config.tell(force, {"nomad-hive.civil-under-attack", p.name, other.name})
        end
      elseif ships.is_target_force(other.force) and not s.told[other.force.index] then
        s.told[other.force.index] = true
        close_all(index)
      end
    end
  end
end

function civil.tick()
  local st = state()
  for index, s in pairs(st.ships) do
    local p = s.platform
    if not (p and p.valid) then
      -- abgeschossen oder abgeflogen (combat/ships.expired)
      st.ships[index] = nil
      close_all(index)
    else
      watch_fights(index, s)
      local entry = ships.get(p)
      if entry and entry.ends_at and game.tick >= entry.ends_at - 60 and not combat.in_fight(p) and not s.leaving then
        s.leaving = true
        for _, f in pairs(forces_at(s.location)) do config.tell(f, {"nomad-hive.civil-left", p.name}) end
      end
    end
  end
  if not config.opt("civil-ships") then return end
  local c = config.CIVIL
  st.next_at = st.next_at or game.tick + minutes(c.first)
  if game.tick < st.next_at then return end
  st.next_at = game.tick + minutes(c.every)
  if table_size(st.ships) >= c.max then return end
  civil.spawn()
end

function civil.status()
  local out = {next_in = state().next_at and math.max(0, state().next_at - game.tick) or nil, ships = {}}
  for _, s in pairs(state().ships) do
    if s.platform.valid then
      local e = ships.get(s.platform)
      out.ships[#out.ships + 1] = {name = s.platform.name, kind = s.kind, location = s.location,
        fighting = combat.in_fight(s.platform), leaves_in = e and e.ends_at and e.ends_at - game.tick, loot = e and e.loot}
    end
  end
  return out
end

return civil
