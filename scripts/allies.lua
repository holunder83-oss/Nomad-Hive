-- Eigene Truppen des Spielers (User, 2026-11-30). Kaserne, Verteidigung daheim, Besatzung fuer Landungen.
-- Die Kaserne (Assembler nh-ally-barracks) stellt Ausbildungs-Items her; am Boden wird daraus jede Sekunde die
-- Einheit neben der Kaserne, auf Plattformen die Besatzung (steigt bei der T.H.U.D-Landung aus). Einheiten bewachen ihre Kaserne: Hive-Feinde (alles Militaerische) und angreifende Beisser
-- (nur Einheiten, keine Nester) im Umkreis `guard` werden angegriffen, danach geht es heim.
local config = require("scripts.config")
local air = require("scripts.air-weapons")
local movers = require("scripts.movers")
local droppods = require("scripts.drop-pods")
local podst = require("scripts.pod-stations")
local races = require("scripts.race-troops")

local allies = {}

-- Ausbildungs-Item → Einheit (gleicher Name). Fahrzeuge (User, 2026-12-01: „Kasernen auch für Fahrzeuge“):
-- prototypes/ally-vehicles.lua legt je Fahrzeug Item + Einheit "nh-av-<fahrzeug>" an.
-- Robot-Army-Droiden: Item "nh-ad-<droide>" → echte Einheit "<droide>" (prototypes/ally-vehicles.lua).
local UNIT_OF = {["nh-ally-soldier"] = "nh-ally-soldier", ["nh-ally-drone"] = "nh-ally-drone"}
local ITEM_OF = {}   -- Einheit → Item (fürs Einsteigen)
local DROID = {}     -- Einheiten-Namen der Droiden
local unit_of_ready = false
local function units_of()
  if not unit_of_ready then
    unit_of_ready = true
    -- Die Untergruppen gibt es nur mit Fahrzeugen bzw. Robot Army; ein Filter auf eine fehlende Untergruppe
    -- bricht ab (ohne Robot Army stürzte der Mod bei Tick 0 ab).
    local function items_in(subgroup)
      if not prototypes.item_subgroup[subgroup] then return {} end
      return prototypes.get_item_filtered{{filter = "subgroup", subgroup = subgroup}}
    end
    for name in pairs(items_in("nh-ally-vehicles")) do
      if prototypes.entity[name] then UNIT_OF[name] = name end
    end
    for name in pairs(items_in("nh-ally-aircraft")) do
      if prototypes.entity[name] then UNIT_OF[name] = name end
    end
    for name in pairs(items_in("nh-ally-droids")) do
      local unit = name:sub(7)
      if prototypes.entity[unit] then
        UNIT_OF[name] = unit
        DROID[unit] = true
      end
    end
    for name in pairs(items_in("nh-ally-races")) do  -- Truppen der Fraktionen (scripts/race-troops.lua)
      if races.UNIT[name] and prototypes.entity[name] then UNIT_OF[name] = name end
    end
    for item, unit in pairs(UNIT_OF) do
      ITEM_OF[unit] = item
      -- Amphibien-Kopien der Fahrzeuge (prototypes/ally-wading.lua) gehören zum selben Item
      for lvl = 1, 2 do
        if prototypes.entity[unit .. "-wade" .. lvl] then ITEM_OF[unit .. "-wade" .. lvl] = item end
      end
    end
  end
  return UNIT_OF
end

-- Truppenart einer Einheit (für die Leiste): soldier, drone, vehicle, droid, air (Flugzeuge aus dem Flughafen).
function allies.kind_of(name)
  if name == "nh-ally-soldier" then return "soldier" end
  if name == "nh-ally-drone" then return "drone" end
  if name:sub(1, 6) == "nh-aa-" then return "air" end
  if name:sub(1, 6) == "nh-av-" then return "vehicle" end
  if name:sub(1, 6) == "nh-ad-" then return "droid" end  -- Ausbildungs-Item eines Droiden (Besatzung)
  if races.UNIT[name] then return races.UNIT[name].air and "air" or "race" end
  units_of()
  if DROID[name] then return "droid" end
end
-- Flugzeug-Truppe (Einheit oder Item)?
local function flies(name)
  return name:sub(1, 6) == "nh-aa-" or races.UNIT[name] ~= nil and races.UNIT[name].air == true
end
allies.KINDS = {"soldier", "drone", "vehicle", "air", "droid", "race"}
local HIVE_TYPES = {"unit", "unit-spawner", "turret", "ammo-turret", "electric-turret", "fluid-turret", "car",
  "spider-vehicle", "artillery-turret", "electric-energy-interface"}
local BITER_TYPES = {"unit"}

local function cfg() return config.ALLIES end

-- Stufe einer Upgrade-Reihe (nh-ally-<kind>-1..n) für eine Force.
local function level(force, kind, max)
  local n = 0
  for i = 1, max do
    local t = force.technologies["nh-ally-" .. kind .. "-" .. i]
    if t and t.researched then n = i else break end
  end
  return n
end

-- Amphibien-Fahrzeuge (Forschung nh-ally-wade-1/2, prototypes/ally-wading.lua): Truppen-Fahrzeuge kommen als Kopie
-- "<einheit>-wade<n>" heraus, die über Wasser (1) bzw. auch Lava/Ammoniak (2) fährt.
local function wade_level(force)
  return force and force.valid and level(force, "wade", 2) or 0
end
local function wade_name(unit, force)
  if not (unit and unit:sub(1, 6) == "nh-av-") then return unit end
  local base = unit:gsub("%-wade%d$", "")
  local lvl = wade_level(force)
  local want = lvl > 0 and base .. "-wade" .. lvl or base
  return prototypes.entity[want] and want or unit
end
allies.wade_name = wade_name
allies.level = level

-- Kapazität eines Gebäudes (User, 2026-12-04): Kaserne 25, +5 je Stufe „Kaserne: Kapazität“ (nh-ally-capacity-1..5,
-- höchstens 50); Flughafen 1 Flugzeug, +4 je Stufe „Flughafen: Stellplätze“ (nh-ally-airport-slots-1..6, höchstens 25).
local function cap_of(e)
  local c = cfg()
  if e.name == "nh-ally-airport" then
    return c.airport + c.airport_step * level(e.force, "airport-slots", c.airport_levels)
  end
  if e.name == "nh-command-center" then
    local cc, n = config.COMMAND_CENTER, 0
    for i = 1, cc.capacity_levels do
      local t = e.force.technologies["nh-command-capacity-" .. i]
      if t and t.researched then n = i else break end
    end
    return cc.capacity + cc.capacity_step * n
  end
  return c.capacity + c.capacity_step * level(e.force, "capacity", 5)
end
allies.capacity = cap_of

-- Kasernen-Stufen (prototypes/barracks-upgrades.lua): Grundform ohne Modulplätze, -m1..-m4 mit 1–4 Plätzen.
local BARRACKS_NAMES = {"nh-ally-barracks", "nh-ally-barracks-m1", "nh-ally-barracks-m2", "nh-ally-barracks-m3",
  "nh-ally-barracks-m4"}
