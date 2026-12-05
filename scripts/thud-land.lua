-- „Landen“-Knopf am Hub (User, 2026-12-01: „neben Step out onto the deck / Emergency landing sollte noch Landen
-- von Thud stehen“). Thud zeigt unter dem Hub-Fenster nur Aussteigen und Notlandung; die weiche Landung gibt es dort
-- nur im Fenster eines Trägheitsdämpfers. Diese eigene kleine Leiste (gleicher Anker: unten am Hub-Fenster) ruft
-- Thuds Schnittstelle remote.call("thud", "soft_land", platform) auf – gleiche Bedingungen wie Thuds Knopf
-- „Land“: Planet darunter, Landeplatz gewählt, Dämpfer genug geladen.
local land = {}

local NAME = "nh_thud_land"
local BUTTON = "nh_thud_soft_land"
local SITE_BUTTON = "nh_thud_pick_site"
local PREVIEW = "nh-landing-preview-blueprint"
-- Leiste: früher am Hub-Fenster verankert (bis Version 5, neben Thuds Leiste); jetzt feste Leiste im Bildschirm,
-- siehe land.refresh (DOCK).
-- „Abheben“ im Fenster des gelandeten Hubs (User: „ein Startbutton im Hub für Thud wäre auch cool“):
-- remote thud.take_off(landed_hub) – was nicht ins All kann, bleibt unten, deshalb zweimal klicken.
local UP_NAME = "nh_thud_takeoff"
local UP_BUTTON = "nh_thud_take_off"
local CONFIRM_TICKS = 300

local function thud() return remote.interfaces["thud"] and remote.interfaces["thud"].soft_land end

local function config_name(platform) return platform.name end

local function gj(j) return string.format("%.2f", j / 1e9) end

-- Knopf-Zustand: enabled, tooltip.
local function state(platform)
  if not (platform and platform.valid and platform.space_location) then
    return false, {"nomad-hive.thud-land-no-planet"}
  end
  if not (game.planets[platform.space_location.name]) then return false, {"nomad-hive.thud-land-no-planet"} end
  local ok, site = pcall(remote.call, "thud", "get_landing_site", platform)
  if not (ok and site) then return false, {"nomad-hive.thud-land-no-site"} end
  local ok2, bank, need = pcall(remote.call, "thud", "get_charge", platform)
  if ok2 and need and need > 0 and (bank or 0) < need then
    return false, {"nomad-hive.thud-land-charging", gj(bank or 0), gj(need)}
  end
  return true, {"nomad-hive.thud-land-tooltip", math.floor(site.x), math.floor(site.y)}
end

-- Knopf „Landeplatz“: enabled, tooltip.
local function site_state(platform)
  if not (platform and platform.valid and platform.space_location and game.planets[platform.space_location.name]) then
    return false, {"nomad-hive.thud-land-no-planet"}
  end
  if platform.state == defines.space_platform_state.on_the_path then return false, {"nomad-hive.thud-site-moving"} end
  local ok, site = pcall(remote.call, "thud", "get_landing_site", platform)
  if ok and site then return true, {"nomad-hive.thud-site-tooltip-set", math.floor(site.x), math.floor(site.y)} end
  return true, {"nomad-hive.thud-site-tooltip"}
end

local function hub_open(player)
  local opened = player.opened
  return opened and player.opened_gui_type == defines.gui_type.entity and opened.object_name == "LuaEntity"
    and opened.valid and opened.type == "space-platform-hub" and opened or nil
end

local function is_landed_hub(name)
  local d = prototypes.mod_data["thud-landed-hubs"]
  return d and d.data and d.data[name] ~= nil or name == "thud-landed-hub"
end

local function landed_open(player)
  local opened = player.opened
  return opened and player.opened_gui_type == defines.gui_type.entity and opened.object_name == "LuaEntity"
    and opened.valid and opened.type == "cargo-landing-pad" and is_landed_hub(opened.name) and opened or nil
end

local function confirming(player)
  storage.nh_takeoff_confirm = storage.nh_takeoff_confirm or {}
  local t = storage.nh_takeoff_confirm[player.index]
  return t and game.tick < t
end

-- Knopf „Abheben“: enabled, tooltip.
local function up_state(landed)
  local ok, rising = pcall(remote.call, "thud", "is_taking_off", landed)
  if ok and rising then return false, {"nomad-hive.thud-up-rising"} end
  local ok2, bank, need = pcall(remote.call, "thud", "get_charge", landed)
  if ok2 and need and need > 0 and (bank or 0) < need then
    return false, {"nomad-hive.thud-land-charging", gj(bank or 0), gj(need)}
  end
  return true, {"nomad-hive.thud-up-tooltip"}
