-- Terraner-Basis verteidigen (User 2026-12-17: „Missionen, wo man Terraner-Basen verteidigen muss“). Nur mit der Mod
-- erm_terran. Läuft wie „Belagerte Stadt“ (scripts/towns.lua, Ziel k = "defend"): Orbit freikämpfen, Wellen abwehren
-- (stehende Gebäude zählen, am Ende eine große Welle), Belagerungslager zerstören. Statt eines Generator-Grundrisses
-- baut terran.build die Basis zur Laufzeit: Kommandozentrale, Kasernen, Fabriken, Raumhafen, Bunker, Raketen- und
-- Panzertürme, Mauerring mit vier Toren (offen). Besitzer ist die Force "nh-terran": befreundet mit allen Spielern,
-- Feind von Hive, Beißern und ERM-Rassen (nh-civil hat mit denen Waffenruhe und würde nicht kämpfen).
-- Missions-Arten: "terraner" (Hive greift an) und "erm-<rasse>-terran" (Zerg, Protoss, Rote Armee).
local config = require("scripts.config")
local erm = require("scripts.erm-missions")

local terran = {}
terran.FORCE = config.TERRAN_FORCE
terran.ACTIVE = script.active_mods["enemyracemanager"] ~= nil and script.active_mods["erm_terran"] ~= nil

local P = "erm_terran--"
local R0 = 36  -- Mauerring
local DEFEND = {k = "defend", label = "terran", minutes = 6}

terran.TYPES = {}
if terran.ACTIVE then
  terran.TYPES["terraner"] = {icon = "nh-mission-terran-hive", town = true,
    {{k = "orbit", ships = {"@station"}}},
    {DEFEND, loot = {{"nh-hive-core", 4}}},
    {{k = "camps", label = "siege", n = 2}, loot = {{"nh-hive-core", 4}}},
  }
  config.SHIPS["mission-terraner"] = {class = "base", role = "mission", mission = "terraner", town = "terran",
    loot = {{"nh-hive-core", 12}, {"nh-ship-salvage", 12}, {"nh-ally-soldier", 8}}}
  for race, r in pairs(erm.RACES) do
    if erm.active(race) then
      local kind = "erm-" .. race .. "-terran"
      terran.TYPES[kind] = {icon = "nh-mission-terran-" .. race, foe = race, town = true,
        {{k = "orbit", label = "faction", ships = {"faction:" .. race}}},
        {DEFEND, loot = {{r.loot, race == "zerg" and 1 or 10}}},
        {{k = "camps", label = "siege", n = 2}, loot = {{r.loot, race == "zerg" and 1 or 10}}},
      }
      config.SHIPS[kind] = {class = "base", role = "erm", mission = kind, foe = race, town = "terran",
        loot = {{r.loot, race == "zerg" and 2 or 30}, {"nh-ship-salvage", 8}, {"nh-ally-soldier", 8}}}
    end
  end
end

-- Art gegen diesen Gegner (race = nil: Hive); nil ohne Terraner
function terran.kind(race)
  local kind = race and ("erm-" .. race .. "-terran") or "terraner"
  return terran.TYPES[kind] and kind or nil
end

