-- Wachstum der Hive-Basen (Wunsch des Users: „Arbeiterdrohnen bauen die Basis langsam größer“).
-- Echte Baudrohnen der Hive bauen Geister, die das Skript am Rand der Basis legt: Geschützstellungen, Mörser,
-- Raketen, Kasernen und neue Roboports für mehr Reichweite. Auf Wasser erst Fundament. Zerstörtes hinterlässt
-- Geister (create_ghost_on_entity_death), die Drohnen bauen es wieder auf – Roboports zuerst ausschalten!
-- Das Lager füllt das Skript mit allem, was die Geister brauchen.

local config = require("scripts.config")
local skills = require("scripts.hive-skills")

local growth = {}

local PORT, BOT, STORE = "nh-hive-roboport", "nh-hive-construction-robot", "nh-hive-storage"

-- Bauteile: Gebäude relativ zur Mitte, Mauerring mit Radius `wall` (Lücke im Süden), Extra per Skript.
local MODULES = {
  turrets = {weight = 40, size = 6, wall = 5,
    parts = {{"gun-turret", -2, 0}, {"gun-turret", 2, 0}, {"gun-turret", 0, -3}}},
  mortars = {weight = 15, size = 6, wall = 5,
    parts = {{"nh-breaker-mortar", -2, 0}, {"nh-breaker-mortar", 2, 0}}},
  rockets = {weight = 15, size = 6, wall = 5,
    parts = {{"rocket-turret", -1.5, 0.5}, {"rocket-turret", 2.5, 0.5}}},
  barracks = {weight = 20, size = 6, wall = 5, parts = {}, extra = "nh-barracks"},
  roboport = {weight = 0, size = 4, parts = {{PORT, 0, 0}}}
}

local function hive() return game.forces[config.FORCE] end