end

local function refresh_up(player)
  local panel = player.gui.relative[UP_NAME]
  local landed = landed_open(player)
  if not landed then
    if panel and panel.valid then panel.visible = false end  -- gleicher Anker wie normale Landeplätze
    return
  end
  if not (panel and panel.valid) then
    panel = player.gui.relative.add{type = "flow", name = UP_NAME, direction = "horizontal",
      anchor = {gui = defines.relative_gui_type.cargo_landing_pad_gui, position = defines.relative_gui_position.bottom}}
    panel.style.horizontally_stretchable = true
    local pusher = panel.add{type = "empty-widget"}
    pusher.style.horizontally_stretchable = true
    local frame = panel.add{type = "frame", name = "frame"}
    frame.add{type = "button", name = UP_BUTTON, caption = {"nomad-hive.thud-up"}, style = "green_button"}
  end
  panel.visible = true
  local button = panel.frame and panel.frame[UP_BUTTON]
  if button then
    local sure = confirming(player)
    button.enabled, button.tooltip = up_state(landed)
    button.caption = sure and {"nomad-hive.thud-up-sure"} or {"nomad-hive.thud-up"}
    button.style = sure and "red_button" or "green_button"
  end
end

-- Feste Knopfleiste (User, 2026-12-04: „die Buttons Deck / Emergency landing / Landeplatz / Landen sollen sich nicht
-- mehr bewegen, wenn ich das Schaltungsnetz ausfahre“): Leisten mit Anker am Hub-Fenster wandern mit, weil das
-- Fenster beim Ausfahren größer wird und neu zentriert. Deshalb eine eigene Leiste im Bildschirm (fester Platz,
-- am Griff verschiebbar, Platz je Spieler gemerkt). Thuds Leiste („thud-landing-panel“) wird ausgeblendet; seine
-- beiden Knöpfe sind hier nachgebaut mit denselben Namen – Thud erkennt Klicks nur am Namen (script/gui.lua on_click)
-- und handelt also selbst. Zustand und Tooltip werden von seinen ausgeblendeten Knöpfen übernommen.
local DOCK = "nh_hub_dock"
local DOCK_VERSION = 1
local THUD_PANEL = "thud-landing-panel"
local THUD_STEP, THUD_EMERGENCY = "thud-step-out", "thud-emergency-land"

local function thud_frame(player)
  local p = player.gui.relative[THUD_PANEL]
  return p and p.valid and p.frame or nil, p
end

local function dock_location(player)
  storage.nh_dock_loc = storage.nh_dock_loc or {}
  local l = storage.nh_dock_loc[player.index]
  if l then return l end
  local r, sc = player.display_resolution, player.display_scale
  return {x = math.floor(r.width / 2 - 260 * sc), y = math.floor(r.height - 200 * sc)}
end

local function dock_close(player)
  local d = player.gui.screen[DOCK]
  if d and d.valid then d.destroy() end
end
land.dock_close = dock_close

local function dock(player, with_thud)
  local d = player.gui.screen[DOCK]
  if d and d.valid and d.tags.v == DOCK_VERSION and d.tags.thud == with_thud then return d end
  if d and d.valid then d.destroy() end
  d = player.gui.screen.add{type = "frame", name = DOCK, direction = "horizontal",
    tags = {v = DOCK_VERSION, thud = with_thud}}
  d.location = dock_location(player)
  local grip = d.add{type = "empty-widget", style = "draggable_space_header", tooltip = {"nomad-hive.hub-dock-drag"}}
  grip.style.width = 14
  grip.style.height = 28
  grip.style.right_margin = 4
  grip.drag_target = d
  if with_thud then
    d.add{type = "button", name = THUD_STEP, caption = {"thud.gui-step-out"}}
    d.add{type = "button", name = THUD_EMERGENCY, caption = {"thud.gui-emergency-land"}, style = "red_button"}
  end
  d.add{type = "button", name = SITE_BUTTON, caption = {"nomad-hive.thud-site"}}
  d.add{type = "button", name = BUTTON, caption = {"nomad-hive.thud-land"}, style = "green_button"}
  return d
end