-- Zufälliger Gegner: Hive und jede aktive Rasse gleich oft
function terran.random_kind()
  local list = {}
  for kind in pairs(terran.TYPES) do list[#list + 1] = kind end
  table.sort(list)
  return #list > 0 and list[math.random(#list)] or nil
end

-- Befreundet mit Spielern, Waffenruhe mit Zivilen; alle übrigen bleiben Feinde (Grundeinstellung neuer Forces).
function terran.relations(f, t)
  if not (f and t and f ~= t) then return end
  local n = f.name
  if n == config.FORCE or n == "enemy" or n == "neutral" or n:find("^enemy") or n == config.BOUNTY_FORCE then return end
  if n == config.CIVIL_FORCE then
    t.set_cease_fire(f, true)
    f.set_cease_fire(t, true)
    return
  end
  t.set_friend(f, true)
  f.set_friend(t, true)
end

function terran.force()
  local t = game.forces[terran.FORCE]
  if t then t.friendly_fire = false return t end
  t = game.create_force(terran.FORCE)
  t.friendly_fire = false  -- die Belagerungspanzer zerlegten mit ihrer Flächenwirkung die eigene Basis
  for _, f in pairs(game.forces) do terran.relations(f, t) end
  return t
end

-- Auch Flächenschaden verbündeter Spieler-Truppen (Panzergranaten) trifft die Terraner nicht (friendly_fire gilt nur
-- innerhalb einer Force).
function terran.on_damaged(event)
  local e, f = event.entity, event.force
  if not (f and e.valid and e.force.name == terran.FORCE and terran.is_player(f)) then return end
  if event.final_health > 0 then
    e.health = e.health + event.final_damage_amount
  end
end

function terran.on_force_created(force)
  terran.relations(force, game.forces[terran.FORCE])
end

-- Qualität der Gebäude und Truppen nach Missions-Stufe (hohe Stufen sollen dem ersten Ansturm standhalten)
local function quality_of(tier)
  local q = "normal"
  for _, e in ipairs(config.TERRAN_DEFENCE.quality) do if tier >= e[1] and prototypes.quality[e[2]] then q = e[2] end end
  return q
end

local function create(surface, name, pos, radius, quality)
  if not prototypes.entity[name] then return nil end
  local at = surface.find_non_colliding_position(name, pos, radius or 6, 0.5)
  if not at then return nil end
  if remote.interfaces["enemyracemanager"] and remote.interfaces["enemyracemanager"].skip_roll_quality then
    pcall(remote.call, "enemyracemanager", "skip_roll_quality")  -- ERM würfelte sonst die Qualität neu
  end
  local ok, e = pcall(surface.create_entity, {name = name, position = at, force = terran.force(), quality = quality,
    -- ERM merkt sich jede Kommandozentrale beim Bauen und stürzt sonst ab, wenn eine unbekannte zerstört wird
    raise_built = prototypes.entity[name].type == "radar" or nil})
  return ok and e or nil
end

-- Truppen nach Missions-Stufe (eigene Kopien, zählen nicht gegen ERMs Armee-Grenze)
local function squad(tier)
  local mk = tier <= 2 and 1 or (tier <= 5 and 2 or 3)
  local list = {"marine--mk" .. mk, "marine--mk" .. mk, "firebat--mk" .. math.min(2, mk)}
  if tier >= 3 then list[#list + 1] = "goliath" end
  if tier >= 5 then list[#list + 1] = "siege_tank" end
  local out = {}
  for _, n in pairs(list) do
    local own = "nh-ar-" .. P .. n
    if prototypes.entity[own] then out[#out + 1] = own elseif prototypes.entity[P .. n] then out[#out + 1] = P .. n end
  end
  return out
end

local function soldiers(site, n, at, spread)
  local pool = squad(site.tier or 0)
  local made = 0
  for _ = 1, n do
    local a, d = math.random() * 2 * math.pi, math.random() * spread
    local u = #pool > 0 and create(site.surface, pool[math.random(#pool)], {x = at.x + math.cos(a) * d,
      y = at.y + math.sin(a) * d}, 8, quality_of(site.tier or 0))
    if u and u.commandable then
      made = made + 1
      u.commandable.set_command{type = defines.command.wander, radius = 14, distraction = defines.distraction.by_enemy}
    end
  end
  return made
end

-- ===== Grundrisse (User 2026-12-17: „Basis voller und verschiedene Grundrisse“) =====
-- norm = Abstandsmaß der Mauer (rund, eckig, achteckig), r = Mauer, core = Platz aus Beton. buildings = {Gebäude, x, y, ab
-- Stufe}, guns = Plätze je Viertel {Art, x, y, ab Stufe} (viermal um 90° gedreht, erstes Viertel nach Osten),
-- props = Füllung je Viertel {Gebäude, x, y}. Die vier Wege (|x| oder |y| <= 4) bleiben frei.
local LAYOUTS = {
  ring = {r = 36, core = 20, norm = function(x, y) return math.sqrt(x * x + y * y) end,
    buildings = {{"barrack", -13, -11}, {"factory", 13, -11}, {"barrack", -13, 11}, {"starport", 13, 11},
      {"factory", -13, -19, 3}, {"barrack", 13, 19, 3}, {"starport", -13, 19, 6}, {"factory", 13, -19, 6}},
    guns = {{"bunker", 29, 8, 0}, {"bunker", 29, -8, 2}, {"missile", 21, 22, 0}, {"tank", 26, 16, 4}, {"bunker", 20, 7, 6},
      {"tank", 16, 26, 6}, {"missile", 24, 19, 7}},
    props = {{"solar-panel", 27, 12}, {"solar-panel", 30, 12}, {"substation", 24, 13}, {"accumulator", 24, 10},
      {"small-lamp", 33, 6}, {"small-lamp", 33, -6}, {"small-lamp", 21, 6}, {"small-lamp", 21, -6}, {"steel-chest", 18, 15},
      {"steel-chest", 19, 15}, {"steel-chest", 18, 16}, {"storage-tank", 24, -13}, {"storage-tank", 12, 28}}},
  fort = {r = 32, core = 17, norm = function(x, y) return math.max(math.abs(x), math.abs(y)) end,
    buildings = {{"barrack", -12, -9}, {"barrack", -12, 9}, {"factory", 12, -9}, {"starport", 12, 9},
      {"barrack", -21, -9, 3}, {"factory", 21, 9, 3}, {"starport", 21, -9, 6}, {"factory", -21, 9, 6}},
    guns = {{"bunker", 28, 7, 0}, {"bunker", 28, -7, 2}, {"missile", 28, 28, 0}, {"tank", 27, 20, 4}, {"tank", 20, 27, 6},
      {"bunker", 23, 23, 6}, {"missile", 28, 14, 7}},
    props = {{"solar-panel", 18, 20}, {"solar-panel", 15, 20}, {"solar-panel", 18, 23}, {"substation", 12, 20},
      {"accumulator", 12, 23}, {"accumulator", 14, 23}, {"small-lamp", 30, 5}, {"small-lamp", 30, -5}, {"small-lamp", 18, 6},
      {"small-lamp", 18, -6}, {"steel-chest", 9, 27}, {"steel-chest", 10, 27}, {"steel-chest", 11, 27}, {"steel-chest", 9, 28},
      {"storage-tank", 16, 28}}},
  okta = {r = 35, core = 15, norm = function(x, y) x, y = math.abs(x), math.abs(y) return math.max(x, y, (x + y) * 0.72) end,
    buildings = {{"barrack", -19, -16}, {"factory", 19, -16}, {"starport", -19, 16}, {"barrack", 19, 16},
      {"barrack", -10, -12, 3}, {"factory", 10, 12, 3}, {"starport", 10, -12, 6}, {"factory", -10, 12, 6}},
    guns = {{"bunker", 29, 9, 0}, {"bunker", 29, -9, 2}, {"missile", 12, 7, 0}, {"tank", 22, 22, 4}, {"bunker", 18, 8, 6},
      {"missile", 25, 17, 6}, {"tank", 12, 28, 7}},
    props = {{"solar-panel", 28, 13}, {"solar-panel", 12, 22}, {"solar-panel", 15, 22}, {"substation", 9, 22},
      {"accumulator", 9, 25}, {"accumulator", 11, 25}, {"small-lamp", 32, 6}, {"small-lamp", 32, -6}, {"small-lamp", 15, 5},
      {"small-lamp", 15, -5}, {"steel-chest", 25, 12}, {"steel-chest", 25, 13}, {"steel-chest", 26, 13},
      {"storage-tank", 22, -11}}},
}
local LAYOUT_NAMES = {"ring", "fort", "okta"}

-- Boden: Fläche unter der Basis und vier Wege nach außen (ROAD Felder weit, über Wasser als Fundament). Die Wellen
-- kommen über diese Wege, sonst erreichten sie die Basis auf Aquilo und Fulgora nicht.
local ROAD = 102
local function rows(l)
  local r, out = ROAD, {}
  for y = -r, r do
    local t = {}
    for x = -r, r do
      local road = math.min(math.abs(x), math.abs(y)) <= 5
      local field = math.max(math.abs(x), math.abs(y)) >= ROAD - 18 and math.min(math.abs(x), math.abs(y)) <= 9
      t[#t + 1] = (l.norm(x, y) <= l.r + 4 or road or field) and "#" or "."
    end
    out[#out + 1] = table.concat(t)
  end
  return {u0 = -r, v0 = -r, rows = out}
end

-- Basis bei `at` bauen; setzt dieselben Felder wie towns.build. false ohne Terraner-Mod.
function terran.build(surface, site, at, lay)
  if not terran.ACTIVE then return false end
  local tier = site.tier or 0
  local force = terran.force()
  local name = storage.nh_terran_layout or LAYOUT_NAMES[math.random(#LAYOUT_NAMES)]  -- storage-Feld nur für Tests
  local l = LAYOUTS[name]
  site.terran_layout = name
  local ground = rows(l)
  lay(surface, {class = "base", role = "settlement", tile_rows = ground, entities = {}}, at, {force = force})
  -- Boden: Beton in der Mitte, Wege zu den vier Toren
  local tiles = {}
  for x = -l.r, l.r do
    for y = -l.r, l.r do
      local d = l.norm(x, y)
      if d < l.core or ((math.abs(x) <= 2 or math.abs(y) <= 2) and d < l.r + 2) then
        tiles[#tiles + 1] = {name = "concrete", position = {at.x + x, at.y + y}}
      end
    end
  end
  surface.set_tiles(tiles, true, false, true, false)

  site.surface = surface
  site.town_owner = "terran"
  local function put(name, x, y, r) return create(surface, P .. name, {x = at.x + x, y = at.y + y}, r, quality_of(tier)) end
  put("command-center", 0, 0)
  for _, b in ipairs(l.buildings) do if tier >= (b[4] or 0) then put(b[1], b[2], b[3]) end end
  local mk = tier <= 2 and 1 or (tier <= 5 and 2 or 3)
  local D, guns = config.TERRAN_DEFENCE, 0
  local GUN = {bunker = {"bunker-turret--mk" .. mk}, missile = {"missile-turret", "rocket", D.rockets},
    tank = {"siege-tank-turret", "cannon-shell", D.shells}}
  -- viermal um 90° gedreht: (x, y) → (-y, x)
  local function quarters(list, fn)
    for _, g in ipairs(list) do
      local x, y = g[2], g[3]
      for _ = 1, 4 do fn(g, x, y) x, y = -y, x end
    end
  end
  quarters(l.guns, function(g, x, y)
    if tier < g[4] then return end
    local e = put(GUN[g[1]][1], x, y, 4)
    if not e then return end
    guns = guns + 1
    if GUN[g[1]][2] then pcall(e.insert, {name = GUN[g[1]][2], count = GUN[g[1]][3]}) end
  end)
  -- Füllung: Sonnenfelder mit Umspannwerk (speisen die Lampen), Kisten, Tanks; zählt nicht als Gebäude der Basis
  quarters(l.props, function(p, x, y)
    if prototypes.entity[p[1]] then
      local pos = surface.find_non_colliding_position(p[1], {at.x + x, at.y + y}, 2, 0.5)
      if pos then surface.create_entity{name = p[1], position = pos, force = force} end
    end
  end)
  -- Fulgora: Blitze trafen sonst die Gebäude, auch lange bevor jemand landet
  if surface.planet and surface.planet.name:find("fulgora") and prototypes.entity["lightning-collector"] then
    for _, p in pairs{{0, 7}, {0, -7}, {-20, -18}, {20, -18}, {-20, 18}, {20, 18}, {-27, 4}, {27, 4}, {4, -27}, {4, 27}} do
      create(surface, "lightning-collector", {x = at.x + p[1], y = at.y + p[2]}, 5)
    end
  end
  -- Mauer, zwei Felder dick, Tore an den Wegen offen
  for x = -l.r - 2, l.r + 2 do
    for y = -l.r - 2, l.r + 2 do
      local d = l.norm(x, y)
      if d >= l.r and d < l.r + 2 and math.abs(x) > 4 and math.abs(y) > 4 then
        local pos = {at.x + x + 0.5, at.y + y + 0.5}
        if surface.can_place_entity{name = "stone-wall", position = pos, force = force} then
          surface.create_entity{name = "stone-wall", position = pos, force = force, quality = quality_of(tier)}
        end
      end
    end
  end
  for _, e in pairs(surface.find_entities_filtered{force = force}) do
    if e.valid and e.type ~= "unit" then e.minable_flag = false end
  end
  soldiers(site, D.garrison + D.garrison_per_tier * tier, at, 26)

  site.town_r = R0 + 2
  site.base_built = true
  site.base_at = at
  local r = site.foe_race and erm.RACES[site.foe_race]
  if r then site.foe = game.forces[r.force] end
  site.no_land = math.ceil(R0 + 2 + config.NO_LAND_MARGIN)
  site.land_near = R0 + 6  -- Verbündete: Landeplatz darf bis an die Mauer (+ Größe des Schiffs, hive-sites guard_landing)
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.land_near,
    color = {r = 0.2, g = 0.5, b = 0.9, a = 0.6}, width = 6, filled = false, draw_on_ground = true, visible = false}
  site.zone_seen = nil
  return true, guns
end

-- Stehende Gebäude (Kommandozentrale zählt fünffach, Fabrikgebäude dreifach, Geschütze einfach, Mauern nicht)
function terran.count(site)
  local s = site.surface
  if not (s and s.valid) then return 0 end
  local n = 0
  for _, e in pairs(s.find_entities_filtered{force = terran.FORCE, type = {"radar", "assembling-machine", "turret", "ammo-turret"}}) do
    n = n + (e.type == "radar" and 5 or (e.type == "assembling-machine" and 3 or 1))
  end
  return n
end

-- Ende eines der vier Wege (0 Osten, 1 Süden, 2 Westen, 3 Norden): dort sammelt sich eine Welle
function terran.gate(site, i)
  local a = i * math.pi / 2
  return {x = site.base_at.x + math.cos(a) * (ROAD - 9), y = site.base_at.y + math.sin(a) * (ROAD - 9)}
end

local DIR = {[0] = "east", [1] = "south", [2] = "west", [3] = "north"}
function terran.unmark(o)
  for _, m in pairs(o.marks or {}) do if m.valid then m.destroy() end end
  o.marks = nil
end

-- Richtungen der nächsten Welle festlegen und zeigen (Karten-Markierung, roter Kreis am Boden, Missions-Fenster);
-- im Chat nur die erste und die letzte, große Welle.
function terran.announce(site, o, dirs, final)
  terran.unmark(o)
  local left, gates = {0, 1, 2, 3}, {}
  for _ = 1, final and math.max(2, dirs) or dirs do gates[#gates + 1] = table.remove(left, math.random(#left)) end
  table.sort(gates)
  o.gates, o.final, o.marks = gates, final, {}
  local names = {""}
  for i, g in ipairs(gates) do
    if i > 1 then names[#names + 1] = ", " end
    names[#names + 1] = {"nomad-hive.dir-" .. DIR[g]}
    local p = terran.gate(site, g)
    o.marks[#o.marks + 1] = rendering.draw_circle{surface = site.surface, target = p, radius = 9, width = 6,
      color = {r = 0.9, g = 0.15, b = 0.1, a = 0.7}, filled = false, draw_on_ground = true}
    for _, f in pairs(game.forces) do
      if terran.is_player(f) then
        local tag = f.add_chart_tag(site.surface, {position = p, text = "!", icon = {type = "virtual", name = "signal-red"}})
        if tag then o.marks[#o.marks + 1] = tag end
      end
    end
  end
  o.from = names
  if final or not o.waves then
    for _, f in pairs(game.forces) do
      if terran.is_player(f) and #f.connected_players > 0 then
        config.tell(f, {final and "nomad-hive.terran-last-wave" or "nomad-hive.terran-first-wave", names,
          config.loc_name(site.surface.name)})
        f.play_sound{path = final and "utility/alert_destroyed" or "utility/new_objective"}
      end
    end
  end
end

function terran.is_player(f)
  local n = f.name
  return not (config.is_ai(f) or n == "enemy" or n == "neutral" or n == terran.FORCE or n == config.BOUNTY_FORCE
    or n:find("^enemy") or n:find("^nh%-"))
end

-- Alle 5 s: beschädigte Gebäude ein wenig reparieren, solange die Kommandozentrale steht
function terran.repair(site)
  local s = site.surface
  if s.count_entities_filtered{force = terran.FORCE, name = P .. "command-center", limit = 1} == 0 then return end
  for _, e in pairs(s.find_entities_filtered{force = terran.FORCE, type = {"radar", "assembling-machine", "turret", "ammo-turret"}}) do
    if e.health and e.health < e.max_health then
      e.health = math.min(e.max_health, e.health + e.max_health * config.TERRAN_DEFENCE.repair)
      rendering.draw_sprite{sprite = "item/repair-pack", surface = s, target = {entity = e, offset = {0, -1}},
        time_to_live = 90, x_scale = 0.6, y_scale = 0.6}
    end
  end
end

-- Gewonnen: überlebende Soldaten gehören jetzt der Force, deren Leute am Ort sind (bis zur Truppen-Höchstzahl, allies.join
-- über terran.join_troops). Für die Heimreise stellen die Terraner eine Landekapsel auf („Einsteigen“).
terran.join_troops = nil  -- scripts/hive-sites.lua setzt allies.join ein (kein Kreis-require)
function terran.thank(site)
  local s = site.surface
  if not (s and s.valid and terran.join_troops) then return 0 end
  local winner, most = nil, 0
  for _, f in pairs(game.forces) do
    if terran.is_player(f) then
      local n = s.count_entities_filtered{force = f, type = {"character", "unit", "cargo-landing-pad"}}
      if n > most then winner, most = f, n end
    end
  end
  if not winner then return 0 end
  local units = s.find_entities_filtered{force = terran.FORCE, type = "unit"}
  local n = terran.join_troops(winner, units, site.base_at)
  if n > 0 then config.tell(winner, {"nomad-hive.terran-joined", n}) end
  return n
end

-- Lebende Einheiten der bisherigen Wellen (Liste in site.wave_units, Gefallene raus)
function terran.wave_units(site)
  local out = {}
  for _, u in pairs(site.wave_units or {}) do if u.valid then out[#out + 1] = u end end
  site.wave_units = out
  return out
end

-- Abschüsse aller Spieler-Forces am Ort
local function player_kills(site)
  local n = 0
  for _, f in pairs(game.forces) do
    if terran.is_player(f) then
      for _, c in pairs(f.get_kill_count_statistics(site.surface).input_counts) do n = n + c end
    end
  end
  return n
end

-- Wert zwischen {Stufe 0, Stufe 4, Stufe 8} für die Stufe des Orts
function terran.by_tier(site, v)
  local tier = math.min(8, site.tier or 0)
  local a = tier < 4 and 1 or 2
  return v[a] + (v[a + 1] - v[a]) * ((tier - (a - 1) * 4) / 4)
end

-- Halten die Terraner noch durch? Die ersten train_waves Wellen immer, danach nur, wenn Spieler mitkämpfen (Anteil
-- help_share der Angreifer selbst getötet). Sonst: keine Ausbildung, keine Reparatur, jede Welle größer.
function terran.supported(site, n)
  local D = config.TERRAN_DEFENCE
  local kills = player_kills(site)
  site.wave_kills0 = site.wave_kills0 or kills
  return n <= D.train_waves or kills - site.wave_kills0 >= (site.wave_total or 0) * D.help_share
end

-- Größe der Welle n: wächst bis Welle ramp_waves, danach gleich stark (config.TERRAN_DEFENCE)
function terran.wave_size(site, n, alive, final)
  local D, tier = config.TERRAN_DEFENCE, math.min(8, site.tier or 0)
  local f = D.ramp[1] + (D.ramp[2] - D.ramp[1]) * math.min(1, (n - 1) / (D.ramp_waves - 1))
  local power = terran.by_tier(site, D.power[site.foe_race or "hive"] or D.power.hive)
  local count = (D.base + D.per_tier * tier) * f * power * (final and D.last or 1)
  if not terran.supported(site, n) then
    count = count * D.alone ^ (n - D.train_waves)
  end
  count = math.max(0, math.min(math.ceil(count), D.alive - alive))
  site.wave_total = (site.wave_total or 0) + count
  return count
end

-- Vor jeder Welle: stehende Kasernen bilden nach, Türme bekommen Munition
function terran.resupply(site, wave)
  local s, D = site.surface, config.TERRAN_DEFENCE
  if not (s and s.valid) then return end
  local alive = s.count_entities_filtered{force = terran.FORCE, type = "unit"}
  for _, b in pairs(s.find_entities_filtered{force = terran.FORCE, name = P .. "barrack"}) do
    if alive < D.max_units and terran.supported(site, wave) then alive = alive + soldiers(site, D.train, b.position, 8) end
  end
  for name, ammo in pairs{["missile-turret"] = {"rocket", D.rockets}, ["siege-tank-turret"] = {"cannon-shell", D.shells}} do
    for _, t in pairs(s.find_entities_filtered{force = terran.FORCE, name = P .. name}) do
      local have = t.get_item_count(ammo[1])
      if have < ammo[2] then t.insert{name = ammo[1], count = ammo[2] - have} end
    end
  end
end

-- Soldaten, die einem Gegner zu weit nachgelaufen sind, zurück zur Basis (sonst räumten sie die Belagerungslager ab)
function terran.leash(site)
  local s, at = site.surface, site.base_at
  for _, u in pairs(s.find_entities_filtered{force = terran.FORCE, type = "unit"}) do
    if (u.position.x - at.x) ^ 2 + (u.position.y - at.y) ^ 2 > (R0 + 12) ^ 2 then
      local a, d = math.random() * 2 * math.pi, math.random(8, 26)
      pcall(u.commandable.set_command, {type = defines.command.go_to_location, radius = 6,
        destination = {x = at.x + math.cos(a) * d, y = at.y + math.sin(a) * d}, distraction = defines.distraction.none})
    end
  end
end

-- Beute der Terraner: spielbare Einheiten, vielleicht ein Gebäude oder ein Bauplan. Gewürfelt schon beim Start der
-- Mission (Fenster zeigt sie); missions.finish staffelt die Mengen nach stehenden Gebäuden.
function terran.loot(site)
  return erm.extra_loot{foe_race = "redarmy", tier = site.tier}
end

return terran
