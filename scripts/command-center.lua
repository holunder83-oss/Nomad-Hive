-- Einsatzzentrale (User 2026-12-14: „ein Gebäude, das quasi eine Truppenkapazität hat, quasi ein Hub, der Landekapseln
-- verschießen kann zu Missionszielen – so könnten Missionen gemacht werden vor dem Schiff“). Bauplan
-- docs/plan-einsatzzentrale.md Teil A, Gebäude in prototypes/command-center.lua, Zahlen in config.COMMAND_CENTER.
-- Die Truppen führt scripts/allies.lua: Die Zentrale ist dort eine Kaserne, deren Besatzung drinnen bleibt. Hier:
--   * Ausbilden wie die Kaserne (Rezept, Greifarme), Treibstoff im Brennstoff-Fach
--   * Fenster neben dem Gebäude-Fenster: Truppen holen/aussteigen, Startrampen, Ziele, Abschnitte anderer Teile
--   * Ansicht des Ziels mit kleiner Leiste (Truppen wählen) und Werkzeug nh-cc-land-tool für die Landestelle
--   * Alle Zentralen des Planeten gemeinsam starten (Belagerung), Landezone per Ziehen
--   * Nachschub: volle Kapseln starten von selbst zur letzten Landestelle
--   * Start (Treibstoff je Kapsel, jede Rampe lädt nach), Rückflug ohne Schiff, Rückhol- und Notkapsel
-- Die Landekapsel ist dieselbe wie beim Bodenabwurf (drop-pods "ground", storage.nh_ground_pods), mit cc = Nummer der
-- Zentrale (0 = Notkapsel ohne Zentrale). Mitflieger (Teil B, cc.ride) kennt dieses Modul nur über Rückrufe.
-- storage.nh_cc[unit_number] = {ready = {Tick je Rampe}, last = {surface, at, spread} letzte Landestelle,
-- supply = Nachschub an, wait = worauf er wartet}; storage.nh_cc_ui[Spieler] = {cc = LuaEntity,
-- surface = Name, all = bool, counts = {[Einheit] = n}, wing = alle Zentralen gemeinsam}; storage.nh_cc_wing[Spieler] = gemerkt

local config = require("scripts.config")
local allies = require("scripts.allies")
local droppods = require("scripts.drop-pods")
local sites = require("scripts.hive-sites")

local cc = {}
cc.NAME = allies.CC
cc.TOOL = "nh-cc-land-tool"
cc.sections = {}  -- function(player, entity, flow): Abschnitte anderer Teile im Fenster
cc.ride = nil     -- Teil B (Mitfliegen), in control.lua gesetzt
allies.center = cc

local PANEL, BAR = "nh_cc_panel", "nh_cc_bar"
local C = config.COMMAND_CENTER
local TUBES = {{-2.35, 2.2}, {0, 2.2}, {2.35, 2.2}}  -- Startringe im Bild
local GREY = {r = 0.75, g = 0.75, b = 0.75}

local function gps(surface, at) return string.format("[gps=%d,%d,%s]", at.x, at.y, surface.name) end

-- ===== Daten =====

local function rec_of(e)
  storage.nh_cc = storage.nh_cc or {}
  local r = storage.nh_cc[e.unit_number]
  if not r then
    r = {ready = {}}
    storage.nh_cc[e.unit_number] = r
  end
  return r
end

local function usable(e) return e and e.valid and e.name == cc.NAME and not e.surface.platform end

-- Ausbilden kostet keinen Kapsel-Treibstoff: Brenner per Skript voll halten, sonst zöge er eine Einheit aus dem Fach.
local function keep_burning(e)
  local b = e.burner
  if not b then return end
  local full = prototypes.item[C.fuel].fuel_value
  if b.currently_burning == nil or b.remaining_burning_fuel < full / 2 then
    b.currently_burning = C.fuel
    b.remaining_burning_fuel = full
  end
end

function cc.list(force, surface) return allies.centers(force, surface) end

-- Treibstoff im Gebäude
function cc.fuel(e)
  local n = 0
  for _, it in pairs(e.get_inventory(defines.inventory.fuel).get_contents()) do
    if it.name == C.fuel then n = n + it.count end
  end
  return n
end

local function burn(e, n)
  local inv = e.get_inventory(defines.inventory.fuel)
  for _, it in pairs(inv.get_contents()) do
    if n <= 0 then return end
    if it.name == C.fuel then n = n - inv.remove{name = it.name, quality = it.quality, count = math.min(n, it.count)} end
  end
end