function land.refresh(player, hub)
  if not thud() then return end
  refresh_up(player)
  hub = hub or hub_open(player)
  if not hub then dock_close(player) return end
  -- alte Leiste am Fenster (bis Version 5) weg
  local old = player.gui.relative[NAME]
  if old and old.valid then old.destroy() end
  local tf, tp = thud_frame(player)
  local with_thud = tf ~= nil and tf[THUD_STEP] ~= nil and tf[THUD_EMERGENCY] ~= nil
  if tp and tp.valid then tp.visible = false end
  local d = dock(player, with_thud)
  if with_thud then
    for _, n in pairs{THUD_STEP, THUD_EMERGENCY} do
      d[n].enabled, d[n].tooltip = tf[n].enabled, tf[n].tooltip
    end
  end
  local platform = hub.surface.platform
  d[BUTTON].enabled, d[BUTTON].tooltip = state(platform)
  d[SITE_BUTTON].enabled, d[SITE_BUTTON].tooltip = site_state(platform)
end

-- Hub-Fenster zu → Leiste weg.
function land.on_closed(event)
  local player = game.get_player(event.player_index)
  if player and not hub_open(player) then dock_close(player) end
end

-- Leiste verschoben → Platz merken.
function land.on_moved(event)
  local el = event.element
  if el and el.valid and el.name == DOCK then
    storage.nh_dock_loc = storage.nh_dock_loc or {}
    storage.nh_dock_loc[event.player_index] = el.location
  end
end

-- Jede Sekunde für Spieler mit offenem Hub-Fenster (Laden der Dämpfer).
function land.tick()
  for _, player in pairs(game.connected_players) do
    local hub = hub_open(player)
    if hub then land.refresh(player, hub)
    else
      dock_close(player)
      if landed_open(player) then refresh_up(player) end
    end
  end
end

function land.on_click(event)
  local el = event.element
  if el and el.valid and el.name == UP_BUTTON then
    local player = game.get_player(event.player_index)
    local landed = player and landed_open(player)
    if landed then
      if not confirming(player) then
        storage.nh_takeoff_confirm[player.index] = game.tick + CONFIRM_TICKS
      else
        storage.nh_takeoff_confirm[player.index] = nil
        local ok, started, lines = pcall(remote.call, "thud", "take_off", landed)
        if not ok then
          player.print({"nomad-hive.thud-up-failed", tostring(started)})
        elseif not started then
          for _, line in pairs(lines or {}) do player.print(line) end
        else
          player.opened = nil
          return true
        end
      end
      refresh_up(player)
    end
    return true
  end
  if el and el.valid and el.name == SITE_BUTTON then
    local player = game.get_player(event.player_index)
    local hub = player and hub_open(player)
    if hub then land.start_pick(player, hub.surface.platform) end
    return true
  end
  if not (el and el.valid and el.name == BUTTON) then return false end
  local player = game.get_player(event.player_index)
  local hub = player and hub_open(player)
  local platform = hub and hub.surface.platform
  if platform then
    local ok, started, lines = pcall(remote.call, "thud", "soft_land", platform)
    if not ok then
      player.print({"nomad-hive.thud-land-failed", tostring(started)})
    elseif not started then
      for _, line in pairs(lines or {}) do player.print(line) end
    else
      player.opened = nil  -- wie bei Thud: Fenster zu, die Landung läuft
    end
  end
  if player and player.valid and hub_open(player) then land.refresh(player) end
  return true
end

-- Landeplatz wählen wie Thuds „Choose site“ (User, 2026-12-04: „genau das gleiche wie bei Thud“): Thud bietet seine
-- Auswahl nicht über die Schnittstelle an, deshalb hier nachgebaut wie in Thud (script/gui.lua start_aiming, script/
-- lift.lua prepare_landing_blueprint und blueprint_anchor): Fernansicht auf den Planeten darunter, eine Blaupause des
-- Schiffs mit Thuds Vorschau-Teilen (Boden thud-landing-preview, gelandeter Hub, Sperre gegen Drehen) im Mauszeiger,
-- Klick = Landeplatz (remote thud.set_landing_site, gleiche Prüfung wie Thud), danach zurück zur vorigen Ansicht.
-- Escape oder Zeiger leeren bricht ab.
local PREVIEW_TILE, PREVIEW_HUB, PREVIEW_LOCK = "thud-landing-preview", "thud-landing-preview-hub",
  "thud-landing-preview-lock"

