-- Hive-Schiffe: eigene Plattformen der Hive-Force, gebaut aus Platzhalter-Aufbau oder Blaupause.

local config = require("scripts.config")
local power = require("scripts.hive-power")
local shipnames = require("scripts.ship-names")
local menace = require("scripts.menace")

local ships = {}

local function hive()
  return game.forces[config.FORCE]
end

function ships.data()
  storage.hive_ships = storage.hive_ships or {}
  storage.first_seen = storage.first_seen or {}
  storage.start_fight = storage.start_fight or {}
  return storage.hive_ships
end

function ships.get(platform)
  return platform and platform.valid and ships.data()[platform.index]
end

ships.TURRET_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

-- Gegner der Hive: jede Force ausser Hive, Beissern und neutral (auch ohne Spieler, z. B. Team-Mods).
-- Gegner-Mods (ERM: enemy_erm_zerg …) heißen enemy…: sie sind keine Spieler (sonst bekämen sie Überfälle, und
-- Fraktions-Trupps suchten einander als Ziel).
function ships.is_target_force(force)
  return force.valid and force.name ~= config.FORCE and force.name ~= "neutral" and not force.name:find("^enemy")
    and force.name ~= config.CIVIL_FORCE and force.name ~= config.BOUNTY_FORCE and force.name ~= config.TERRAN_FORCE
end

-- Zivilschiff (scripts/civil.lua)?
function ships.is_civil(platform)
  local e = ships.get(platform)
  return e and e.civil or false
end