-- Bereite Rampen (Liste der Nummern), Sekunden bis zur nächsten (nil, wenn eine bereit ist), Nummer der nächsten
function cc.tubes(e)
  local r = rec_of(e)
  local ready, soon, at = {}, nil, nil
  for i = 1, C.pods do
    local t = r.ready[i] or 0
    if t <= game.tick then ready[#ready + 1] = i
    elseif not at or t < at then soon, at = i, t end
  end
  if #ready > 0 then return ready, nil, ready[1] end
  return ready, math.ceil((at - game.tick) / 60), soon
end

local function tube_pos(e, i)
  local t = TUBES[(i - 1) % #TUBES + 1]
  return {x = e.position.x + t[1], y = e.position.y + t[2]}
end

-- Planet einer Oberfläche (Hive-Plätze gehören zu ihrem Planeten); nil = kein Planet (Plattform, Arena …)
local function planet_name(name)
  local parent = sites.parent_of(name)
  if parent then return sites.planet_of(parent) end
  return game.planets[name] and name or nil
end

local function has_range(force)
  local t = force.technologies["nh-command-range"]
  return t and t.researched or false
end

-- Reicht die Zentrale bis zu dieser Oberfläche? (nur Entfernung, nicht ob dort ein Einsatz läuft)
local function in_range(e, name)
  if not usable(e) then return false, "center" end
  local s = game.surfaces[name]
  local there = s and s.valid and planet_name(name)
  if not there then return false, "gone" end
  if planet_name(e.surface.name) == there then return true end
  if not has_range(e.force) then return false, "range" end
  if not e.force.is_space_location_unlocked(there) then return false, "locked" end
  return true
end

-- Darf die Zentrale dorthin starten? → bool, Grund (Text nomad-hive.cc-why-<grund>)
function cc.can_reach(e, name)
  local ok, why = in_range(e, name)
  if not ok then return false, why end
  local parent = sites.parent_of(name)
  if parent then
    if sites.is_mother(parent) then return false, "mother" end
    local site = sites.get(parent)
    if not (site and site.founded) or site.destroyed then return false, "closed" end
  end
  return true
end

-- Treibstoff je Kapsel
function cc.fuel_cost(e, name)
  return planet_name(e.surface.name) == planet_name(name) and C.fuel_near or C.fuel_far
end

-- Der eigene Planet (überall, wo kartiert) und offene Plätze, die erreichbar sind; mit Reichweiten-Forschung auch die anderen Planeten selbst
function cc.targets(e)
  local out = {}
  if not usable(e) then return out end
  local force = e.force
  local own = e.surface.name
  if not sites.parent_of(own) and cc.can_reach(e, own) then
    out[1] = {surface = own, label = {"nomad-hive.cc-own-planet", config.loc_name(own)}}
  end
  for _, parent in ipairs(config.SLOTS) do
    local name = sites.location(parent)
    local site = sites.get(parent)
    if site and site.founded and not site.destroyed and (site.ground_op or force.is_space_location_unlocked(name))
      and cc.can_reach(e, name) then
      out[#out + 1] = {surface = name, parent = parent, label = config.loc_name(name)}
    end
  end
  if has_range(force) then
    local planets = {}
    for name in pairs(game.planets) do
      if not name:find("^nh%-") and planet_name(e.surface.name) ~= name and cc.can_reach(e, name) then
        planets[#planets + 1] = name
      end
    end
    table.sort(planets)
    for _, name in ipairs(planets) do out[#out + 1] = {surface = name, label = config.loc_name(name)} end
  end
  return out
end

-- Wer ist auf Einsätzen? {[Oberfläche] = {units = n, players = n, at = Stelle}} – Truppen der Zentralen (auch ohne
-- Kaserne) und Spieler, die dort stehen; wo eine Zentrale steht, nur Truppen, die sie abgesetzt hat.
local function away(force)
  local out, home = {}, {}
  for _, e in pairs(cc.list(force)) do home[e.surface.index] = true end
  local function add(surface, key, at, drop)
    if surface.platform or (home[surface.index] and not drop) or not planet_name(surface.name) then return end
    local a = out[surface.name]
    if not a then
      a = {units = 0, players = 0, at = {x = at.x, y = at.y}}
      out[surface.name] = a
    end
    a[key] = a[key] + 1
    if key == "players" then a.at = {x = at.x, y = at.y} end
  end
  local s = storage.nh_allies or {}
  for _, u in pairs(s.units or {}) do
    local ent = u.entity
    if ent.valid and ent.force == force then
      local b = u.barracks and s.barracks[u.barracks]
      if not b or b.cc then add(ent.surface, "units", ent.position, allies.dropped(u, ent, b)) end
    end
  end
  for _, p in pairs(force.players) do
    local ch = p.character
    if ch and ch.valid then add(ch.surface, "players", ch.position) end
  end
  return out
end
cc.away = away

-- ===== Start =====

-- Boden an der Landestelle erzeugen (sonst gibt es dort nichts zu prüfen) und freien Platz für die Kapsel suchen
local function landing_spot(surface, at, radius)
  if not surface.is_chunk_generated{math.floor(at.x / 32), math.floor(at.y / 32)} then
    surface.request_to_generate_chunks(at, 1)
    surface.force_generate_chunk_requests()
  end
  return surface.find_non_colliding_position("nh-ground-pod", at, radius, 1)
end

-- Kapseln starten: opts = {surface, at, counts = {[Einheit] = n} | all = true, rider = Spieler-Index,
-- spread/scatter/charted (Landezone, allies.send_pods), pods = höchstens so viele, supply = Nachschub, took = Tabelle, bekommt die Zahl je Einheit}.
-- Gibt Truppen, Kapseln, Grund zurück (Grund nur bei 0 Kapseln). Mit rider startet die erste Kapsel auch leer.
function cc.launch(e, opts)
  local surface = opts.surface
  if not (surface and surface.valid and opts.at) then return 0, 0, "gone" end
  local ok, why = cc.can_reach(e, surface.name)
  if not ok then return 0, 0, why end
  if not (opts.all or opts.counts or opts.rider) then return 0, 0, "empty" end
  local at = {x = opts.at.x or opts.at[1], y = opts.at.y or opts.at[2]}
  if not landing_spot(surface, at, 12) then return 0, 0, "spot" end
  local ready = cc.tubes(e)
  if #ready == 0 then return 0, 0, "cooldown" end
  local cost = cc.fuel_cost(e, surface.name)
  local can = math.floor(cc.fuel(e) / cost)
  if can == 0 then return 0, 0, "fuel" end
  can = math.min(can, opts.pods or can)
  while #ready > can do ready[#ready] = nil end
  local r = rec_of(e)
  local n, used, reason = allies.send_pods({
    force = e.force, surface = e.surface, launchers = ready, multi = true, rider = opts.rider,
    from = function(i) return tube_pos(e, i) end,
    fired = function(i)
      r.ready[i] = game.tick + C.cooldown * 60
      burn(e, cost)
    end,
    holds = function(b) return b.entity == e end,
    ctx = function() return {cc = e.unit_number, force = e.force.name, home = e.surface.name, supply = opts.supply} end,
    launched = function(rec)
      if rec.ctx.rider and cc.ride then cc.ride.on_launch(rec, rec.ctx.rider) end
    end,
  }, nil, {ground = surface, at = at, all = opts.all, counts = not opts.all and (opts.counts or {}) or nil,
    spread = opts.spread, scatter = opts.scatter, charted = opts.charted, took = opts.took})
  if used == 0 then return 0, 0, reason or "empty" end
  cc.refresh(e)
  return n, used
end

-- Zentralen, die mit `e` gemeinsam starten können: alle der Force auf demselben Planeten, `e` zuerst
function cc.wing(e)
  local out = {e}
  for _, o in ipairs(cc.list(e.force, e.surface)) do if o ~= e then out[#out + 1] = o end end
  return out
end

-- Mehrere Zentralen gleichzeitig starten (User 2026-12-17: „Massenbelagerung“), opts wie cc.launch; counts gilt für alle
-- zusammen, der Mitflieger sitzt bei der ersten. Ohne opts.spread wächst die Landezone mit der Zahl der Kapseln.
-- Gibt Truppen, Kapseln, Grund zurück (Grund nur bei 0 Kapseln).
local WHY = {limit = 5, spot = 4, cooldown = 3, fuel = 2, empty = 1}
local SOFT = {limit = true, cooldown = true, fuel = true, empty = true}  -- vorübergehend: Nachschub wartet einfach
local function supplied(list)
  for _, e in ipairs(list) do if not rec_of(e).supply then return false end end
  return true
end
function cc.launch_wing(list, opts)
  local left
  if opts.counts then
    left = {}
    for k, v in pairs(opts.counts) do left[k] = v end
  end
  local spread = opts.spread
  if not spread then
    local pods = 0
    for _, e in ipairs(list) do pods = pods + #cc.tubes(e) end
    local r = math.max(7, 2.6 * math.sqrt(pods))
    spread = {x = r, y = r}
  end
  local n, used, why = 0, 0, nil
  for i, e in ipairs(list) do
    if left and not next(left) and not (i == 1 and opts.rider) then break end
    local took = {}
    local a, b, w = cc.launch(e, {surface = opts.surface, at = opts.at, all = opts.all, counts = left,
      rider = i == 1 and opts.rider or nil, spread = spread, scatter = used > 0, charted = opts.charted, took = took})
    n, used = n + a, used + b
    if b == 0 and (not why or (WHY[w] or 9) > (WHY[why] or 9)) then why = w end
    if b == 0 and i == 1 and opts.rider then break end  -- ohne den Mitflieger startet niemand
    for unit, c in pairs(took) do
      if left then left[unit] = left[unit] > c and left[unit] - c or nil end
    end
  end
  -- Landestelle merken (Nachschub), auch wenn gerade nichts starten konnte, der Nachschub aber an ist
  if used > 0 or (supplied(list) and SOFT[why or "empty"] and not opts.rider) then
    local at = {x = opts.at.x or opts.at[1], y = opts.at.y or opts.at[2]}
    local zone = opts.spread or {x = math.max(12, spread.x), y = math.max(12, spread.y)}
    for _, e in ipairs(list) do rec_of(e).last = {surface = opts.surface, at = at, spread = zone} end
  end
  if used == 0 then return 0, 0, why or "empty" end
  return n, used
end

-- ===== Nachschub (User 2026-12-17) =====
-- Ist er an, startet jede volle Kapsel von selbst zur letzten Landestelle. Er endet mit dem Einsatz und wenn der
-- Spieler Truppen von dort zurückruft (sonst flögen die Rückkehrer gleich wieder hin).

-- `name` (Leiste): Landestellen an anderen Orten vergessen; Zentralen ohne Landestelle übernehmen die der anderen
function cc.set_supply(list, on, name)
  local shared
  for _, e in ipairs(list) do
    local r = rec_of(e)
    if r.last and (not r.last.surface.valid or (on and name and r.last.surface.name ~= name)) then r.last = nil end
    shared = shared or r.last
  end
  for _, e in ipairs(list) do
    local r = rec_of(e)
    r.supply, r.wait = on and true or nil, nil
    if on then r.last = r.last or shared end
  end
  for _, e in ipairs(list) do cc.refresh(e) end
end

local function supply_step(e, r)
  local t = r.last
  if not (r.supply and t) then return end
  local over = not t.surface.valid or not cc.can_reach(e, t.surface.name)
  if not over then
    local parent = sites.parent_of(t.surface.name)
    over = parent and sites.finished(sites.get(parent))
  end
  if over then
    r.supply, r.last, r.wait = nil, nil, nil
    storage.nh_cc_over = storage.nh_cc_over or {}
    storage.nh_cc_over[e.force.name] = true  -- eine Meldung für alle Zentralen (cc.tick)
    return
  end
  local inside, taken, cap, kinds = allies.center_info(e)
  local _, load = allies.pod_limits(e.force)
  local weight = 0
  for _, k in ipairs(kinds) do weight = weight + k.count * allies.weight(k.name) end
  -- eine Zentrale, in die nichts mehr passt, schickt auch eine nicht ganz volle Kapsel
  if inside == 0 or (weight < load and taken < cap) then
    r.wait = "troops"
    return
  end
  if #cc.tubes(e) == 0 then
    r.wait = "cooldown"
    return
  end
  local room = allies.room_outside(e.force)
  if room < math.min(inside, load) then
    r.wait = "limit"
    return
  end
  local pods = math.max(1, math.min(math.floor(weight / load), math.floor(room / load)))
  local _, used, why = cc.launch(e, {surface = t.surface, at = t.at, all = true, pods = pods, spread = t.spread,
    scatter = true, charted = true, supply = true})
  r.wait = used == 0 and why or nil
  if why == "fuel" then
    storage.nh_cc_dry = storage.nh_cc_dry or {}
    local last = storage.nh_cc_dry[e.force.name]
    if not last or game.tick - last >= 18000 then
      storage.nh_cc_dry[e.force.name] = game.tick
      config.tell(e.force, {"nomad-hive.cc-supply-dry", gps(e.surface, e.position)})
    end
  end
end

-- „Einsteigen“ an Truppen (allies.order): stehen welche davon an der Nachschub-Landestelle, hört der Nachschub auf
function cc.on_recall(force, surface, units)
  local off = {}
  for _, e in ipairs(cc.list(force)) do
    local r = rec_of(e)
    local t = r.supply and r.last
    if t and t.surface == surface then
      for _, u in ipairs(units) do
        local ent = u.entity
        if u.cc_home and ent.valid and math.abs(ent.position.x - t.at.x) < 200 and math.abs(ent.position.y - t.at.y) < 200 then
          off[#off + 1] = e
          break
        end
      end
    end
  end
  if #off == 0 then return end
  local at = rec_of(off[1]).last.at
  cc.set_supply(off, false)
  config.tell(force, {"nomad-hive.cc-supply-recall", gps(surface, at)})
end

-- Stand als Text für das Fenster
local function supply_text(e)
  local r = rec_of(e)
  if not r.supply then return {"nomad-hive.cc-supply-off"} end
  local t = r.last
  if not (t and t.surface.valid) then return {"nomad-hive.cc-supply-pick"} end
  local where = {"", config.loc_name(t.surface.name), string.format(" (%d, %d)", t.at.x, t.at.y)}
  return {"", {"nomad-hive.cc-supply-to", where}, " ", r.wait and {"nomad-hive.cc-supply-wait-" .. r.wait} or ""}
end

-- Leere Kapsel schicken, mit der Gestrandete heimkommen → bool, Grund, Sekunden bis zum Start.
-- Bezahlt die billigste Zentrale in Reichweite mit genug Treibstoff ("fuel"). Gibt es keine, kommt nach
-- COMMAND_CENTER.emergency Sekunden eine kostenlose Notkapsel ("emergency") – so sitzt nie jemand fest (User
-- 2026-12-14), auch ohne Zentrale. Je Force und Ort nur eine gerufene Kapsel zugleich ("coming").
function cc.call_pod(force, surface, at, player_index)
  if not (force and surface and surface.valid and at) or not planet_name(surface.name) then return false, "gone" end
  for _, r in pairs(storage.nh_drop_pods or {}) do
    if r.kind == "ground" and r.ctx.called and r.ctx.force == force.name and r.surface == surface and not r.open then
      return false, "coming", math.max(0, math.ceil((r.start - game.tick) / 60))
    end
  end
  at = {x = at.x or at[1], y = at.y or at[2]}
  local spot = landing_spot(surface, {x = at.x + 4, y = at.y}, 40) or at
  local best, cost
  for _, e in ipairs(cc.list(force)) do
    -- eine auf dem Einsatz-Ort gebaute Zentrale bringt niemanden nach Hause
    if in_range(e, surface.name) and not (e.surface == surface and sites.parent_of(surface.name)) then
      local c = cc.fuel_cost(e, surface.name)
      if cc.fuel(e) >= c and (not cost or c < cost) then best, cost = e, c end
    end
  end
  local rec = {kind = "ground", surface = surface, at = {x = spot.x, y = spot.y}, units = {}, high = true,
    ctx = {cc = 0, force = force.name, called = true}}
  local why = "emergency"
  if best then
    why = "fuel"
    local _, wait, tube = cc.tubes(best)
    rec.delay = (wait or 0) * 60
    rec.from_surface, rec.from = best.surface, tube_pos(best, tube)
    rec.ctx.cc, rec.ctx.home = best.unit_number, best.surface.name
    burn(best, cost)
    rec_of(best).ready[tube] = game.tick + rec.delay + C.cooldown * 60
  else
    rec.delay = C.emergency * 60
    local any = cc.list(force)[1]
    if any then rec.ctx.cc, rec.ctx.home = any.unit_number, any.surface.name end
  end
  droppods.launch(rec)
  local sec = math.ceil(rec.delay / 60)
  config.tell(force, {"nomad-hive.cc-called-" .. why, gps(surface, spot), sec})
  if best then cc.refresh(best) end
  return true, why, sec
end

-- „Einsteigen“ an Truppen `u` ohne Kaserne und ohne Kapsel: Wer per Kapsel einer Zentrale kam (u.cc_home = Planet des
-- Starts), die es nicht mehr gibt, oder auf einem Hive-Platz steht, während es gar keine Zentrale gibt, für den fordert
-- der Befehl selbst eine Kapsel an; danach noch einmal „Einsteigen“.
function cc.rescue(u, ent)
  local away = u.cc_home and u.cc_home ~= ent.surface.name
  if away or (sites.parent_of(ent.surface.name) and #cc.list(ent.force) == 0) then
    cc.call_pod(ent.force, ent.surface, ent.position)
  end
end

-- Zentrale gebaut oder geklont: anmelden, Brenner füllen
function cc.on_built(event)
  local e = event.entity or event.destination
  if usable(e) then
    rec_of(e)
    keep_burning(e)
  end
end

-- Forces zusammengelegt: Kapseln und Zentralen merken sich die Force als Namen
function cc.on_forces_merged(event)
  local from, to = event.source_name, event.destination.name
  for _, p in pairs(storage.nh_ground_pods or {}) do if p.force == from then p.force = to end end
  for _, r in pairs(storage.nh_drop_pods or {}) do if r.ctx and r.ctx.force == from then r.ctx.force = to end end
  for _, b in pairs(storage.nh_allies and storage.nh_allies.barracks or {}) do
    if b.cc and b.cc.force == from then b.cc.force = to end
  end
end

-- ===== Landung und Rückflug (Rückrufe aus allies.lua) =====

function cc.on_landed(rec, at)
  if rec.ctx.rider and cc.ride then cc.ride.on_landed(rec, at) end
  -- neue Kapsel da: „keine Kapsel“ darf wieder gemeldet werden
  for _, u in pairs(storage.nh_allies and storage.nh_allies.units or {}) do
    if u.no_pod_told and u.entity.valid and u.entity.surface == rec.surface then u.no_pod_told = nil end
  end
end

function cc.on_lost(rec)
  if rec.ctx.rider and cc.ride then cc.ride.on_lost(rec) end
end

-- Gelandete Kapsel zerstört, Mitflieger saßen schon drin (optionaler Rückruf, nicht im Bauplan)
function cc.on_pod_destroyed(pod)
  if pod.riders and #pod.riders > 0 and cc.ride and cc.ride.on_pod_destroyed then cc.ride.on_pod_destroyed(pod) end
end

-- Heimatplanet ohne Zentrale: Oberfläche, von der gestartet wurde (Hive-Platz → sein Planet), sonst Nauvis
local function home_spot(force, home)
  local name = home and planet_name(home) or "nauvis"
  local surface = game.surfaces[name] or game.surfaces["nauvis"] or game.surfaces[1]
  local p = force.get_spawn_position(surface)
  local q = surface.find_non_colliding_position("nh-ground-pod", p, 60, 1) or p
  return surface, {x = q.x, y = q.y}
end

-- Zielzentrale eines Rückflugs: die eigene, sonst auf der Start-Oberfläche, sonst am gleichen Planeten, sonst
-- irgendeine. Auf derselben Oberfläche nur, wenn die Kapsel auch dort gestartet ist (Abwurf am eigenen Planeten).
local function return_center(force, pod)
  local best, bs
  local planet = planet_name(pod.entity.surface.name)
  for _, e in ipairs(cc.list(force)) do
    if e.surface ~= pod.entity.surface or pod.home == e.surface.name then
      local score = e.unit_number == pod.cc and 4 or e.surface.name == pod.home and 3
        or planet_name(e.surface.name) == planet and 2 or 1
      if not bs or score > bs then best, bs = e, score end
    end
  end
  return best
end

-- Kapsel `id` (storage.nh_ground_pods) mit Insassen heimschicken
function cc.return_pod(id, pod)
  local force = game.forces[pod.force]
  local e = pod.entity
  if not (force and e.valid) then return end
  local dest = return_center(force, pod)
  local surface, at
  if dest then
    surface, at = dest.surface, {x = dest.position.x, y = dest.position.y + 6}
  else
    surface, at = home_spot(force, pod.home or e.surface.name)
  end
  local inside, riders = pod.inside or {}, pod.riders or {}
  droppods.launch{kind = "cc-return", surface = surface, at = at, units = inside, high = true,
    from_surface = e.surface, from = {x = e.position.x, y = e.position.y},
    ctx = {cc = dest and dest.unit_number, force = pod.force, riders = riders, home = pod.home}}
  -- Meldungen sammeln: eine ganze Belagerung kehrt mit Dutzenden Kapseln zurück
  storage.nh_cc_back = storage.nh_cc_back or {}
  local k = pod.force .. "/" .. surface.name
  local m = storage.nh_cc_back[k] or {force = pod.force, n = 0, first = game.tick}
  m.n, m.last, m.at = m.n + #inside + #riders, game.tick, gps(surface, at)
  storage.nh_cc_back[k] = m
  storage.nh_ground_pods[id] = nil
  e.destroy()
end

local function riders_home(rec, surface, at)
  if rec.riders_out then return end
  rec.riders_out = true
  for _, index in pairs(rec.ctx.riders or {}) do
    if cc.ride then
      local p = surface.find_non_colliding_position("character", {at.x, at.y + 2}, 30, 0.5) or at
      cc.ride.on_returned(index, surface, {x = p.x, y = p.y})
    end
  end
end

droppods.handlers["cc-return"] = {
  landed = function(rec, at)
    riders_home(rec, rec.surface, at)
    return false
  end,
  spawn = function(rec, x, pos) allies.arrive(rec, x, pos) end,
  lost = function(rec, x) allies.arrive(rec, x, nil) end,
  gone = function(rec)
    local force = game.forces[rec.ctx.force]
    if force then riders_home(rec, home_spot(force, rec.ctx.home)) end
  end,
}

-- ===== Fenster neben dem Treibstoff-Inventar =====

local function unit_name(unit)
  local p = prototypes.entity[unit]
  return p and p.localised_name or unit
end

-- Bereite Rampen aller Zentralen aus `list`, Sekunden bis zur nächsten (nil, wenn eine bereit ist)
local function tubes_of(list)
  local n, soon = 0, nil
  for _, e in ipairs(list) do
    local ready, wait = cc.tubes(e)
    n = n + #ready
    if wait then soon = math.min(soon or wait, wait) end
  end
  return n, n == 0 and soon or nil
end

local function tube_text(list)
  local n, wait = tubes_of(list)
  if wait then return {"nomad-hive.cc-tubes-wait", C.pods * #list, wait} end
  return {"nomad-hive.cc-tubes", n, C.pods * #list}
end

local function heading(flow, caption)
  flow.add{type = "label", caption = caption, style = "caption_label"}
end

local function hint(flow, caption)
  local l = flow.add{type = "label", caption = caption}
  l.style.single_line = false
  l.style.maximal_width = 400
  l.style.font_color = GREY
  return l
end

-- Orte für das Fenster: offene Ziele, dazu Orte, an denen noch jemand steht (auch nach dem Ende eines Einsatzes)
local function places(e)
  local list, seen = cc.targets(e), {}
  local gone = away(e.force)
  for _, t in ipairs(list) do
    seen[t.surface] = true
    t.away, t.open = gone[t.surface], true
  end
  local rest = {}
  for name in pairs(gone) do if not seen[name] then rest[#rest + 1] = name end end
  table.sort(rest)
  for _, name in ipairs(rest) do
    list[#list + 1] = {surface = name, parent = sites.parent_of(name), label = config.loc_name(name), away = gone[name]}
  end
  return list
end

-- Was das Fenster zeigt, als Text: neu gebaut wird nur bei Änderung (sonst verlören Abschnitte anderer Teile ihre Eingaben)
local function signature(e, list, near)
  local inside, taken, cap, kinds, out = allies.center_info(e)
  local s = {inside, taken, cap, out, cc.fuel(e), tostring(rec_of(e).supply)}
  for _, k in ipairs(kinds) do s[#s + 1] = k.name .. k.count end
  for _, k in ipairs(near) do s[#s + 1] = "~" .. k.name .. k.count end
  for _, t in ipairs(list) do
    s[#s + 1] = t.surface .. (t.open and "+" or "-") .. (t.away and t.away.units .. "/" .. t.away.players or "")
  end
  return table.concat(s, "|")
end

local function kind_row(flow, kinds, action, tip)
  local row = flow.add{type = "table", column_count = 8}
  row.style.horizontal_spacing = 2
  for _, k in ipairs(kinds) do
    row.add{type = "sprite-button", style = "slot_button", sprite = "entity/" .. k.name, number = k.count,
      tooltip = {"", unit_name(k.name), "\n", {tip}}, tags = {nh = action, unit = k.name}}
  end
end

local function fill_panel(player, panel, e)
  local list, near = places(e), allies.center_nearby(e)
  panel.tags = {sig = signature(e, list, near), cc = e.unit_number}
  local pane = panel.nh_pane
  pane.clear()
  local body = pane.add{type = "flow", name = "nh_body", direction = "vertical"}
  body.style.vertical_spacing = 6
  local inside, _, cap, kinds, out = allies.center_info(e)

  heading(body, {"nomad-hive.cc-troops", inside, cap, out})
  if #kinds > 0 then kind_row(body, kinds, "cc_unload", "nomad-hive.cc-unload-tooltip")
  else hint(body, {"nomad-hive.cc-none-inside"}) end
  if #near > 0 then
    body.add{type = "label", caption = {"nomad-hive.cc-nearby"}}
    kind_row(body, near, "cc_fetch", "nomad-hive.cc-fetch-tooltip")
  end
  local row = body.add{type = "flow", direction = "horizontal"}
  row.add{type = "button", caption = {"nomad-hive.cc-fetch-all"}, tags = {nh = "cc_fetch"},
    tooltip = {"nomad-hive.cc-fetch-all-tooltip", C.fetch_radius}}
  row.add{type = "button", caption = {"nomad-hive.cc-unload-all"}, tags = {nh = "cc_unload"},
    tooltip = {"nomad-hive.cc-unload-all-tooltip"}, enabled = inside > 0}

  body.add{type = "line"}
  heading(body, {"nomad-hive.cc-fuel", cc.fuel(e)})
  body.add{type = "label", name = "nh_tubes", caption = tube_text({e})}
  hint(body, {"nomad-hive.cc-fuel-hint", C.fuel_near, C.fuel_far})

  body.add{type = "line"}
  local sup = body.add{type = "flow", name = "nh_sup", direction = "horizontal"}
  sup.style.vertical_align = "center"
  sup.add{type = "button", caption = {"nomad-hive.cc-supply"}, toggled = rec_of(e).supply or false,
    tooltip = {"nomad-hive.cc-supply-tooltip"}, tags = {nh = "cc_supply"}}
  local l = sup.add{type = "label", name = "nh_supply", caption = supply_text(e)}
  l.style.single_line = false
  l.style.maximal_width = 290

  body.add{type = "line"}
  heading(body, {"nomad-hive.cc-targets"})
  if #list == 0 then hint(body, {"nomad-hive.cc-no-targets"}) end
  for _, t in ipairs(list) do
    local box = body.add{type = "frame", style = "bordered_frame", direction = "vertical"}
    local top = box.add{type = "flow", direction = "horizontal"}
    top.style.vertical_align = "center"
    top.add{type = "label", caption = t.label, style = "caption_label"}
    local push = top.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    if t.open then
      top.add{type = "label", caption = {"nomad-hive.cc-cost", cc.fuel_cost(e, t.surface)}}
      top.add{type = "button", caption = {"nomad-hive.cc-go"}, tooltip = {"nomad-hive.cc-go-tooltip"},
        style = "green_button", tags = {nh = "cc_go", surface = t.surface}}
    end
    if t.away then
      local low = box.add{type = "flow", direction = "horizontal"}
      low.style.vertical_align = "center"
      low.add{type = "label", caption = {"nomad-hive.cc-away", t.away.units, t.away.players}}
      low.add{type = "button", caption = {"nomad-hive.cc-call"},
        tooltip = {"nomad-hive.cc-call-tooltip", cc.fuel_cost(e, t.surface), C.emergency},
        tags = {nh = "cc_call", surface = t.surface}}
    end
  end
  for _, section in ipairs(cc.sections) do
    body.add{type = "line"}
    section(player, e, body.add{type = "flow", direction = "vertical"})
  end
end

local function opened_center(player)
  local o = player.opened
  if o and o.object_name == "LuaEntity" and usable(o) then return o end
end

-- Ohne Rezept zeigt das Spiel die Rezept-Auswahl, sonst das Maschinen-Fenster: eigener Anker je Fenster
local function anchor_type(e)
  local t = defines.relative_gui_type
  return e.get_recipe() and t.assembling_machine_gui or t.assembling_machine_select_recipe_gui
end

local function open_panel(player, e)
  local panel = player.gui.relative[PANEL]
  if panel then panel.destroy() end
  panel = player.gui.relative.add{type = "frame", name = PANEL, direction = "vertical", caption = {"nomad-hive.cc-title"},
    anchor = {gui = anchor_type(e), position = defines.relative_gui_position.right,
      names = {cc.NAME}}}
  local pane = panel.add{type = "scroll-pane", name = "nh_pane", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space"}
  pane.style.maximal_height = math.max(300, math.floor(player.display_resolution.height / player.display_scale) - 160)
  pane.style.minimal_width = 440
  fill_panel(player, panel, e)
end

function cc.on_gui_opened(event)
  local e = event.entity
  local player = game.get_player(event.player_index)
  if player and usable(e) and e.force == player.force then
    rec_of(e)
    open_panel(player, e)
  end
end

-- Offene Fenster dieser Zentrale neu bauen
function cc.refresh(e)
  if not usable(e) then return end
  for _, player in pairs(e.force.connected_players) do
    local panel = player.gui.relative[PANEL]
    if panel and opened_center(player) == e then fill_panel(player, panel, e) end
  end
end

-- ===== Leiste über der Zielansicht =====

local function ui()
  storage.nh_cc_ui = storage.nh_cc_ui or {}
  return storage.nh_cc_ui
end

local function say(player, text, good)
  player.create_local_flying_text{text = text, create_at_cursor = true, time_to_live = 180,
    color = good and {r = 0.4, g = 0.9, b = 1} or {r = 1, g = 0.6, b = 0.3}}
end

-- Zentralen, für die die Leiste gilt: die geöffnete oder alle des Planeten
local function bar_list(st) return st.wing and cc.wing(st.cc) or {st.cc} end

local function bar_status(st)
  local list, fuel = bar_list(st), 0
  for _, e in ipairs(list) do fuel = fuel + cc.fuel(e) end
  return {"", tube_text(list), "   ", {"nomad-hive.cc-bar-fuel", fuel, cc.fuel_cost(st.cc, st.surface)}}
end

-- Truppen darin zusammen: Zahl, {{name, count}} je Art
local function bar_troops(st)
  local total, by, kinds = 0, {}, {}
  for _, e in ipairs(bar_list(st)) do
    local inside, _, _, list = allies.center_info(e)
    total = total + inside
    for _, k in ipairs(list) do
      if not by[k.name] then
        by[k.name] = {name = k.name, count = 0}
        kinds[#kinds + 1] = by[k.name]
      end
      by[k.name].count = by[k.name].count + k.count
    end
  end
  table.sort(kinds, function(a, b) return a.name < b.name end)
  return total, kinds
end

local function armed(player)
  return cc.ride and cc.ride.armed and cc.ride.armed(player.index) or false
end

local function holds_tool(player)
  local cs = player.cursor_stack
  return cs and cs.valid_for_read and cs.name == cc.TOOL or false
end

local function close_bar(player)
  local f = player.gui.screen[BAR]
  if f then f.destroy() end
  ui()[player.index] = nil
  if holds_tool(player) then player.clear_cursor() end
end

local function build_bar(player)
  local st = ui()[player.index]
  local old = player.gui.screen[BAR]
  local loc = old and old.location
  if old then old.destroy() end
  if not (st and usable(st.cc)) then return end
  local inside, kinds = bar_troops(st)
  local frame = player.gui.screen.add{type = "frame", name = BAR, direction = "vertical"}
  frame.style.padding = 4
  if loc then
    frame.location = loc
  else
    local res, scale = player.display_resolution, player.display_scale
    frame.location = {x = math.floor(res.width / 2 - 240 * scale), y = math.floor(56 * scale)}
  end
  local head = frame.add{type = "flow", name = "nh_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 8
  head.drag_target = frame
  head.add{type = "sprite", sprite = "entity/" .. cc.NAME}
  head.add{type = "label", style = "caption_label", caption = {"nomad-hive.cc-bar-title", config.loc_name(st.surface)}}
  head.add{type = "label", name = "nh_status", caption = bar_status(st)}
  local push = head.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  push.style.minimal_width = 8
  head.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"nomad-hive.cc-bar-close"}, tags = {nh = "cc_bar_close"}}
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 4
  row.style.vertical_align = "center"
  local centers = #cc.wing(st.cc)
  if centers > 1 then
    row.add{type = "button", caption = {"nomad-hive.cc-bar-wing", centers}, toggled = st.wing or false,
      tooltip = {"nomad-hive.cc-bar-wing-tooltip", config.loc_name(st.cc.surface.name)}, tags = {nh = "cc_bar_wing"}}
  end
  row.add{type = "button", caption = {"nomad-hive.cc-bar-all", inside}, toggled = st.all,
    tooltip = {"nomad-hive.cc-bar-all-tooltip"}, tags = {nh = "cc_bar_all"}}
  for _, k in ipairs(kinds) do
    local n = math.min(st.counts[k.name] or 0, k.count)
    st.counts[k.name] = n > 0 and n or nil
    row.add{type = "sprite-button", style = not st.all and n > 0 and "yellow_slot_button" or "slot_button",
      sprite = "entity/" .. k.name, number = st.all and k.count or n,
      tooltip = {"nomad-hive.cc-bar-kind-tooltip", unit_name(k.name), k.count}, tags = {nh = "cc_bar_kind", unit = k.name}}
  end
  row.add{type = "button", caption = {"nomad-hive.cc-supply"}, toggled = supplied(bar_list(st)),
    tooltip = {"nomad-hive.cc-supply-tooltip"}, tags = {nh = "cc_bar_supply"}}
  if armed(player) then row.add{type = "label", style = "caption_label", caption = {"nomad-hive.cc-bar-rider"}} end
  frame.add{type = "label", caption = {"nomad-hive.cc-bar-hint"}}.style.font_color = GREY
  st.inside, st.centers, st.supply = inside, centers, supplied(bar_list(st))
end

local function give_tool(player)
  if player.clear_cursor() and player.cursor_stack then player.cursor_stack.set_stack{name = cc.TOOL} end
end

-- Stelle, auf die die Zielansicht schaut: eigene Leute, sonst das kartierte Landefeld
local function view_spot(e, name, gone)
  local force = e.force
  if gone[name] then return gone[name].at end
  if name == e.surface.name then return e.position end
  local parent = sites.parent_of(name)
  local site = parent and sites.get(parent)
  local surface = game.surfaces[name]
  if site then
    local c = site.landing_patch
    if not (c and force.is_chunk_charted(surface, {math.floor(c.x / 32), math.floor(c.y / 32)})) then
      c = sites.chart_landing(force, parent) or c
    end
    if c then return {x = c.x, y = c.y} end
  end
  return force.get_spawn_position(surface)
end

-- Zielansicht mit Leiste öffnen
function cc.open_view(player, e, name)
  local ok, why = cc.can_reach(e, name)
  if not ok then
    say(player, {"nomad-hive.cc-why-" .. why})
    return false
  end
  local pos = view_spot(e, name, away(player.force))
  player.opened = nil
  player.set_controller{type = defines.controllers.remote, surface = game.surfaces[name], position = pos}
  ui()[player.index] = {cc = e, surface = name, all = true, counts = {},
    wing = storage.nh_cc_wing and storage.nh_cc_wing[player.index] or nil}
  build_bar(player)
  give_tool(player)
  return true
end

-- Klick auf eine Truppenart: +1/−1 (rechts), Umschalt 5, Strg alle/keine
local function bar_kind(st, unit, event)
  local back = event.button == defines.mouse_button_type.right
  local step = event.shift and 5 or 1
  local _, kinds = bar_troops(st)
  for _, k in ipairs(kinds) do
    if k.name == unit then
      if st.all then st.all, st.counts = false, {} end
      local n = (st.counts[unit] or 0) + (back and -step or step)
      if event.control then n = back and 0 or k.count end
      n = math.max(0, math.min(k.count, n))
      st.counts[unit] = n > 0 and n or nil
    end
  end
end

local PANEL_ACTS = {cc_fetch = true, cc_unload = true, cc_go = true, cc_call = true, cc_supply = true}
function cc.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  local act = tags and tags.nh
  if not act then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if act == "cc_bar_close" then
    close_bar(player)
    return true
  elseif act == "cc_bar_all" or act == "cc_bar_kind" or act == "cc_bar_wing" or act == "cc_bar_supply" then
    local st = ui()[player.index]
    if not (st and usable(st.cc)) then
      close_bar(player)
      return true
    end
    if act == "cc_bar_wing" then
      st.wing = not st.wing or nil
      storage.nh_cc_wing = storage.nh_cc_wing or {}
      storage.nh_cc_wing[player.index] = st.wing
    elseif act == "cc_bar_supply" then
      local list = bar_list(st)
      local on = not supplied(list)
      cc.set_supply(list, on, st.surface)
      if on then say(player, {rec_of(st.cc).last and "nomad-hive.cc-supply-last" or "nomad-hive.cc-supply-click"}, true) end
    elseif act == "cc_bar_all" then st.all = not st.all else bar_kind(st, tags.unit, event) end
    build_bar(player)
    give_tool(player)
    return true
  end
  if not PANEL_ACTS[act] then return false end
  local e = opened_center(player)
  if not (e and e.force == player.force) then return true end
  if act == "cc_fetch" then
    local n = allies.center_fetch(e, tags.unit, tags.unit and not event.shift and 1 or nil)
    say(player, n > 0 and {"nomad-hive.cc-fetched", n} or {"nomad-hive.cc-fetch-none"}, n > 0)
    cc.refresh(e)
  elseif act == "cc_unload" then
    local n, why = allies.center_unload(e, tags.unit, tags.unit and not event.shift and 1 or nil)
    if n == 0 then
      say(player, why == "limit" and {"nomad-hive.cc-why-limit", config.troop_limit()} or {"nomad-hive.cc-why-space"})
    end
    cc.refresh(e)
  elseif act == "cc_supply" then
    cc.set_supply({e}, not rec_of(e).supply)
  elseif act == "cc_go" then
    cc.open_view(player, e, tags.surface)
  elseif act == "cc_call" then
    local a = away(player.force)[tags.surface]
    if a then
      local ok, why = cc.call_pod(player.force, game.surfaces[tags.surface], a.at, player.index)
      if not ok then say(player, {"nomad-hive.cc-why-" .. why}) end
    end
  end
  return true
end

-- Landestelle angeklickt (control.lua, beide Auswahl-Arten). true = erledigt.
function cc.on_selected(event)
  if event.item ~= cc.TOOL then return false end
  local player = game.get_player(event.player_index)
  local st = player and ui()[player.index]
  if not st then return true end
  local e, surface = st.cc, event.surface
  if not (usable(e) and e.force == player.force) then
    close_bar(player)
    return true
  end
  if surface.name ~= st.surface then
    say(player, {"nomad-hive.cc-not-here", config.loc_name(st.surface)})
    return true
  end
  local a = event.area
  local at = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  if not player.force.is_chunk_charted(surface, {math.floor(at.x / 32), math.floor(at.y / 32)}) then
    say(player, {"nomad-hive.cc-why-uncharted"})
    return true
  end
  -- aufgezogene Fläche = Landezone, Klick = genau dort
  local w, h = (a.right_bottom.x - a.left_top.x) / 2, (a.right_bottom.y - a.left_top.y) / 2
  local spread = math.max(w, h) >= 3 and {x = math.min(w, C.zone), y = math.min(h, C.zone)} or nil
  local rider = armed(player) and player.index or nil
  -- Leiste vor dem Start schließen, wenn der Spieler mitfliegt: on_launch (Teil B) wechselt seine Ansicht
  local keep = st
  if rider then close_bar(player) end
  local list = bar_list(st)
  local n, used, why = cc.launch_wing(list, {surface = surface, at = at, all = st.all,
    counts = not st.all and st.counts or nil, rider = rider, spread = spread, charted = true})
  if used == 0 and not rider and supplied(list) and SOFT[why] then
    say(player, {"nomad-hive.cc-supply-set"}, true)
    return true
  end
  if used == 0 then
    local _, wait = tubes_of(list)
    say(player, {"nomad-hive.cc-why-" .. why, why == "limit" and config.troop_limit() or wait or 0})
    if rider then
      ui()[player.index] = keep
      build_bar(player)
      give_tool(player)
    end
    return true
  end
  config.tell(player.force, {"nomad-hive.cc-launched-chat", n, used, gps(surface, at)})
  if not rider then
    say(player, {"nomad-hive.cc-launched", n, used}, true)
    build_bar(player)
  end
  return true
end

-- ===== Jede Sekunde =====

-- Sicht um Truppen und Kapseln der Zentralen auf Einsätzen (ohne Schiff und Satellit sähe man sonst nichts)
local function chart_ops()
  local seen = {}
  local function look(ent)
    local p = ent.position
    local x, y = math.floor(p.x / 32), math.floor(p.y / 32)
    local k = ent.force.index .. ":" .. ent.surface.index .. ":" .. x .. ":" .. y
    if seen[k] then return end
    seen[k] = true
    ent.force.chart(ent.surface, {{x * 32 - 32, y * 32 - 32}, {x * 32 + 63, y * 32 + 63}})
  end
  local s = storage.nh_allies or {}
  for _, u in pairs(s.units or {}) do
    local ent = u.entity
    if ent.valid then
      local b = u.barracks and s.barracks[u.barracks]
      if b and b.cc and b.entity.valid and (b.entity.surface ~= ent.surface or allies.dropped(u, ent, b)) then look(ent) end
    end
  end
  for _, p in pairs(storage.nh_ground_pods or {}) do
    if p.cc and p.entity.valid then look(p.entity) end
  end
end

-- Leere Kapseln auf erledigten Plätzen wegräumen, wenn niemand mehr dort ist (sie hielten sonst den Platz besetzt)
-- Am eigenen Planeten: eine Kapsel verschwindet, wenn TIDY Ticks lang keine ihrer Truppen mehr draußen und keine
-- Figur in der Nähe ist (sie lässt sich nicht abbauen).
local TIDY = 3600
local function unused(id, p)
  local e = p.entity
  if p.home ~= e.surface.name then return false end
  for _, u in pairs(storage.nh_allies and storage.nh_allies.units or {}) do
    local ent = u.entity
    if ent.valid and (u.pod == id or (u.cc_home == p.home and ent.surface == e.surface
      and math.abs(ent.position.x - e.position.x) + math.abs(ent.position.y - e.position.y) < 200)) then
      p.free_since = nil
      return false
    end
  end
  if e.surface.count_entities_filtered{type = "character", force = e.force, position = e.position, radius = 200,
    limit = 1} > 0 then
    p.free_since = nil
    return false
  end
  p.free_since = p.free_since or game.tick
  return game.tick - p.free_since >= TIDY
end

-- Nachschub-Kapsel, deren Trupp gefallen ist, während eine andere Kapsel in der Nähe steht (sonst füllte eine lange
-- Belagerung das Landefeld mit leeren Kapseln)
local function spent(id, p, crew)
  local e = p.entity
  local near = false
  if p.supply and not crew[id] then
    for other, q in pairs(storage.nh_ground_pods) do
      local o = q.entity
      if other ~= id and q.cc and o.valid and o.surface == e.surface and o.force == e.force
        and math.abs(o.position.x - e.position.x) + math.abs(o.position.y - e.position.y) < 200 then
        near = true
        break
      end
    end
  end
  if not near or e.surface.count_entities_filtered{type = "character", force = e.force, position = e.position, radius = 30,
    limit = 1} > 0 then
    p.spent_since = nil
    return false
  end
  p.spent_since = p.spent_since or game.tick
  return game.tick - p.spent_since >= TIDY
end

local function tidy_pods()
  local gone, crew = {}, {}
  for _, u in pairs(storage.nh_allies and storage.nh_allies.units or {}) do
    if u.pod and u.entity.valid then crew[u.pod] = true end
  end
  for id, p in pairs(storage.nh_ground_pods or {}) do
    local e = p.entity
    if p.cc and e.valid and #(p.inside or {}) == 0 and #(p.riders or {}) == 0 then
      local parent = sites.parent_of(e.surface.name)
      local site = parent and sites.get(parent)
      if (not parent and unused(id, p)) or spent(id, p, crew) then
        storage.nh_ground_pods[id] = nil
        e.destroy()
      elseif site and sites.finished(site) then
        local f = e.force
        gone[f.index] = gone[f.index] or away(f)
        local here = gone[f.index][e.surface.name] ~= nil
        for _, pl in pairs(f.players) do here = here or pl.physical_surface == e.surface end
        if not here then
          storage.nh_ground_pods[id] = nil
          e.destroy()
        end
      end
    end
  end
end

function cc.tick(tick)
  for k, m in pairs(storage.nh_cc_back or {}) do
    if tick - m.last >= 180 or tick - m.first >= 1200 then
      storage.nh_cc_back[k] = nil
      if game.forces[m.force] then config.tell(game.forces[m.force], {"nomad-hive.cc-pod-return", m.n, m.at}) end
    end
  end
  for id in pairs(storage.nh_cc or {}) do
    local b = storage.nh_allies and storage.nh_allies.barracks and storage.nh_allies.barracks[id]
    if not (b and b.entity.valid) then
      storage.nh_cc[id] = nil
    else
      keep_burning(b.entity)
      if usable(b.entity) then supply_step(b.entity, storage.nh_cc[id]) end
    end
  end
  for name in pairs(storage.nh_cc_over or {}) do
    if game.forces[name] then config.tell(game.forces[name], {"nomad-hive.cc-supply-over"}) end
  end
  storage.nh_cc_over = nil
  for index, st in pairs(storage.nh_cc_ui or {}) do
    local player = game.get_player(index)
    local frame = player and player.gui.screen[BAR]
    if not player then
      storage.nh_cc_ui[index] = nil
    elseif not (player.connected and frame and usable(st.cc) and cc.can_reach(st.cc, st.surface)
      and player.controller_type == defines.controllers.remote
      and player.surface.name == st.surface) then
      close_bar(player)
    elseif (bar_troops(st)) ~= st.inside or #cc.wing(st.cc) ~= st.centers
      or supplied(bar_list(st)) ~= st.supply then
      build_bar(player)
    else
      frame.nh_head.nh_status.caption = bar_status(st)
    end
  end
  for _, player in pairs(game.connected_players) do
    local panel = player.gui.relative[PANEL]
    if panel then
      local e = opened_center(player)
      if not e then
        panel.destroy()
      elseif panel.anchor.gui ~= anchor_type(e) then
        open_panel(player, e)
      elseif panel.tags.cc ~= e.unit_number or panel.tags.sig ~= signature(e, places(e), allies.center_nearby(e)) then
        fill_panel(player, panel, e)
      else
        panel.nh_pane.nh_body.nh_tubes.caption = tube_text({e})
        panel.nh_pane.nh_body.nh_sup.nh_supply.caption = supply_text(e)
      end
    end
  end
  if tick % 300 == 0 then
    chart_ops()
    tidy_pods()
  end
end

-- ===== Tests (Remotes in control.lua) =====

function cc.launch_any(force, surface, at, counts, rider)
  local why = "center"
  for _, e in ipairs(cc.list(force)) do
    local n, used, w = cc.launch(e, {surface = surface, at = at, counts = counts, all = counts == nil, rider = rider})
    if used > 0 then return n, used end
    why = w
  end
  return 0, 0, why
end

function cc.launch_all(force, surface, at, counts, spread)
  return cc.launch_wing(cc.list(force), {surface = surface, at = at, counts = counts, all = counts == nil, spread = spread})
end

-- `fuel` = Treibstoff dazu (Standard 20)
function cc.fill(force, item, n, fuel)
  local added = 0
  for _, e in ipairs(cc.list(force)) do
    rec_of(e)
    added = added + allies.center_fill(e, item, n)
    if fuel ~= 0 then e.insert{name = C.fuel, count = fuel or 20} end
  end
  return added
end

function cc.status(force)
  local out = {centers = {}, pods = {}, flying = {}}
  for _, e in ipairs(cc.list(force)) do
    local inside, taken, cap, kinds, outside = allies.center_info(e)
    local ready, wait = cc.tubes(e)
    local targets = {}
    for _, t in ipairs(cc.targets(e)) do targets[#targets + 1] = t.surface end
    out.centers[#out.centers + 1] = {unit_number = e.unit_number, surface = e.surface.name, position = e.position,
      inside = inside, taken = taken, cap = cap, out = outside, kinds = kinds, fuel = cc.fuel(e), ready = #ready, wait = wait,
      supply = rec_of(e).supply, supply_wait = rec_of(e).wait, last = rec_of(e).last and rec_of(e).last.at,
      targets = targets}
  end
  for id, p in pairs(storage.nh_ground_pods or {}) do
    if p.cc and p.force == force.name then
      local ok = p.entity.valid
      out.pods[#out.pods + 1] = {id = id, cc = p.cc, surface = ok and p.entity.surface.name, inside = #(p.inside or {}),
        riders = #(p.riders or {}), supply = p.supply, position = ok and p.entity.position}
    end
  end
  for _, r in pairs(storage.nh_drop_pods or {}) do
    if r.ctx and r.ctx.cc and r.ctx.force == force.name then
      out.flying[#out.flying + 1] = {kind = r.kind, surface = r.surface.valid and r.surface.name, units = #r.units,
        start = r.start}
    end
  end
  return out
end

return cc