-- Gebäude, die in der Vorschau zu sehen sind: am Boden möglich und ohne eigene Boden-Regeln (wie Thud, sonst wäre die
-- Vorschau überall rot). Bedingungen, die T.H.U.D den Prototypen abgenommen hat, stehen in dessen mod-data.
local shown_cache = {}
local function shown(proto, ground)
  local key = proto.name .. "@" .. ground.name
  if shown_cache[key] ~= nil then return shown_cache[key] end
  local ok = not (proto.tile_buildability_rules and proto.tile_buildability_rules[1])
  if ok then
    local md = prototypes.mod_data["thud-surface-conditions"]
    local conds = proto.surface_conditions or (md and md.data[proto.name])
    for _, c in pairs(conds or {}) do
      local v = ground.get_property(c.property)
      if (c.min and v < c.min) or (c.max and v > c.max) then ok = false break end
    end
  end
  shown_cache[key] = ok
  return ok
end

-- Blaupause des Schiffs in `stack`; liefert die Feld-Box (min/max, snap) oder nil.
-- ===== Schwimmfundament (Forschung nh-thud-pontoons) =====
-- User 2026-12-05: „T.H.U.D soll per Forschung auf Flüssigkeiten landen können – Wasser, Ammoniak und Co.“ Thud
-- verweigert Felder mit der Ebene water_tile. Mit der Forschung wird unter dem gewählten Landeplatz vorher Fundament
-- ausgelegt (Ammoniak-Meer: Eisplattform, sonst Fundament bzw. Aufschüttung) – das bleibt liegen wie ein Landefeld.
local PONTOON_TECH = "nh-thud-pontoons"
local WET_PREVIEW = "nh-landing-preview-wet"
local function pontoons(force)
  local t = force.technologies[PONTOON_TECH]
  return t and t.researched or false
end
local function pontoon_tile(name)
  if name:find("ammonia") and prototypes.tile["ice-platform"] then return "ice-platform" end
  if prototypes.tile["foundation"] then return "foundation" end
  return "landfill"
end

