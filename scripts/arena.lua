-- Arena für Balance-Tests (User 2026-12-06: „100 Truppen gegen 100 Truppen von jeder Fraktion, am besten alle
-- gleichzeitig“). Eigene flache Oberfläche nh-arena (Spielstand bleibt unberührt), Zuschauen per Fernsicht.
--   Duell:    arena.start(a, b, n, band)        zwei Seiten in einem Feld
--   Alle:     arena.all(n, band)                jede Paarung gleichzeitig in eigenem Feld (Raster)
--   Ringkampf arena.ffa(n, band)                alle Seiten in einem Ring, treffen sich in der Mitte
--   Ende:     arena.stop()                      Oberfläche weg, Fernsicht zu
-- Seiten: hive, allies (eigene Truppen), biters, zerg, toss, redarmy (ERM nur, wenn aktiv). band 1–3 = früh/mittel/
-- spät (Einheiten-Auswahl, ERM-Stufe 1/3/5). Anzeigetafel oben (Bildschirm-Rahmen nh_arena), Ergebnis im Chat.
-- storage.nh_arena = {matches = {…}, started = tick}

local config = require("scripts.config")
local erm = require("scripts.erm-missions")
local troops = require("scripts.hive-troops")

local arena = {}
local SURFACE = "nh-arena"
local FRAME = "nh_arena"
local FIELD = {w = 150, h = 70, gap_x = 230, gap_y = 130}
local START_DELAY = 180  -- 3 s Zeit zum Hinsehen
local clear  -- unten

arena.SIDES = {"hive", "allies", "biters", "zerg", "toss", "redarmy"}
local ERM_SIDE = {zerg = true, toss = true, redarmy = true}
local COLOR = {hive = {1, 0.35, 0.35}, allies = {0.4, 0.8, 1}, biters = {0.9, 0.7, 0.3}, zerg = {0.8, 0.4, 0.9},
  toss = {0.4, 0.7, 1}, redarmy = {1, 0.5, 0.4}}
local BITERS = {{"small-biter", "small-spitter"}, {"medium-biter", "medium-spitter", "big-biter"},
  {"big-biter", "big-spitter", "behemoth-biter", "behemoth-spitter"}}

local function st() return storage.nh_arena end

function arena.available(side)
  if ERM_SIDE[side] then return erm.active(side) end
  for _, s in pairs(arena.SIDES) do if s == side then return true end end
  return false
end

local function force_of(side, own)
  if side == "hive" then return game.forces[config.FORCE] end
  if side == "allies" then return own or game.forces.player end
  if side == "biters" then return game.forces.enemy end
  local r = erm.RACES[side]
  return r and game.forces[r.force]
end

