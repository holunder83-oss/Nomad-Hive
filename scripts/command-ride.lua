-- Einsatzzentrale, Teil B: der Spieler fliegt selbst in der Landekapsel mit (User 2026-12-14, docs/plan-einsatzzentrale.md).
--
-- Ablauf: Die Figur bleibt die ganze Zeit an ihrem Spieler angehängt (nie abgetrennt, nie kopiert – nur so überleben
-- Inventar, Rüstung, Cursor, Handwerks-Schlange und Logistik-Wünsche sicher, auch bei Verbindungsabbruch). Der Spieler
-- kommt in die Fernansicht (kann nichts bewegen oder abbauen), die Figur steht solange unerreichbar auf der leeren
-- Oberfläche LIMBO. Die Kamera folgt der Kapsel. Beim Öffnen wird die Figur neben die Kapsel gesetzt und die
-- Fernansicht verlassen. Kein Zwischensequenz-Controller: der verliert die Figur, sobald sie die Oberfläche wechselt
-- (headless geprüft), und kann nicht über zwei Oberflächen fahren.
--
-- storage.nh_ride = {
--   rides[spieler] = {phase = "fly"|"aboard", rec = Kapsel-Datensatz (drop-pods), back = Rückflug, pod = unit_number,
--                     body = Figur, home = {surface, at}, cc = unit_number, spot = {surface, at}, dest = {…} (wartet
--                     auf den Spieler, falls er gerade nicht verbunden ist)},
--   armed[spieler]  = unit_number der Zentrale („Selbst mitfliegen“ an),
--   there[spieler]  = surface.index, wohin der Spieler per Kapsel gekommen ist,
--   loc[spieler] = Lage der Leiste }

local config = require("scripts.config")
local util = require("util")

local ride = {}
ride.cc = nil   -- Modul scripts/command-center.lua (ride.attach)

local LIMBO = "nh-ride-limbo"
local BAR = "nh_ride_bar"
local CONF = config.COMMAND_RIDE

local function state()
  local s = storage.nh_ride
  if not s then
    s = {}
    storage.nh_ride = s
  end
  for _, k in pairs{"rides", "armed", "there", "loc"} do s[k] = s[k] or {} end
  return s
end

-- Meldung nur an einen Spieler, aber mit dessen Meldungs-Einstellung (config.tell liest nur connected_players)
local function tell(player, msg)
  if player.connected then config.tell({connected_players = {player}}, msg) end
end

local function gps(surface, at) return string.format("[gps=%d,%d,%s]", at.x, at.y, surface.name) end

local function limbo(force)
  local s = game.surfaces[LIMBO]
  if not s then
    s = game.create_surface(LIMBO, {width = 64, height = 64, default_enable_all_autoplace_controls = false,
      autoplace_settings = {entity = {treat_missing_as_default = false}, decorative = {treat_missing_as_default = false}}})
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({0, 0}, 1)
    s.force_generate_chunk_requests()
  end
  force.set_surface_hidden(s, true)  -- nicht in der Liste der Fernansicht
  return s
end

local function limbo_spot(index) return {(index % 14) * 4 - 26, 0} end

-- ------------------------------------------------------------------ Darf mitfliegen?

-- Grund (Locale-Teilschlüssel), warum der Spieler gerade nicht einsteigen kann, sonst nil.
local function blocked(player)
  if not (player and player.valid and player.connected) then return "gone" end
  if state().rides[player.index] then return "flying" end
  if player.hub or player.cargo_pod then return "ship" end
  local body = player.character
  if player.physical_controller_type ~= defines.controllers.character or not (body and body.valid) then return "no-body" end
  if body.surface.platform then return "ship" end
  return nil
end