-- Blaupause selbst lesen (helpers.decode_string + json_to_table) statt ueber ein Blaupausen-Item: Gebaeude und
-- Felder, die es nicht gibt (z. B. aus anderen Mods), werden uebersprungen statt den ganzen Import scheitern zu
-- lassen. Ergebnis je Text zwischengespeichert (nicht in storage, wird nach dem Laden neu gelesen).
local parsed = {}
function ships.blueprint_parts(text)
  if parsed[text] then return parsed[text] end
  local out = {tiles = {}, entities = {}}
  local ok, json = pcall(helpers.decode_string, text:sub(2))
  local bp = ok and json and helpers.json_to_table(json)
  bp = bp and (bp.blueprint or (bp.blueprint_book and bp.blueprint_book.blueprints and
    bp.blueprint_book.blueprints[1] and bp.blueprint_book.blueprints[1].blueprint))
  if not bp then
    log("[nomad-hive] Blaupause nicht lesbar")
  else
    for _, t in pairs(bp.tiles or {}) do
      if prototypes.tile[t.name] then out.tiles[#out.tiles + 1] = {name = t.name, position = t.position} end
    end
    local skipped = 0
    for _, e in pairs(bp.entities or {}) do
      if prototypes.entity[e.name] then
        out.entities[#out.entities + 1] = {name = e.name, position = e.position, direction = e.direction,
          quality = e.quality}
      else
        skipped = skipped + 1
      end
    end
    if skipped > 0 then log("[nomad-hive] Blaupause: " .. skipped .. " unbekannte Gebaeude uebersprungen") end
  end
  parsed[text] = out
  return out
end

-- ERM-Gebäude in der gewünschten Stufe (Entwürfe stehen in Stufe 1); fehlt die Stufe, die nächst niedrigere.
local function erm_level(name, lvl)
  local head = name:match("^(enemy_erm_.+%-%-)%d+$")
  if not head then return name end
  for l = lvl, 1, -1 do
    if prototypes.entity[head .. l] then return head .. l end
  end
  return name
end

-- Qualität für Fraktions-Gebäude (User, 2026-12-05: „hie und da Qualitäts-Sachen beim Gegner“): Geschütze und
-- Nester mit Chance base + per_tier × Stufe, Qualität wie bei Hive-Waffen nach Stufe. Mauern bleiben normal.
local function erm_quality(name, tier)
  if not (tier and name:find("^enemy_erm_")) then return nil end
  local cfg = config.FACTION_QUALITY
  if math.random() >= cfg.base + cfg.per_tier * tier then return nil end
  return config.hive_weapon_quality(tier)
end

-- Bau-Optionen eines Fraktions-Schiffs (nil für andere): Qualitätswurf nach Schiffsstufe (1–7 ≈ Fortschritt 1–8),
-- ERM-Stufe aus Bedrohung (scripts/menace.lua) + config.FACTION_SHIP_LEVEL je Klasse (große Schiffe zäher).
function ships.faction_opts(def)
  if not (def and def.faction) then return nil end
  local b = {tier = math.min(8, math.floor((def.tier or 1) * 1.6))}
  local lvl = 1 + menace.erm_levels() + (config.FACTION_SHIP_LEVEL[def.class] or 0)
  if lvl > 1 then b.level = lvl end
  return b
end

-- Aufbau auf eine Flaeche setzen (Hive-Plattform oder Boden einer Hive-Basis), verschoben um `offset`.
-- `opts` (optional): force (sonst die Hive), level (ERM-Stufe der Fraktions-Gebäude), tier (Qualitätswurf 0–8),
-- quality (alle Gebäude in dieser Qualität).
function ships.build(surface, def, offset, opts)
  config.unpack(def)
  opts = opts or {}
  local force = opts.force or hive()
  -- Hive-Schiffe (nicht Fraktionen, nicht Basen am Boden): Gebäude mit Zufallsqualität nach Klassenstufe
  local ship_tier = not def.faction and surface.platform and force.name == config.FORCE
    and (config.CLASS_INDEX[def.size_class or def.class or ""] or def.tier or 1)
  local ox, oy = offset and offset.x or 0, offset and offset.y or 0
  local tiles, parts = {}, {}
  if def.blueprint then
    local bp = ships.blueprint_parts(def.blueprint)
    for _, t in pairs(bp.tiles) do
      tiles[#tiles + 1] = {name = t.name, position = {t.position.x + ox, t.position.y + oy}}
    end
    for _, b in pairs(bp.entities) do
      if b.name ~= "space-platform-hub" then
        parts[#parts + 1] = {name = b.name, position = {b.position.x + ox, b.position.y + oy},
          direction = b.direction, quality = b.quality}
      end
    end
  else
    -- Felder: Rechteck `tiles`, Liste `tile_list` ({{u, v}}, Ecken) oder Zeilen `tile_rows`
    -- ({u0, v0, rows = {"##..", ...}}: Zeile i, Zeichen j, '#' = Fundament mit Ecke u0 + j - 1, v0 + i - 1).
    if def.tiles then
      for u = def.tiles.u[1], def.tiles.u[2] - 1 do
        for v = def.tiles.v[1], def.tiles.v[2] - 1 do
          tiles[#tiles + 1] = {name = "space-platform-foundation", position = {u + ox, v + oy}}
        end
      end
    end
    for _, t in pairs(def.tile_list or {}) do
      tiles[#tiles + 1] = {name = "space-platform-foundation", position = {(t[1] or t.u) + ox, (t[2] or t.v) + oy}}
    end
    if def.tile_rows then
      local u0, v0 = def.tile_rows.u0 or 0, def.tile_rows.v0 or 0
      for row, text in ipairs(def.tile_rows.rows or {}) do
        for col = 1, #text do
          if text:sub(col, col) == "#" then
            tiles[#tiles + 1] = {name = "space-platform-foundation", position = {u0 + col - 1 + ox, v0 + row - 1 + oy}}
          end
        end
      end
    end
    -- Gebaeude: `entities` ({{name, u, v, direction, quality}}, Mitte relativ zum Hub) und/oder turrets/hangars.
    for _, list in pairs{def.entities or {}, def.turrets or {}, def.hangars or {}} do
      for _, p in pairs(list) do
        if p.name ~= "space-platform-hub" then
          -- Gebaeude einer optionalen Mod (Heavy Gun, Scattergun, Repair Turret, Shield Generators) fehlt →
          -- Ersatz aus dem Grundspiel/der Hive (`alt`); ohne Ersatz entfaellt es (create_entity scheitert im pcall).
          local name = p.name
          if opts.level then name = erm_level(name, opts.level) end
          if not prototypes.entity[name] and p.alt then name = p.alt end
          -- Hive-Basen am Boden: Kegel-Geschütze als Rundum-Fassung (prototypes/hive-360.lua)
          if not surface.platform and force.name == config.FORCE and prototypes.entity["nh-360-" .. name] then
            name = "nh-360-" .. name
          end
          parts[#parts + 1] = {name = name, position = {(p.u or 0) + ox, (p.v or 0) + oy}, direction = p.direction,
            -- „or nil“: ship_tier ist bei Nicht-Hive-Schiffen false → quality = false ließ create_entity scheitern
            -- (Zivilschiffe, Wanderer, Kopfgeldjäger, Mauern/Masten der Fraktions-Schiffe waren nackt)
            quality = p.quality
              or (type(opts.quality) == "table" and opts.quality[math.random(#opts.quality)] or opts.quality)
              or erm_quality(name, opts.tier)
              or (ship_tier and config.hive_ship_quality(ship_tier)) or nil,
            mod = p.mod and name == p.name}
        end
      end
    end
  end
  surface.set_tiles(tiles, true, false, true, false)
  -- Rezepte der Generator-Entwürfe ("u,v,rezept", Mitte des Gebäudes): Triebwerks-Treibstoff, Brecher, Munition …
  local recipes = {}
  for _, r in pairs(def.recipes or {}) do
    local u, v, name = r:match("^([^,]+),([^,]+),(.+)$")
    if name and prototypes.recipe[name] then
      recipes[tostring(tonumber(u) + ox) .. "," .. tostring(tonumber(v) + oy)] = name
      if force.recipes[name] then force.recipes[name].enabled = true end
    end
  end
  local poles, modded = {}, {}
  local erm_quality = remote.interfaces["enemyracemanager"] and remote.interfaces["enemyracemanager"].skip_roll_quality
  -- Geschütze mit Feuerkegel (Scattergun-Mod: 20°–180°, Bobs Plasma 120°) am Boden nach außen drehen (User 2026-12-11:
  -- „Geschütze sollen dorthin schießen, wo sie sollen“): der Generator stellt alle nach Norden, an Süd-/Ost-/Westmauer
  -- zielten sie in die Basis. Richtung weg von der Mitte der Basis, 8 Richtungen (sonst 4).
  local ground = not surface.platform
  for _, p in pairs(parts) do
    -- ERM-Gebäude (Fraktions-Schiffe): ERM würfelt sonst die Qualität neu und ersetzt das Gebäude
    local erm_part = p.name:find("^enemy_erm_")
    if erm_part and erm_quality then pcall(remote.call, "enemyracemanager", "skip_roll_quality") end
    local dir = p.direction
    local proto = ground and prototypes.entity[p.name]
    local aim = proto and proto.turret_base_has_direction and (p.position[1] ~= ox or p.position[2] ~= oy)
    if aim then
      -- Winkel im Uhrzeigersinn ab Norden (Factorio: y nach unten)
      local a = math.atan2(p.position[1] - ox, -(p.position[2] - oy))
      dir = (math.floor(a / (2 * math.pi) * 8 + 0.5) % 8) * 2
    end
    local ok, e = pcall(surface.create_entity, {name = p.name, position = p.position, direction = dir,
      quality = p.quality, force = force, raise_built = false})
    if aim and not (ok and e) then
      dir = (math.floor(math.atan2(p.position[1] - ox, -(p.position[2] - oy)) / (2 * math.pi) * 4 + 0.5) % 4) * 4
      ok, e = pcall(surface.create_entity, {name = p.name, position = p.position, direction = dir,
        quality = p.quality, force = force, raise_built = false})
    end
    local recipe = ok and e and recipes[tostring(p.position[1]) .. "," .. tostring(p.position[2])]
    if recipe then pcall(e.set_recipe, recipe) end
    if ok and e and e.type == "electric-pole" then poles[#poles + 1] = e end
    if ok and e and p.mod then modded[#modded + 1] = e end
  end
  -- Strommasten verbinden (create_entity verkabelt nicht von selbst): jeder mit allen in Reichweite.
  for i, a in pairs(poles) do
    local ca = a.valid and a.get_wire_connector(defines.wire_connector_id.pole_copper, true)
    if ca then
      local reach = a.prototype.get_max_wire_distance(a.quality)
      for j = i + 1, #poles do
        local b = poles[j]
        if b.valid then
          local d = math.min(reach, b.prototype.get_max_wire_distance(b.quality))
          local dx, dy = a.position.x - b.position.x, a.position.y - b.position.y
          if dx * dx + dy * dy <= d * d then
            local cb = b.get_wire_connector(defines.wire_connector_id.pole_copper, true)
            if cb then pcall(ca.connect_to, cb, false) end
          end
        end
      end
    end
  end
  if def.blueprint then
    for _, h in pairs(def.hangars or {}) do
      local pos = surface.find_non_colliding_position(h.name, {ox, oy}, 30, 1)
      if pos then surface.create_entity{name = h.name, position = pos, force = force} end
    end
  end
  -- Munition, damit man die Art im Geschuetz sieht (gefeuert wird per Skript, unbegrenzt).
  for _, t in pairs(surface.find_entities_filtered{type = "ammo-turret", force = force}) do
    local categories = t.prototype.attack_parameters.ammo_categories
    local ammo = categories and config.HIVE_AMMO[categories[1]]
    if ammo then t.insert{name = ammo, count = 10} end
  end
  -- Kraftwerke: Strom per Skript (Kern je Turbine/Generator), faellt mit dem Modul aus.
  power.setup(surface, force)
  -- Gebaeude optionaler Mods erst jetzt (Masten verbunden) als gebaut melden, damit deren Skripte sie kennen
  -- (Shield Generators, Repair Turret …); Reparaturtuerme bekommen Reparaturpakete.
  for _, e in pairs(modded) do
    if e.valid then
      pcall(script.raise_script_built, {entity = e})
      if e.valid and e.type == "roboport" and prototypes.item["repair-pack"] then
        pcall(e.insert, {name = "repair-pack", count = config.GROWTH.repair.start})
      end
    end
  end
end

-- Größte Entfernung eines Feldes/Gebäudes vom Mittelpunkt (Blaupause oder Generator-Entwurf; sonst grob 30).
function ships.extent(def)
  config.unpack(def)
  if not def.blueprint then
    local r = 0
    for _, p in pairs(def.entities or {}) do r = math.max(r, math.abs(p.u or 0), math.abs(p.v or 0)) end
    local t = def.tile_rows
    if t and t.rows then
      r = math.max(r, math.abs(t.u0 or 0), math.abs(t.v0 or 0), math.abs((t.u0 or 0) + #(t.rows[1] or "")),
        math.abs((t.v0 or 0) + #t.rows))
    end
    return r > 0 and math.ceil(r) + 2 or 30
  end
  local bp = ships.blueprint_parts(def.blueprint)
  local r = 0
  for _, list in pairs{bp.tiles, bp.entities} do
    for _, x in pairs(list) do r = math.max(r, math.abs(x.position.x), math.abs(x.position.y)) end
  end
  return math.ceil(r) + 2
end

-- Hive-Schiff `kind` am Ort `location` erzeugen. `target_force`: wen es angreifen soll (Meldung).
-- `opts.station`: Wachstation eines Hive-Orts (bleibt, bis sie besiegt ist), `opts.title`: Titel vor dem Eigennamen (sonst die Klasse, scripts/ship-names.lua).
function ships.spawn(kind, location, target_force, opts)
  opts = opts or {}
  local def = config.SHIPS[kind]
  if not def then return end
  local force = opts.force or hive()
  local planet = prototypes.space_location[location] and game.planets[location] and location or "nauvis"
  local platform = force.create_space_platform{name = shipnames.make(kind, opts.title), planet = planet,
    starter_pack = "space-platform-starter-pack"}
  if not platform then return end
  platform.apply_starter_pack()
  platform.space_location = location
  platform.paused = true
  local bopts = ships.faction_opts(def)
  if opts.force then bopts = bopts or {} bopts.force = opts.force end
  if opts.quality then bopts = bopts or {} bopts.quality = opts.quality end  -- alle Gebäude in dieser Qualität (Wanderer)
  ships.build(platform.surface, def, nil, bopts)
  ships.data()[platform.index] = {
    platform = platform, kind = kind, attacker = (def.attacker or opts.station) and not opts.invader, station = opts.station, loot = opts.loot,
    -- Verweildauer nicht durch den Zeitraffer teilen (Kaempfe brauchen echte Zeit). Stationen bleiben.
    ends_at = not opts.station and def.duration and game.tick + def.duration or nil
  }
  -- Spieler sollen das Schiff in der Fernansicht sehen.
  for _, f in pairs(game.forces) do
    if #f.players > 0 then f.chart_all(platform.surface) end
  end
  if target_force then config.tell(target_force, {"nomad-hive.ship-arrived", platform.name, location}) end
  return platform
end

-- Hive-Schiff entfernen (besiegt oder abgezogen).
function ships.remove(platform)
  if not (platform and platform.valid) then return end
  if ships.on_remove then ships.on_remove(platform) end  -- eigene Enterer zurückholen (allies.recall, control.lua)
  ships.data()[platform.index] = nil
  local surface = platform.surface
  platform.destroy()
  -- Falls die Plattform noch steht (destroy wirkt verzoegert), Flaeche direkt loeschen.
  if platform.valid and surface and surface.valid then
    local ok, err = pcall(game.delete_surface, surface)
    if not ok then log("[nomad-hive] Hive-Schiff nicht geloescht: " .. tostring(err)) end
  end
end

-- Abgelaufene Angreifer ziehen ab (nur wenn nicht im Kampf, siehe combat).
function ships.expired(entry)
  return entry.ends_at and game.tick >= entry.ends_at
end

local function turret_count(platform)
  return platform.surface.count_entities_filtered{type = ships.TURRET_TYPES, force = platform.force}
end

-- Entdeckt die Hive die Force? Mit Nomad sofort (man lebt auf dem Schiff). Ohne Nomad erst, wenn ein Schiff
-- der Force Nauvis verlaesst ("unter dem Radar", Wunsch des Users).
function ships.discovered(force)
  if script.active_mods["nomad"] then return true end
  storage.discovered = storage.discovered or {}
  return storage.discovered[force.index] == true
end

function ships.on_platform_state(event)
  local platform = event.platform
  if not (platform and platform.valid and ships.is_target_force(platform.force)) then return end
  if platform.state ~= defines.space_platform_state.on_the_path then return end
  storage.discovered = storage.discovered or {}
  if storage.discovered[platform.force.index] then return end
  storage.discovered[platform.force.index] = true
  config.tell(platform.force, {"nomad-hive.discovered", platform.name})
end

-- Kleiner Kampf am Start: einmal pro Force, kurz nachdem ihr erstes bewaffnetes Schiff im Orbit steht.
function ships.check_start()
  ships.data()
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) and ships.discovered(force) and not storage.start_fight[force.index]
      and config.opt("ship-attacks") then
      for _, platform in pairs(force.platforms) do
        if platform.valid and platform.hub and platform.space_location
          and turret_count(platform) >= config.START_MIN_TURRETS then
          local seen = storage.first_seen[platform.index]
          if not seen then
            storage.first_seen[platform.index] = game.tick
          elseif game.tick - seen >= config.ticks(config.START_DELAY) then
            if ships.spawn("scout", platform.space_location.name, force) then
              storage.start_fight[force.index] = true
              break
            end
          end
        end
      end
    end
  end
end

return ships