-- Name einer Einheit der Seite (Mischung je Stufe)
local function unit_name(side, band)
  if side == "hive" then return troops.pick(({1, 4, 7})[band]) end
  if side == "allies" then return math.random() < 0.7 and "nh-ally-soldier" or "nh-ally-drone" end
  if side == "biters" then
    local pool = BITERS[band]
    return pool[math.random(#pool)]
  end
  local r = erm.RACES[side]
  local pool = r.units[band]
  return erm.name(side, pool[math.random(#pool)], ({1, 3, 5})[band])
end

local function surface()
  local s = game.surfaces[SURFACE]
  if s and s.valid then return s end
  s = game.create_surface(SURFACE, {default_enable_all_autoplace_controls = false,
    autoplace_settings = {entity = {treat_missing_as_default = false, settings = {}},
      decorative = {treat_missing_as_default = false, settings = {}}}})
  s.always_day = true
  return s
end

-- Feld pflastern und leeren
local function pave(s, c, w, h)
  local x0, y0, x1, y1 = math.floor(c.x - w / 2), math.floor(c.y - h / 2), math.ceil(c.x + w / 2), math.ceil(c.y + h / 2)
  s.request_to_generate_chunks(c, math.ceil(math.max(w, h) / 64) + 1)
  s.force_generate_chunk_requests()
  local tiles = {}
  for x = x0, x1 do
    for y = y0, y1 do
      local edge = x == x0 or x == x1 or y == y0 or y == y1
      tiles[#tiles + 1] = {name = edge and "hazard-concrete-left" or "refined-concrete", position = {x, y}}
    end
  end
  s.set_tiles(tiles)
  for _, e in pairs(s.find_entities_filtered{area = {{x0, y0}, {x1 + 1, y1 + 1}}}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
end

-- Sicht (User 2026-12-06: „bei mir ist alles schwarz“): Fernsicht zeigt nur, was die eigene Force sieht. Zuschauer-
-- Force nh-arena-eye mit unzerstörbaren Radaren (Strom aus einer Energie-Schnittstelle), befreundet mit allen
-- Spieler-Forces und teilt ihre Karte; Waffenruhe mit allen Kämpfern, damit niemand die Radare angreift.
local EYE = "nh-arena-eye"
local function eye_force()
  local f = game.forces[EYE] or game.create_force(EYE)
  f.share_chart = true
  for _, p in pairs(game.forces) do
    if p ~= f and (#p.players > 0 or p.name == "player") then
      f.set_friend(p, true) p.set_friend(f, true)
    end
  end
  return f
end

local function eye_peace(force)
  local f = eye_force()
  if force and force ~= f then
    f.set_cease_fire(force, true) force.set_cease_fire(f, true)
  end
end

local function eye(s, at)
  local f = eye_force()
  for _, spec in pairs{{"radar", 0, 0}, {"electric-energy-interface", 3, 0}, {"medium-electric-pole", 0, 2}} do
    local e = s.create_entity{name = spec[1], position = {at.x + spec[2], at.y + spec[3]}, force = f}
    if e then
      e.destructible, e.minable_flag, e.operable = false, false, false
      if spec[1] == "electric-energy-interface" then
        e.electric_buffer_size = 1e9
        e.power_production = 1e7
      end
    end
  end
  for _, p in pairs(game.forces) do
    if #p.players > 0 or p.name == "player" then p.chart(s, {{at.x - 120, at.y - 120}, {at.x + 120, at.y + 120}}) end
  end
end

local function enemies(f1, f2)
  if f1 == f2 then return end
  f1.set_friend(f2, false) f2.set_friend(f1, false)
  f1.set_cease_fire(f2, false) f2.set_cease_fire(f1, false)
end

local function spawn(s, side, force, n, band, at, spread)
  local list = {}
  for _ = 1, n do
    local name = unit_name(side, band)
    if name and prototypes.entity[name] then
      local p = s.find_non_colliding_position(name, {at.x + (math.random() - 0.5) * spread,
        at.y + (math.random() - 0.5) * spread}, 12, 0.5)
      local ok, u = pcall(s.create_entity, {name = name, position = p or at, force = force})
      if ok and u and u.valid then list[#list + 1] = u end
    end
  end
  return list
end

local function label(s, text, at, color)
  rendering.draw_text{text = text, surface = s, target = at, color = color, scale = 4, alignment = "center",
    draw_on_ground = true}
end

-- Seite eines Kampfs: {side, force, units, start}
local function side_rec(s, side, own, n, band, at, spread)
  local force = force_of(side, own)
  local units = spawn(s, side, force, n, band, at, spread)
  label(s, {"nomad-hive.arena-side-" .. side}, {at.x, at.y - spread / 2 - 6}, COLOR[side])
  return {side = side, force = force, units = units, start = #units, home = at}
end

local function new_state()
  storage.nh_arena = {matches = {}, started = game.tick, band = 1}
  return storage.nh_arena
end

local function view(player, m)
  if not (player and m) then return end
  local s = game.surfaces[SURFACE]
  if not s then return end
  player.set_controller{type = defines.controllers.remote, surface = s, position = m.center}
  player.zoom = m.ffa and 0.35 or 0.5
end

local function setup_duel(s, a, b, own, n, band, c)
  pave(s, c, FIELD.w, FIELD.h)
  local A = side_rec(s, a, own, n, band, {x = c.x - FIELD.w / 2 + 25, y = c.y}, 30)
  local B = side_rec(s, b, own, n, band, {x = c.x + FIELD.w / 2 - 25, y = c.y}, 30)
  enemies(A.force, B.force)
  eye_peace(A.force) eye_peace(B.force)
  eye(s, {x = c.x, y = c.y - FIELD.h / 2 - 12})
  return {sides = {A, B}, center = c, start = game.tick + START_DELAY}
end

local function report(player, n, band)
  config.tell(game, {"nomad-hive.arena-started", #st().matches, n, {"nomad-hive.arena-band-" .. band}})
  if player then
    arena.gui(player)
    view(player, st().matches[1])
  end
end

local function check_sides(list)
  for _, side in pairs(list) do
    if not arena.available(side) then return side end
  end
end

-- Duell zweier Seiten
function arena.start(player, a, b, n, band)
  n, band = n or 100, math.max(1, math.min(3, band or 1))
  local bad = check_sides{a, b}
  if bad then return false, bad end
  clear()
  storage.nh_arena = nil
  local s = surface()
  local state = new_state()
  state.band = band
  state.matches[1] = setup_duel(s, a, b, player and player.force, n, band, {x = 0, y = 0})
  report(player, n, band)
  return true
end

-- Alle Paarungen gleichzeitig (Raster)
function arena.all(player, n, band)
  n, band = n or 100, math.max(1, math.min(3, band or 1))
  clear()
  storage.nh_arena = nil
  local sides = {}
  for _, side in pairs(arena.SIDES) do if arena.available(side) then sides[#sides + 1] = side end end
  local s = surface()
  local state = new_state()
  state.band = band
  local k = 0
  for i = 1, #sides do
    for j = i + 1, #sides do
      local col, row = k % 3, math.floor(k / 3)
      k = k + 1
      state.matches[k] = setup_duel(s, sides[i], sides[j], player and player.force, n, band,
        {x = col * FIELD.gap_x, y = row * FIELD.gap_y})
    end
  end
  report(player, n, band)
  return true
end

-- Alle gegen alle in einem Ring
function arena.ffa(player, n, band)
  n, band = n or 100, math.max(1, math.min(3, band or 1))
  clear()
  storage.nh_arena = nil
  local sides = {}
  for _, side in pairs(arena.SIDES) do if arena.available(side) then sides[#sides + 1] = side end end
  local s = surface()
  local state = new_state()
  state.band = band
  local c = {x = 0, y = 0}
  pave(s, c, 200, 200)
  local list = {}
  for i, side in ipairs(sides) do
    local a = 2 * math.pi * (i - 1) / #sides
    list[i] = side_rec(s, side, player and player.force, n, band, {x = math.cos(a) * 75, y = math.sin(a) * 75}, 24)
  end
  for i = 1, #list do for j = i + 1, #list do enemies(list[i].force, list[j].force) end end
  for _, rec in pairs(list) do eye_peace(rec.force) end
  for _, d in pairs{{-108, -108}, {108, -108}, {-108, 108}, {108, 108}} do eye(s, {x = d[1], y = d[2]}) end
  state.matches[1] = {sides = list, center = c, start = game.tick + START_DELAY, ffa = true}
  report(player, n, band)
  return true
end

-- Neustart: Oberfläche leeren statt löschen (delete_surface wirkt erst am Ende des Ticks – der neue Aufbau wäre mit
-- weg gewesen)
clear = function()
  local s = game.surfaces[SURFACE]
  if not s then return end
  for _, e in pairs(s.find_entities_filtered{}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  for _, o in pairs(rendering.get_all_objects(script.mod_name)) do
    if o.valid and o.surface == s then o.destroy() end
  end
end

function arena.stop(quiet)
  if game.surfaces[SURFACE] then
    for _, p in pairs(game.players) do
      if p.surface.name == SURFACE then pcall(p.exit_remote_view) end
      local f = p.gui.screen[FRAME]
      if f then f.destroy() end
    end
    game.delete_surface(SURFACE)
  end
  storage.nh_arena = nil
  if not quiet then config.tell(game, {"nomad-hive.arena-stopped"}) end
end

local function alive(rec)
  local n, sx, sy = 0, 0, 0
  for _, u in pairs(rec.units) do
    if u.valid then
      n = n + 1
      local p = u.position
      sx, sy = sx + p.x, sy + p.y
    end
  end
  rec.alive = n
  rec.mid = n > 0 and {x = sx / n, y = sy / n} or nil
  return n
end

-- Nächste lebende feindliche Seite (Mitte ihrer Truppe)
local function foe_mid(m, rec)
  local best, bd
  for _, o in pairs(m.sides) do
    if o ~= rec and o.alive > 0 and rec.mid then
      local d = (o.mid.x - rec.mid.x) ^ 2 + (o.mid.y - rec.mid.y) ^ 2
      if not bd or d < bd then best, bd = o.mid, d end
    end
  end
  return best
end

local function order(m, rec, all)
  local target = foe_mid(m, rec)
  if not target then return end
  for _, u in pairs(rec.units) do
    if u.valid then
      local c = u.commandable
      if c and (all or not c.has_command) then
        pcall(c.set_command, {type = defines.command.attack_area, destination = target, radius = 25,
          distraction = defines.distraction.by_enemy})
      end
    end
  end
end

local function seconds(m) return math.max(0, math.floor((game.tick - m.start) / 60)) end

-- Jede Sekunde (control.lua)
function arena.tick()
  local state = st()
  if not state then return end
  if not (game.surfaces[SURFACE]) then storage.nh_arena = nil return end
  for _, m in pairs(state.matches) do
    if not m.done then
      local living = 0
      for _, rec in pairs(m.sides) do
        if alive(rec) > 0 then living = living + 1 end
      end
      if game.tick >= m.start then
        -- Befehle: beim Start alle, danach alle 5 s alle (Ziel wandert mit), sonst nur untätige
        local all = not m.ordered or (game.tick - m.start) % 300 < 60
        m.ordered = true
        for _, rec in pairs(m.sides) do order(m, rec, all) end
      end
      if living <= 1 then
        m.done = true
        m.time = seconds(m)
        local win
        for _, rec in pairs(m.sides) do if rec.alive > 0 then win = rec end end
        if m.ffa then
          config.tell(game, win and {"nomad-hive.arena-ffa-winner", {"nomad-hive.arena-side-" .. win.side},
            win.alive, win.start, m.time} or {"nomad-hive.arena-draw", m.time})
        else
          local a, b = m.sides[1], m.sides[2]
          local lose = win == a and b or a
          config.tell(game, win and {"nomad-hive.arena-winner", {"nomad-hive.arena-side-" .. win.side},
            {"nomad-hive.arena-side-" .. lose.side}, win.alive, win.start, m.time}
            or {"nomad-hive.arena-draw", m.time})
        end
        m.winner = win and win.side
        log(string.format("[nh-arena] %s winner=%s survivors=%d/%d time=%ds", m.ffa and "ffa" or
          (m.sides[1].side .. "-" .. m.sides[2].side), tostring(m.winner), win and win.alive or 0,
          win and win.start or 0, m.time))
      end
    end
  end
  for _, p in pairs(game.connected_players) do
    if p.gui.screen[FRAME] then arena.gui(p) end
  end
end

-- Anzeigetafel
function arena.gui(player)
  local state = st()
  local old = player.gui.screen[FRAME]
  local loc = old and old.location
  if old then old.destroy() end
  if not state then return end
  local frame = player.gui.screen.add{type = "frame", name = FRAME, direction = "vertical"}
  frame.style.padding = 4
  if loc then frame.location = loc else frame.location = {x = 10, y = math.floor(120 * player.display_scale)} end
  local head = frame.add{type = "flow", direction = "horizontal"}
  head.style.horizontal_spacing = 8
  head.style.vertical_align = "center"
  head.add{type = "label", style = "caption_label",
    caption = {"nomad-hive.arena-title", {"nomad-hive.arena-band-" .. (state.band or 1)}}}
  local push = head.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  head.add{type = "button", caption = {"nomad-hive.arena-stop"}, tags = {nh = "arena_stop"}}
  local t = frame.add{type = "table", column_count = 3}
  t.style.horizontal_spacing = 10
  t.style.vertical_spacing = 2
  for i, m in ipairs(state.matches) do
    local parts = {""}
    for k, rec in ipairs(m.sides) do
      if k > 1 then parts[#parts + 1] = "  ·  " end
      local c = COLOR[rec.side]
      parts[#parts + 1] = string.format("[color=%.2f,%.2f,%.2f]", c[1], c[2], c[3])
      parts[#parts + 1] = {"nomad-hive.arena-side-" .. rec.side}
      parts[#parts + 1] = string.format(" %d/%d[/color]", rec.alive or rec.start, rec.start)
    end
    t.add{type = "button", caption = {"nomad-hive.arena-view"}, tags = {nh = "arena_view", idx = i}}
    local l = t.add{type = "label", caption = parts}
    l.style.maximal_width = 520
    l.style.single_line = false
    t.add{type = "label", caption = m.done and {"nomad-hive.arena-done", m.winner and {"nomad-hive.arena-side-" .. m.winner}
      or "–", m.time} or {"nomad-hive.arena-time", seconds(m)}}
  end
end

function arena.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if tags.nh == "arena_stop" then
    arena.stop()
    return true
  elseif tags.nh == "arena_view" then
    local state = st()
    view(player, state and state.matches[tags.idx])
    return true
  end
  return false
end

-- Befehl /nh-arena: "<a> <b> [n] [stufe]" | "alle [n] [stufe]" | "ring [n] [stufe]" | "stop"
function arena.command(cmd)
  local player = cmd.player_index and game.get_player(cmd.player_index)
  local args = {}
  for w in (cmd.parameter or ""):gmatch("%S+") do args[#args + 1] = w end
  local mode = args[1] or "alle"
  local ok, bad
  if mode == "stop" then
    arena.stop()
    return
  elseif mode == "alle" or mode == "all" then
    ok = arena.all(player, tonumber(args[2]), tonumber(args[3]))
  elseif mode == "ring" or mode == "ffa" then
    ok = arena.ffa(player, tonumber(args[2]), tonumber(args[3]))
  else
    ok, bad = arena.start(player, args[1], args[2], tonumber(args[3]), tonumber(args[4]))
  end
  if not ok and player then player.print({"nomad-hive.arena-bad-side", tostring(bad), table.concat(arena.SIDES, ", ")}) end
end

-- Test/Remote: Stand
function arena.status()
  local out = {}
  for _, m in pairs((st() or {}).matches or {}) do
    local e = {done = m.done, winner = m.winner, time = m.time or seconds(m)}
    for _, rec in pairs(m.sides) do e[rec.side] = (rec.alive or rec.start) .. "/" .. rec.start end
    out[#out + 1] = e
  end
  return out
end

return arena