-- wie oben, dazu: steht er körperlich an dieser Zentrale?
function ride.why_not(player, center)
  local why = blocked(player)
  if why then return why end
  if not (center and center.valid) then return "far" end
  if player.physical_surface ~= center.surface then return "planet" end
  local a, b = player.physical_position, center.position
  if (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 > CONF.near ^ 2 then return "far" end
  return nil
end

local function center_of(force, unit, surface)
  local cc = ride.cc
  if not (cc and cc.list and force) then return nil end
  local first, here
  for _, e in pairs(cc.list(force) or {}) do
    if e.valid then
      if e.unit_number == unit then return e end
      if surface and e.surface == surface then here = here or e end
      first = first or e
    end
  end
  return here or first
end

-- „Selbst mitfliegen“ an und gerade möglich (Teil A fragt beim Klick auf die Landestelle)
function ride.armed(player_index)
  local player = game.get_player(player_index)
  local unit = storage.nh_ride and state().armed[player_index]
  if not (player and unit) then return false end
  local center = center_of(player.force, unit)
  return center ~= nil and center.unit_number == unit and ride.why_not(player, center) == nil
end

-- ------------------------------------------------------------------ Einsteigen und Absetzen

-- Figur aus der Welt nehmen, Kamera auf surface/at. true = drin.
local function put_away(player, surface, at)
  local body = player.character
  local zoom = player.controller_type == defines.controllers.character and player.zoom or CONF.zoom
  if body.vehicle then body.set_driving(false, true) end
  if body.vehicle then return false end
  if player.opened then player.opened = nil end
  player.clear_cursor()  -- volles Inventar: der Stapel bleibt im Cursor der Figur und kommt mit
  body.walking_state = {walking = false, direction = body.walking_state.direction}
  player.set_controller{type = defines.controllers.remote, surface = surface, position = at}
  if player.controller_type ~= defines.controllers.remote then return false end
  if not body.teleport(limbo_spot(player.index), limbo(player.force)) then
    player.exit_remote_view()
    return false
  end
  player.zoom = math.max(CONF.zoom_min, math.min(CONF.zoom_max, zoom))
  return true
end

-- Sicherer Platz zu Hause: eigene Zentrale, sonst eine andere, sonst wo er eingestiegen ist, sonst Startpunkt.
local function home_of(player, r)
  local center = center_of(player.force, r.cc, r.home and r.home.surface.valid and r.home.surface or nil)
  if center then
    local p = center.position
    return center.surface, {x = p.x, y = p.y + 6}
  end
  if r.home and r.home.surface.valid then return r.home.surface, r.home.at end
  local s = game.surfaces.nauvis or game.surfaces[1]
  return s, player.force.get_spawn_position(s)
end

-- Figur auf `surface` nahe `at` absetzen und die Fernansicht verlassen. Danach ist der Flug zu Ende.
local function set_down(player, r, surface, at)
  local s = state()
  local body = player.character
  if not (body and body.valid) then body = r.body end
  s.rides[player.index] = nil
  if not (body and body.valid) then return false end  -- inzwischen gestorben/entfernt: nichts mehr zu setzen
  local pf = surface.platform
  local pos = surface.find_non_colliding_position(body.name, at, 24, 0.5) or at
  if not body.teleport(pos, surface) then
    -- darf nie in LIMBO hängen bleiben
    surface = game.surfaces.nauvis or game.surfaces[1]
    pos = player.force.get_spawn_position(surface)
    body.teleport(surface.find_non_colliding_position(body.name, pos, 64, 1) or pos, surface)
    pf = nil
  end
  if player.character == body then
    if player.controller_type == defines.controllers.remote then player.exit_remote_view() end
    if pf and pf.valid then player.enter_space_platform(pf) end
  end
  return true
end

-- Im Karten-Editor ist die Figur weggepackt: Versetzen geht erst, wenn er ihn wieder verlässt.
local function in_editor(player)
  return player.controller_type == defines.controllers.editor or player.physical_controller_type == defines.controllers.editor
end

-- Flug beenden. Ist der Spieler gerade nicht verbunden oder im Karten-Editor, wird das Ziel gemerkt und er beim
-- Wiederkommen abgesetzt (step).
-- dest: home (bool) oder surface + at; msg = Meldung danach; there = Ziel eines Einsatzes
local function finish(player, r, dest)
  if not player.connected or in_editor(player) then
    r.dest = dest
    return
  end
  local surface, at = dest.surface, dest.at
  local lost = not dest.home and not (surface and surface.valid)
  if dest.home or lost then surface, at = home_of(player, r) end
  if not set_down(player, r, surface, at) then return end
  if dest.there and not lost then
    state().there[player.index] = surface.index
  else
    state().there[player.index] = nil
  end
  if dest.msg then tell(player, lost and {"nomad-hive.cr-lost"} or dest.msg) end
  ride.update_bar(player)
end

-- ------------------------------------------------------------------ Rückrufe aus Teil A

-- direkt nach droppods.launch der ersten Kapsel
function ride.on_launch(rec, player_index)
  local player = game.get_player(player_index)
  local why = blocked(player)
  if why then
    if player then tell(player, {"nomad-hive.cr-left-behind", {"nomad-hive.cr-why-" .. why}}) end
    return false
  end
  local body = player.character
  local s = state()
  local home = {surface = body.surface, at = {x = body.position.x, y = body.position.y}}
  local view, at = rec.from_surface, rec.from
  if not (view and view.valid and at) then view, at = body.surface, home.at end
  if not put_away(player, view, at) then
    tell(player, {"nomad-hive.cr-left-behind", {"nomad-hive.cr-why-no-body"}})
    return false
  end
  s.armed[player.index] = nil
  s.rides[player.index] = {phase = "fly", rec = rec, body = body, home = home, cc = rec.ctx and rec.ctx.cc}
  ride.update_bar(player)
  return true
end

-- Kapsel am Ziel offen
function ride.on_landed(rec, at)
  local index = rec.ctx and rec.ctx.rider
  local r = index and state().rides[index]
  local player = index and game.get_player(index)
  if not (r and player) or r.rec ~= rec then return false end
  at = at or rec.at
  local p = {x = at.x or at[1], y = (at.y or at[2]) + 2}
  finish(player, r, {surface = rec.surface, at = p, there = true,
    msg = {"nomad-hive.cr-landed", config.loc_name(rec.surface.name), gps(rec.surface, p)}})
  return true
end

-- Ziel verschwunden oder Kapsel abgeschossen, bevor sie gelandet ist (Hin- oder Rückflug)
function ride.on_lost(rec)
  local ctx = rec.ctx or {}
  local list = {}
  for _, i in pairs(ctx.riders or {}) do list[#list + 1] = i end
  if ctx.rider then list[#list + 1] = ctx.rider end
  for _, index in pairs(list) do
    local r, player = state().rides[index], game.get_player(index)
    -- nur die Kapsel, in der er jetzt sitzt (nicht eine ältere, in der er gestorben ist)
    if r and player and r.rec == rec then finish(player, r, {home = true, msg = {"nomad-hive.cr-lost"}}) end
  end
end

-- Rückflug an der Zentrale gelandet. rec = Kapsel-Datensatz (fehlt er, muss der Spieler auf irgendeinem Rückflug sein):
-- Eine ältere Kapsel, in der er gestorben ist, darf einen neuen Flug nicht beenden.
function ride.on_returned(player_index, surface, at, rec)
  local r, player = state().rides[player_index], game.get_player(player_index)
  if not (r and player and r.back) or (rec and r.rec ~= rec) then return false end
  at = {x = at.x or at[1], y = at.y or at[2]}
  finish(player, r, {surface = surface, at = at, msg = {"nomad-hive.cr-returned"}})
  return true
end

-- ------------------------------------------------------------------ Gelandete Kapsel: ein- und aussteigen

-- Kapseln der Einsatzzentrale (mit `cc`), eigene Force, auf der Oberfläche des Spielers: nächste + Entfernung
local function nearest_pod(player)
  local surface, p = player.physical_surface, player.physical_position
  local best, id, bd
  for unit, pod in pairs(storage.nh_ground_pods or {}) do
    local e = pod.entity
    if pod.cc and e.valid and e.surface == surface and e.force == player.force then
      local d = (e.position.x - p.x) ^ 2 + (e.position.y - p.y) ^ 2
      if not bd or d < bd then best, id, bd = pod, unit, d end
    end
  end
  return best, id, bd and math.sqrt(bd)
end

-- Einsteigen (pod_id nil = nächste Kapsel in Reichweite). Teil A startet sie, sobald niemand mehr kommt.
function ride.board(player, pod_id)
  local why = blocked(player)
  if why then return false, why end
  local pod, id, d = nearest_pod(player)
  if pod_id and pod_id ~= id then
    pod = (storage.nh_ground_pods or {})[pod_id]
    id = pod_id
    local e = pod and pod.entity
    if not (e and e.valid and pod.cc and e.force == player.force and e.surface == player.physical_surface) then
      return false, "no-pod"
    end
    local p = player.physical_position
    d = math.sqrt((e.position.x - p.x) ^ 2 + (e.position.y - p.y) ^ 2)
  end
  if not pod or d > CONF.board_reach + 1 then return false, "no-pod" end
  local body, e = player.character, pod.entity
  local at = {x = e.position.x, y = e.position.y}
  if not put_away(player, e.surface, at) then return false, "no-body" end
  pod.riders = pod.riders or {}
  pod.riders[#pod.riders + 1] = player.index
  pod.last_in = game.tick
  state().rides[player.index] = {phase = "aboard", pod = id, body = body, cc = pod.cc, spot = {surface = e.surface, at = at}}
  ride.update_bar(player)
  return true
end

local function strike(pod, index)
  if not (pod and pod.riders) then return end
  for i = #pod.riders, 1, -1 do if pod.riders[i] == index then table.remove(pod.riders, i) end end
  if #pod.riders == 0 then pod.riders = nil end
end

-- Rückflug-Kapsel, in der dieser Spieler sitzt
local function return_rec(index)
  for _, rec in pairs(storage.nh_drop_pods or {}) do
    for _, i in pairs(rec.ctx and rec.ctx.riders or {}) do if i == index then return rec end end
  end
end

-- Vor dem Abheben wieder aussteigen
function ride.leave(player)
  local r = state().rides[player.index]
  if not (r and r.phase == "aboard") then return false end
  strike((storage.nh_ground_pods or {})[r.pod], player.index)
  local rec = return_rec(player.index)
  strike(rec and rec.ctx, player.index)  -- eben in diesem Moment abgehoben
  finish(player, r, {surface = r.spot.surface, at = {x = r.spot.at.x, y = r.spot.at.y + 2}, there = true})
  return true
end

-- ------------------------------------------------------------------ Kapsel anfordern

local function mission_surface(surface) return surface.name:find("^nh%-hive%-") ~= nil end

-- Schiff der Force hier (im Orbit oder mit T.H.U.D gelandet)? Dann braucht es keine Kapsel.
local function ship_here(force, surface)
  for _, pf in pairs(force.platforms) do
    if pf.valid and pf.space_location and pf.space_location.name == surface.name then return true end
  end
  return prototypes.entity["thud-landed-hub"] ~= nil
    and surface.count_entities_filtered{force = force, name = "thud-landed-hub", limit = 1} > 0
end

-- Sekunden, bis die nächste Kapsel hier startet (0 = schon im Anflug), nil = keine unterwegs
local function pod_coming(force, surface)
  local best
  for _, rec in pairs(storage.nh_drop_pods or {}) do
    if rec.kind == "ground" and rec.surface == surface and rec.ctx and rec.ctx.cc and rec.ctx.force == force.name
      and not rec.open then
      local left = math.max(0, math.ceil((rec.start - game.tick) / 60))
      if not best or left < best then best = left end
    end
  end
  return best
end

-- Darf der Spieler hier eine Kapsel rufen? Wer per Kapsel kam, immer (auch auf fremden Planeten und mit Schiff im
-- Orbit: ein Frachter kann ihn vielleicht nicht holen). Sonst nur auf Einsatz-Orten ohne Schiff am Ort, wenn die Force
-- eine Zentrale hat oder gar kein Schiff mehr.
local function may_call(player)
  local cc = ride.cc
  if not (cc and cc.call_pod) or blocked(player) then return false end
  local surface = player.physical_surface
  if state().there[player.index] == surface.index then return true end  -- nahe einer Zentrale gelöscht (ride.tick)
  return mission_surface(surface) and not ship_here(player.force, surface)
    and (center_of(player.force) ~= nil or next(player.force.platforms) == nil)
end

function ride.call(player)
  if not may_call(player) then return false end
  local surface, p = player.physical_surface, player.physical_position
  if pod_coming(player.force, surface) then return false, "coming" end
  -- freien Platz daneben sucht cc.call_pod, von dort kommt auch die Meldung (Ort, Wartezeit)
  local ok, why = ride.cc.call_pod(player.force, surface, {x = p.x, y = p.y}, player.index)
  if not ok then
    tell(player, {"nomad-hive.cr-call-failed", {"?", {"nomad-hive.cc-why-" .. tostring(why)}, tostring(why or "")}})
  end
  ride.update_bar(player)
  return ok, why
end

-- ------------------------------------------------------------------ Leiste am Bildschirm

-- Was die Leiste gerade zeigt: key (Änderung → neu bauen), caption, button = {caption, tooltip, nh}
local function bar_view(player)
  local r = state().rides[player.index]
  if r then
    if r.phase == "aboard" then
      return {key = "aboard", caption = {"nomad-hive.cr-bar-aboard"},
        button = {{"nomad-hive.cr-leave"}, {"nomad-hive.cr-leave-tooltip"}, "ride_leave"}}
    end
    local s = r.rec.surface
    if r.back or not (s and s.valid) then return {key = "back", caption = {"nomad-hive.cr-bar-back"}} end
    return {key = "fly", caption = {"nomad-hive.cr-bar-fly", config.loc_name(s.name)}}
  end
  if player.controller_type ~= defines.controllers.character or blocked(player) then return nil end
  local pod, _, d = nearest_pod(player)
  if pod and d <= CONF.board_reach then
    return {key = "near", caption = {"nomad-hive.cr-bar-near"},
      button = {{"nomad-hive.cr-board"}, {"nomad-hive.cr-board-tooltip"}, "ride_board"}}
  end
  if pod and d <= CONF.far then return nil end
  if not may_call(player) then return nil end
  local left = pod_coming(player.force, player.physical_surface)
  if left and left > 0 then
    return {key = "wait", caption = {"nomad-hive.cr-bar-wait", util.formattime(left * 60)}}
  end
  if left then
    return {key = "coming", caption = {"nomad-hive.cr-bar-coming"}}
  end
  local button = {{"nomad-hive.cr-call"}, {"nomad-hive.cr-call-tooltip"}, "ride_call"}
  if pod then
    local n = math.floor(d / 10) * 10
    return {key = "far" .. n, caption = {"nomad-hive.cr-bar-far", n, gps(pod.entity.surface, pod.entity.position)},
      button = button}
  end
  return {key = "call", caption = {"nomad-hive.cr-bar-none"}, button = button}
end

function ride.update_bar(player)
  if not player.connected then return end
  local old = player.gui.screen[BAR]
  local v = bar_view(player)
  if not v then
    if old then
      state().loc[player.index] = old.location
      old.destroy()
    end
    return
  end
  if old and old.tags.view == v.key then
    old.nh_row.nh_text.caption = v.caption  -- Wartezeit läuft
    return
  end
  local loc = old and old.location or state().loc[player.index]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = BAR, direction = "horizontal", tags = {view = v.key}}
  frame.style.padding = 6
  if loc then
    frame.location = loc
  else
    local res, scale = player.display_resolution, player.display_scale
    frame.location = {x = math.floor(res.width / 2 - 170 * scale), y = math.floor(150 * scale)}
  end
  local row = frame.add{type = "flow", name = "nh_row", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  row.drag_target = frame
  row.add{type = "sprite", sprite = "entity/nh-ground-pod"}
  row.add{type = "label", name = "nh_text", caption = v.caption}.drag_target = frame
  if v.button then
    row.add{type = "button", caption = v.button[1], tooltip = v.button[2], tags = {nh = v.button[3]}}
  end
end

-- ------------------------------------------------------------------ Abschnitt im Fenster der Zentrale

function ride.section(player, entity, flow)
  local s = state()
  local why = ride.why_not(player, entity)
  if why then s.armed[player.index] = nil end
  local on = s.armed[player.index] == entity.unit_number
  flow.add{type = "label", style = "caption_label", caption = {"nomad-hive.cr-title"}}
  local row = flow.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  row.add{type = "button", caption = {on and "nomad-hive.cr-arm-on" or "nomad-hive.cr-arm-off"}, toggled = on,
    enabled = not why, tooltip = {"nomad-hive.cr-arm-tooltip"},
    tags = {nh = "ride_arm", unit = entity.unit_number}}
  local hint = row.add{type = "label", caption = why and {"nomad-hive.cr-why-" .. why}
    or {on and "nomad-hive.cr-armed-hint" or "nomad-hive.cr-arm-hint"}}
  hint.style.single_line = false
  hint.style.maximal_width = 280
  hint.style.font_color = why and {r = 1, g = 0.6, b = 0.3} or {r = 0.75, g = 0.75, b = 0.75}
end

-- „Selbst mitfliegen“ umschalten; gibt den neuen Stand zurück
function ride.arm(player, center, on)
  local s = state()
  local why = ride.why_not(player, center)
  if on == nil then on = s.armed[player.index] ~= center.unit_number end
  s.armed[player.index] = on and not why and center.unit_number or nil
  if ride.cc and ride.cc.refresh then ride.cc.refresh(center) end
  return s.armed[player.index] ~= nil, why
end

function ride.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  local nh = tags and tags.nh
  if type(nh) ~= "string" or nh:sub(1, 5) ~= "ride_" then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if nh == "ride_arm" then
    local center = center_of(player.force, tags.unit)
    if center and center.unit_number == tags.unit then ride.arm(player, center) end
  elseif nh == "ride_board" then
    local ok, why = ride.board(player)
    if not ok then
      player.create_local_flying_text{text = {"nomad-hive.cr-why-" .. why}, create_at_cursor = true,
        color = {r = 1, g = 0.6, b = 0.3}, time_to_live = 150}
      ride.update_bar(player)
    end
  elseif nh == "ride_leave" then ride.leave(player)
  elseif nh == "ride_call" then ride.call(player)
  end
  return true
end

-- ------------------------------------------------------------------ Takt

-- Wo die Kapsel gerade zu sehen ist: Oberfläche, Punkt
local function camera_spot(rec)
  local o = rec.objs or {}
  if o.rise and o.rise.valid then
    local t = o.rise.target
    return rec.from_surface, t and t.position or rec.from
  end
  if game.tick < rec.start and rec.from_surface and rec.from_surface.valid and rec.from then
    return rec.from_surface, rec.from
  end
  local at = rec.at
  if o.pod and o.pod.valid then
    local t = o.pod.target
    local p = t and t.position
    if p then
      -- nahe an der Landestelle bleiben (dort ist aufgedeckt), die Kapsel fliegt ins Bild
      local m = CONF.camera_lead
      return rec.surface, {x = math.max(at.x - m, math.min(at.x + m, p.x)), y = math.max(at.y - m, math.min(at.y + m, p.y))}
    end
  end
  return rec.surface, at
end

local function follow(player, rec)
  local surface, p = camera_spot(rec)
  if not (surface and surface.valid and p) then return end
  local ctl = player.controller_type
  -- Spectator/Editor (Befehl eines Admins): nicht anfassen
  if ctl ~= defines.controllers.remote and ctl ~= defines.controllers.character then return end
  if ctl == defines.controllers.character or player.surface ~= surface then
    if surface == rec.surface then
      local c, m = rec.at, CONF.camera_lead + 40
      player.force.chart(surface, {{c.x - m, c.y - m}, {c.x + m, c.y + m}})  -- sonst fliegt man ins Schwarze
    end
    player.set_controller{type = defines.controllers.remote, surface = surface, position = p}
  else
    player.teleport(p)
  end
end

local function in_flight(rec)
  for _, x in pairs(storage.nh_drop_pods or {}) do if x == rec then return true end end
  return false
end

local function step(index, r)
  local player = game.get_player(index)
  if not player then
    state().rides[index] = nil
    return
  end
  if r.dest then
    if player.connected then finish(player, r, r.dest) end
    return
  end
  if r.phase == "aboard" then
    local pod = (storage.nh_ground_pods or {})[r.pod]
    if pod and pod.entity.valid then
      -- wartet: umsehen erlaubt, aber nicht zurück in die Figur
      if player.connected and player.controller_type == defines.controllers.character then
        player.set_controller{type = defines.controllers.remote, surface = r.spot.surface, position = r.spot.at}
      end
      return
    end
    local rec = return_rec(index)
    if not rec then
      -- Kapsel zerstört: der Spieler wird herausgeschleudert (Truppen darin sind verloren, er nicht)
      return finish(player, r, {surface = r.spot.surface, at = r.spot.at, there = true, msg = {"nomad-hive.cr-pod-destroyed"}})
    end
    r.phase, r.rec, r.back, r.pod = "fly", rec, true, nil
    ride.update_bar(player)
  end
  if not player.connected then return end  -- Figur ist mit ausgeloggt, geht beim Wiederkommen weiter
  if in_flight(r.rec) then
    r.gone = nil
    return follow(player, r.rec)
  end
  -- Kapsel fertig, aber kein Rückruf gekommen: nach kurzer Frist selbst absetzen, nie hängen lassen
  r.gone = r.gone or game.tick
  if game.tick - r.gone < CONF.grace then return end
  local rec = r.rec
  if rec.landed and rec.surface and rec.surface.valid then
    finish(player, r, {surface = rec.surface, at = {x = rec.at.x, y = rec.at.y + 2}, there = not r.back})
  else
    finish(player, r, {home = true, msg = {"nomad-hive.cr-lost"}})
  end
end

-- Jeden Tick, nach droppods.on_tick (control.lua)
function ride.on_tick()
  local s = storage.nh_ride
  if not (s and s.rides and next(s.rides)) then return end
  for index, r in pairs(s.rides) do step(index, r) end
end

-- Jede Sekunde: Leiste, aufräumen
function ride.tick()
  local s = state()
  for index, si in pairs(s.there) do
    local player = game.get_player(index)
    if not player then s.there[index] = nil
    elseif player.connected and not s.rides[index] and player.physical_surface_index ~= si then s.there[index] = nil
    elseif player.connected and not s.rides[index] and not mission_surface(player.physical_surface) then
      -- am eigenen Planeten wieder in der Nähe einer Zentrale: zu Hause
      local p = player.physical_position
      for _, e in pairs(ride.cc and ride.cc.list(player.force, player.physical_surface) or {}) do
        local q = e.position
        if (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 < CONF.home_near ^ 2 then s.there[index] = nil break end
      end
    end
  end
  local lim = game.surfaces[LIMBO]
  for _, player in pairs(game.connected_players) do
    -- Sicherheitsnetz: Figur in LIMBO, aber kein Flug (mehr) → nach Hause
    local body = lim and not s.rides[player.index] and not in_editor(player) and player.character
    if body and body.valid and body.surface == lim then
      local surface, at = home_of(player, {})
      if set_down(player, {}, surface, at) then tell(player, {"nomad-hive.cr-lost"}) end
    end
    ride.update_bar(player)
  end
end

-- Stirbt die Figur während des Flugs (Befehl, fremde Mod): vorher heraussetzen, sonst läge die Leiche in LIMBO.
function ride.on_pre_died(event)
  local s = storage.nh_ride
  local r = s and s.rides and s.rides[event.player_index]
  if not r then return end
  local player = game.get_player(event.player_index)
  local body = player.character or r.body
  if r.phase == "aboard" then strike((storage.nh_ground_pods or {})[r.pod], player.index) end
  if r.rec and r.rec.ctx then strike(r.rec.ctx, player.index) end  -- die Kapsel fliegt ohne ihn weiter
  s.rides[player.index] = nil
  if not (body and body.valid) then return end
  local surface, at
  if r.spot and r.spot.surface.valid then surface, at = r.spot.surface, r.spot.at else surface, at = home_of(player, r) end
  body.teleport(surface.find_non_colliding_position(body.name, at, 24, 0.5) or at, surface)
end

-- ------------------------------------------------------------------ Verbinden mit Teil A, Tests

function ride.attach(cc)
  ride.cc = cc
  cc.ride = ride
  cc.sections = cc.sections or {}
  cc.sections[#cc.sections + 1] = ride.section
end

function ride.status()
  local s = state()
  local out = {armed = s.armed, there = s.there, rides = {}}
  for i, r in pairs(s.rides) do
    local p = game.get_player(i)
    out.rides[i] = {phase = r.phase, back = r.back, pod = r.pod, waiting = r.dest ~= nil,
      view = p and p.connected and p.surface.name, body = p and p.character and p.character.surface.name}
  end
  return out
end

return ride