-- Bauteile aus dem Generator (class = "module": entities {{name, u, v, direction}}, size, weight) dazunehmen.
local loaded = false
local function load_generated()
  if loaded then return end
  loaded = true
  for name, def in pairs(config.SHIPS) do
    if def.class == "module" and config.unpack(def).entities then
      local parts, r = {}, 0
      for _, e in pairs(def.entities) do
        parts[#parts + 1] = {e.name or e[1], e.u or e[2], e.v or e[3], e.direction or e[4]}
        r = math.max(r, math.abs(e.u or e[2]) + 1, math.abs(e.v or e[3]) + 1)
      end
      MODULES["gen:" .. name] = {weight = def.weight or 20, size = def.size or math.ceil(r), parts = parts,
        extra = def.extra}
    end
  end
end

local function usable(mod)
  for _, p in pairs(mod.parts) do
    if not prototypes.entity[p[1]] then return false end
  end
  return true
end

local function pick_module()
  load_generated()
  local total, list = 0, {}
  for name, m in pairs(MODULES) do
    if m.weight > 0 and usable(m) then total = total + m.weight; list[#list + 1] = {name, m.weight} end
  end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  local r = math.random() * total
  for _, e in ipairs(list) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return list[1] and list[1][1]
end

local function item_for(proto)
  local items = proto and proto.items_to_place_this
  return items and items[1] and (items[1].name or items[1])
end

-- Alles, was zum Bauen eines Bauteils gebraucht wird (für das Lager).
local function stock(site, name, count)
  local chest = site.growth and site.growth.storage
  if not (chest and chest.valid and name and prototypes.item[name]) then return end
  local have = chest.get_item_count(name)
  if have < count then chest.insert{name = name, count = count - have} end
end

-- Roboports der Hive auf dieser Oberfläche.
local function ports(surface)
  return surface.find_entities_filtered{name = PORT, force = config.FORCE}
end

local function covered(surface, pos, margin)
  local r = prototypes.entity[PORT].construction_radius - (margin or 0)
  for _, p in pairs(ports(surface)) do
    if math.abs(p.position.x - pos.x) <= r and math.abs(p.position.y - pos.y) <= r then return p end
  end
end

local function nearest_port(surface, pos)
  local best, bd
  for _, p in pairs(ports(surface)) do
    local d = (p.position.x - pos.x) ^ 2 + (p.position.y - pos.y) ^ 2
    if not bd or d < bd then best, bd = p, d end
  end
  return best, bd and math.sqrt(bd)
end

local function is_water(surface, x, y)
  local t = surface.get_tile(x, y)
  return t.valid and t.collides_with("water_tile")
end

-- Fläche frei (keine Gebäude außer Neutralem, das weichen darf)?
local function free(surface, pos, size)
  local area = {{pos.x - size, pos.y - size}, {pos.x + size, pos.y + size}}
  for _, e in pairs(surface.find_entities_filtered{area = area}) do
    if e.force.name ~= "neutral" and e.type ~= "entity-ghost" and e.type ~= "tile-ghost"
      and e.type ~= "construction-robot" and e.type ~= "unit" and e.type ~= "spider-vehicle"
      and e.type ~= "spider-leg" then
      return false
    end
  end
  return true
end

local function clear(surface, pos, size)
  local area = {{pos.x - size, pos.y - size}, {pos.x + size, pos.y + size}}
  for _, e in pairs(surface.find_entities_filtered{area = area, force = "neutral"}) do
    if e.valid and (e.type == "tree" or e.type == "simple-entity" or e.type == "cliff" or e.type == "fish") then
      e.destroy()
    end
  end
end

-- Teile eines Bauteils als Liste {name, position, direction}.
local function parts_of(mod, pos)
  local out = {}
  for _, p in pairs(mod.parts) do
    out[#out + 1] = {name = p[1], position = {x = pos.x + p[2], y = pos.y + p[3]}, direction = p[4]}
  end
  if mod.wall and prototypes.entity["stone-wall"] then
    local w = mod.wall
    for i = -w, w - 1 do
      for _, xy in pairs{{i, -w}, {i, w - 1}, {-w, i}, {w - 1, i}} do
        if not (xy[2] == w - 1 and math.abs(xy[1] + 0.5) < 1.5) then  -- Tor-Lücke im Süden
          out[#out + 1] = {name = "stone-wall", position = {x = pos.x + xy[1] + 0.5, y = pos.y + xy[2] + 0.5}}
        end
      end
    end
  end
  return out
end

local function count_ghosts(surface, pos, size, kind)
  local area = {{pos.x - size - 1, pos.y - size - 1}, {pos.x + size + 1, pos.y + size + 1}}
  return surface.count_entities_filtered{area = area, type = kind, force = config.FORCE}
end

-- Endloses Wachstum (User, 2026-12-03: „langsamer bauen, aber nicht aufhören, bis man ihn besiegt – Hives und
-- Koloniemissionen“): Mütter und Kolonien haben keine Obergrenze; der Abstand zwischen zwei Bauteilen wächst mit
-- jedem Bauteil (config.GROWTH.endless). Missionen bleiben gedeckelt (g.max).
local function endless(site) return site.role ~= "mission" end

local function wait_ticks(site)
  local g = site.growth
  local e = config.GROWTH.endless
  if g.endless then
    local t = math.min(e.max_every, e.every * (1 + e.per_module * g.modules))
    return math.floor(config.ticks(t) * (1 - 0.05 * g.bonus) * skills.growth_mult())
  end
  return math.floor(config.ticks(config.GROWTH.every) * (1 - 0.1 * g.bonus) * skills.growth_mult())
end

-- Basis bekommt Roboport, Lager und Drohnen (beim Bau der Hive-Basis).
function growth.init(surface, site, bonus)
  local at = site.base_at
  local g = {modules = 0, max = config.GROWTH.max + config.GROWTH.max_per_tier * bonus, bonus = bonus,
    radius = site.no_land and (site.no_land - config.NO_LAND_MARGIN + 10) or 40, next_at = game.tick + config.ticks(config.GROWTH.first)}
  site.growth = g
  g.endless = endless(site)
  hive().create_ghost_on_entity_death = true
  local pp = surface.find_non_colliding_position(PORT, at, 40, 1)
  local port = pp and surface.create_entity{name = PORT, position = pp, force = config.FORCE}
  if port then port.insert{name = BOT, count = config.GROWTH.bots + 5 * bonus} end
  local sp = port and surface.find_non_colliding_position(STORE, {x = pp.x + 3, y = pp.y}, 10, 1)
  g.storage = sp and surface.create_entity{name = STORE, position = sp, force = config.FORCE}
end

-- Nächstes Bauteil am Rand anlegen.
local function start_module(surface, site)
  local g = site.growth
  local at = site.base_at
  local name = pick_module()
  if not name then return end
  local mod = MODULES[name]
  for _ = 1, 24 do
    local a = math.random() * 2 * math.pi
    local pos = {x = math.floor(at.x + math.cos(a) * g.radius) + 0.0, y = math.floor(at.y + math.sin(a) * g.radius) + 0.0}
    if free(surface, pos, mod.size) then
      if not covered(surface, pos, mod.size) then
        -- außer Reichweite: erst einen Roboport dazwischen, in Reichweite des nächsten.
        local near, d = nearest_port(surface, pos)
        if not near then return end
        local step = math.min(d, prototypes.entity[PORT].construction_radius - 8)
        local rp = {x = math.floor(near.position.x + (pos.x - near.position.x) / d * step),
          y = math.floor(near.position.y + (pos.y - near.position.y) / d * step)}
        if free(surface, rp, 4) then pos, name, mod = rp, "roboport", MODULES.roboport else pos = nil end
      end
      if pos then
        clear(surface, pos, mod.size + 1)
        g.current = {name = name, pos = pos, phase = "tiles", size = mod.size, since = game.tick}
        -- Wasser? Erst Fundament (Geister der Fundament-Felder).
        -- Wasser: Fundament-Geister, die die Drohnen bauen. Wo Fundament nicht erlaubt ist (Ammoniak-Ozean, Lava;
        -- config.robot_foundation), legt das Skript es gleich selbst (OFFEN B3, 2026-12-04).
        local tiles, direct = 0, {}
        if prototypes.tile["foundation"] then
          for x = pos.x - mod.size, pos.x + mod.size - 1 do
            for y = pos.y - mod.size, pos.y + mod.size - 1 do
              if is_water(surface, x, y) then
                if config.robot_foundation(surface.get_tile(x, y).name) then
                  surface.create_entity{name = "tile-ghost", inner_name = "foundation", position = {x + 0.5, y + 0.5},
                    force = config.FORCE}
                  tiles = tiles + 1
                else
                  direct[#direct + 1] = {name = "foundation", position = {x, y}}
                end
              end
            end
          end
        end
        if #direct > 0 then surface.set_tiles(direct, true, false, true, false) end
        if tiles > 0 then stock(site, "foundation", tiles + 10) end
        return
      end
    end
  end
  g.radius = g.radius + config.GROWTH.step  -- kein Platz auf diesem Ring: weiter außen versuchen
end

local function place_parts(surface, site)
  local c = site.growth.current
  local mod = MODULES[c.name]
  local need = {}
  for _, p in pairs(parts_of(mod, c.pos)) do
    if surface.can_place_entity{name = p.name, position = p.position, direction = p.direction, force = config.FORCE,
      build_check_type = defines.build_check_type.ghost_revive} then
      surface.create_entity{name = "entity-ghost", inner_name = p.name, position = p.position, direction = p.direction,
        force = config.FORCE}
      local it = item_for(prototypes.entity[p.name])
      if it then need[it] = (need[it] or 0) + 1 end
    end
  end
  for it, n in pairs(need) do stock(site, it, n + 5) end
end

local function finish(surface, site)
  local g = site.growth
  local c = g.current
  local mod = MODULES[c.name]
  if mod.extra then
    local p = surface.find_non_colliding_position(mod.extra, c.pos, 4, 1)
    if p then surface.create_entity{name = mod.extra, position = p, force = config.FORCE} end
  end
  if c.name == "roboport" then
    local port = surface.find_entities_filtered{name = PORT, position = c.pos, radius = 3}[1]
    if port then port.insert{name = BOT, count = 3} end
  else
    g.modules = g.modules + 1
  end
  -- Sperrzone mitwachsen lassen.
  local d = math.sqrt((c.pos.x - site.base_at.x) ^ 2 + (c.pos.y - site.base_at.y) ^ 2) + c.size
  local r = math.ceil(d + config.NO_LAND_MARGIN)
  if r > (site.no_land or 0) then
    site.no_land = r
    if site.zone and site.zone.valid then site.zone.radius = r end
  end
  g.current = nil
  g.next_at = game.tick + wait_ticks(site)
  -- Mehr Bauteile = mehr Drohnen (sonst baut eine große Basis ihre Verluste nicht mehr nach)
  if g.endless and g.modules % 4 == 0 and g.storage and g.storage.valid then
    local port = surface.find_entities_filtered{name = PORT, force = config.FORCE, limit = 1}[1]
    if port then port.insert{name = BOT, count = 5} end
  end
end

-- Absicherung: Geister, die die Drohnen nach config.GROWTH.assist Ticks nicht gebaut haben (kommt vor: Fundament
-- auf dem Aquilo-Ozean, Geister zerstörter Gebäude), setzt das Skript selbst – nur im Baubereich eines Roboports.
local function around(site)
  local at, r = site.base_at, (site.no_land or 100) + 80
  return {{at.x - r, at.y - r}, {at.x + r, at.y + r}}
end

-- Gehört ein Geist zum Bauteil, das gerade wächst? (Die werden gleich gebaut; Wiederaufbau zerstörter Gebäude dagegen
-- verzögert und gedrosselt, config.GROWTH.rebuild.)
local function in_module(g, pos)
  local c = g and g.current
  if not (c and c.pos) then return false end
  local r = (c.size or 6) + 2
  return math.abs(pos.x - c.pos.x) <= r and math.abs(pos.y - c.pos.y) <= r
end

local function assist(surface, site)
  storage.nh_ghost_seen = storage.nh_ghost_seen or {}
  local seen = storage.nh_ghost_seen
  local wait = config.GROWTH.assist
  for _, gh in pairs(surface.find_entities_filtered{type = {"entity-ghost", "tile-ghost"}, force = config.FORCE,
    area = around(site)}) do
    local id = gh.unit_number
    -- Fundament-Geist auf Boden, auf den Drohnen es nicht legen dürfen (alte Spielstände): sofort setzen
    if id and gh.type == "tile-ghost" and not config.robot_foundation(surface.get_tile(gh.position).name) then
      local name, pos = gh.ghost_name, gh.position
      gh.destroy()
      surface.set_tiles({{name = name, position = pos}}, true, false, true, false)
      id = nil
    end
    -- Wiederaufbau (Todes-Geister außerhalb des wachsenden Bauteils) nicht per Skript beschleunigen
    if id and gh.type == "entity-ghost" and not in_module(site.growth, gh.position) then id = nil end
    if id then
      if not seen[id] then
        seen[id] = game.tick
      elseif game.tick - seen[id] > wait and covered(surface, gh.position) then
        seen[id] = nil
        if gh.type == "tile-ghost" then
          local name, pos = gh.ghost_name, gh.position
          gh.destroy()
          surface.set_tiles({{name = name, position = pos}}, true, false, true, false)
        else
          pcall(gh.revive, {raise_revive = true})
        end
      end
    end
  end
  for id, t in pairs(seen) do
    if game.tick - t > wait * 4 then seen[id] = nil end
  end
end

-- Gebäude der Basis zählen (ohne Geister, Drohnen, Einheiten, Fahrzeuge) – für die Wiederaufbau-Grenze.
local NOT_BUILDINGS = {"entity-ghost", "tile-ghost", "construction-robot", "logistic-robot", "combat-robot", "unit",
  "character", "car", "spider-vehicle", "corpse", "item-entity", "projectile", "fire", "stream", "smoke-with-trigger",
  "segmented-unit", "segment"}
local function count_buildings(surface, site)
  local area = around(site)
  -- invert würde auch den Force-Filter umdrehen → alle zählen, Nicht-Gebäude abziehen
  return surface.count_entities_filtered{force = config.FORCE, area = area}
    - surface.count_entities_filtered{force = config.FORCE, area = area, type = NOT_BUILDINGS}
end

-- Meldung an die Forces, deren Spieler gerade auf der Oberfläche sind (die greifen an).
local function tell_gave_up(surface)
  local loc = surface.planet and surface.planet.name or surface.name
  local told = {}
  for _, p in pairs(game.connected_players) do
    if p.surface == surface and not told[p.force.index] then
      told[p.force.index] = true
      config.tell(p.force, {"nomad-hive.hive-rebuild-gave-up", config.loc_name(loc)})
    end
  end
end

-- Alle 5 s je Hive-Basis.
function growth.tick(surface, site)
  local g = site.growth
  if not g or site.destroyed then return end
  if not config.opt("base-growth") then return end
  if g.endless == nil then g.endless = endless(site) end  -- ältere Spielstände
  -- Generator-Bauteile laden (nach dem Laden eines Spielstands kann ein „gen:“-Bauteil schon im Bau sein).
  load_generated()
  if g.current and not MODULES[g.current.name] then
    g.current = nil  -- Bauteil gibt es nicht mehr (Entwurf oder Mod entfernt): abbrechen, nächstes wählen
  end
  if game.tick % 1800 < 300 then assist(surface, site) end
  -- Lager: was Geister (auch wiederaufzubauende) brauchen, nachfüllen – alle 5 s (OFFEN B3, 2026-12-04: vorher nur
  -- alle 30 s, bis dahin standen die Drohnen ohne Material da; das sah aus wie „bauen nicht“).
  do
    -- Bauteil-Geister: sofort Material. Wiederaufbau zerstörter Gebäude: erst nach rebuild.delay, je Basis höchstens
    -- ein Gebäude alle rebuild.every (User, 2026-12-04: „der Hive repariert extrem schnell“ – vorher ~10 s).
    -- Todes-Geister werden dazu abgeräumt und in g.queue gemerkt; das Skript setzt sie einzeln wieder (g.mine). Sonst
    -- bauten die Drohnen sie mit dem Material eines wachsenden Bauteils sofort mit (Test 2026-12-05: 25 auf einmal).
    -- Grenze (User 2026-12-05): insgesamt höchstens rb.cap × Gebäude der Basis (höchster je gezählter Stand, sinkt
    -- nicht durch Zerstörung); danach gibt die Hive den Wiederaufbau auf.
    local rb = config.GROWTH.rebuild
    g.queue = g.queue or {}
    g.mine = g.mine or {}
    g.ghost_seen = nil  -- ältere Spielstände
    if game.tick >= (g.count_at or 0) then
      g.count_at = game.tick + 3600
      g.peak = math.max(g.peak or 0, count_buildings(surface, site))
    end
    -- aufgegeben bleibt aufgegeben (auch wenn die Basis weiterwächst)
    local limit = g.rebuild_done and 0 or math.floor(rb.cap * (g.peak or 0))
    local need, mine = {}, {}
    for _, gh in pairs(surface.find_entities_filtered{type = {"entity-ghost", "tile-ghost"}, force = config.FORCE,
      area = around(site)}) do
      local it = item_for(gh.ghost_prototype)
      if gh.type == "tile-ghost" or in_module(g, gh.position) then
        if it then need[it] = (need[it] or 0) + 1 end
      elseif gh.unit_number and g.mine[gh.unit_number] then
        mine[gh.unit_number] = true
        if it then need[it] = (need[it] or 0) + 1 end
      else
        if (g.rebuilt or 0) < limit and it then
          g.queue[#g.queue + 1] = {name = gh.ghost_name, position = gh.position, direction = gh.direction,
            t = game.tick}  -- Qualität nicht: das Lager liefert nur normale Gegenstände
        elseif not g.rebuild_done then
          g.rebuild_done = true
          tell_gave_up(surface)
        end
        gh.destroy()
      end
    end
    g.mine = mine
    local q = g.queue[1]
    if q and game.tick - q.t >= rb.delay and game.tick >= (g.rebuild_at or 0) then
      table.remove(g.queue, 1)
      if (g.rebuilt or 0) < limit then
        g.rebuild_at = game.tick + rb.every
        g.rebuilt = (g.rebuilt or 0) + 1
        local gh = surface.can_place_entity{name = q.name, position = q.position, direction = q.direction,
          force = config.FORCE, build_check_type = defines.build_check_type.ghost_revive}
          and surface.create_entity{name = "entity-ghost", inner_name = q.name, position = q.position,
            direction = q.direction, force = config.FORCE}
        if gh and gh.unit_number then
          g.mine[gh.unit_number] = true
          local it = item_for(prototypes.entity[q.name])
          if it then need[it] = (need[it] or 0) + 1 end
        end
      else
        g.queue = {}
        if not g.rebuild_done then
          g.rebuild_done = true
          tell_gave_up(surface)
        end
      end
    end
    -- Lager genau auf den Bedarf bringen: Überschuss (z. B. aus älteren Spielständen) würde den Drohnen erlauben,
    -- sofort alles wieder aufzubauen.
    local chest = g.storage
    if chest and chest.valid then
      local inv = chest.get_inventory(defines.inventory.chest)
      for _, c in pairs(inv.get_contents()) do
        local want = need[c.name] or 0
        if c.count > want then inv.remove{name = c.name, quality = c.quality, count = c.count - want} end
      end
    end
    for it, n in pairs(need) do stock(site, it, math.min(n, 200)) end
  end
  local c = g.current
  if c then
    if c.phase == "tiles" then
      if count_ghosts(surface, c.pos, c.size, "tile-ghost") == 0 then
        c.phase = "parts"
        place_parts(surface, site)
      end
    elseif count_ghosts(surface, c.pos, c.size, "entity-ghost") == 0 then
      finish(surface, site)
    elseif game.tick - c.since > config.GROWTH.give_up then
      g.current = nil  -- hängt (z. B. kein Weg für die Drohnen): später neues Bauteil
      g.next_at = game.tick + config.ticks(config.GROWTH.every)
    end
  elseif (g.endless or g.modules < g.max) and game.tick >= g.next_at then
    start_module(surface, site)
  end
end

-- Zerstört: Drohnen, Roboports, Lager und Geister weg (kaputt ist kaputt).
function growth.shutdown(surface)
  if not (surface and surface.valid) then return end
  for _, e in pairs(surface.find_entities_filtered{force = config.FORCE,
    type = {"entity-ghost", "tile-ghost", "construction-robot", "roboport", "logistic-container"}}) do
    if e.valid then e.destroy() end
  end
end

function growth.status(site)
  local g = site.growth
  if not g then return nil end
  return {modules = g.modules, max = g.endless and "∞" or g.max, radius = g.radius,
    next_in = not g.current and g.next_at and math.max(0, g.next_at - game.tick) or nil, current = g.current and g.current.name,
    phase = g.current and g.current.phase, no_land = site.no_land,
    rebuilt = g.rebuilt or 0, queued = g.queue and #g.queue or 0, rebuild_limit = math.floor(config.GROWTH.rebuild.cap * (g.peak or 0)), peak = g.peak}
end

return growth