-- Nasse Felder unter dem Schiff am Landeplatz `origin` (wie Thud: auf das 2er-Raster gerundet) befestigen.
-- Gibt die Zahl der ausgelegten Felder zurück.
local function pave(platform, ground, origin)
  local ox, oy = 2 * math.floor(origin.x / 2 + 0.5), 2 * math.floor(origin.y / 2 + 0.5)
  local sky = platform.surface
  local wanted = {}
  local min_x, min_y, max_x, max_y
  for _, t in pairs(sky.find_tiles_filtered{name = "empty-space", invert = true}) do
    local x, y = t.position.x + ox, t.position.y + oy
    wanted[#wanted + 1] = {x, y}
    min_x, min_y = math.min(min_x or x, x), math.min(min_y or y, y)
    max_x, max_y = math.max(max_x or x, x), math.max(max_y or y, y)
  end
  if not min_x then return 0 end
  ground.request_to_generate_chunks({(min_x + max_x) / 2, (min_y + max_y) / 2},
    math.ceil(math.max(max_x - min_x, max_y - min_y) / 64) + 1)
  ground.force_generate_chunk_requests()
  local tiles = {}
  for _, p in pairs(wanted) do
    local tile = ground.get_tile(p[1], p[2])
    if tile.valid and tile.collides_with("water_tile") and tile.name ~= "out-of-map"
      and not tile.collides_with("empty_space") then
      tiles[#tiles + 1] = {name = pontoon_tile(tile.name), position = p}
    end
  end
  if #tiles > 0 then ground.set_tiles(tiles, true, true, true, true) end
  return #tiles
end

land.pave = pave  -- Test (Remote thud_pave)

local function prepare(platform, stack, ground)
  local sky = platform.surface
  local preview_tile = (pontoons(platform.force) and prototypes.tile[WET_PREVIEW]) and WET_PREVIEW or PREVIEW_TILE
  local min_x, min_y, max_x, max_y
  local tiles = {}
  for _, t in pairs(sky.find_tiles_filtered{name = "empty-space", invert = true}) do
    local p = t.position
    tiles[#tiles + 1] = {name = preview_tile, position = {p.x, p.y}}
    if not min_x or p.x < min_x then min_x = p.x end
    if not min_y or p.y < min_y then min_y = p.y end
    if not max_x or p.x > max_x then max_x = p.x end
    if not max_y or p.y > max_y then max_y = p.y end
  end
  if not min_x then return nil end
  local made = stack.create_blueprint{surface = sky, force = platform.force,
    area = {{min_x, min_y}, {max_x + 1, max_y + 1}}, always_include_tiles = false}
  local captured = made and stack.get_blueprint_entities() or {}
  -- create_blueprint wählt eigene Koordinaten: Abstand an einem Gebäude ablesen
  local sx, sy
  for _, e in pairs(captured) do
    local src = made[e.entity_number]
    if src and src.valid then sx, sy = e.position.x - src.position.x, e.position.y - src.position.y break end
  end
  sx, sy = sx or 0, sy or 0
  stack.set_blueprint_tiles(tiles)
  local kept, unwired, last, hub_at = {}, {}, 0, nil
  for _, e in pairs(captured) do
    if e.entity_number > last then last = e.entity_number end
    e.position = {x = e.position.x - sx, y = e.position.y - sy}
    local proto = prototypes.entity[e.name]
    if proto and proto.type == "space-platform-hub" then
      hub_at = e.position
      unwired[e.entity_number] = true
    elseif proto and shown(proto, ground) then
      kept[#kept + 1] = e
    else
      unwired[e.entity_number] = true
    end
  end
  hub_at = hub_at or (platform.hub and platform.hub.valid and platform.hub.position)
  if hub_at and prototypes.entity[PREVIEW_HUB] then
    last = last + 1
    kept[#kept + 1] = {entity_number = last, name = PREVIEW_HUB, position = hub_at}
    if prototypes.entity[PREVIEW_LOCK] then
      last = last + 1
      kept[#kept + 1] = {entity_number = last, name = PREVIEW_LOCK, position = hub_at}
    end
  end
  for _, e in pairs(kept) do
    if e.wires then
      local w = {}
      for _, wire in pairs(e.wires) do if not (unwired[wire[1]] or unwired[wire[3]]) then w[#w + 1] = wire end end
      e.wires = w
    end
  end
  stack.set_blueprint_entities(kept)
  -- Box wie die Engine sie beim Platzieren rechnet (Thud blueprint_box)
  local snap = 1
  for _, e in pairs(kept) do
    local proto = prototypes.entity[e.name]
    if proto then
      if proto.build_grid_size > snap then snap = proto.build_grid_size end
      local w, h = proto.tile_width, proto.tile_height
      local x1, y1 = math.floor(e.position.x - w / 2), math.floor(e.position.y - h / 2)
      min_x, min_y = math.min(min_x, x1), math.min(min_y, y1)
      max_x, max_y = math.max(max_x, x1 + w - 1), math.max(max_y, y1 + h - 1)
    end
  end
  min_x, min_y = math.floor(min_x / snap) * snap, math.floor(min_y / snap) * snap
  max_x, max_y = math.ceil((max_x + 1) / snap) * snap - 1, math.ceil((max_y + 1) / snap) * snap - 1
  return {min_x = min_x, min_y = min_y, max_x = max_x, max_y = max_y, snap = snap}
end

-- Bodenfeld, auf das (0, 0) des Schiffs bei einem Klick auf `click` fällt (Thud blueprint_anchor).
local function anchor(box, click)
  local grid = box.snap or 1
  local function snap(lo, hi, at)
    local cells = (hi + 1 - lo) / grid
    if cells % 2 == 0 then at = at + grid / 2 end
    local s = math.floor(math.floor(at) / grid) * grid
    if cells % 2 == 1 then s = s + grid / 2 end
    return s
  end
  return {x = snap(box.min_x, box.max_x, click.x) - (box.min_x + box.max_x + 1) / 2,
    y = snap(box.min_y, box.max_y, click.y) - (box.min_y + box.max_y + 1) / 2}
end

local function picks() storage.nh_site_pick = storage.nh_site_pick or {} return storage.nh_site_pick end

local function is_preview(stack) return stack and stack.valid_for_read and stack.name == PREVIEW end

-- Vorschau (neu) in den Zeiger. false, wenn nichts zu zeigen ist.
local function fill(player, pick)
  local cursor = player.cursor_stack
  if not cursor then return false end
  cursor.set_stack{name = PREVIEW}
  local box = prepare(pick.platform, cursor, pick.ground)
  if not box then cursor.clear() return false end
  pick.box = box
  cursor.label = pick.platform.name
  return true
end

-- Auswahl beenden; `stay` = in der Fernansicht bleiben, sonst zurück zur Ansicht vor dem Klick (wie Thud).
local function stop(player, stay)
  local pick = picks()[player.index]
  picks()[player.index] = nil
  if not (player and player.valid) then return end
  if is_preview(player.cursor_stack) then player.cursor_stack.clear() end
  if stay or not pick or player.controller_type ~= defines.controllers.remote then return end
  local was, body = pick.was, player.character
  if was and was.type ~= defines.controllers.character and was.surface and was.surface.valid then
    player.set_controller{type = was.type, surface = was.surface, position = was.position}
  elseif body and body.valid then
    pcall(player.exit_remote_view)
  end
end

function land.start_pick(player, platform)
  local ok_state, why = site_state(platform)
  if not ok_state then
    player.create_local_flying_text{text = why, create_at_cursor = true}
    return
  end
  local planet = game.planets[platform.space_location.name]
  local ground = planet.surface or planet.create_surface()
  local old = picks()[player.index]
  local was = old and old.was or {type = player.controller_type, surface = player.surface, position = player.position}
  if old then stop(player, true) end
  player.opened = nil
  player.clear_cursor()
  local ok, site = pcall(remote.call, "thud", "get_landing_site", platform)
  local body = player.character
  local at = (ok and site) or (body and body.valid and body.surface == ground and body.position)
    or player.force.get_spawn_position(ground)
  local pick = {platform = platform, ground = ground, was = was}
  picks()[player.index] = pick
  if not fill(player, pick) then
    picks()[player.index] = nil
    player.create_local_flying_text{text = {"thud.land-gone"}, create_at_cursor = true}
    return
  end
  player.set_controller{type = defines.controllers.remote, surface = ground, position = at}
end

-- Klick mit der Vorschau (on_pre_build). Die Engine baut, was danach im Zeiger liegt → Zeiger immer leeren.
function land.on_pre_build(event)
  local player = game.get_player(event.player_index)
  local pick = player and picks()[player.index]
  local cursor = player and player.cursor_stack
  if not is_preview(cursor) then return end
  if pick then pick.busy = true end  -- vor dem Leeren: sonst hielte on_cursor_changed das für einen Abbruch
  cursor.clear()
  if not (pick and pick.platform.valid and pick.box) then picks()[player.index] = nil return end
  if event.direction ~= defines.direction.north or event.flip_horizontal or event.flip_vertical then
    player.create_local_flying_text{text = {"thud.land-no-rotate"}, create_at_cursor = true}
    pick.refill = true
    return
  end
  local origin = anchor(pick.box, event.position)
  if pontoons(pick.platform.force) then
    local n = pave(pick.platform, pick.ground, origin)
    if n > 0 then player.print({"nomad-hive.thud-pontoons-laid", n}) end
  end
  local ok, stored, lines = pcall(remote.call, "thud", "set_landing_site", pick.platform, origin)
  if not ok then
    player.print({"nomad-hive.thud-land-failed", tostring(stored)})
    pick.stop = true
    return
  end
  if stored and not lines then
    player.create_local_flying_text{text = {"thud.site-stored"}, create_at_cursor = true}
    pick.stop = true
  elseif stored then
    for _, line in pairs(lines) do player.print(line) end
    pick.stop = true
  else
    -- Abgelehnt (Wasser, Lava …): Grund zeigen, weiter zielen
    for _, line in pairs(lines or {}) do player.print(line) end
    pick.refill = true
  end
end

-- Jeden Tick, solange jemand zielt: Vorschau nach einem Klick zurück bzw. Auswahl beenden (nicht im on_pre_build,
-- sonst würde gebaut, was dort in den Zeiger kommt).
function land.on_tick()
  local list = storage.nh_site_pick
  if not (list and next(list)) then return end
  for index, pick in pairs(list) do
    local player = game.get_player(index)
    if not (player and player.valid and pick.platform and pick.platform.valid) then
      list[index] = nil
      if player and player.valid and is_preview(player.cursor_stack) then player.cursor_stack.clear() end
    elseif pick.stop then
      stop(player)
    elseif pick.refill then
      pick.refill, pick.busy = nil, nil
      if not fill(player, pick) then stop(player) end
    end
  end
end

-- Zeiger geleert (Q) oder Fernansicht verlassen (Escape) → Auswahl beendet.
function land.on_cursor_changed(event)
  local player = game.get_player(event.player_index)
  local pick = player and storage.nh_site_pick and storage.nh_site_pick[event.player_index]
  if not pick or pick.busy or pick.stop or pick.refill then return end
  if not is_preview(player.cursor_stack) then stop(player) end
end

function land.on_controller_changed(event)
  local player = game.get_player(event.player_index)
  local pick = player and storage.nh_site_pick and storage.nh_site_pick[event.player_index]
  if pick and player.controller_type ~= defines.controllers.remote then stop(player, true) end
end

function land.on_selected() return false end

return land