local IS_BARRACKS = {}
for _, n in pairs(BARRACKS_NAMES) do IS_BARRACKS[n] = true end
-- Flughafen (User, 2026-12-04, Flugzeuge aus „Aircraft“): verhält sich wie eine Kaserne (Besatzung, Landung, Leiste),
-- bildet aber nur Flugzeug-Truppen (nh-aa-*) aus und hat eine kleine Kapazität.
-- Den Flughafen gibt es nur mit einer Flugzeug-Mod: Namen ohne Prototyp nie in Filter/Suchen geben
-- („Unknown entity name: nh-ally-airport“ ohne Aircraft).
local AIRPORT = "nh-ally-airport"
if prototypes.entity[AIRPORT] then
  BARRACKS_NAMES[#BARRACKS_NAMES + 1] = AIRPORT
  IS_BARRACKS[AIRPORT] = true
end
allies.AIRPORT = AIRPORT
-- Einsatzzentrale (User 2026-12-14, scripts/command-center.lua): verhält sich wie eine Kaserne am Boden, deren
-- Truppen drinnen bleiben (bildet selbst aus, keine Flugzeuge, steigt nie von selbst aus); Kapseln statt Schiff.
local CC = "nh-command-center"
BARRACKS_NAMES[#BARRACKS_NAMES + 1] = CC
IS_BARRACKS[CC] = true
allies.CC = CC
allies.center = nil  -- Modul scripts/command-center.lua, setzt sich selbst (kein require-Kreis)
allies.BARRACKS_NAMES = BARRACKS_NAMES
allies.IS_BARRACKS = IS_BARRACKS

-- Passt eine Truppe (Ausbildungs-Item) in dieses Gebäude? Flugzeuge nur in den Flughafen, alles andere nur in Kasernen.
local function fits(e, item)
  -- ohne Flughafen (keine Flugzeug-Mod) bildet die Kaserne auch Flieger der Fraktionen aus
  return (e.name == AIRPORT) == (flies(item) and prototypes.entity[AIRPORT] ~= nil)
end
allies.fits = fits

local function state()
  storage.nh_allies = storage.nh_allies or {}
  local s = storage.nh_allies
  s.barracks = s.barracks or {}   -- unit_number -> {entity, units = {[unit_number] = true}}
  s.units = s.units or {}         -- unit_number -> {entity, home = position, barracks = unit_number}
  return s
end

local function dist2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return dx * dx + dy * dy
end

local function count_force(s, force)
  local n = 0
  for _, u in pairs(s.units) do
    if u.entity.valid and u.entity.force == force then n = n + 1 end
  end
  return n
end

local function register(s, b)
  if not s.barracks[b.unit_number] then
    s.next_no = (s.next_no or 0) + 1
    s.barracks[b.unit_number] = {entity = b, units = {}, garrison = {}, no = s.next_no}
  end
end

-- Kasernen kommen über Bau-Ereignisse (allies.on_built). Alle Oberflächen absuchen nur einmal nach dem Laden einer
-- neuen Mod-Version (s.scanned) bzw. mit `full`: Auf einer Karte mit 7800 Chunks kostete jede Suche über einen Planeten
-- ~12 ms, vorher alle 5 s (Leistung, User 2026-12-02).
local function rescan(s, full)
  if full or not s.scanned then
    s.scanned = true
    for _, surface in pairs(game.surfaces) do
      for _, b in pairs(surface.find_entities_filtered{name = BARRACKS_NAMES}) do register(s, b) end
    end
  end
  for id, b in pairs(s.barracks) do
    if not b.entity.valid then
      if b.cc then allies.center_lost(id, b) end
      s.barracks[id] = nil
    end
  end
  for id, u in pairs(s.units) do
    if not u.entity.valid then
      if u.barracks and s.barracks[u.barracks] then s.barracks[u.barracks].units[id] = nil end
      s.units[id] = nil
    end
  end
end

-- Besatzung mit Qualität (User, 2026-12-03): Schlüssel „item“ für normal, „item@qualität“ sonst; die Einheit bekommt
-- beim Aussteigen dieselbe Qualität (Leben ×1,3 je Stufe macht das Spiel selbst).
local function gkey(item, quality)
  if quality and quality ~= "normal" then return item .. "@" .. quality end
  return item
end
local function gsplit(k)
  local item, q = k:match("^(.-)@(.+)$")
  if item then return item, q end
  return k, "normal"
end
allies.gsplit = gsplit

-- Fahrzeug-Truppen erst baubar, wenn „Kaserne: Fahrzeuge“ und die Forschung des Fahrzeugs selbst erforscht sind
-- (mod-data nh-ally-vehicle-tech: Rezept → Forschung, false = Fahrzeug ohne Forschung). Die Forschung
-- nh-ally-vehicles schaltet zuerst alle frei, das hier nimmt die noch nicht erforschten gleich wieder weg.
function allies.sync_vehicle_recipes(force)
  local md = prototypes.mod_data["nh-ally-vehicle-tech"]
  if not (md and force and force.valid) then return end
  local base = force.technologies["nh-ally-vehicles"]
  local airport = force.technologies["nh-ally-airport"]
  for recipe, tech in pairs(md.data) do
    local r = force.recipes[recipe]
    if r then
      -- Flugzeuge (nh-aa-*) gehören zur Forschung „Flughafen“, alle anderen zu „Fahrzeug-Truppen“
      local b = recipe:sub(1, 6) == "nh-aa-" and airport or base
      local base_done = b and b.researched
      local t = tech and force.technologies[tech]
      r.enabled = base_done and (not tech or not t or t.researched) or false
    end
  end
end

local function garrison_count(b)
  local n = 0
  for _, c in pairs(b.garrison or {}) do n = n + c end
  return n
end

-- Belegte Plätze (Bugfix 2026-12-05, User: „die Kaserne kann überfüllt werden“): Besatzung + draußen laufende
-- Truppen + beim Entern Ausgestiegene. Vorher zählte die Fertigung nur die Besatzung (im All, eingestiegen) bzw. nur
-- die Truppen draußen (am Boden) – wer danach einstieg, kam über die Grenze.
-- Einsatzzentrale (User 2026-12-17: „soll ja Massenbelagerung möglich sein“): Truppen im Einsatz (anderer Ort, Landestelle
-- am eigenen Planeten, in Kapseln) belegen keinen Platz, sonst bildete sie nie Nachschub aus. Grenze draußen ist die
-- Truppen-Höchstzahl. Rückkehrer ohne freien Platz steigen neben der Zentrale aus (allies.arrive).
local function occupied(b)
  if b.cc and b.entity.valid then
    local n, s = garrison_count(b), state()
    for id in pairs(b.units or {}) do
      local u = s.units[id]
      local ent = u and u.entity
      if ent and ent.valid and ent.surface == b.entity.surface and not allies.dropped(u, ent, b) then n = n + 1 end
    end
    return n
  end
  return garrison_count(b) + table_size(b.units or {}) + (b.sortie_out or 0)
end

-- Boden eines gelandeten T.H.U.D-Schiffs? Alle Bodenplatten von Thud tragen die Kollisionsebene thud_platform_floor.
local FLOOR = {}
local function is_floor(tile)
  local name = tile.name
  local v = FLOOR[name]
  if v == nil then
    local mask = tile.prototype.collision_mask
    v = mask and mask.layers and mask.layers.thud_platform_floor and true or false
    FLOOR[name] = v
  end
  return v
end

-- Rampe einer Kaserne, die auf einem gelandeten Schiff steht (User 2026-12-04: „Truppen bleiben am Schiff stecken“):
-- nächster begehbarer Punkt außerhalb des Schiffsbodens, 3 Felder vom Rand. Gemerkt je Kaserne; false = Kaserne steht
-- nicht auf einem Schiffsboden.
local function ramp_point(b)
  if b.ramp ~= nil then return b.ramp end
  local e = b.entity
  local surface, c = e.surface, e.position
  b.ramp = false
  if surface.platform or not is_floor(surface.get_tile(c.x, c.y)) then return false end
  local DIRS = 24
  for r = 4, 200, 2 do
    for i = 0, DIRS - 1 do
      local a = i * 2 * math.pi / DIRS
      local x, y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
      local tile = surface.get_tile(x, y)
      if tile.valid and tile.name ~= "out-of-map" and not is_floor(tile) and not tile.collides_with("water_tile") then
        local x2, y2 = c.x + math.cos(a) * (r + 3), c.y + math.sin(a) * (r + 3)
        local t2 = surface.get_tile(x2, y2)
        if t2.valid and not is_floor(t2) and not t2.collides_with("water_tile") then
          b.ramp = {x = x2, y = y2}
          return b.ramp
        end
      end
    end
  end
  return false
end

-- Rampe nur ohne Weg (User 2026-12-04: „Rampe nur ohne Tor“): Hat das gelandete Schiff einen Weg nach draußen (Tor
-- oder Lücke), steigen die Truppen neben der Kaserne aus und gehen hindurch. Nur ohne Weg steigen sie an der Rampe aus,
-- sammeln sich dort und steigen dort wieder ein. Geprüft einmal je Kaserne per Wegsuche (1 x 1 Feld, damit auch
-- Fahrzeug-Truppen passen; Tore zählen als offen). Bis zur Antwort bleibt die Besatzung an Bord.
-- Ausgang am Boden (User 2026-12-04, OFFEN B2: „Truppen bleiben an eigenen Gebäuden hängen“): Ist der Platz südlich
-- der Kaserne eine eingeschlossene Tasche (Rohre, Maschinen, Mauern ringsum), kam keine Truppe heraus. Flutfüllung
-- über Felder ab dem Ausstiegspunkt: erreicht sie FLOOD_FAR Felder Abstand oder FLOOD_MAX Felder, ist die Seite offen.
-- Sonst Osten, Westen, Norden. Tore zählen als offen (Truppen öffnen sie). Alle SIDE_RECHECK neu (Fabrik ändert sich).
local FLOOD_MAX, FLOOD_FAR, SIDE_RECHECK = 400, 24, 10 * 3600
local UNIT_LAYERS
local function unit_layers()
  if not UNIT_LAYERS then
    UNIT_LAYERS = {}
    local m = prototypes.entity["nh-ally-soldier"].collision_mask
    for layer in pairs(m and m.layers or {}) do UNIT_LAYERS[#UNIT_LAYERS + 1] = layer end
  end
  return UNIT_LAYERS
end
local TILE_BLOCKS = {}
local function tile_blocks(tile)
  local v = TILE_BLOCKS[tile.name]
  if v == nil then
    v = false
    local m = tile.prototype.collision_mask
    for _, layer in pairs(unit_layers()) do
      if m and m.layers and m.layers[layer] then v = true break end
    end
    TILE_BLOCKS[tile.name] = v
  end
  return v
end

local function side_open(surface, force, start, center)
  local layers = unit_layers()
  local seen, queue, head = {}, {}, 1
  local sx, sy = math.floor(start.x), math.floor(start.y)
  queue[1] = {sx, sy}
  seen[sx .. "," .. sy] = true
  local n = 0
  while queue[head] do
    local x, y = queue[head][1], queue[head][2]
    head = head + 1
    local tile = surface.get_tile(x, y)
    local free = tile.valid and not tile_blocks(tile)
    if free then
      for _, ent in pairs(surface.find_entities_filtered{area = {{x + 0.1, y + 0.1}, {x + 0.9, y + 0.9}},
        collision_mask = layers}) do
        if ent.type ~= "gate" and ent.type ~= "unit" and ent.type ~= "character" and not (ent.type == "car") then
          free = false
          break
        end
      end
    end
    if free then
      n = n + 1
      local dx, dy = x + 0.5 - center.x, y + 0.5 - center.y
      if n >= FLOOD_MAX or dx * dx + dy * dy >= FLOOD_FAR * FLOOD_FAR then return true end
      for _, d in pairs{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} do
        local nx, ny = x + d[1], y + d[2]
        local k = nx .. "," .. ny
        if not seen[k] then
          seen[k] = true
          queue[#queue + 1] = {nx, ny}
        end
      end
    end
  end
  return false
end

-- Seite mit Weg ins Freie; nil = Süden ist offen (Standard) oder alles zu (dann bleibt es beim Süden).
local function ground_exit(b)
  local e = b.entity
  local c = e.position
  local box = e.selection_box
  local hx = (box.right_bottom.x - box.left_top.x) / 2
  local hy = (box.right_bottom.y - box.left_top.y) / 2
  for i, off in ipairs{{0, hy + 1.5}, {hx + 1.5, 0}, {-hx - 1.5, 0}, {0, -hy - 1.5}} do
    local p = {x = c.x + off[1], y = c.y + off[2]}
    if side_open(e.surface, e.force, p, c) then return i > 1 and p or nil end
  end
  return nil
end
allies.ground_exit = ground_exit

local PATH_BOX = {{-0.5, -0.5}, {0.5, 0.5}}
local function exit_decided(s, id, b)
  if b.exit_mode and b.exit_mode ~= "none" then return true end
  local ramp = ramp_point(b)
  if not ramp then
    -- Boden ohne Schiff: Seite prüfen (einmal, dann alle SIDE_RECHECK)
    if b.exit_mode ~= "none" or not b.side_at or game.tick >= b.side_at then
      b.exit_mode = "none"
      b.side_at = game.tick + SIDE_RECHECK
      if not b.entity.surface.platform then b.side_exit = ground_exit(b) end
    end
    return true
  end
  local e = b.entity
  local req = b.exit_req
  if req and req.id then
    if game.tick < req.until_tick then return false end
    b.exit_mode = "ramp"  -- keine Antwort: lieber Rampe als eingesperrt
    return true
  end
  local proto = prototypes.entity["nh-ally-soldier"]
  local start = e.surface.find_non_colliding_position("nh-ally-soldier", {e.position.x, e.position.y + 3}, 10, 0.5)
    or {x = e.position.x, y = e.position.y + 3}
  local ok, rid = pcall(e.surface.request_path, {bounding_box = PATH_BOX, collision_mask = proto.collision_mask,
    start = start, goal = ramp, force = e.force, radius = 4, can_open_gates = true,
    pathfind_flags = {cache = false, prefer_straight_paths = false}})
  if not ok then b.exit_mode = "ramp" return true end
  s.path_req = s.path_req or {}
  s.path_req[rid] = id
  b.exit_req = {id = rid, until_tick = game.tick + 600}
  return false
end

-- Ergebnis der Wegsuche (control.lua: on_script_path_request_finished).
function allies.on_path(event)
  local s = state()
  local id = s.path_req and s.path_req[event.id]
  if not id then return end
  s.path_req[event.id] = nil
  local b = s.barracks[id]
  if not b then return end
  if event.try_again_later then b.exit_req = nil return end
  b.exit_mode = event.path and "inside" or "ramp"
end

-- Ausgang für Aussteigen, Sammeln und Einsteigen: die Rampe, wenn das Schiff keinen Weg nach draußen hat, sonst false
-- (neben der Kaserne).
local function barracks_exit(b)
  if b.exit_mode == "ramp" then return ramp_point(b) end
  return b.side_exit or false
end
allies.barracks_exit = barracks_exit

-- Abstand der Wachstelle südlich der Gebäudemitte (Zentrale ist 8x8, Kasernen 4x4)
local function front(e) return e.name == CC and 5.5 or 3 end

-- Eine Einheit neben der Kaserne erzeugen (Wache um `home`), auf einem gelandeten Schiff am Ausgang. Gibt false,
-- wenn kein Platz ist.
local function spawn(s, id, b, unit, radius, quality)
  local e = b.entity
  local exit = barracks_exit(b)
  local home = exit and {exit.x, exit.y} or {e.position.x, e.position.y + front(e)}
  local surface = e.surface
  local pos = surface.find_non_colliding_position(unit, home, radius, 0.5)
  -- An der Rampe nie zurück aufs Schiff (sonst eingesperrt): bei Gedränge weiter vom Schiff weg suchen.
  if exit and pos and is_floor(surface.get_tile(pos.x, pos.y)) then
    pos = nil
    local dx, dy = exit.x - e.position.x, exit.y - e.position.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 0 then dx, dy = dx / len, dy / len end
    for k = 3, 30, 3 do
      local p = surface.find_non_colliding_position(unit, {exit.x + dx * k, exit.y + dy * k}, 4, 0.5)
      if p and not is_floor(surface.get_tile(p.x, p.y)) then pos = p break end
    end
  end
  if not pos then return false end
  local ent = surface.create_entity{name = wade_name(unit, e.force), position = pos, force = e.force,
    quality = quality and prototypes.quality[quality] and quality or nil}
  if not ent then return false end
  air.track(ent)
  s.units[ent.unit_number] = {entity = ent, home = home, barracks = id}
  b.units[ent.unit_number] = true
  return true
end

-- Ausfall beim Entern (User, 2026-12-05: „wenn ich geentert werde, sollen meine Truppen auch aussteigen, wenn das
-- möglich ist“): Steht ein Feind (Enterer, Fraktions-Brut) auf dem eigenen Schiff, steigt die Besatzung der Kaserne
-- aus – nur Bodeneinheiten (Soldaten, Drohnen, Droiden, Fahrzeug-Einheiten; keine Flugzeuge), auf Fundament neben der
-- Kaserne. scripts/movers.lua schiebt sie zum Feind. Ist SORTIE.calm Sekunden lang kein Feind mehr in der Nähe,
-- steigen sie wieder ein (eigene Kaserne, sonst eine andere auf dem Schiff mit Platz). storage.nh_sortie[unit] =
-- {entity, barracks, key}; nicht in s.units (Leiste, Befehle und Höchstzahl bleiben unberührt).
local function sorties()
  storage.nh_sortie = storage.nh_sortie or {}
  return storage.nh_sortie
end

-- `boarding`: Entern (Flugzeuge dürfen mit), sonst Ausfall auf dem eigenen Schiff (ohne Flugzeuge)
local function can_sortie(unit, boarding)
  local p = prototypes.entity[unit]
  return p and p.type == "unit" and (boarding or not flies(unit))
end

-- Enterkapseln: Kapseln je Kampf und Ladeplätze je Kapsel nach Forschung, Platzbedarf einer Einheit
function allies.pod_limits(force)
  local p = cfg().pod
  return p.count + p.count_step * level(force, "pod-count", p.count_levels),
    p.load + p.load_step * level(force, "pod-load", p.load_levels)
end
function allies.weight(unit)
  if races.UNIT[unit] then return races.UNIT[unit].weight end
  return cfg().pod.weight[allies.kind_of(unit) or ""] or 1
end
-- Startbereite Abwurfstationen von `own` (scripts/pod-stations.lua; jede startet eine Kapsel, dann Nachladen)
function allies.pods_left(own)
  local ready = podst.status(own)
  return #ready
end

-- Für Enterkapseln eingeteilte Truppen bleiben an Bord (User 2026-12-06: „Leute, die in Kapseln sind, steigen nicht
-- aus – immer bereit zum Entern“): je Einheitenart die Summe aller Kapseln des Schiffs (storage.nh_pods), abzüglich
-- was schon in Kapseln unterwegs ist, gilt als reserviert; nur der Rest steigt zur Abwehr aus.
local function sortie_free(surface, units)
  local platform = surface.platform
  local pods = platform and storage.nh_pods and storage.nh_pods[platform.index]
  if not (pods and pods.list and #pods.list > 0) then return nil end
  local keep = {}
  for _, e in pairs(pods.list) do
    for unit, n in pairs(e.counts or {}) do keep[unit] = (keep[unit] or 0) + n end
  end
  -- an Bord je Art (alle Kasernen des Schiffs)
  local have = {}
  for _, b in pairs(state().barracks) do
    if b.entity.valid and b.entity.surface == surface then
      for k, cnt in pairs(b.garrison or {}) do
        local unit = units[gsplit(k)]
        if unit then have[unit] = (have[unit] or 0) + cnt end
      end
    end
  end
  local free = {}
  for unit, n in pairs(have) do free[unit] = math.max(0, n - (keep[unit] or 0)) end
  return free
end

local function sortie(id, b)
  local e = b.entity
  local surface = e.surface
  local units = units_of()
  local list = sorties()
  local n = 0
  local free = sortie_free(surface, units)
  for k, cnt in pairs(b.garrison) do
    local item, q = gsplit(k)
    local unit = units[item]
    if unit and can_sortie(unit) then
      local stay = 0
      if free then
        local f = free[unit] or 0
        if cnt > f then stay, cnt = cnt - f, f end
        free[unit] = f - cnt
      end
      while cnt > 0 do
        local pos = surface.find_non_colliding_position(unit, e.position, 12, 0.5)
        local tile = pos and surface.get_tile(pos.x, pos.y)
        if not (tile and tile.valid and tile.name ~= "empty-space") then break end
        local ent = surface.create_entity{name = wade_name(unit, e.force), position = pos, force = e.force,
          quality = q and prototypes.quality[q] and q or nil}
        if not ent then break end
        cnt, n = cnt - 1, n + 1
        b.sortie_out = (b.sortie_out or 0) + 1
        list[ent.unit_number] = {entity = ent, barracks = id, key = k}
        movers.add(ent)
      end
      cnt = cnt + stay
      b.garrison[k] = cnt > 0 and cnt or nil
    end
  end
  if n > 0 then
    config.tell(e.force, {"nomad-hive.ally-sortie", n, string.format("[gps=%d,%d,%s]", e.position.x, e.position.y,
      surface.name)})
  end
end

local function foe_near(ent, range)
  local f = ent.surface.find_nearest_enemy{position = ent.position, max_distance = range, force = ent.force}
  return f and f.valid and f.type == "unit"
end

-- Jede Sekunde: Ausgestiegene zurück, wenn Ruhe ist.
local function sortie_tick(s)
  local list = storage.nh_sortie
  if not list then return end
  local c = config.ALLIES.sortie
  for k, so in pairs(list) do
    local ent = so.entity
    local own = s.barracks[so.barracks]
    if not ent.valid then
      list[k] = nil
      if own then own.sortie_out = math.max(0, (own.sortie_out or 1) - 1) end
    elseif foe_near(ent, c.range) then
      so.calm = nil
    else
      so.calm = (so.calm or 0) + 1
      if so.calm >= c.calm then
        local home = own
        local item = gsplit(so.key)
        -- eigene Kaserne: Platz ist schon reserviert (sortie_out); andere nur mit freiem Platz
        local function room(b)
          return b and b.entity.valid and b.entity.surface == ent.surface and fits(b.entity, item)
            and (b == own or occupied(b) < cap_of(b.entity))
        end
        if not room(home) then
          home = nil
          for _, b in pairs(s.barracks) do if room(b) then home = b break end end
        end
        if home then
          if own then own.sortie_out = math.max(0, (own.sortie_out or 1) - 1) end
          home.garrison = home.garrison or {}
          home.garrison[so.key] = (home.garrison[so.key] or 0) + 1
          list[k] = nil
          ent.destroy()
        end
      end
    end
  end
end

-- Entern (User 2026-12-06: „ein Knopf, dass man Units auf die andere Seite senden kann“): Gefechtsleiste → die
-- Besatzung aller Kasernen des eigenen Schiffs (nur Bodeneinheiten, wie beim Ausfall) springt per Enterkapsel auf das
-- Fundament des Feindschiffs und greift an (scripts/movers.lua schiebt sie). Die Plätze bleiben reserviert
-- (sortie_out). Ist der Kampf vorbei, steigen Überlebende wieder in ihre Kaserne (sonst eine andere mit Platz);
-- storage.nh_boarders[unit] = {entity, barracks, key, own (Plattform-Index), enemy (Plattform)}.
allies.fight_of = nil  -- in control.lua gesetzt (combat.fight_of; kein require-Kreis)

-- Zur Abwehr ausgestiegene Einheiten auf `own` (Ausfall), die eine Enterkapsel mitnehmen kann: {k, so}
-- (Bugfix 2026-12-06: Hatte der Gegner Enterer an Bord, war die ganze Besatzung draußen und Entern ging nicht,
-- obwohl die Gefechtsleiste Kapsel und Truppen anzeigte.)
local function sortied_on(own)
  local out = {}
  local s = state()
  for k, so in pairs(storage.nh_sortie or {}) do
    local ent = so.entity
    local home = s.barracks[so.barracks]
    if ent.valid and ent.surface == own.surface and home and home.entity.valid and can_sortie(ent.name, true) then
      out[#out + 1] = {k = k, so = so}
    end
  end
  table.sort(out, function(a, b) return a.k < b.k end)
  return out
end

-- Bodeneinheiten an Bord der Kasernen von `own` (dazu Ausgestiegene an Deck)
function allies.board_ready(own)
  local s = state()
  local units = units_of()
  local n = #sortied_on(own)
  for _, b in pairs(s.barracks) do
    if b.entity.valid and b.entity.surface == own.surface then
      for k, cnt in pairs(b.garrison or {}) do
        local unit = units[gsplit(k)]
        if unit and can_sortie(unit, true) then n = n + cnt end
      end
    end
  end
  return n
end

-- Bodeneinheiten an Bord je Art (Einheiten-Name, alle Qualitäten): {{name, count}}, sortiert (Kapsel-Fenster)
function allies.board_kinds(own)
  local s = state()
  local units = units_of()
  local by, order = {}, {}
  for _, b in pairs(s.barracks) do
    if b.entity.valid and b.entity.surface == own.surface then
      for k, cnt in pairs(b.garrison or {}) do
        local unit = units[gsplit(k)]
        if unit and can_sortie(unit, true) then
          if not by[unit] then by[unit] = 0 order[#order + 1] = unit end
          by[unit] = by[unit] + cnt
        end
      end
    end
  end
  for _, x in pairs(sortied_on(own)) do
    local unit = x.so.entity.name
    if not by[unit] then by[unit] = 0 order[#order + 1] = unit end
    by[unit] = by[unit] + 1
  end
  table.sort(order)
  local out = {}
  for _, n in pairs(order) do out[#out + 1] = {name = n, count = by[n]} end
  return out
end

-- Zufälliger freier Platz auf einem Fundament-Feld aus `cells` (Felder des Feindschiffs, bis zu 20 Versuche)
local function deck_cell(surface, cells, unit)
  if #cells == 0 then return end
  for _ = 1, 20 do
    local c = cells[math.random(#cells)].position
    local pos = surface.find_non_colliding_position(unit, {c.x + 0.5, c.y + 0.5}, 3, 0.5)
    local t2 = pos and surface.get_tile(pos.x, pos.y)
    if t2 and t2.valid and t2.name ~= "empty-space" and t2.name ~= "out-of-map" then return pos end
  end
end

-- Besatzung von `own` auf `enemy` schicken. Gibt die Zahl der Enterer zurück.
-- opts (Enterkapseln, scripts/pod-window.lua): counts = {[Einheit] = höchstens n}, at = Landepunkt (Umkreis 8),
-- all = alle übrigen Kapseln auf einmal (Knopf „Entern“), sonst eine. Ladung je Kapsel nach Forschung
-- (allies.pod_limits, Platzbedarf allies.weight). Gibt (Enterer, verbrauchte Kapseln) zurück.
-- Bodenabwurf (User 2026-12-06, scripts/ground-drop.lua): opts.ground = Planeten-Oberfläche, opts.at = Landestelle;
-- `enemy` = nil. Die Kapseln fallen aus dem Orbit, die Truppen werden normale Bodentruppen (s.units, Truppen-Leiste)
-- ihrer Kaserne an Bord (Platz bleibt belegt), höchstens bis zur Truppen-Höchstzahl.
function allies.board(own, enemy, opts)
  opts = opts or {}
  local ground = opts.ground
  if ground then
    if not (own and own.valid and ground.valid and opts.at) then return 0, 0 end
  elseif not (own and own.valid and enemy and enemy.valid and enemy.surface) then
    return 0, 0
  end
  return allies.send_pods({
    force = own.force, surface = own.surface, launchers = podst.status(own), fired = podst.fired,
    from = function(station) return station.position end,
    holds = function(b) return b.entity.surface == own.surface end,
    deck = function() return sortied_on(own) end,
    ctx = function() return {own = own.index, force = own.force.name} end,
  }, enemy, opts)
end

-- Landeplatz einer Kapsel am Boden: `exact` = genau opts.at, sonst verteilt um opts.at (opts.spread = {x, y} halbe
-- Breite/Höhe, Standard 7), mit Abstand zu Kapseln, die noch im Anflug sind; opts.charted = nur kartiertes Gebiet.
local function ground_spot(surface, force, opts, exact)
  local at, sp = opts.at, opts.spread or {x = 7, y = 7}
  local best, bd
  for try = 1, 15 do
    local want = exact and try == 1 and at
      or {x = at.x + (math.random() * 2 - 1) * sp.x, y = at.y + (math.random() * 2 - 1) * sp.y}
    local p = surface.find_non_colliding_position("nh-ground-pod", want, 12, 1)
    if p and (not opts.charted or force.is_chunk_charted(surface, {math.floor(p.x / 32), math.floor(p.y / 32)})) then
      local d = math.huge
      for _, r in pairs(storage.nh_drop_pods or {}) do
        if r.kind == "ground" and r.surface == surface and not r.open then d = math.min(d, dist2(r.at, p)) end
      end
      if d >= 16 then return p end
      if not bd or d > bd then best, bd = p, d end
    end
  end
  return best or at
end

-- Wie viele Truppen dürfen noch hinaus? Truppen-Höchstzahl minus draußen und im Anflug
function allies.room_outside(force)
  local room = config.troop_limit() - count_force(state(), force)
  for _, r in pairs(storage.nh_drop_pods or {}) do
    if r.kind == "ground" and r.ctx and r.ctx.force == force.name then room = room - (#r.units - r.exited) end
  end
  return room
end

-- Kapseln beladen und starten, gemeinsam für Schiffe (allies.board) und die Einsatzzentrale (scripts/command-center.lua).
-- src: force, surface (Startort), launchers (bereite Startplätze, je einer startet eine Kapsel), from(launcher) =
-- Startpunkt, fired(launcher), holds(b) = Kaserne gehört zur Quelle, deck() = Ausgestiegene an Deck, ctx() = neuer
-- ctx-Eintrag je Kapsel; optional multi (auch mit opts.counts so viele Kapseln wie nötig), rider (Spieler-Index, fliegt
-- in der ersten Kapsel mit, die startet dann auch leer), launched(rec) nach jedem Start.
function allies.send_pods(src, enemy, opts)
  local ground = opts.ground
  local stations = src.launchers
  local pods = #stations
  if pods == 0 then return 0, 0 end
  local _, load = allies.pod_limits(src.force)
  if not (opts.all or src.multi) then pods = 1 end
  local s = state()
  local units = units_of()
  local surface = ground or enemy.surface
  -- Bodenabwurf: Truppen-Höchstzahl (draußen + schon im Anflug)
  local room = math.huge
  if ground then
    room = allies.room_outside(src.force)
    if room <= 0 and not src.rider then return 0, 0, "limit" end
  end
  local left
  if opts.counts then
    left = {}
    for k, v in pairs(opts.counts) do left[k] = v end
  end
  -- Landezone: am gewählten Punkt, sonst um den Hub des Gegners (dort wird gekämpft), höchstens 40 Felder
  local c = enemy and enemy.hub and enemy.hub.valid and enemy.hub.position or {x = 0, y = 0}
  local cells
  if ground then
    cells = {{position = {x = math.floor(opts.at.x), y = math.floor(opts.at.y)}}}
  elseif opts.at then
    local a = opts.at
    cells = surface.find_tiles_filtered{position = a, radius = 8, name = "space-platform-foundation", limit = 400}
  end
  if not (cells and #cells > 0) then
    cells = surface.find_tiles_filtered{area = {{c.x - 40, c.y - 40}, {c.x + 40, c.y + 40}},
      name = "space-platform-foundation", limit = 4000}
  end
  if #cells == 0 then return 0, 0 end
  -- Ladung auf die Kapseln verteilen (je Kapsel `load` Plätze, Platzbedarf allies.weight); die Plätze in der
  -- Kaserne bleiben reserviert (sortie_out), aussteigen erst beim Öffnen der Kapsel (scripts/drop-pods.lua)
  local bins = {}
  for i = 1, pods do bins[i] = {room = load, units = {}, station = stations[i]} end
  local n = 0
  for id, b in pairs(s.barracks) do
    if b.entity.valid and src.holds(b) then
      for k, cnt in pairs(b.garrison or {}) do
        local item, q = gsplit(k)
        local unit = units[item]
        if unit and can_sortie(unit, true) then
          local w = allies.weight(unit)
          while cnt > 0 and (not left or (left[unit] or 0) > 0) and n < room do
            local bin
            for _, x in ipairs(bins) do if x.room >= w then bin = x break end end
            if not bin then break end
            bin.room = bin.room - w
            bin.units[#bin.units + 1] = {unit = unit, quality = q, barracks = id, key = k}
            cnt, n = cnt - 1, n + 1
            if left then left[unit] = left[unit] - 1 end
            if opts.took then opts.took[unit] = (opts.took[unit] or 0) + 1 end
            b.sortie_out = (b.sortie_out or 0) + 1
          end
          b.garrison[k] = cnt > 0 and cnt or nil
        end
      end
    end
  end
  -- danach Ausgestiegene an Deck einsammeln (ihr Kasernenplatz ist schon reserviert: sortie_out bleibt)
  for _, x in pairs(src.deck and src.deck() or {}) do
    local so, ent = x.so, x.so.entity
    local unit = ent.name
    if (not left or (left[unit] or 0) > 0) and n < room then
      local w = allies.weight(unit)
      local bin
      for _, y in ipairs(bins) do if y.room >= w then bin = y break end end
      if bin then
        bin.room = bin.room - w
        bin.units[#bin.units + 1] = {unit = unit, quality = ent.quality.name, barracks = so.barracks, key = so.key}
        n = n + 1
        if left then left[unit] = left[unit] - 1 end
        storage.nh_sortie[x.k] = nil
        ent.destroy()
      end
    end
  end
  if n == 0 and not src.rider then return 0, 0 end
  local used = 0
  local delay = 0
  for i, bin in ipairs(bins) do
    if #bin.units > 0 or (i == 1 and src.rider) then
      used = used + 1
      src.fired(bin.station)
      -- Landestelle: gewählter Punkt (nächstes Fundament-Feld), sonst ein zufälliges Feld beim Hub
      local cell = cells[math.random(#cells)].position
      if opts.at then
        local best
        for _, t in pairs(cells) do
          local d = (t.position.x + 0.5 - opts.at.x) ^ 2 + (t.position.y + 0.5 - opts.at.y) ^ 2
          if not best or d < best then best, cell = d, t.position end
        end
      end
      if ground then
        -- Bodenabwurf: erste Kapsel genau am Punkt, weitere daneben; freier Platz für die Kapsel (kein Wasser)
        local p = ground_spot(surface, src.force, opts, used == 1 and not opts.scatter)
        local rec = droppods.launch{kind = "ground", surface = surface, at = {x = p.x, y = p.y}, units = bin.units,
          high = true, from_surface = src.surface, from = src.from(bin.station), delay = delay, ctx = src.ctx()}
        if i == 1 then rec.ctx.rider = src.rider end
        if src.launched then src.launched(rec) end
      else
        local ctx = src.ctx()
        ctx.enemy, ctx.focus = enemy, opts.at ~= nil
        droppods.launch{kind = "board", surface = surface, at = {x = cell.x + 0.5, y = cell.y + 0.5},
          units = bin.units, from_surface = src.surface, from = src.from(bin.station), delay = delay, ctx = ctx}
      end
      -- nächste Kapsel startet etwas später (nacheinander, nicht alle im selben Moment)
      delay = delay + math.random(25, 60)
    end
  end
  return n, used
end

-- Kapsel geöffnet: eine Einheit steigt aus (scripts/drop-pods.lua). Kampf vorbei/Ziel weg → zurück in die Kaserne.
local function pod_lost(rec, e)
  local s = state()
  local home = s.barracks[e.barracks]
  if home and home.entity.valid then
    home.sortie_out = math.max(0, (home.sortie_out or 1) - 1)
    home.garrison = home.garrison or {}
    home.garrison[e.key] = (home.garrison[e.key] or 0) + 1
  end
end
droppods.handlers.board = {
  lost = pod_lost,
  spawn = function(rec, e, pos)
    local ctx = rec.ctx
    local force = game.forces[ctx.force]
    local own = force and force.platforms[ctx.own]
    local enemy = ctx.enemy
    local surface = rec.surface
    if not (own and own.valid and enemy.valid and allies.fight_of and allies.fight_of(own, enemy)) then
      return pod_lost(rec, e)
    end
    local at = surface.find_non_colliding_position(e.unit, pos, 6, 0.5)
    local tile = at and surface.get_tile(at.x, at.y)
    if not (tile and tile.valid and tile.name ~= "empty-space" and tile.name ~= "out-of-map") then
      local cells = surface.find_tiles_filtered{position = pos, radius = 10, name = "space-platform-foundation", limit = 200}
      at = deck_cell(surface, cells, e.unit)
    end
    local ent = at and surface.create_entity{name = wade_name(e.unit, force), position = at, force = force,
      quality = e.quality and prototypes.quality[e.quality] and e.quality or nil}
    if not ent then return pod_lost(rec, e) end
    air.track(ent)
    storage.nh_boarders = storage.nh_boarders or {}
    storage.nh_boarders[ent.unit_number] = {entity = ent, barracks = e.barracks, key = e.key, own = own.index, enemy = enemy}
    if ent.commandable then
      -- an der Landestelle anfangen, dann zum Hub weiterkämpfen (boarders_tick)
      ent.commandable.set_command{type = defines.command.attack_area, destination = ctx.focus and rec.at
        or (enemy.hub and enemy.hub.valid and enemy.hub.position) or rec.at,
        radius = ctx.focus and 16 or 30, distraction = defines.distraction.by_anything}
    end
    movers.add(ent)
  end,
}

-- Bodenabwurf: Kapsel bleibt als Entität stehen (nh-ground-pod, storage.nh_ground_pods), Truppen werden Bodentruppen.
droppods.handlers.ground = {
  lost = pod_lost,
  landed = function(rec, at)
    local ok, pod = pcall(rec.surface.create_entity, {name = "nh-ground-pod", position = at, force = rec.ctx.force})
    ok = ok and pod and pod.valid or false
    if ok then
      storage.nh_ground_pods = storage.nh_ground_pods or {}
      storage.nh_ground_pods[pod.unit_number] = {entity = pod, own = rec.ctx.own, force = rec.ctx.force, cc = rec.ctx.cc,
        home = rec.ctx.home, supply = rec.ctx.supply}
      rec.ctx.pod = pod.unit_number
    end
    if rec.ctx.cc and allies.center then allies.center.on_landed(rec, at) end
    return ok
  end,
  -- Ziel weg, bevor die Kapsel gelandet ist (einmal je Kapsel, auch ohne Truppen)
  gone = function(rec)
    if rec.ctx.cc and not rec.open and allies.center then allies.center.on_lost(rec) end
  end,
  spawn = function(rec, e, pos)
    local s = state()
    local home = s.barracks[e.barracks]
    local surface = rec.surface
    local force = game.forces[rec.ctx.force]
    if not (home and home.entity.valid) then home = nil end
    -- Zentrale inzwischen zerstört: ihre Truppen landen trotzdem (ohne Kaserne), ein Schiff nimmt seine mit
    if not (force and (home or rec.ctx.cc)) then return pod_lost(rec, e) end
    local at = surface.find_non_colliding_position(e.unit, pos, 10, 0.5)
    local ent = at and surface.create_entity{name = wade_name(e.unit, force), position = at, force = force,
      quality = e.quality and prototypes.quality[e.quality] and e.quality or nil}
    if not ent then return pod_lost(rec, e) end
    air.track(ent)
    s.units[ent.unit_number] = {entity = ent, home = {rec.at.x, rec.at.y}, barracks = home and e.barracks,
      pod = rec.ctx.pod, cc_home = rec.ctx.cc and (rec.ctx.home or "nauvis") or nil}
    s.fresh = game.tick + 60  -- sofort ein Ziel suchen (field_guard)
    if home then
      home.sortie_out = math.max(0, (home.sortie_out or 1) - 1)
      home.units[ent.unit_number] = true
    end
  end,
}

-- Bodenkapsel für die Rückholung: die eigene (u.pod), sonst die nächste der Force auf dieser Oberfläche
-- `cc_only`: nur Kapseln einer Einsatzzentrale (Truppen ohne Kaserne, deren Zentrale zerstört ist)
function allies.pod_for(u, ent, cc_only)
  local pods = storage.nh_ground_pods
  if not pods then return nil end
  local p = u.pod and pods[u.pod]
  if p and p.entity.valid and p.entity.surface == ent.surface and (p.cc or not cc_only) then return p end
  local best, bd
  for id, q in pairs(pods) do
    local e = q.entity
    if e.valid and e.surface == ent.surface and e.force == ent.force and (q.cc or not cc_only) then
      local d = dist2(e.position, ent.position)
      if not bd or d < bd then best, bd = q, d end
    end
  end
  if best then u.pod = best.entity.unit_number end
  return best
end

-- Jede Sekunde (Bodenabwurf Stufe B, User 2026-12-06: „Zurückholen kostenlos, solange die Kapsel überlebt, sonst keine
-- Aussicht auf Rettung“): Bodenkapseln mit Insassen heben ab, sobald seit RETURN_WAIT niemand mehr eingestiegen ist,
-- kein weiterer Abgeworfener mit „Einsteigen“ auf dem Weg zu ihr ist und ihr Schiff über dem Planeten steht. Sonst
-- warten die Insassen in der Kapsel (Meldung). Zerstörte Kapsel mit Insassen: alle verloren.
local RETURN_WAIT = 120
local CC_HOLD = 1800
local function ground_pods_tick(s)
  local pods = storage.nh_ground_pods
  if not pods then return end
  -- wer ist noch unterwegs zu welcher Kapsel?
  local coming = {}
  for _, u in pairs(s.units) do
    if u.order and u.order.kind == "board" and u.pod and u.entity.valid then coming[u.pod] = true end
  end
  for id, p in pairs(pods) do
    local inside = p.inside or {}
    if not p.entity.valid then
      if #inside > 0 then
        for _, x in pairs(inside) do
          local b = s.barracks[x.barracks]
          if b then b.sortie_out = math.max(0, (b.sortie_out or 1) - 1) end
        end
        local f = game.forces[p.force]
        if f then config.tell(f, {"nomad-hive.gd-pod-lost", #inside}) end
      end
      pods[id] = nil
      if p.cc and allies.center then allies.center.on_pod_destroyed(p) end
    elseif p.cc then
      -- Kapsel einer Einsatzzentrale: fliegt ohne Schiff heim, auch nur mit Mitfliegern. Sie wartet auf Nachzügler,
      -- höchstens CC_HOLD Ticks, nachdem zuletzt jemand eingestiegen oder näher gekommen ist (Festsitzende).
      if #inside > 0 or (p.riders and #p.riders > 0) then
        local since = game.tick - (p.last_in or 0)
        if since >= RETURN_WAIT and (not coming[id] or math.min(since, game.tick - (p.closer or 0)) >= CC_HOLD)
          and allies.center then
          allies.center.return_pod(id, p)
        end
      end
    elseif #inside > 0 and not coming[id] and game.tick - (p.last_in or 0) >= RETURN_WAIT then
      local e = p.entity
      local force = game.forces[p.force]
      local own = force and force.platforms[p.own]
      local over = own and own.valid and own.space_location and own.space_location.name == e.surface.name
      if not over then
        -- eigenes Schiff weg: ein anderes Schiff der Force über dem Planeten mit Kaserne?
        own = nil
        for _, pf in pairs(force and force.platforms or {}) do
          if pf.valid and pf.space_location and pf.space_location.name == e.surface.name then
            for _, b in pairs(s.barracks) do
              if b.entity.valid and b.entity.surface == pf.surface then own = pf break end
            end
          end
          if own then break end
        end
      end
      if own then
        local at = own.hub and own.hub.valid and own.hub.position or {x = 0, y = 0}
        local st = podst.list(own)[1]
        if st then at = st.position end
        droppods.launch{kind = "return", surface = own.surface, at = {x = at.x, y = at.y + 3}, units = inside,
          from_surface = e.surface, from = {x = e.position.x, y = e.position.y},
          ctx = {own = own.index, force = p.force}}
        if force then config.tell(force, {"nomad-hive.gd-pod-return", #inside, own.name}) end
        pods[id] = nil
        e.destroy()
      elseif not p.waiting_told then
        p.waiting_told = true
        if force then
          config.tell(force, {"nomad-hive.gd-pod-waiting", #inside, string.format("[gps=%d,%d,%s]", e.position.x,
            e.position.y, e.surface.name)})
        end
      end
    end
  end
end

-- Rückflug gelandet: Insassen zurück in die Besatzung (eigene Kaserne, sonst eine mit Platz auf diesem Schiff)
droppods.handlers["return"] = {
  spawn = function(rec, x, pos)
    local s = state()
    local home = s.barracks[x.barracks]
    if home then home.sortie_out = math.max(0, (home.sortie_out or 1) - 1) end
    local target = home and home.entity.valid and home.entity.surface == rec.surface and home or nil
    if not target then
      for _, b in pairs(s.barracks) do
        if b.entity.valid and b.entity.surface == rec.surface and fits(b.entity, (gsplit(x.key)))
          and occupied(b) < cap_of(b.entity) then target = b break end
      end
    end
    -- Truppe einer Einsatzzentrale in einer Schiffs-Kapsel, kein Platz an Bord: zurück in ihre Zentrale
    if not target and home and home.entity.valid and home.cc then target = home end
    if target then
      target.garrison = target.garrison or {}
      target.garrison[x.key] = (target.garrison[x.key] or 0) + 1
    end
  end,
  lost = function(rec, x)
    local s = state()
    local home = s.barracks[x.barracks]
    if home then home.sortie_out = math.max(0, (home.sortie_out or 1) - 1) end
  end,
}

-- Rückflug zur Einsatzzentrale gelandet: Insasse `x` zurück in seine Kaserne/Zentrale, sonst in eine Zentrale oder
-- Kaserne der Force hier mit Platz, sonst als Bodentruppe neben die Landestelle (`pos`). `pos` = nil: Landeort weg.
function allies.arrive(rec, x, pos)
  local s = state()
  local home = s.barracks[x.barracks]
  if home then home.sortie_out = math.max(0, (home.sortie_out or 1) - 1) end
  if not (home and home.entity.valid) then home = nil end
  local surface = rec.surface
  local target = home and (not pos or home.entity.surface == surface) and home or nil
  if target and pos and target.cc and occupied(target) >= cap_of(target.entity) then target = nil end
  if not target and pos then
    for _, b in pairs(s.barracks) do
      local e = b.entity
      if e.valid and e.surface == surface and e.force.name == rec.ctx.force and fits(e, (gsplit(x.key)))
        and occupied(b) < cap_of(e) and (b.cc or not target) then target = b end
    end
  end
  -- Zentrale inzwischen mit Nachschub voll: daneben aussteigen
  if not target and home and not (pos and home.cc and home.entity.surface == surface) then target = home end
  if target then
    target.garrison = target.garrison or {}
    target.garrison[x.key] = (target.garrison[x.key] or 0) + 1
    return
  end
  local force = game.forces[rec.ctx.force]
  local _, q = gsplit(x.key)
  local at = pos and force and surface.find_non_colliding_position(x.unit, pos, 20, 0.5)
  local ent = at and surface.create_entity{name = wade_name(x.unit, force), position = at, force = force,
    quality = prototypes.quality[q] and q or nil}
  if ent then
    air.track(ent)
    s.units[ent.unit_number] = {entity = ent, home = {rec.at.x, rec.at.y}}
  end
end

-- Enterer `k` zurück an Bord (eigene Kaserne, sonst eine andere mit Platz auf dem eigenen Schiff; sonst verloren).
local function bring_home(s, k, bo)
  local list = storage.nh_boarders
  local ent = bo.entity
  local home = s.barracks[bo.barracks]
  if home then home.sortie_out = math.max(0, (home.sortie_out or 1) - 1) end
  list[k] = nil
  if not ent.valid then return end
  local own = ent.force.platforms[bo.own]
  local item = gsplit(bo.key)
  local target = home
  if not (target and target.entity.valid and fits(target.entity, item)) then
    target = nil
    for _, b in pairs(s.barracks) do
      if b.entity.valid and own and own.valid and b.entity.surface == own.surface and fits(b.entity, item)
        and occupied(b) < cap_of(b.entity) then target = b break end
    end
  end
  if target then
    target.garrison = target.garrison or {}
    target.garrison[bo.key] = (target.garrison[bo.key] or 0) + 1
  end
  ent.destroy()
end

-- Jede Sekunde: Enterer nach dem Kampf zurück an Bord.
local function boarders_tick(s)
  local list = storage.nh_boarders
  if not list then return end
  for k, bo in pairs(list) do
    local ent = bo.entity
    if not ent.valid then
      bring_home(s, k, bo)
    else
      local own = ent.force.platforms[bo.own]
      local fighting = own and own.valid and bo.enemy.valid and allies.fight_of and allies.fight_of(own, bo.enemy)
      if not fighting then
        bring_home(s, k, bo)
      elseif ent.commandable and not ent.commandable.has_command and bo.enemy.hub and bo.enemy.hub.valid then
        -- Landepunkt der Kapsel geräumt: weiter zum Hub
        ent.commandable.set_command{type = defines.command.attack_area, destination = bo.enemy.hub.position,
          radius = 30, distraction = defines.distraction.by_anything}
      end
    end
  end
end

-- Feindschiff wird gelöscht (ships.remove): Enterer vorher zurückholen.
function allies.recall(enemy)
  local list = storage.nh_boarders
  if not list then return end
  local s = state()
  for k, bo in pairs(list) do
    if bo.enemy == enemy or not bo.enemy.valid then bring_home(s, k, bo) end
  end
end

-- Jede Sekunde: Im All (User: „keine Truppen im All“) wandern fertige Items in die Besatzung der Kaserne
-- (hoechstens `capacity`, voll → Kaserne stockt). Am Boden steigt zuerst die Besatzung aus (nach einer
-- T.H.U.D-Landung), dann werden neue Items zu Einheiten – solange Kaserne und Force Platz haben.
local function release(s, id, b)
  local e = b.entity
  local c = cfg()
  local cap = cap_of(e)
  b.garrison = b.garrison or {}
  if e.name == CC then
    -- Einsatzzentrale: Truppen bleiben drinnen, nur Anzeige. Ort merken (Abriss/Zerstörung: allies.center_lost).
    b.cc = b.cc or {surface = e.surface, position = e.position, force = e.force.name}
    -- selbst Ausgebildete (Rezept wie in der Kaserne) gleich in die Besatzung; voll → die Maschine stockt
    local out = e.get_output_inventory()
    if out and not out.is_empty() then
      for _, it in pairs(out.get_contents()) do
        local n = math.min(it.count, cap - occupied(b))
        if units_of()[it.name] and n > 0 then
          n = out.remove{name = it.name, quality = it.quality, count = n}
          local k = gkey(it.name, it.quality)
          b.garrison[k] = (b.garrison[k] or 0) + n
        end
      end
    end
    e.custom_status = {diode = occupied(b) >= cap and defines.entity_status_diode.yellow
      or defines.entity_status_diode.green, label = {"nomad-hive.cc-status", garrison_count(b), cap}}
    return
  end
  local out = e.get_output_inventory()
  -- Im All oder eingestiegen (Befehl „Einsteigen“): fertige Items in die Besatzung, niemand steigt aus.
  if e.surface.platform or b.boarded then
    if out and not out.is_empty() then
      local units = units_of()
      for _, it in pairs(out.get_contents()) do
        local room = cap - occupied(b)
        local n = math.min(it.count, room)
        if units[it.name] and n > 0 then
          n = out.remove{name = it.name, quality = it.quality, count = n}
          for _ = 1, n do
            local k = gkey(it.name, it.quality)
            b.garrison[k] = (b.garrison[k] or 0) + 1
          end
        end
      end
    end
    if e.surface.platform and config.ALLIES.sortie and garrison_count(b) > 0
      and foe_near(e, config.ALLIES.sortie.range) then
      sortie(id, b)
    end
    local n = occupied(b)
    e.custom_status = {diode = n >= cap and defines.entity_status_diode.yellow or defines.entity_status_diode.green,
      label = {"nomad-hive.ally-garrison", n, cap}}
    return
  end
  -- Gelandetes Schiff: erst klären, ob es einen Weg nach draußen gibt (Rampe oder nicht)
  if not exit_decided(s, id, b) then
    e.custom_status = {diode = defines.entity_status_diode.yellow, label = {"nomad-hive.ally-finding-exit"}}
    return
  end
  local landed = garrison_count(b) > 0
  local units = units_of()
  for k, n in pairs(b.garrison) do
    local item, q = gsplit(k)
    local unit = units[item]
    if unit then
      while n > 0 and count_force(s, e.force) < config.troop_limit() do
        if not spawn(s, id, b, unit, 25, q) then break end
        n = n - 1
      end
    end
    b.garrison[k] = n > 0 and n or nil
  end
  if landed and garrison_count(b) == 0 then
    config.tell(e.force, {"nomad-hive.ally-landed", table_size(b.units),
      string.format("[gps=%d,%d,%s]", e.position.x, e.position.y, e.surface.name)})
  end
  -- Höchstzahl erreicht: Besatzung bleibt an Bord – einmal melden, Status an der Kaserne (statt stumm nichts zu tun)
  local stuck = garrison_count(b)
  if stuck > 0 and count_force(s, e.force) >= config.troop_limit() then
    if not b.limit_warned then
      b.limit_warned = true
      config.tell(e.force, {"nomad-hive.ally-limit", stuck, config.troop_limit(), string.format("[gps=%d,%d,%s]", e.position.x,
        e.position.y, e.surface.name)})
    end
    e.custom_status = {diode = defines.entity_status_diode.red, label = {"nomad-hive.ally-limit-status", stuck, config.troop_limit()}}
    return
  end
  b.limit_warned = nil
  if out and not out.is_empty() then
    for _, it in pairs(out.get_contents()) do
      local unit = units[it.name]
      local have = unit and it.count or 0
      while have > 0 and occupied(b) < cap and count_force(s, e.force) < config.troop_limit() do
        if not spawn(s, id, b, unit, 10, it.quality) then break end
        out.remove{name = it.name, quality = it.quality, count = 1}
        have = have - 1
      end
    end
  end
  local n = table_size(b.units)
  e.custom_status = {diode = n >= cap and defines.entity_status_diode.yellow or defines.entity_status_diode.green,
    label = {"nomad-hive.ally-active", n, cap}}
  -- Flughafen: Flugzeuge warten auf Munition (scripts/air-weapons.lua setzt need_ammo)
  if b.need_ammo and b.need_ammo + 120 >= game.tick then
    e.custom_status = {diode = defines.entity_status_diode.red, label = {"nomad-hive.ally-airport-no-ammo"}}
  end
end

-- T.H.U.D-Landung/-Start kopiert die Kaserne (on_entity_cloned): Besatzung geht mit auf die Kopie.
function allies.on_cloned(event)
  local src, dst = event.source, event.destination
  if not (dst and dst.valid and IS_BARRACKS[dst.name]) then return end
  local s = state()
  local old = src and src.valid and s.barracks[src.unit_number]
  local entry = {entity = dst, units = {}, garrison = {}}
  if old then
    entry.garrison = old.garrison or {}
    entry.no = old.no
    old.garrison = {}
  else
    s.next_no = (s.next_no or 0) + 1
    entry.no = s.next_no
  end
  s.barracks[dst.unit_number] = entry
  if allies.apply_effects then allies.apply_effects(dst) end
  -- Abheben (Boden → Plattform, User 2026-12-04: „Truppen bleiben unten und blockieren die Höchstzahl“): eigene Truppen
  -- im Umkreis `recall` um die alte Kaserne steigen wieder ein, soweit Platz ist – zuerst die dieser Kaserne, dann
  -- zurückgelassene ohne lebende Kaserne, dann alle übrigen.
  if src and src.valid and not src.surface.platform and dst.surface.platform then
    units_of()
    local c = cfg()
    local list = {}
    for id, u in pairs(s.units) do
      local ent = u.entity
      if ent.valid and ent.force == dst.force and ent.surface == src.surface
        and dist2(ent.position, src.position) <= c.recall * c.recall and ITEM_OF[ent.name] then
        local home = s.barracks[u.barracks]
        local rank = (old and old.units[id]) and 0 or ((home and home.entity.valid) and 2 or 1)
        list[#list + 1] = {id = id, u = u, rank = rank}
      end
    end
    table.sort(list, function(a, b) return a.rank < b.rank end)
    local n = 0
    for _, x in ipairs(list) do
      if garrison_count(entry) >= cap_of(dst) then break end
      if (x.rank < 2 or not old) and fits(dst, ITEM_OF[x.u.entity.name]) then
        local ent = x.u.entity
        local k = gkey(ITEM_OF[ent.name], ent.quality and ent.quality.name)
        entry.garrison[k] = (entry.garrison[k] or 0) + 1
        local home = s.barracks[x.u.barracks]
        if home then home.units[x.id] = nil end
        s.units[x.id] = nil
        ent.destroy()
        n = n + 1
      end
    end
    if n > 0 then
      s.reboarded = s.reboarded or {}
      local r = s.reboarded[dst.force.index] or {n = 0, surface = src.surface.name}
      r.n = r.n + n
      s.reboarded[dst.force.index] = r
    end
  end
end

-- Naechste Bedrohung um `pos` (User: „Truppen greifen immer zuerst Truppen an“): erst Einheiten und Fahrzeuge
-- der Hive oder angreifende Beisser, erst wenn keine da sind Hive-Gebaeude (Geschuetze, Kasernen ...).
local TROOP_TYPES = {"unit", "car", "spider-vehicle"}
local function threat_near(surface, force, pos, radius)
  local best, bd
  local function consider(list)
    for _, t in pairs(list) do
      if t.valid and t.force ~= force and not t.force.get_cease_fire(force) then
        local d = dist2(t.position, pos)
        if not bd or d < bd then best, bd = t, d end
      end
    end
  end
  local hive = game.forces[config.FORCE]
  if hive then
    consider(surface.find_entities_filtered{position = pos, radius = radius, force = hive, type = TROOP_TYPES,
      limit = 50})
  end
  local enemy = game.forces["enemy"]
  if enemy and enemy ~= force then
    consider(surface.find_entities_filtered{position = pos, radius = radius, force = enemy, type = BITER_TYPES,
      limit = 50})
  end
  if best or not hive then return best end
  consider(surface.find_entities_filtered{position = pos, radius = radius, force = hive, type = HIVE_TYPES,
    is_military_target = true, limit = 50})
  return best
end

-- Tore (User 2026-12-04: „Truppen sollen nicht durch Mauern glitchen, Pathfinding muss durchs Tor“): Factorio
-- öffnet Tore nur für Spieler, Fahrzeuge mit Fahrer und Züge; für die Wegsuche von Einheiten ist ein geschlossenes
-- Tor eine Mauer. Bekommt eine eigene Truppe einen Laufbefehl, öffnen sich die Tore ihrer Force im Umkreis
-- GATE_RADIUS für GATE_TICKS (scheitert der erste Weg, weil sie noch aufgehen, plant der nächste Versuch mit offenen
-- Toren). Unterwegs halten Truppen Tore in GATE_NEAR offen (allies.tick). Offene Tore lassen auch Feinde durch.
local GATE_RADIUS, GATE_TICKS, GATE_NEAR = 30, 420, 6
local function open_gates(ent, radius, ticks)
  local force = ent.force
  for _, g in pairs(ent.surface.find_entities_filtered{type = "gate", position = ent.position, radius = radius,
    force = force}) do
    g.request_to_open(force, ticks)
  end
end

-- erm_unit_control (kommt mit ERM, steuert jede Einheit; User 2026-12-04: „Nomad-Leiste versteckt, solange ERM
-- installiert ist“). Dann weicht Nomad Hive aus: Hat eine Truppe einen Befehl, den nicht wir gegeben haben, gehört sie
-- dem Spieler (u.uc) – kein Bewachen, kein Heimholen; ein neuer Leisten-Befehl holt sie zurück (allies.order). Neue Truppen bewachen ihre Kaserne,
-- bis der Spieler sie übernimmt. Erkennung über eine Kennung des zuletzt von uns gegebenen Befehls (u.sig).
local function uc_active() return script.active_mods["erm_unit_control"] ~= nil end
allies.uc_active = uc_active

local function pos_sig(p)
  if not p then return "" end
  return string.format("%.1f,%.1f", p.x or p[1] or 0, p.y or p[2] or 0)
end
local function cmd_sig(c)
  if not c then return "" end
  local t = c.target
  local s = tostring(c.type) .. "|" .. pos_sig(c.destination) .. "|" .. tostring(t and t.valid and t.unit_number or "")
  if c.commands and c.commands[1] then s = s .. "[" .. cmd_sig(c.commands[1]) .. "]" end
  return s
end

local function remember(ent, command)
  local u = storage.nh_allies and storage.nh_allies.units and storage.nh_allies.units[ent.unit_number]
  if u then u.sig = cmd_sig(command) end
end
air.remember = remember  -- Nachladeflüge (scripts/air-weapons.lua) sind auch unsere Befehle

-- Hat der Spieler die Truppe mit erm_unit_control übernommen? (merkt es sich in u.uc)
local function taken_over(u, cmd)
  if u.uc then return true end
  if not uc_active() then return false end
  local c = cmd.has_command and cmd.command
  if not c or c.type == defines.command.wander then return false end
  if cmd_sig(c) ~= (u.sig or "") then u.uc = true end
  return u.uc == true
end
allies.taken_over = taken_over
air.taken_over = taken_over  -- Nachladen: vorher prüfen, ob der laufende Befehl von ERM stammt

-- Laufbefehl geben (vorher Tore in der Nähe öffnen).
-- Befehl ohne Tore (Stopp, Ziel in Reichweite angreifen), als eigener gemerkt.
local function order(ent, command)
  ent.commandable.set_command(command)
  remember(ent, command)
end

local function go(ent, command)
  if not ent.surface.platform then open_gates(ent, GATE_RADIUS, GATE_TICKS) end
  order(ent, command)
end

-- Angriff auf einen Punkt: erst hinlaufen (unterwegs kämpfen), dann dort den Bereich angreifen.
local function attack_cmd(ent, p, radius)
  go(ent, {type = defines.command.compound, structure_type = defines.compound_command.return_last,
    distraction = defines.distraction.by_enemy, commands = {
      {type = defines.command.go_to_location, destination = p, radius = 4, distraction = defines.distraction.by_enemy},
      {type = defines.command.attack_area, destination = p, radius = radius or 12, distraction = defines.distraction.by_enemy},
    }})
end

-- Hat die Einheit nur noch „wandern“ (Standard ohne Befehl bzw. nach einem gescheiterten)? Dann gilt sie als ohne
-- Befehl und bekommt ihren Auftrag neu (vorher blieben solche Einheiten für immer untätig).
local function idle(cmd)
  local c = cmd.has_command and cmd.command
  return not c or c.type == defines.command.wander
end

-- Jede Kaserne: Bedrohung suchen, ihre Einheiten hinschicken bzw. heimholen.
-- Von der Einsatzzentrale `b` auf ihrem eigenen Planeten abgesetzt (User 2026-12-17: „Nauvis kann überall auf Nauvis“)?
-- Die Landestelle (u.home) liegt dann weit weg: Sie bewachen diese, nicht die Zentrale, und fliegen per Kapsel heim.
local function dropped(u, ent, b)
  return u.cc_home ~= nil and b ~= nil and b.cc ~= nil and b.entity.valid and ent.surface == b.entity.surface
    and dist2({x = u.home[1], y = u.home[2]}, b.entity.position) > config.COMMAND_CENTER.local_radius ^ 2
end
allies.dropped = dropped

local function guard(s, b)
  local e = b.entity
  local c = cfg()
  local target = threat_near(e.surface, e.force, e.position, c.guard)
  for id in pairs(b.units) do
    local u = s.units[id]
    local ent = u and u.entity
    if ent and ent.valid and not u.order and not u.rearm and ent.surface == e.surface and not dropped(u, ent, b)
      and not taken_over(u, ent.commandable) then
      local cmd = ent.commandable
      if target then
        if u.target ~= target or idle(cmd) then
          u.target = target
          attack_cmd(ent, target.position, 16)
        end
      else
        u.target = nil
        if dist2(ent.position, {x = u.home[1], y = u.home[2]}) > c.home_radius ^ 2 and idle(cmd) then
          go(ent, {type = defines.command.go_to_location, destination = u.home, radius = 4,
            distraction = defines.distraction.by_enemy})
        end
      end
    end
  end
end

-- Gelandete Truppen ohne Befehl (Kapsel der Zentrale oder vom Schiff, auch wenn ihre Zentrale nicht mehr steht): greifen
-- das nächste Feindziel in ihrer Nähe an und arbeiten sich so weiter vor; ist nichts mehr da, zurück zur Landestelle.
-- Wer selbst nichts sieht, schließt zu den Kameraden auf, die noch kämpfen (Verstärkung am Landeplatz).
-- Ein Ziel bleibt, bis es fällt. Gesucht wird je Feld von 16 × 16 nur einmal.
local ROBOTS = {["construction-robot"] = true, ["logistic-robot"] = true}
local function nearest_foe(surface, force, pos, range)
  local t = surface.find_nearest_enemy{position = pos, max_distance = range, force = force}
  if not t then return nil end
  local wild = cfg().strike.biters ^ 2
  local function skip(e)
    return ROBOTS[e.type] or (e.force.name == "enemy" and dist2(e.position, pos) > wild)
  end
  if not skip(t) then return t end
  -- nicht den Baudrohnen oder entfernten Nestern hinterherlaufen: nächstes echtes Ziel dahinter
  local foes, list = {}, {}
  for _, f in pairs(game.forces) do
    if f ~= force and f.name ~= "neutral" and not f.get_cease_fire(force) and not force.get_friend(f) then foes[#foes + 1] = f end
  end
  for _, e in pairs(surface.find_entities_filtered{position = pos, radius = range, force = foes, is_military_target = true}) do
    if not skip(e) then list[#list + 1] = e end
  end
  return #list > 0 and surface.get_closest(pos, list) or nil
end

local function field_guard(s)
  local c = cfg()
  local range, leash = c.strike.range, c.strike.leash ^ 2
  local seen, front = {}, {}
  for _, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and not u.order and u.target and u.target.valid and u.target.surface == ent.surface then
      local k = ent.force.index .. ":" .. ent.surface.index
      front[k] = front[k] or {}
      front[k][u.target.unit_number or 0] = u.target
    end
  end
  for _, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and not u.order and not u.rearm then
      local b = u.barracks and s.barracks[u.barracks]
      local away
      if b and b.entity.valid then away = ent.surface ~= b.entity.surface or dropped(u, ent, b)
      else away = u.cc_home ~= nil or u.joined end
      if away and not ent.surface.platform and not taken_over(u, ent.commandable) then
        local cmd, home = ent.commandable, {x = u.home[1], y = u.home[2]}
        if idle(cmd) or not (u.target and u.target.valid) then
          local p = ent.position
          local k = ent.force.index .. ":" .. ent.surface.index .. ":" .. math.floor(p.x / 16) .. ":" .. math.floor(p.y / 16)
            .. (u.target ~= nil and "+" or "")
          if seen[k] == nil then
            seen[k] = nearest_foe(ent.surface, ent.force, p, u.target ~= nil and c.strike.push or range) or false
          end
          local t = seen[k]
          if not (t and t.valid and dist2(t.position, home) <= leash) then
            local bd
            t = nil
            for _, x in pairs(front[ent.force.index .. ":" .. ent.surface.index] or {}) do
              local d = dist2(x.position, p)
              if dist2(x.position, home) <= leash and (not bd or d < bd) then t, bd = x, d end
            end
          end
          if t then
            u.target = t
            attack_cmd(ent, t.position, 16)
          else
            local was = u.target ~= nil
            u.target = nil
            if dist2(p, home) > c.home_radius ^ 2 and (was or idle(cmd)) then
              go(ent, {type = defines.command.go_to_location, destination = home, radius = 4,
                distraction = defines.distraction.by_enemy})
            end
          end
        end
      end
    end
  end
end

-- ===== Befehle aus der Truppen-Leiste (scripts/ally-bar.lua) =====
-- u.order = {kind = "attack" | "patrol" | "hold" | "stop" | "follow" | "board", points = {...}, idx, pos, player}
-- Angriff: Wegpunkte nacheinander (Gebiet angreifen), danach Halten am letzten Punkt. Patrouille: Start + Punkte im
-- Kreis. Halten: bleibt am Ort (schiesst, kehrt nach Verfolgung zurueck). Folgen: hinter der Spielfigur her.
-- Einsteigen: zur Kaserne laufen und in die Besatzung. Ohne order bewachen die Einheiten ihre Kaserne.

-- Schluessel einer Einheit fuer die Auswahl: ihre Truppenart (User: „unten die Truppenarten statt der Kasernen“).
-- Truppenart einer Einheit für die Leiste (User 2026-12-04: „Knopf je einzelner Truppenart“): das Ausbildungs-Item
-- (nh-ally-soldier, nh-av-tank, nh-ad-droid-rifle …) – dasselbe wie in der Besatzung, so passen Draußen und An Bord
-- zusammen. Einheiten ohne Item (sollte es nicht geben) unter ihrem eigenen Namen.
local function type_key(name)
  units_of()
  return ITEM_OF[name] or name
end
allies.type_key = type_key

-- Einheiten der Auswahl `sel` ({[item] = true, …} oder {all = true}) auf `surface`.
function allies.selected_units(force, surface, sel)
  local s = state()
  local out = {}
  for _, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and ent.force == force and ent.surface == surface and (sel.all or sel[type_key(ent.name)]) then
      out[#out + 1] = u
    end
  end
  return out
end

-- Arten für die Leiste auf `surface`: {type, kind, units (draußen), garrison (an Bord)}, sortiert nach Gruppe
-- (allies.KINDS) und Name; dazu die Zahl der Kasernen dort und ob eine davon „eingestiegen“ ist.
function allies.groups(force, surface)
  local s = state()
  local by = {}
  local function entry(t)
    local g = by[t]
    if not g then
      g = {type = t, kind = allies.kind_of(t) or "soldier", units = 0, garrison = 0}
      by[t] = g
    end
    return g
  end
  local barracks, boarded = 0, false
  for _, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.force == force and e.surface == surface then
      barracks = barracks + 1
      if b.boarded then boarded = true end
      for gk, n in pairs(b.garrison or {}) do
        if n > 0 then
          local g = entry((gsplit(gk)))
          g.garrison = g.garrison + n
        end
      end
    end
  end
  for _, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and ent.force == force and ent.surface == surface then
      local g = entry(type_key(ent.name))
      g.units = g.units + 1
    end
  end
  local order = {}
  for i, k in ipairs(allies.KINDS) do order[k] = i end
  local groups = {}
  for _, g in pairs(by) do groups[#groups + 1] = g end
  table.sort(groups, function(a, b)
    local oa, ob = order[a.kind] or 9, order[b.kind] or 9
    if oa ~= ob then return oa < ob end
    return a.type < b.type
  end)
  return groups, barracks, boarded
end

-- Ziel je Einheit leicht verteilt, damit nicht alle auf denselben Punkt drängen.
local function spread(pos, i, n)
  if n <= 1 then return {x = pos.x, y = pos.y} end
  local a = i * 2.4
  local r = 1 + math.sqrt(i) * 1.2
  return {x = pos.x + math.cos(a) * r, y = pos.y + math.sin(a) * r}
end

-- Höchstens alle RETRY Ticks einen Befehl neu geben, wenn der alte weg ist (gescheiterte Wegsuche hätte sonst
-- jede Sekunde eine neue ausgelöst – Leistung, User 2026-12-02).
local RETRY = 300
local RUSH = 900
local function may_retry(u)
  if (u.retry_at or 0) > game.tick then return false end
  u.retry_at = game.tick + RETRY
  return true
end


-- Angriffsziel genau ein Gebäude/eine Einheit (Wegpunkt mit target): nicht ablenken lassen, nur zurückschießen.
local function strike_cmd(ent, target)
  go(ent, {type = defines.command.attack, target = target, distraction = defines.distraction.by_damage})
end

-- Markierte Ziele (Angriffs-Werkzeug, User 2026-12-04: „wie im Weltraum Gebäude markieren“) als Wegpunkte für die
-- i-te Einheit: jede beginnt bei einem anderen Ziel (Truppen verteilen sich) und nimmt danach die übrigen der Reihe nach.
local function target_points(targets, i)
  local pts, m = {}, #targets
  for k = 0, m - 1 do
    local e = targets[(i - 1 + k) % m + 1]
    if e.valid then pts[#pts + 1] = {x = e.position.x, y = e.position.y, target = e} end
  end
  return pts
end

-- Befehl an die Auswahl. `queue` (Umschalt) haengt Wegpunkte an statt zu ersetzen. `targets` (nur Angriff): markierte
-- Ziele statt eines Punkts. Gibt die Anzahl Einheiten.
function allies.order(player, sel, kind, pos, queue, targets)
  local s = state()
  local list = allies.selected_units(player.force, player.surface, sel)
  local n = #list
  if targets and #targets == 0 then targets = nil end
  for i, u in ipairs(list) do
    local ent = u.entity
    -- Nomad-Befehl hat Vorrang vor erm_unit_control (User, 2026-12-04: „Nomad-Steuerung soll ERM überschreiben“):
    -- Übernahme aufheben und den laufenden Befehl als eigenen merken, sonst hielte run_orders ihn für fremd.
    u.uc = nil
    u.sig = cmd_sig(ent.commandable.has_command and ent.commandable.command or nil)
    local o = u.order
    if kind == "attack" and targets then
      local pts = target_points(targets, i)
      if queue and o and o.kind == "attack" then
        for _, p in ipairs(pts) do o.points[#o.points + 1] = p end
      elseif queue and o and o.kind == "patrol" then
        for _, p in ipairs(pts) do o.points[#o.points + 1] = {x = p.x, y = p.y} end
      else
        u.order = {kind = "attack", points = pts, idx = 1}
        u.issued = 1
        strike_cmd(ent, pts[1].target)
      end
    elseif kind == "attack" or kind == "patrol" then
      local p = spread(pos, i, n)
      if queue and o and (o.kind == "attack" or o.kind == "patrol") then
        o.points[#o.points + 1] = p
      else
        local pts = kind == "patrol" and {{x = ent.position.x, y = ent.position.y}, p} or {p}
        u.order = {kind = kind, points = pts, idx = kind == "patrol" and 2 or 1}
        u.issued = u.order.idx
        attack_cmd(ent, p)
      end
    elseif kind == "hold" then
      -- Stellung halten: mit Zielpunkt (Klick, User 2026-12-04: „diese Stellung halten“) dorthin, verteilt; ohne Punkt
      -- genau hier. Nicht verfolgen, nur in Reichweite schießen (run_orders/hold_tick); unterwegs nur schießen, was in
      -- Reichweite kommt.
      u.hold_target = nil
      if pos then
        local p = spread(pos, i, n)
        u.order = {kind = "hold", pos = p}
        go(ent, {type = defines.command.go_to_location, destination = p, radius = 0.5,
          distraction = defines.distraction.none})
      else
        u.order = {kind = "hold", pos = {x = ent.position.x, y = ent.position.y}}
        order(ent, {type = defines.command.stop, distraction = defines.distraction.none})
      end
    elseif kind == "stop" then
      -- Stopp: alles abbrechen, hier stehen bleiben; wehrt sich (verfolgt kurz) und kommt dann hierher zurück
      u.order = {kind = "stop", pos = {x = ent.position.x, y = ent.position.y}}
      order(ent, {type = defines.command.stop, distraction = defines.distraction.by_enemy})
    elseif kind == "follow" then
      u.order = {kind = "follow", player = player.index, slot = i, n = n}
      u.issued = nil
    elseif kind == "guard" then
      u.order = nil
      u.target = nil
      go(ent, {type = defines.command.go_to_location, destination = u.home, radius = 4,
        distraction = defines.distraction.by_enemy})
    elseif kind == "board" then
      local b = u.barracks and s.barracks[u.barracks]
      if (b and b.entity.valid) or allies.pod_for(u, ent, true) then
        u.order = {kind = "board"}
        u.issued = nil
        if b and b.cc then u.no_pod_told = nil end
      elseif allies.center then
        allies.center.rescue(u, ent)
      end
    end
  end
  if kind == "board" and n > 0 and allies.center then allies.center.on_recall(player.force, player.surface, list) end
  if kind == "board" or kind == "unboard" then
    for _, b in pairs(s.barracks) do
      local e = b.entity
      if e.valid and e.force == player.force and e.surface == player.surface and not e.surface.platform then
        b.boarded = (kind == "board") or nil
      end
    end
  end
  return n
end

local function near(a, b, r) return dist2(a, b) <= r * r end

-- Halbe Größe einer Einheit (Fahrzeuge sind deutlich größer als Soldaten).
local function unit_reach(ent)
  local box = ent.prototype.collision_box
  return math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y) / 2
end

-- Jede Sekunde: laufende Befehle weiterfuehren.
-- Reichweite einer Einheit (Angriff), gemerkt je Name.
local RANGE = {}
local function unit_range(ent)
  local r = RANGE[ent.name]
  if not r then
    local ap = ent.prototype.attack_parameters
    r = ap and ap.range or 15
    RANGE[ent.name] = r
  end
  return r
end

-- Position halten (User 2026-12-04): Feind in Reichweite → genau diesen angreifen ohne Ablenkung (steht schon in
-- Reichweite, läuft also nicht los); sonst zurück auf den Punkt (abgedrängt) bzw. stehen bleiben.
local function hold_tick(u, ent, cmd, o)
  local enemy = ent.surface.find_nearest_enemy{position = ent.position, max_distance = unit_range(ent), force = ent.force}
  if enemy then
    if u.hold_target ~= enemy or idle(cmd) then
      u.hold_target = enemy
      order(ent, {type = defines.command.attack, target = enemy, distraction = defines.distraction.none})
    end
    return
  end
  if u.hold_target then
    u.hold_target = nil
    order(ent, {type = defines.command.stop, distraction = defines.distraction.none})
  end
  if not near(ent.position, o.pos, 1.5) and (idle(cmd) or (cmd.command and cmd.command.type == defines.command.stop))
    and may_retry(u) then
    go(ent, {type = defines.command.go_to_location, destination = o.pos, radius = 0.5,
      distraction = defines.distraction.none})
  end
end

-- „Einsteigen“ über eine Bodenkapsel: Kaserne auf einer anderen Oberfläche, oder keine Kaserne mehr (Zentrale
-- zerstört) und eine Kapsel der Einsatzzentrale in der Nähe.
local function away_from_home(s, u, ent)
  local b = u.barracks and s.barracks[u.barracks]
  if b and b.entity.valid then
    if b.entity.surface ~= ent.surface then return true end
    if not dropped(u, ent, b) then return false end
    -- gleicher Planet: zur Kapsel, wenn sie näher ist als die Zentrale, sonst zu Fuß
    local pod = allies.pod_for(u, ent)
    return pod ~= nil and dist2(pod.entity.position, ent.position) < dist2(b.entity.position, ent.position)
  end
  if u.joined then return allies.pod_for(u, ent) ~= nil end  -- übergelaufene Terraner: jede Kapsel
  local pod = allies.pod_for(u, ent, true)
  if not pod then return false end
  -- Kapsel am eigenen Planeten: nur für die, die damit kamen (nicht die aus der zerstörten Zentrale Ausgestiegenen)
  return u.cc_home ~= nil or pod.home ~= ent.surface.name
end

local function run_orders(s)
  for id, u in pairs(s.units) do
    local ent = u.entity
    local o = u.order
    -- Mit erm_unit_control umbefohlen: unser Befehl (auch das Halten am Ende eines Angriffs) endet, bis die Leiste
    -- wieder befiehlt (allies.order)
    if o and ent.valid and not u.rearm and taken_over(u, ent.commandable) then
      u.order, o = nil, nil
    end
    -- u.rearm: Flugzeug ohne Munition fliegt zum Nachladen (scripts/air-weapons.lua), Befehl ruht so lange
    if o and ent.valid and not u.rearm then
      local cmd = ent.commandable
      if o.kind == "attack" or o.kind == "patrol" then
        local p = o.points[o.idx]
        if not p then
          u.order = {kind = "stop", pos = {x = ent.position.x, y = ent.position.y}}
        elseif p.target ~= nil then
          -- markiertes Ziel: bis es fällt, dann das nächste (nach dem letzten stehen bleiben und sich wehren)
          if not p.target.valid then
            o.idx = o.idx + 1
            u.issued = nil
            if o.idx > #o.points then u.order = {kind = "stop", pos = {x = ent.position.x, y = ent.position.y}} end
          elseif u.issued ~= o.idx or (idle(cmd) and may_retry(u)) then
            u.issued = o.idx
            strike_cmd(ent, p.target)
          end
        elseif near(ent.position, p, 6)
          and not ent.surface.find_nearest_enemy{position = ent.position, max_distance = 18, force = ent.force} then
          -- Am Punkt und kein Feind mehr in der Nähe: weiter (Gebiet angreifen endet nicht von selbst).
          o.idx = o.idx + 1
          if o.idx > #o.points then
            if o.kind == "patrol" then o.idx = 1 else u.order = {kind = "stop", pos = p} end
          end
          u.issued = nil
        elseif u.issued ~= o.idx or (idle(cmd) and may_retry(u)) then
          u.issued = o.idx
          attack_cmd(ent, p)
        end
      elseif o.kind == "hold" then
        hold_tick(u, ent, cmd, o)
      elseif o.kind == "stop" then
        if idle(cmd) and not near(ent.position, o.pos, 6) and may_retry(u) then
          go(ent, {type = defines.command.go_to_location, destination = o.pos, radius = 2,
            distraction = defines.distraction.by_enemy})
        end
      elseif o.kind == "follow" then
        local pl = game.get_player(o.player)
        local ch = pl and pl.character
        if not (ch and ch.valid and ch.surface == ent.surface) then
          u.order = {kind = "stop", pos = {x = ent.position.x, y = ent.position.y}}
        elseif not near(ent.position, ch.position, 8) and (idle(cmd) or (u.issued or 0) + 180 < game.tick) then
          u.issued = game.tick
          go(ent, {type = defines.command.go_to_location, destination = spread(ch.position, o.slot, o.n),
            radius = 2, distraction = defines.distraction.by_enemy})
        end
      elseif o.kind == "board" and away_from_home(s, u, ent) then
        -- Abgeworfene (Kaserne im Orbit, Bodenabwurf Stufe B): zur eigenen Bodenkapsel, sonst zur nächsten der Force
        local pod = allies.pod_for(u, ent)
        if not pod then
          u.order = nil
          if not u.no_pod_told then
            u.no_pod_told = true
            local hb = s.barracks[u.barracks]
            -- Truppen einer Zentrale: eine Meldung je Ort, nicht je Soldat
            if hb and hb.cc then
              for _, v in pairs(s.units) do
                if v.barracks == u.barracks and v.entity.valid and v.entity.surface == ent.surface then
                  v.no_pod_told = true
                end
              end
            end
            config.tell(ent.force, {hb and hb.cc and "nomad-hive.cc-no-pod" or "nomad-hive.gd-no-pod",
              string.format("[gps=%d,%d,%s]", ent.position.x, ent.position.y, ent.surface.name)})
          end
        elseif near(ent.position, pod.entity.position, 4 + unit_reach(ent)) then
          local b = u.barracks and s.barracks[u.barracks]
          units_of()
          local item = ITEM_OF[ent.name]
          if item then
            pod.inside = pod.inside or {}
            pod.inside[#pod.inside + 1] = {key = gkey(item, ent.quality and ent.quality.name), barracks = u.barracks,
              unit = ent.name}
            pod.last_in = game.tick
            -- Platz in der Kaserne bleibt reserviert (wie beim Flug)
            if b then b.sortie_out = (b.sortie_out or 0) + 1 end
          end
          if b then b.units[id] = nil end
          s.units[id] = nil
          ent.destroy()
        else
          -- Unterwegs nur zurückschießen: mit by_enemy blieben sie stehen und schossen endlos auf übrige Hive-Mauern.
          -- Kommt einer RUSH Ticks lang nicht näher, läuft er ohne jede Ablenkung weiter.
          local d = math.sqrt(dist2(ent.position, pod.entity.position))
          if not o.near or d < o.near - 3 then o.near, o.closer, pod.closer = d, game.tick, game.tick end
          local rush = not o.rush and game.tick - o.closer >= RUSH
          if rush then o.rush = true end
          if not u.issued or rush or (idle(cmd) and may_retry(u)) then
            u.issued = game.tick
            go(ent, {type = defines.command.go_to_location, destination = pod.entity.position, radius = 2 + unit_reach(ent),
              distraction = o.rush and defines.distraction.none or defines.distraction.by_damage})
          end
        end
      elseif o.kind == "board" then
        local b = u.barracks and s.barracks[u.barracks]
        if not (b and b.entity.valid) then
          u.order = nil
        elseif near(ent.position, b.entity.position, front(b.entity) + 3 + unit_reach(ent))
          or (barracks_exit(b) and near(ent.position, barracks_exit(b), 6 + unit_reach(ent))) then
          if b.cc and garrison_count(b) >= cap_of(b.entity) then
            -- Zentrale mit Nachschub voll: davor warten
            u.order, u.home = nil, {ent.position.x, ent.position.y}
            goto continue
          end
          units_of()
          local item = ITEM_OF[ent.name]
          if item then
            local k = gkey(item, ent.quality and ent.quality.name)
            b.garrison[k] = (b.garrison[k] or 0) + 1
          end
          b.units[id] = nil
          s.units[id] = nil
          ent.destroy()
        elseif not u.issued or (idle(cmd) and may_retry(u)) then
          u.issued = game.tick
          -- Vor die Kaserne (südlich), nicht in ihre Mitte: große Fahrzeuge kämen dort nie hin (Weg schlägt fehl).
          -- Auf einem gelandeten Schiff zum Ausgang (Rampe).
          local bp = b.entity.position
          local exit = barracks_exit(b)
          go(ent, {type = defines.command.go_to_location,
            destination = exit or {x = bp.x, y = bp.y + front(b.entity) + 1 + unit_reach(ent)},
            radius = 3 + unit_reach(ent), distraction = defines.distraction.none})
        end
      end
    end
    ::continue::
  end
end



-- Nach der Forschung: draußen stehende Fahrzeug-Truppen der Force gegen die passende Kopie tauschen (Leben,
-- Qualität, Kaserne und Befehle bleiben; die neue Einheit bekommt den Eintrag der alten).
function allies.sync_wade(force)
  local s = state()
  for uid, u in pairs(s.units) do
    local e = u.entity
    if e and e.valid and e.force == force and e.name:sub(1, 6) == "nh-av-" then
      local want = wade_name(e.name, force)
      if want ~= e.name then
        local new = e.surface.create_entity{name = want, position = e.position, force = force, quality = e.quality}
        if new and new.valid then
          new.health = e.health
          air.track(new)
          s.units[uid] = nil
          u.entity = new
          s.units[new.unit_number] = u
          local b = u.barracks and s.barracks[u.barracks]
          if b and b.units then b.units[uid], b.units[new.unit_number] = nil, true end
          e.destroy()
        end
      end
    end
  end
end

-- Modulplätze (Forschung nh-ally-modules-n): Kasernen der Force gegen die passende Stufe tauschen (fast_replace
-- behält Rezept, Module, Ein- und Ausgang; Besatzung, Nummer und Truppen ziehen im Skript mit). `only` = nur diese.
local function variant_for(force)
  local n = level(force, "modules", 4)
  return n == 0 and "nh-ally-barracks" or ("nh-ally-barracks-m" .. n)
end

function allies.sync_barracks(force, only)
  if not (force and force.valid) then return end
  if not only then allies.sync_wade(force) end
  local s = state()
  local want = variant_for(force)
  local list = {}
  if only then list[1] = only else
    for _, b in pairs(s.barracks) do if b.entity.valid and b.entity.force == force then list[#list + 1] = b end end
  end
  for _, b in pairs(list) do
    local e = b.entity
    if e.valid and e.name ~= want and e.name ~= AIRPORT and e.name ~= CC then
      local old_id = e.unit_number
      local ok, new = pcall(e.surface.create_entity, {name = want, position = e.position, direction = e.direction,
        force = e.force, quality = e.quality, fast_replace = true, spill = true, create_build_effect_smoke = false})
      if ok and new and new.valid and new ~= e then
        s.barracks[old_id] = nil
        b.entity = new
        s.barracks[new.unit_number] = b
        for uid in pairs(b.units) do
          local u = s.units[uid]
          if u then u.barracks = new.unit_number end
        end
      end
    end
    if b.entity.valid then allies.apply_effects(b.entity) end
  end
end

-- Tempo und Qualität (Forschung nh-ally-speed-n / nh-ally-quality-n, User 2026-12-04: „echter Effekt, der unten im
-- Gebäude-Info steht“): LuaEntity.local_effect der Kaserne (Prototyp uses_local_effects), je Stufe +25 % Tempo bzw.
-- +5 % Qualität (Qualitätsmodul 1 = 0,01). Das Spiel rechnet Bonusproduktion, Qualität und Anzeige selbst.
local SPEED_PER_LEVEL, QUALITY_PER_LEVEL = 0.25, 0.05
function allies.apply_effects(e)
  if not (e and e.valid) then return end
  local sp, ql = level(e.force, "speed", 4), level(e.force, "quality", 5)
  local want = {}
  if sp > 0 then want.speed = sp * SPEED_PER_LEVEL end
  if ql > 0 then want.quality = ql * QUALITY_PER_LEVEL end
  pcall(function() e.local_effect = want end)
end

-- Oberfläche wird gleich gelöscht (Platz zurückgesetzt, User 2026-12-04): eigene Truppen dort – Einheiten und die
-- Besatzung von Kasernen am Boden – steigen in Kasernen eigener Schiffe im Orbit dieses Ortes, soweit Platz ist.
-- Der Rest geht verloren. Je Force eine Meldung. Gibt {[force_index] = {saved, lost}} zurück.
local function ship_force_ok(force)
  return force.valid and force.name ~= config.FORCE and force.name ~= "neutral" and not force.name:find("^enemy")
end

function allies.evacuate(surface)
  if not (surface and surface.valid) or surface.platform then return {} end
  local s = state()
  units_of()
  local c = cfg()
  local res = {}
  local function bucket(force)
    local r = res[force.index]
    if not r then
      r = {saved = 0, lost = 0, force = force, orbit = {}}
      for _, b in pairs(s.barracks) do
        local e = b.entity
        local p = e.valid and e.force == force and e.surface.platform
        if p and p.valid and p.space_location and p.space_location.name == surface.name then
          b.garrison = b.garrison or {}
          r.orbit[#r.orbit + 1] = b
        end
      end
      res[force.index] = r
    end
    return r
  end
  local function board(r, k)
    for _, b in ipairs(r.orbit) do
      if occupied(b) < cap_of(b.entity) and fits(b.entity, (gsplit(k))) then
        b.garrison[k] = (b.garrison[k] or 0) + 1
        r.saved = r.saved + 1
        return
      end
    end
    -- kein Schiff im Orbit: zurück in eine Einsatzzentrale mit Platz (User 2026-12-14)
    for _, b in pairs(s.barracks) do
      local e = b.entity
      if b.cc and e.valid and e.force == r.force and e.surface ~= surface and not e.surface.platform
        and occupied(b) < cap_of(e) and fits(e, (gsplit(k))) then
        b.garrison[k] = (b.garrison[k] or 0) + 1
        r.center = (r.center or 0) + 1
        return
      end
    end
    r.lost = r.lost + 1
  end
  -- Besetzte Kapseln der Einsatzzentrale heben sofort ab
  for id, p in pairs(storage.nh_ground_pods or {}) do
    if p.cc and p.entity.valid and p.entity.surface == surface and allies.center
      and (#(p.inside or {}) > 0 or #(p.riders or {}) > 0) then allies.center.return_pod(id, p) end
  end
  -- Einheiten am Boden
  for id, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and ent.surface == surface then
      local item = ITEM_OF[ent.name]
      -- erst austragen: die Einheit belegt sonst selbst noch einen Platz ihrer Kaserne (occupied)
      local home = u.barracks and s.barracks[u.barracks]
      if home then home.units[id] = nil end
      if item and ship_force_ok(ent.force) then
        board(bucket(ent.force), gkey(item, ent.quality and ent.quality.name))
      end
      s.units[id] = nil
      ent.destroy()
    end
  end
  -- Besatzung von Kasernen, die selbst auf der Oberfläche stehen
  for id, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.surface == surface then
      if ship_force_ok(e.force) then
        for k, n in pairs(b.garrison or {}) do
          for _ = 1, n do board(bucket(e.force), k) end
        end
      end
      b.garrison = {}
      s.barracks[id] = nil
    end
  end
  local name = config.loc_name(surface.name)
  for _, r in pairs(res) do
    if r.force.valid then
      if r.saved > 0 then config.tell(r.force, {"nomad-hive.ally-evacuated", r.saved, name}) end
      if r.center then config.tell(r.force, {"nomad-hive.cc-evacuated", r.center, name}) end
      if r.lost > 0 then config.tell(r.force, {"nomad-hive.ally-lost", r.lost, name}) end
    end
  end
  return res
end

-- ===== Einsatzzentrale (scripts/command-center.lua) =====

local function center_of(e)
  if not (e and e.valid and e.name == CC) then return nil end
  local s = state()
  register(s, e)
  local b = s.barracks[e.unit_number]
  b.garrison = b.garrison or {}
  b.cc = b.cc or {surface = e.surface, position = e.position, force = e.force.name}
  return b, s
end

-- Zentrale zerstört oder abgerissen: Wer drinnen war, steht danach draußen (Kasernen verlieren ihre Besatzung, hier
-- säße der ganze Trupp drin). Über der Truppen-Höchstzahl gehen sie verloren. Truppen auf Einsätzen bleiben, ohne Kaserne.
function allies.center_lost(id, b)
  local s = state()
  s.barracks[id] = nil
  local units = units_of()
  local c = b.cc
  local force = game.forces[c.force]
  local garrison = b.garrison or {}
  b.garrison = {}
  if not (force and c.surface.valid) or c.surface.platform then return end
  local n, lost = 0, 0
  local free = config.troop_limit() - count_force(s, force)
  for k, cnt in pairs(garrison) do
    local item, q = gsplit(k)
    local unit = units[item]
    for _ = 1, unit and cnt or 0 do
      local pos = free > 0 and c.surface.find_non_colliding_position(unit, c.position, 30, 0.5)
      local ent = pos and c.surface.create_entity{name = wade_name(unit, force), position = pos, force = force,
        quality = prototypes.quality[q] and q or nil}
      if ent then
        air.track(ent)
        s.units[ent.unit_number] = {entity = ent, home = {c.position.x, c.position.y}}
        n, free = n + 1, free - 1
      else
        lost = lost + 1
      end
    end
  end
  if n + lost > 0 then
    config.tell(force, {"nomad-hive.cc-lost", n, lost, string.format("[gps=%d,%d,%s]", c.position.x, c.position.y,
      c.surface.name)})
  end
end

-- Alle gültigen Zentralen auf Planeten (`force`, `surface` optional), nach Nummer sortiert
function allies.centers(force, surface)
  local out = {}
  for _, b in pairs(state().barracks) do
    local e = b.entity
    if e.valid and e.name == CC and (not force or e.force == force) and not e.surface.platform
      and (not surface or e.surface == surface) then out[#out + 1] = e end
  end
  table.sort(out, function(x, y) return x.unit_number < y.unit_number end)
  return out
end

-- Belegung: drinnen, belegte Plätze (dazu Truppen an der Zentrale), Plätze insgesamt, {{name, count}} je Einheit, draußen/unterwegs
function allies.center_info(e)
  local b = center_of(e)
  if not b then return 0, 0, 0, {} end
  local units = units_of()
  local by, list = {}, {}
  for k, n in pairs(b.garrison) do
    local unit = units[gsplit(k)]
    if unit then by[unit] = (by[unit] or 0) + n end
  end
  for name, n in pairs(by) do list[#list + 1] = {name = name, count = n} end
  table.sort(list, function(x, y) return x.name < y.name end)
  return garrison_count(b), occupied(b), cap_of(e), list, table_size(b.units or {}) + (b.sortie_out or 0)
end

-- Truppen in der Nähe, die sich holen lassen: eigene der Zentrale draußen, Truppen von Kasernen und ohne Kaserne,
-- keine Flugzeuge, keine anderer Zentralen. Nächste zuerst: {{id, u, own}}
local function nearby(s, e, unit)
  local out = {}
  units_of()
  local r2 = config.COMMAND_CENTER.fetch_radius ^ 2
  for id, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and ent.surface == e.surface and ent.force == e.force then
      local item = ITEM_OF[ent.name]
      local own = u.barracks == e.unit_number
      local hb = u.barracks and s.barracks[u.barracks]
      local d = dist2(ent.position, e.position)
      local may
      if own then may = d <= r2 or not dropped(u, ent, hb) else may = d <= r2 and not (hb and hb.cc) end
      if item and may and fits(e, item) and not (u.order and u.order.kind == "board")
        and (not unit or UNIT_OF[item] == unit) then
        out[#out + 1] = {id = id, u = u, own = own, d = d, unit = UNIT_OF[item]}
      end
    end
  end
  table.sort(out, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
  return out
end

-- Holbare Truppen je Art (draußen in der Nähe): {{name, count}}
function allies.center_nearby(e)
  local b, s = center_of(e)
  local by, list = {}, {}
  for _, x in pairs(b and nearby(s, e) or {}) do by[x.unit] = (by[x.unit] or 0) + 1 end
  for name, n in pairs(by) do list[#list + 1] = {name = name, count = n} end
  table.sort(list, function(x, y) return x.name < y.name end)
  return list
end

-- Bis zu `max` Truppen (Art `unit`, nil = alle) zur Zentrale schicken; sie laufen hin und steigen ein. Dazu die
-- Besatzung eingestiegener Kasernen in der Nähe (wechselt direkt). Gibt die Zahl zurück.
function allies.center_fetch(e, unit, max)
  local b, s = center_of(e)
  if not b then return 0 end
  local n = 0
  max = max or math.huge
  for _, x in ipairs(nearby(s, e, unit)) do
    if n >= max then break end
    if x.own or occupied(b) < cap_of(e) then
      if not x.own then
        local old = x.u.barracks and s.barracks[x.u.barracks]
        if old then old.units[x.id] = nil end
        x.u.barracks = e.unit_number
        x.u.home = {e.position.x, e.position.y + front(e)}
        b.units[x.id] = true
      end
      x.u.order, x.u.issued, x.u.uc = {kind = "board"}, nil, nil
      n = n + 1
    end
  end
  local r2 = config.COMMAND_CENTER.fetch_radius ^ 2
  for _, o in pairs(s.barracks) do
    local oe = o.entity
    if o.boarded and not o.cc and oe.valid and oe.surface == e.surface and oe.force == e.force
      and dist2(oe.position, e.position) <= r2 then
      for k, cnt in pairs(o.garrison or {}) do
        local item = gsplit(k)
        while cnt > 0 and n < max and fits(e, item) and (not unit or units_of()[item] == unit)
          and occupied(b) < cap_of(e) do
          cnt, n = cnt - 1, n + 1
          o.garrison[k] = cnt > 0 and cnt or nil
          b.garrison[k] = (b.garrison[k] or 0) + 1
        end
      end
    end
  end
  return n
end

-- Bis zu `max` Truppen (Art `unit`, nil = alle) steigen aus und bewachen die Zentrale. Gibt Zahl und Grund zurück.
function allies.center_unload(e, unit, max)
  local b, s = center_of(e)
  if not b or e.surface.platform then return 0 end
  exit_decided(s, e.unit_number, b)
  local units = units_of()
  local n, why = 0, nil
  max = max or math.huge
  for k, cnt in pairs(b.garrison) do
    local item, q = gsplit(k)
    local name = units[item]
    if name and (not unit or name == unit) then
      while cnt > 0 and n < max do
        if count_force(s, e.force) >= config.troop_limit() then why = "limit" break end
        if not spawn(s, e.unit_number, b, name, 25, q) then why = "space" break end
        cnt, n = cnt - 1, n + 1
      end
      b.garrison[k] = cnt > 0 and cnt or nil
    end
  end
  return n, why
end

-- Besatzung auffüllen (Tests, Remote cc_fill): `n` Truppen `item` (Standard Soldat, so viele wie Platz ist)
function allies.center_fill(e, item, n)
  local b = center_of(e)
  item = item or "nh-ally-soldier"
  if not (b and units_of()[item] and fits(e, item)) then return 0 end
  n = math.max(0, math.min(n or math.huge, cap_of(e) - occupied(b)))
  if n > 0 then b.garrison[item] = (b.garrison[item] or 0) + n end
  return n
end

-- Diagnose (remote ally_debug): Zustand aller Kasernen einer Force.
function allies.debug(force)
  local s = state()
  local out = {per_force = config.troop_limit(), capacity = cfg().capacity, units_total = count_force(s, force), barracks = {}}
  for id, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.force == force then
      local out_inv = e.get_output_inventory()
      out.barracks[#out.barracks + 1] = {id = id, unit_number = e.unit_number, name = e.name, surface = e.surface.name,
        platform = e.surface.platform ~= nil, boarded = b.boarded, name = e.name, cap = cap_of(e), garrison = b.garrison, units = table_size(b.units),
        output = out_inv and out_inv.get_contents(), status = e.status, pos = e.position}
    end
  end
  return out
end

function allies.tick(tick)
  local s = state()
  air.tick(tick, s)
  if s.reboarded then
    for index, r in pairs(s.reboarded) do
      local f = game.forces[index]
      if f then config.tell(f, {"nomad-hive.ally-reboarded", r.n, config.loc_name(r.surface)}) end
    end
    s.reboarded = nil
  end
  run_orders(s)
  ground_pods_tick(s)
  sortie_tick(s)
  boarders_tick(s)
  -- Unterwegs: Tore in der Nähe laufender Truppen offen halten (Truppen ohne Befehl lassen sie zugehen).
  for _, u in pairs(s.units) do
    local ent = u.entity
    if ent.valid and not ent.surface.platform and not idle(ent.commandable) then open_gates(ent, GATE_NEAR, 150) end
  end
  if tick % 300 == 240 or (s.fresh and s.fresh >= tick) then field_guard(s) end
  -- versetzt zu den anderen 5-Sekunden-Aufgaben (control.lua: 0 regroup, 120 sites, 180 invasions)
  if tick % 300 == 240 then rescan(s) end
  -- Rückfall für Droiden ohne Bau-Ereignis (z. B. Editor): selten, weil es jeden Planeten absucht.
  if tick % 36000 == 240 then allies.adopt_droids(s) end
  for id, b in pairs(s.barracks) do
    if b.entity.valid then
      release(s, id, b)
      if tick % 300 == 240 then guard(s, b) end
    elseif b.cc then
      allies.center_lost(id, b)
    end
  end
end

-- Robot-Army-Droiden übernehmen (User: „Meldung von Robot Army spamt immer noch“): Robot Army führt Droiden, die der
-- Spieler selbst hinstellt (auch im Editor), als Trupps und meldet ohne Droiden-Montagewerk immer wieder
-- „There are no droid assemblers …“. Auf Oberflächen ohne Montagewerk der Force werden solche Droiden an gleicher
-- Stelle mit gleichem Leben neu erzeugt und gehören dann zu unseren Truppen (nächste Kaserne, sonst ohne).
-- Robot Armys Trupp ist damit leer und verschwindet. Mit Montagewerk bleibt alles bei Robot Army.
function allies.adopt_droids(s)
  units_of()
  local names = {}
  for unit in pairs(DROID) do names[#names + 1] = unit end
  if #names == 0 then return end
  local adopted = {}
  for _, surface in pairs(game.surfaces) do
    if not surface.platform then
      for _, d in pairs(surface.find_entities_filtered{name = names, type = "unit"}) do
        allies.adopt_one(s, d, adopted)
      end
    end
  end
  for index, n in pairs(adopted) do
    config.tell(game.forces[index], {"nomad-hive.ally-adopted-droids", n})
  end
end

-- Tests/Vorführung: alle Truppen-Einheiten (Soldaten, Fahrzeuge, Flugzeuge) der Force auf `surface`, die per Skript
-- erzeugt wurden, als eigene Truppen anmelden (ohne Kaserne) – dann steuert sie die Truppen-Leiste.
function allies.adopt_all(force, surface)
  local s = state()
  local n = 0
  for _, u in pairs(surface.find_entities_filtered{force = force, type = "unit"}) do
    if not s.units[u.unit_number] and allies.kind_of(u.name) then
      s.units[u.unit_number] = {entity = u, home = {u.position.x, u.position.y}}
      n = n + 1
    end
  end
  return n
end

-- Fremde Einheiten (gerettete Terraner) schließen sich `force` an, bis zur Truppen-Höchstzahl; sie bewachen `at` und
-- haben dort eine Landekapsel für die Heimreise. Zahl der Übernommenen.
function allies.join(force, units, at)
  local s = state()
  local room, n = config.troop_limit() - count_force(s, force), 0
  local surface
  for _, e in pairs(units) do
    if n < room and e.valid and not s.units[e.unit_number] and allies.kind_of(e.name) then
      e.force = force
      surface = e.surface
      s.units[e.unit_number] = {entity = e, home = {at.x, at.y}, joined = true}
      air.track(e)
      n = n + 1
    end
  end
  local p = n > 0 and surface.find_non_colliding_position("nh-ground-pod", {x = at.x, y = at.y + 14}, 30, 1)
  local pod = p and surface.create_entity{name = "nh-ground-pod", position = p, force = force}
  if pod then
    storage.nh_ground_pods = storage.nh_ground_pods or {}
    storage.nh_ground_pods[pod.unit_number] = {entity = pod, own = 0, force = force.index}
  end
  return n
end

-- Einen Droiden übernehmen, wenn seine Force auf dieser Oberfläche kein Droiden-Montagewerk hat.
function allies.adopt_one(s, d, adopted)
  if not (d.valid and not s.units[d.unit_number]) then return end
  local surface, force = d.surface, d.force
  if force.name == config.FORCE or force.name == "neutral" or force.name:find("^enemy") then return end
  if prototypes.entity["droid-assembling-machine"]
    and surface.count_entities_filtered{name = "droid-assembling-machine", force = force, limit = 1} > 0 then
    return
  end
  local name, pos, health = d.name, d.position, d.health
  d.destroy()
  local ent = surface.create_entity{name = name, position = pos, force = force}
  if not ent then return end
  ent.health = health
  local home, best, bd = {pos.x, pos.y}, nil, nil
  for id, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.name ~= CC and e.surface == surface and e.force == force then
      local dd = (e.position.x - pos.x) ^ 2 + (e.position.y - pos.y) ^ 2
      if not bd or dd < bd then best, bd = id, dd end
    end
  end
  if best then
    local be = s.barracks[best].entity
    home = {be.position.x, be.position.y + 3}
    s.barracks[best].units[ent.unit_number] = true
  end
  s.units[ent.unit_number] = {entity = ent, home = home, barracks = best}
  adopted[force.index] = (adopted[force.index] or 0) + 1
end
-- Bau-Ereignisse (control.lua, Filter: Kaserne + Einheiten): Kaserne anmelden, hingestellte Droiden übernehmen.
function allies.on_built(event)
  local e = event.entity or event.destination
  if not (e and e.valid) then return end
  local s = state()
  if IS_BARRACKS[e.name] then
    register(s, e)
    allies.sync_barracks(e.force, s.barracks[e.unit_number])
    return
  end
  units_of()
  if DROID[e.name] and not s.units[e.unit_number] then
    local adopted = {}
    allies.adopt_one(s, e, adopted)
    for index, n in pairs(adopted) do config.tell(game.forces[index], {"nomad-hive.ally-adopted-droids", n}) end
  end
end


-- Befehl/Remote fill_barracks: alle Kasernen der Force bis zur Kapazität mit Besatzung füllen. `item` = Ausbildungs-
-- Item (Standard: das eingestellte Rezept der Kaserne, sonst Soldat). Am Boden steigen sie in der nächsten Sekunde
-- aus, im All bleiben sie an Bord. Gibt die Zahl der neuen Truppen zurück.
function allies.fill(force, item)
  local s = state()
  rescan(s, true)
  local added = 0
  for _, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.force == force then
      local it = item
      if not it then
        local r = e.get_recipe()
        it = r and r.products[1] and r.products[1].name or "nh-ally-soldier"
      end
      if not fits(e, it) then it = nil end
      if it and units_of()[it] then
        b.garrison = b.garrison or {}
        local room = cap_of(e) - occupied(b)
        if room > 0 then
          b.garrison[it] = (b.garrison[it] or 0) + room
          added = added + room
        end
      end
    end
  end
  return added
end

-- Fuer Tests: Anzahl Kasernen/Einheiten.
function allies.status()
  local s = state()
  local units = 0
  for _, u in pairs(s.units) do if u.entity.valid then units = units + 1 end end
  local garrison = 0
  for _, b in pairs(s.barracks) do garrison = garrison + garrison_count(b) end
  return {barracks = table_size(s.barracks), units = units, garrison = garrison}
end

return allies
