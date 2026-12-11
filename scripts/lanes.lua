-- Schusslinien (User, 2026-12-05): „für jedes Geschütz eine Linie ziehen und sie greifen dann von dort an – außer
-- von Süden“, „die Schusslinien sollen beim Gegner sein, und ich ziehe sie selbst“, „entlang der Linie feuern“,
-- Gegenfeuer „zufällig von der Seite“, „für jedes verschiedene Geschütz eine verschiedene Linie“,
-- „Fokusfeuerlinie und Breitseitenlinie“. Feuerleitung (KI-Linien) für Hive und Auto-Zielen, s. unten.
--
-- Bedienung (User: „Auswählen ist noch fummelig“): in der Gefechtsleiste „Schusslinien“ an (ohne gewählte Waffe =
-- alle Waffen) → Ansicht beim Feindschiff, Werkzeug in der Hand → Linie ZIEHEN = Fokus, Umschalt+ziehen =
-- Breitseite, rechts ziehen = löschen. Andere Waffe in der Leiste anklicken wechselt, ohne dass die Kamera springt.
--   Fokus (ziehen):              Schüsse fliegen ENTLANG der Linie (Start → Ende) und treffen, was darauf liegt.
--   Breitseite (Umschalt+ziehen): Linie längs über das Schiff; jedes Geschütz bekommt einen eigenen Platz auf der
--                                Linie (über die Länge verteilt) und feuert QUER darauf – von links der
--                                Zeichenrichtung, nie von hinten.
-- Je Geschützart (Prototyp) eine eigene Linie mit eigener Farbe und Symbol, auch wenn mehrere Arten gemeinsam
-- gewählt wurden („Alle Waffen“). Herkunft von Süden (±45°) rastet ein. Linien gelten je Kampf. Rechts ziehen =
-- Linie der gewählten Waffe löschen.
-- Feuerleitung (User: „dass Gegner auch so schießen, jede Kanone des Gegners von anderen Winkeln“): Hive-Geschütze
-- und das Auto-Feuer des Spielers (Arten ohne eigene Linie) bekommen je Geschützart eine KI-Linie (Fokus durch ein
-- Geschütz/den Hub oder Breitseite quer übers Schiff) aus einem zufälligen Winkel (≤ 120°, nie von hinten), alle
-- 25–45 s neu. Hive-Linien sieht der Angegriffene (rot), eigene KI-Linien blass mit „A“.
-- Einstellung nh-fight-lanes aus = alter Kampf (alles über config.FIGHT_SIDE).

local config = require("scripts.config")

local lanes = {}

lanes.TOOL = "nh-lane-tool"
lanes.BROADSIDE = "nh-broadside-tool"
-- Weitere Linienarten (User, 2026-12-05: „1 und 2 einfügen und 6“):
--   Sperrfeuer (zone): Rechteck aufziehen, die Schüsse verteilen sich gleichmäßig darüber (von vorne).
--   Schwenk (sweep):   Linie wie eine Breitseite, aber alle Geschütze treffen einen Punkt, der langsam an der Linie
--                      hin und her wandert (SWEEP_PERIOD) – wie ein Suchscheinwerfer.
--   Wechselfeuer:      kein Linientyp, sondern ein Schalter je Waffe (lanes.alternate): die Geschütze einer Art feuern
--                      nacheinander über die ganze Nachladezeit statt alle zugleich (combat launch_delay).
lanes.ZONE = "nh-zone-tool"
lanes.SWEEP = "nh-sweep-tool"
local SWEEP_PERIOD = 6 * 60   -- Ticks für einmal hin und zurück (nur Rückfall ohne Anteil)
-- Schwenk (User: „schwenkt, aber OP, weil es nicht mehr aufhört“): je Salve EIN Durchgang über die Linie in
-- SWEEP_PASS Ticks, dann Pause bis zum Nachladen; die Richtung wechselt von Salve zu Salve.
lanes.SWEEP_PASS = 2 * 60
lanes.MODES = {"focus", "broadside", "zone", "sweep"}
local TOOL_OF = {focus = "nh-lane-tool", broadside = "nh-broadside-tool", zone = "nh-zone-tool", sweep = "nh-sweep-tool"}
-- Zwei Werkzeuge (User: „vorher mit den Knöpfen war es ok, nur nicht klar, was gewählt ist“): das Werkzeug bestimmt
-- die Art; Umschalt+ziehen = die andere Art, rechts ziehen = löschen.
local MODE_OF = {["nh-lane-tool"] = "focus", ["nh-broadside-tool"] = "broadside", ["nh-zone-tool"] = "zone",
  ["nh-sweep-tool"] = "sweep"}
local OTHER = {focus = "broadside", broadside = "focus", zone = "zone", sweep = "sweep"}
local function mode_for(item, kind)
  if kind == "delete" then return "delete" end
  local m = MODE_OF[item]
  if kind == "alt" then return OTHER[m] end
  return m
end
-- Linienarten per Forschung (User 2026-12-10: „Linien in einzelne Forschungen, Breitseite von Anfang an“).
-- Ohne Eintrag (Breitseite) oder ohne Forschungs-Prototyp: frei.
lanes.TECH = {focus = "nh-lanes-focus", zone = "nh-lanes-zone", sweep = "nh-lanes-sweep", alternate = "nh-lanes-alternate"}
function lanes.unlocked(force, mode)
  local name = lanes.TECH[mode]
  local tech = name and force and force.technologies[name]
  return not tech or tech.researched
end
-- Umschalt+ziehen wechselt nur zu einer freigeschalteten Art, sonst bleibt es bei der des Werkzeugs
local function alt_mode(event)
  local m = mode_for(event.item, "alt")
  local player = game.get_player(event.player_index)
  if player and not lanes.unlocked(player.force, m) then return MODE_OF[event.item] end
  return m
end
-- Breitseite/Schwenk mindestens BROADSIDE_MIN Felder lang (User 2026-12-10): kürzere Linien wachsen um die Mitte
local BROADSIDE_MIN = 16
local function stretch(mode, from, to)
  if mode ~= "broadside" and mode ~= "sweep" then return from, to end
  local dx, dy = to.x - from.x, to.y - from.y
  local len = math.sqrt(dx * dx + dy * dy)
  if len >= BROADSIDE_MIN or len < 0.01 then return from, to end
  local k = BROADSIDE_MIN / len / 2
  local mx, my = (from.x + to.x) / 2, (from.y + to.y) / 2
  return {x = mx - dx * k, y = my - dy * k}, {x = mx + dx * k, y = my + dy * k}
end
local function kind_of(event)
  local m = event.selection_mode
  local sm = defines.selection_mode
  if m == sm.alt_select then return alt_mode(event) end
  if m == sm.reverse_select or m == sm.alt_reverse_select then return "delete" end
  return mode_for(event.item, "select")
end
lanes.TYPES = {"ammo-turret", "electric-turret", "artillery-turret"}
local BACK = 3 * math.pi / 4      -- erlaubte Herkunft: |Winkel| <= 135° (hinten ±45° gesperrt)
local SIDE_MAX = 2 * math.pi / 3  -- Gegenfeuer: höchstens 120° zur Seite
local SHIFT = 30 * 60             -- Gegenfeuer wechselt die Seiten alle 30 s
local PALETTE = {
  {r = 0.3, g = 0.85, b = 1}, {r = 1, g = 0.75, b = 0.2}, {r = 0.5, g = 1, b = 0.4}, {r = 1, g = 0.4, b = 0.8},
  {r = 0.7, g = 0.55, b = 1}, {r = 1, g = 0.45, b = 0.3}, {r = 0.3, g = 1, b = 0.85}, {r = 0.95, g = 0.95, b = 0.5}
}

-- Wird von combat gesetzt (sonst Kreis-require).
lanes.enemies_of = function() return {} end   -- (platform) → Liste der Gegner-Plattformen im Kampf

function lanes.enabled()
  return config.opt("fight-lanes")
end

function lanes.is_tool(name) return MODE_OF[name] ~= nil end

function lanes.clamp(a)
  while a > math.pi do a = a - 2 * math.pi end
  while a < -math.pi do a = a + 2 * math.pi end
  if a > BACK then return BACK, true end
  if a < -BACK then return -BACK, true end
  return a, false
end

-- Winkel (0 = Norden, im Uhrzeigersinn) ↔ Einheitsvektor
function lanes.vec(a) return {x = math.sin(a), y = -math.cos(a)} end
local function angle_of(dx, dy) return math.atan2(dx, -dy) end
local function blocked(v) return math.abs(angle_of(v.x, v.y)) > BACK end

-- ===== Gespeicherte Linien =====
-- storage.nh_plines[id] = {force, own, enemy, surface, from, to, origin, mode, name, auto, turrets = {unit = true},
--   slots = {unit = 0..1} (Breitseite), draw}
-- storage.nh_pline_of[unit_number] = id
local function lines()
  storage.nh_plines = storage.nh_plines or {}
  storage.nh_pline_of = storage.nh_pline_of or {}
  return storage.nh_plines, storage.nh_pline_of
end

local function undraw(l)
  for _, o in pairs(l.draw or {}) do
    if o.valid then o.destroy() end
  end
  l.draw = nil
end

local draw
local function drop(id)
  local all, of = lines()
  local l = all[id]
  if not l then return end
  undraw(l)
  for u in pairs(l.turrets) do
    if of[u] == id then of[u] = nil end
  end
  all[id] = nil
  -- Bündel: der Rest wird neu gezeichnet (die Zeichnung hängt am ersten noch stehenden Mitglied)
  if l.bundle then
    for _, m in pairs(all) do
      if m.bundle == l.bundle then draw(m) break end
    end
  end
end

local function color_of(name, alpha)
  local h = 0
  for i = 1, #name do h = (h * 31 + name:byte(i)) % 1000003 end
  local c = PALETTE[h % #PALETTE + 1]
  return {r = c.r, g = c.g, b = c.b, a = alpha}
end

local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

-- ===== Kampflinien (Gruppen) =====
-- User 2026-12-05: „Kampflinie hinzufügen, auswählen wie viele von welchen Geschützen man in dieser Linie hat,
-- speichern. Im Kampf die Linie auswählen und welche Art von Linie und diese dann ziehen.“
-- storage.nh_lane_groups[platform] = {next = n, list = {{id, label, counts = {Geschützart = Anzahl}}}}
-- Welche Geschütze genau: je Art nach unit_number, in Reihenfolge der Kampflinien verteilt (fest, solange sich das
-- Schiff nicht ändert). Im Kampf heißt eine Kampflinie "grp:<id>" (statt einer Geschützart).
lanes.GROUP = "grp:"
function lanes.groups(own_index)
  local g = storage.nh_lane_groups and storage.nh_lane_groups[own_index]
  return g and g.list or {}
end
function lanes.set_groups(own_index, list)
  storage.nh_lane_groups = storage.nh_lane_groups or {}
  local g = storage.nh_lane_groups[own_index] or {next = 0}
  for _, e in pairs(list) do
    if not e.id then
      g.next = g.next + 1
      e.id = g.next
    end
    g.next = math.max(g.next, e.id)
  end
  g.list = list
  storage.nh_lane_groups[own_index] = (#list > 0) and g or nil
end
function lanes.group(own_index, id)
  for _, e in pairs(lanes.groups(own_index)) do if e.id == id then return e end end
end
function lanes.group_id(name)
  return type(name) == "string" and tonumber(name:match("^grp:(%d+)$")) or nil
end

-- Geschütze von `own` nach Kampflinien: {id = {Geschütze}}
function lanes.group_turrets(own)
  local by_kind = {}
  for _, t in pairs(own.surface.find_entities_filtered{type = lanes.TYPES, force = own.force}) do
    if t.unit_number then
      by_kind[t.name] = by_kind[t.name] or {}
      table.insert(by_kind[t.name], t)
    end
  end
  for _, l in pairs(by_kind) do table.sort(l, function(a, b) return a.unit_number < b.unit_number end) end
  local used, out = {}, {}
  for _, e in pairs(lanes.groups(own.index)) do
    local list = {}
    for kind, n in pairs(e.counts or {}) do
      local pool = by_kind[kind] or {}
      used[kind] = used[kind] or 0
      for i = used[kind] + 1, math.min(#pool, used[kind] + n) do list[#list + 1] = pool[i] end
      used[kind] = math.min(#pool, used[kind] + n)
    end
    out[e.id] = list
  end
  return out
end

-- Auto-Linien sichtbar nur im Planmodus (User, 2026-12-05: „random violetter Strich beim Kampf wie eine Breitseite
-- über die ganze Map – Vorschau nur im Plan-Modus zeigen“): Spieler der Force mit Linien-Werkzeug in der Hand oder mit
-- eingeschaltetem Fokus/Breitseite in der Gefechtsleiste (storage.nh_battle_bar[i].lane_mode).
local function planners(force)
  local out = {}
  local bb = storage.nh_battle_bar or {}
  for _, p in pairs(force.connected_players) do
    local cs = p.cursor_stack
    local tool = cs and cs.valid_for_read and MODE_OF[cs.name]
    local ps = bb[p.index]
    if tool or (ps and ps.lane_mode) then out[#out + 1] = p end
  end
  return out
end

-- Spieler, die automatische Linien ausgeblendet haben (User 2026-12-06, Screenshot voller Linien: „Checkbox
-- ‚automatische Feuerlinien ausblenden‘ im Kampffenster“): Gefechtsleiste ps.hide_auto. Gilt für eigene Auto-Linien
-- und die Linien der Gegner (rot „!“); gezogene Linien und die Warnung vor schweren Schüssen bleiben.
local function hides(p)
  local ps = storage.nh_battle_bar and storage.nh_battle_bar[p.index]
  return ps and ps.hide_auto
end
local function hostile_viewers(force)
  local out = {}
  for _, p in pairs(force.connected_players) do
    if not hides(p) then out[#out + 1] = p end
  end
  return out
end

local function apply_vis(l, cache)
  -- eigene Auto-Linien (Auto-Zielen) nur im Planmodus; gezogene Fokus-/Breitseiten-Linien immer (User: „Breitseite
  -- und Fokus sind im Kampf immer zu sehen“); Hive-Linien immer, außer für Spieler mit „ausblenden“
  if not l.auto then return end
  local force = game.forces[l.show or l.force]
  if not force then return end
  local ck = (l.hostile and "h" or "a") .. force.index
  local list = cache and cache[ck]
  if not list then
    if l.hostile then
      list = hostile_viewers(force)
    else
      list = {}
      for _, p in pairs(planners(force)) do
        if not hides(p) then list[#list + 1] = p end
      end
    end
    if cache then cache[ck] = list end
  end
  for _, o in pairs(l.draw or {}) do
    if o.valid then
      if #list == 0 then
        o.visible = false
      else
        o.players = list
        o.visible = true
      end
    end
  end
end

-- Jede Sekunde und bei Werkzeug-/Modus-Wechsel: Sichtbarkeit aller Linien.
function lanes.visibility_tick()
  local cache = {}
  for _, l in pairs(storage.nh_plines or {}) do apply_vis(l, cache) end
  for _, set in pairs(storage.nh_alines or {}) do
    for _, l in pairs(set) do apply_vis(l, cache) end
  end
end

-- Bündel (User 2026-12-06: „wenn mehr als 5 Arten Waffen in einer Feuerlinie sind, mach einen dicken Balken mit
-- den Pfeilen, statt jede einzeln anzuzeigen“): Linien einer Ziehung mit mehr als BUNDLE_MAX Geschützarten liegen
-- aufeinander (l.bundle = Kennung); gezeichnet wird ein dicker Balken mit Pfeilen und einer Reihe Symbole, am ersten
-- noch stehenden Mitglied (kleinste id). Wirkung bleibt je Art (eigene Linie).
local BUNDLE_MAX = 5
local BUNDLE_ARROWS = 10
local function draw_bundle(key)
  local all = lines()
  local members, lead = {}, nil
  for id, m in pairs(all) do
    if m.bundle == key then
      undraw(m)
      members[#members + 1] = m
      if not lead or id < lead.id then lead = m end
    end
  end
  if not lead then return end
  table.sort(members, function(a, b) return a.name < b.name end)
  local l = lead
  local surface = game.surfaces[l.surface]
  local force = game.forces[l.show or l.force]
  if not (surface and force) then return end
  local color = {r = 1, g = 0.85, b = 0.35, a = l.auto and 0.45 or 0.75}
  local f, t, o = l.from, l.to, l.origin
  local dx, dy = t.x - f.x, t.y - f.y
  local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
  local ux, uy = dx / len, dy / len
  local forces = {force}
  local out = {}
  local function line(a, b, w)
    out[#out + 1] = rendering.draw_line{color = color, width = w, from = a, to = b, surface = surface, forces = forces}
  end
  local function arrow(tip, vx, vy, size, w)
    local hx, hy = tip.x - vx * size, tip.y - vy * size
    local px, py = -vy * size * 0.6, vx * size * 0.6
    line({hx + px, hy + py}, tip, w)
    line({hx - px, hy - py}, tip, w)
  end
  line(f, t, 10)
  if l.mode == "broadside" then
    -- Pfeile quer von der Herkunftsseite, gleichmäßig über die Länge (nicht je Geschütz)
    for i = 1, BUNDLE_ARROWS do
      local p = {x = f.x + dx * (i - 0.5) / BUNDLE_ARROWS, y = f.y + dy * (i - 0.5) / BUNDLE_ARROWS}
      line({x = p.x + o.x * 4, y = p.y + o.y * 4}, p, 4)
      arrow(p, -o.x, -o.y, 1.4, 4)
    end
  elseif l.mode == "sweep" then
    arrow(t, ux, uy, 2.2, 6)
    arrow(f, -ux, -uy, 2.2, 6)
  else
    arrow(t, ux, uy, 2.6, 7)
  end
  -- Symbole aller Arten in einer Reihe quer zur Herkunftsseite, darunter die Gesamtzahl
  local n = 0
  for _, m in pairs(members) do n = n + count(m.turrets) end
  local bx, by = f.x + o.x * 2.5, f.y + o.y * 2.5
  local qx, qy = -o.y, o.x
  for i, m in ipairs(members) do
    local k = (i - (#members + 1) / 2) * 1.1
    if prototypes.entity[m.name] then
      out[#out + 1] = rendering.draw_sprite{sprite = "entity/" .. m.name, target = {bx + qx * k, by + qy * k},
        surface = surface, forces = forces, x_scale = 0.5, y_scale = 0.5}
    end
  end
  out[#out + 1] = rendering.draw_text{text = (l.auto and "A " or "") .. #members .. " × " .. n,
    target = {bx + o.x * 1.4, by + o.y * 1.4 - 0.5}, surface = surface, forces = forces, color = color, scale = 1.5,
    alignment = "center"}
  l.draw = out
  apply_vis(l)
end

draw = function(l)
  if l.bundle then return draw_bundle(l.bundle) end
  undraw(l)
  local surface = game.surfaces[l.surface]
  local force = game.forces[l.show or l.force]
  if not (surface and force) then return end
  local color = l.hostile and {r = 1, g = 0.25, b = 0.2, a = 0.55} or color_of(l.name, l.auto and 0.5 or 0.9)
  local width = l.auto and 2 or 3
  local f, t, o = l.from, l.to, l.origin
  local dx, dy = t.x - f.x, t.y - f.y
  local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
  local ux, uy = dx / len, dy / len
  local fl = {forces = {force}, surface = surface}
  local out = {}
  local function line(a, b, w, dashed)
    out[#out + 1] = rendering.draw_line{color = color, width = w or width, from = a, to = b, surface = surface,
      forces = fl.forces, dash_length = dashed and 1.2 or nil, gap_length = dashed and 0.5 or nil}
  end
  local function arrow(tip, vx, vy, size)
    local hx, hy = tip.x - vx * size, tip.y - vy * size
    local px, py = -vy * size * 0.55, vx * size * 0.55
    line({hx + px, hy + py}, tip)
    line({hx - px, hy - py}, tip)
  end
  if l.mode == "zone" then
    -- Rechteck, leicht gefüllt; Pfeil von vorne auf die Mitte
    local lt = {x = math.min(f.x, t.x), y = math.min(f.y, t.y)}
    local rb = {x = math.max(f.x, t.x), y = math.max(f.y, t.y)}
    -- (User: „Sperrfeuer sieht schrecklich aus, richtig buggy“): nur ein gestrichelter Rahmen mit Eckwinkeln, keine
    -- Füllung über den Gebäuden; mehrere Geschützarten teilen sich den Rahmen, nur ihre Symbole stehen nebeneinander.
    local rt, lb = {x = rb.x, y = lt.y}, {x = lt.x, y = rb.y}
    line(lt, rt, 2, true) line(rt, rb, 2, true) line(rb, lb, 2, true) line(lb, lt, 2, true)
    local cw = math.min(1.5, (rb.x - lt.x) / 3, (rb.y - lt.y) / 3)
    for _, c in pairs{{lt, 1, 1}, {rt, -1, 1}, {rb, -1, -1}, {lb, 1, -1}} do
      line(c[1], {x = c[1].x + c[2] * cw, y = c[1].y}, width)
      line(c[1], {x = c[1].x, y = c[1].y + c[3] * cw}, width)
    end
    f = {x = lt.x + 1 + (l.slot_i or 0) * 2.6, y = lt.y}
  elseif l.mode == "sweep" then
    -- Linie mit Doppelpfeil (hin und her), dazu ein Pfeil quer von der Herkunftsseite in der Mitte
    line(f, t, width, true)
    arrow(t, ux, uy, 1.2)
    arrow(f, -ux, -uy, 1.2)
    local m = {x = (f.x + t.x) / 2, y = (f.y + t.y) / 2}
    line({x = m.x + o.x * 3, y = m.y + o.y * 3}, m, 1.5)
    arrow(m, -o.x, -o.y, 0.8)
  elseif l.mode == "broadside" then
    -- Linie längs, dazu je Geschütz ein Pfeil quer von der Herkunftsseite auf seinen Platz
    line(f, t, width, l.auto)
    for _, s in pairs(l.slots or {}) do
      local p = {x = f.x + dx * s, y = f.y + dy * s}
      local a = {x = p.x + o.x * 3, y = p.y + o.y * 3}
      line(a, p, 1.5)
      arrow(p, -o.x, -o.y, 0.8)
    end
  else
    line(f, t, width, true)
    arrow(t, ux, uy, 1.5)
    out[#out + 1] = rendering.draw_circle{color = color, radius = 0.5, filled = true, target = f, surface = surface,
      forces = fl.forces}
  end
  -- Symbol der Geschützart und Anzahl am Anfang (auf der Herkunftsseite)
  local ix, iy = f.x + o.x * 2, f.y + o.y * 2
  if l.label then
    out[#out + 1] = rendering.draw_text{text = l.label, target = {ix + 1, iy - 1.4}, surface = surface,
      forces = fl.forces, color = color, scale = 1.5, alignment = "center"}
  end
  if prototypes.entity[l.name] then
    out[#out + 1] = rendering.draw_sprite{sprite = "entity/" .. l.name, target = {ix, iy}, surface = surface,
      forces = fl.forces, x_scale = 0.9, y_scale = 0.9, tint = l.auto and {r = 1, g = 1, b = 1, a = 0.6} or nil}
  end
  out[#out + 1] = rendering.draw_text{text = (l.hostile and "! " or l.auto and "A " or "") .. "× " .. count(l.turrets),
    target = {ix + 1, iy - 0.4}, surface = surface, forces = fl.forces, color = color, scale = 1.3}
  l.draw = out
  apply_vis(l)
end

local function slots(l, turrets)
  -- Breitseite: Plätze gleichmäßig über die Länge, nach Lage der Geschütze sortiert (links/oben zuerst)
  table.sort(turrets, function(a, b)
    if a.position.x ~= b.position.x then return a.position.x < b.position.x end
    return a.position.y < b.position.y
  end)
  l.slots = {}
  for i, t in ipairs(turrets) do l.slots[t.unit_number] = (i - 0.5) / #turrets end
end

local function detach(unit_number)
  local all, of = lines()
  local id = of[unit_number]
  if not id then return end
  of[unit_number] = nil
  local l = all[id]
  if not l then return end
  l.turrets[unit_number] = nil
  if l.slots then l.slots[unit_number] = nil end
  if next(l.turrets) == nil then drop(id) else draw(l) end
end

-- Linie eines Geschützes gegen `target` (Feind-Plattform), sonst nil.
function lanes.line(turret, target)
  if not (turret.unit_number and storage.nh_pline_of) then return nil end
  local id = storage.nh_pline_of[turret.unit_number]
  local l = id and storage.nh_plines[id]
  if l and l.enemy == target.index then return l end
end

-- Zielpunkt eines Schusses: Fokus = zufällig auf der Linie; Breitseite = um den Platz des Geschützes.
-- `at` = Tick, zu dem der Schuss fliegt (Schwenk: Lage des wandernden Punkts dann).
function lanes.point(l, turret, at, frac)
  if l.mode == "zone" then
    return {x = l.from.x + (l.to.x - l.from.x) * math.random(), y = l.from.y + (l.to.y - l.from.y) * math.random()}
  end
  if l.mode == "sweep" and frac then
    -- Richtung je Salve umdrehen (alle Geschütze einer Salve feuern im selben Tick los)
    if l.flip_tick ~= game.tick and game.tick - (l.flip_tick or -1e9) > lanes.SWEEP_PASS then
      l.flip = not l.flip
      l.flip_tick = game.tick
    end
    local t = l.flip and 1 - frac or frac
    t = math.max(0, math.min(1, t + (math.random() - 0.5) * 0.04))
    return {x = l.from.x + (l.to.x - l.from.x) * t, y = l.from.y + (l.to.y - l.from.y) * t}
  end
  if l.mode == "sweep" then
    local ph = ((at or game.tick) % SWEEP_PERIOD) / SWEEP_PERIOD
    local t = (ph < 0.5 and ph * 2 or 2 - ph * 2) + (math.random() - 0.5) * 0.06
    t = math.max(0, math.min(1, t))
    return {x = l.from.x + (l.to.x - l.from.x) * t, y = l.from.y + (l.to.y - l.from.y) * t}
  end
  local t = math.random()
  local s = l.slots and turret and turret.valid and l.slots[turret.unit_number]
  if l.mode == "broadside" and s then
    local n = math.max(1, count(l.slots))
    t = math.max(0, math.min(1, s + (math.random() - 0.5) / n))
  end
  return {x = l.from.x + (l.to.x - l.from.x) * t, y = l.from.y + (l.to.y - l.from.y) * t}
end

-- Richtung, aus der die Schüsse der Linie kommen (zeigt vom Ziel zum Schützen, Einheitsvektor).
-- Sperrfeuer (User: „nicht spannend, da alle Schüsse von vorne kommen“): jedes Geschütz feuert aus einem eigenen,
-- zufälligen Winkel (bis 120° zur Seite, nie von hinten) – Kreuzfeuer auf die Zone.
function lanes.origin(l)
  if l.mode == "zone" then return lanes.vec((math.random() * 2 - 1) * SIDE_MAX) end
  return l.origin
end

-- ===== Feuerleitung: KI-Linien =====
-- storage.nh_alines["own>enemy"][Geschützart] = Linie wie oben (auto = true, hostile, show = Force, die sie sieht,
-- until_tick). Nicht in nh_pline_of: eigene Linien gehen immer vor (lanes.lane).
local function ai_store()
  storage.nh_alines = storage.nh_alines or {}
  return storage.nh_alines
end
local function pkey(own, enemy) return own.index .. ">" .. enemy.index end

local function ai_drop(set, name)
  local l = set[name]
  if l then undraw(l) end
  set[name] = nil
end

-- Taktik der Hive (User: „die Gegner sollen nicht immer gleich schießen, sonst langweilig“): je Schiff und Gegner
-- eine Taktik, alle 60–120 s eine neue (dann werden alle Linien neu gezogen).
--   mixed     jede Art eigener Winkel, Art nach Vorliebe
--   focus     alle als Fokus durch DASSELBE Ziel, aus verschiedenen Winkeln (Kreuzfeuer)
--   broadside alle als Breitseite aus fast derselben Richtung (volle Breitseite)
--   pincer    Zange: Arten abwechselnd von links und rechts
--   front     alles aus einem engen Kegel von vorne
local TACTICS = {"mixed", "focus", "broadside", "pincer", "front"}
lanes.TACTICS = TACTICS
local function tactic_store()
  storage.nh_atactic = storage.nh_atactic or {}
  return storage.nh_atactic
end

-- Taktik nach Gewichten (Rolle des Schiffs, config.ROLE_BEHAVIOR), sonst gleich verteilt.
local function pick_tactic(weights)
  if not weights then return TACTICS[math.random(#TACTICS)] end
  local sum = 0
  for _, w in pairs(weights) do sum = sum + w end
  local r = math.random() * sum
  for _, k in ipairs(TACTICS) do
    r = r - (weights[k] or 0)
    if r <= 0 and weights[k] then return k end
  end
  return TACTICS[1]
end

local function new_tactic(kind, aim, weights)
  local side = math.random() < 0.5 and -1 or 1
  return {kind = kind or pick_tactic(weights), until_tick = game.tick + math.random(40, 80) * 60,
    base = side * (0.6 + math.random() * (SIDE_MAX - 0.6)), aim_ent = aim(), flip = 0}
end

-- Winkel und Art einer neuen Linie nach Taktik `t` (nil = gemischt).
local function shape(t, prefer)
  local kind = t and t.kind or "mixed"
  local mode = prefer
  if math.random() < 0.3 then mode = OTHER[prefer] end
  local a = (math.random() * 2 - 1) * SIDE_MAX
  if kind == "focus" then
    mode = "focus"
  elseif kind == "broadside" then
    mode = "broadside"
    a = t.base + (math.random() - 0.5) * 0.4
  elseif kind == "pincer" then
    t.flip = (t.flip or 0) + 1
    a = (t.flip % 2 == 0 and 1 or -1) * (1.0 + math.random() * 0.9)
  elseif kind == "front" then
    a = (math.random() * 2 - 1) * 0.5
  end
  return mode, (lanes.clamp(a))
end

-- Neue KI-Linie für die Art `name` von `own` gegen `enemy`. aim() = Ziel-Gebäude (oder nil), boxer(p) = Rahmen des
-- Schiffs um den Punkt p und dessen Index im Verband (Einzelschiff: immer der ganze Rahmen, Index nil).
-- Auto-Feuer des Spielers (scripts/auto-fire.lua): `prefer` mit "!" = fest gewählte Feuerart (focus/broadside/sweep/
-- zone), sonst Vorliebe; Schwenk und Sperrfeuer werden wie Breitseite bzw. als Rechteck um das Ziel gezogen.
local function make_ai(own, enemy, boxer, name, prefer, show, hostile, aim, tactic)
  local fixed = prefer and prefer:sub(-1) == "!" and prefer:sub(1, -2) or nil
  local mode, angle
  if fixed then
    mode, angle = fixed, lanes.clamp((math.random() * 2 - 1) * SIDE_MAX)
  else
    mode, angle = shape(tactic, prefer)
  end
  local target = aim(name)
  if tactic and tactic.kind == "focus" then
    -- Kreuzfeuer auf EIN Ziel; ist es gefallen, wird das neue Ziel das gemeinsame
    if not (tactic.aim_ent and tactic.aim_ent.valid) then tactic.aim_ent = target end
    target = tactic.aim_ent
  end
  local tp = target and target.valid and target.position or nil
  local box, mi = boxer(tp)
  local o = lanes.vec(angle)
  local cx, cy = (box.left + box.right) / 2, (box.top + box.bottom) / 2
  local hx, hy = (box.right - box.left) / 2, (box.bottom - box.top) / 2
  local from, to
  if mode == "zone" then
    -- Sperrfeuer: Rechteck um das Ziel (bzw. die Mitte des Schiffs)
    local p = tp or {x = cx, y = cy}
    local w, h = 4 + math.random() * 4, 4 + math.random() * 4
    from = {x = p.x - w, y = p.y - h}
    to = {x = p.x + w, y = p.y + h}
  elseif mode == "broadside" or mode == "sweep" then
    -- quer zur Herkunft, irgendwo in der Tiefe des Schiffs; Herkunft = links der Zeichenrichtung (origin_of)
    local d = {x = -o.y, y = o.x}
    local half = (hx * math.abs(d.x) + hy * math.abs(d.y)) * 0.75
    local off = (math.random() * 2 - 1) * (hx * math.abs(o.x) + hy * math.abs(o.y)) * 0.6
    local c = {x = cx + o.x * off, y = cy + o.y * off}
    from = {x = c.x - d.x * half, y = c.y - d.y * half}
    to = {x = c.x + d.x * half, y = c.y + d.y * half}
  else
    -- Fokus durch ein Ziel (Geschütz oder Hub), Schüsse fliegen von der Herkunftsseite hindurch
    local p = tp or {x = cx, y = cy}
    local half = math.max(6, (hx * math.abs(o.x) + hy * math.abs(o.y)) * 0.8)
    from = {x = p.x + o.x * half, y = p.y + o.y * half}
    to = {x = p.x - o.x * half, y = p.y - o.y * half}
  end
  local l = {force = own.force.name, show = show, hostile = hostile or nil, own = own.index, enemy = enemy.index,
    surface = enemy.surface.index, from = from, to = to, origin = o, mode = mode, name = name, auto = true,
    turrets = {}, until_tick = game.tick + math.random(15, 30) * 60,  -- öfter neu (User 2026-12-10: „sehr statisch“)
    aim_ent = mode == "focus" and target or nil, mi = mi}
  local list = {}
  for _, t in pairs(own.surface.find_entities_filtered{name = name, force = own.force}) do
    if t.unit_number then
      l.turrets[t.unit_number] = true
      list[#list + 1] = t
    end
  end
  if mode == "broadside" then slots(l, list) end
  draw(l)
  return l
end

-- KI-Linien von `own` gegen `enemy` auf Stand bringen. `want[name] = "focus"/"broadside"` (bevorzugte Art) für alle
-- Arten, die eine brauchen; andere werden entfernt, abgelaufene neu gewürfelt.
-- `hostile` (Hive): mit Taktik; sonst gemischt (Auto-Zielen des Spielers).
-- Anpassung an den Kampf (User 2026-12-08): eine Linie wird sofort neu gezogen, wenn ihr Fokus-Ziel zerstört ist oder
-- das Schiff im Verband fällt, auf dem sie liegt (alive(mi) = false) – außer sie ist gerade angekündigt (warned_until).
-- `box` = Rahmen (Tabelle) oder boxer(p) → Rahmen, Index im Verband.
local function stale(l, alive)
  if game.tick < (l.warned_until or 0) then return false end
  if l.aim_ent ~= nil and not l.aim_ent.valid then return true end
  return l.mi ~= nil and alive ~= nil and not alive(l.mi)
end

-- Alle KI-Linien eines eigenen Schiffs verwerfen (Auto-Feuer-Einstellung geändert → sofort neu ziehen).
function lanes.ai_reset(own_index)
  local store = ai_store()
  local prefix = own_index .. ">"
  for k, set in pairs(store) do
    if k:sub(1, #prefix) == prefix then
      for name in pairs(set) do ai_drop(set, name) end
      store[k] = nil
      tactic_store()[k] = nil
    end
  end
end

function lanes.ai_refresh(own, enemy, box, want, show, hostile, aim, alive, weights, tactics)
  local boxer = box
  if type(box) == "table" then boxer = function() return box end end
  local store = ai_store()
  local k = pkey(own, enemy)
  local set = store[k] or {}
  store[k] = set
  local tactic
  if hostile or tactics then
    local ts = tactic_store()
    tactic = ts[k]
    if not tactic or game.tick >= tactic.until_tick then
      tactic = new_tactic(storage.nh_force_tactic, aim, weights)
      ts[k] = tactic
      for name in pairs(set) do ai_drop(set, name) end
    end
  end
  for name, l in pairs(set) do
    -- Feuerart geändert (Auto-Feuer-Fenster) zählt wie abgelaufen
    local fixed = want[name] and want[name]:sub(-1) == "!" and want[name]:sub(1, -2)
    if not want[name] or game.tick >= l.until_tick or stale(l, alive) or (fixed and l.mode ~= fixed) then
      ai_drop(set, name)
    end
  end
  for name, prefer in pairs(want) do
    if not set[name] then set[name] = make_ai(own, enemy, boxer, name, prefer, show, hostile, aim, tactic) end
  end
  if next(set) == nil then store[k] = nil end
end

-- Taktik des Hive-Schiffs `own` gegen `enemy` (für Anzeige/Test), nil = keine.
function lanes.tactic(own, enemy)
  local t = storage.nh_atactic and storage.nh_atactic[pkey(own, enemy)]
  return t and t.kind
end

-- Hat `own` gegen `enemy` eine eigene (gezogene) Linie für die Art `name`?
function lanes.has_manual(own, enemy, name)
  for _, l in pairs(storage.nh_plines or {}) do
    if l.own == own.index and l.enemy == enemy.index and (l.name == name or (l.kinds and l.kinds[name])) then
      return true
    end
  end
  return false
end

-- Hat `own` für die Art `name` eine gezogene Linie (gegen irgendeinen Gegner)? (Auto-Feuer „Aus“ feuert dann trotzdem)
function lanes.has_any_manual(own, name)
  for _, l in pairs(storage.nh_plines or {}) do
    if l.own == own.index and (l.name == name or (l.kinds and l.kinds[name])) then return true end
  end
  return false
end

-- Eigene (gezogene) Linien von `own`: {Geschützart = "focus"/"broadside"} (Gefechtsleiste färbt die Knöpfe).
function lanes.modes_of(own)
  local out = {}
  for _, l in pairs(storage.nh_plines or {}) do
    if l.own == own.index then
      out[l.name] = l.mode
      for k in pairs(l.kinds or {}) do out[k] = l.mode end
    end
  end
  return out
end

-- Linie eines Geschützes gegen `target`: eigene vor KI-Linie.
function lanes.lane(turret, target)
  local l = lanes.line(turret, target)
  if l then return l end
  local own = storage.nh_alines and turret.surface.platform
  local set = own and storage.nh_alines[pkey(own, target)]
  return set and set[turret.name] or nil
end

-- Alle gezogenen Linien eines eigenen Schiffs löschen (Knopf „Linien löschen“, User 2026-12-05). Gibt die Anzahl zurück.
function lanes.clear_own(own)
  local all = lines()
  local n = 0
  for id, l in pairs(all) do
    if l.own == own.index and not l.auto then
      drop(id)
      n = n + 1
    end
  end
  return n
end

-- Kampf zwischen `a` und `b` vorbei: deren Linien löschen. a/b = Plattform-Indizes (Zahlen); die Plattformen
-- selbst können schon ungültig sein (Schiff zerstört).
function lanes.clear_pair(a, b)
  local all = lines()
  for id, l in pairs(all) do
    if (l.own == a and l.enemy == b) or (l.own == b and l.enemy == a) then drop(id) end
  end
  local store = ai_store()
  for _, k in pairs{a .. ">" .. b, b .. ">" .. a} do
    for name in pairs(store[k] or {}) do ai_drop(store[k], name) end
    store[k] = nil
    tactic_store()[k] = nil
  end
end

-- ===== Vorlage (User: „Auto-Feuer manuell setzen, dann fängt jeder Kampf so an“) =====
-- storage.nh_lane_tpl[own.index] = {{name, mode, from = {u, v}, to = {u, v}}, …}; u/v relativ zum Rahmen des
-- Gegners (0..1), damit die Vorlage auf jedes Feindschiff passt. lanes.box_of setzt combat.
lanes.box_of = function() return nil end

local function rel(p, b)
  return {u = (p.x - b.left) / math.max(1, b.right - b.left), v = (p.y - b.top) / math.max(1, b.bottom - b.top)}
end
local function abs(q, b)
  return {x = b.left + q.u * (b.right - b.left), y = b.top + q.v * (b.bottom - b.top)}
end

function lanes.template(own) return storage.nh_lane_tpl and storage.nh_lane_tpl[own.index] end

-- Gezogene Linien von `own` gegen `enemy` als Vorlage speichern. Gibt Anzahl Linien zurück.
function lanes.save_template(own, enemy)
  local b = lanes.box_of(own, enemy)
  if not b then return 0 end
  local list = {}
  for _, l in pairs(storage.nh_plines or {}) do
    if l.own == own.index and l.enemy == enemy.index then
      list[#list + 1] = {name = l.name, group = l.group, mode = l.mode, from = rel(l.from, b), to = rel(l.to, b),
        bundle = l.bundle}
    end
  end
  if #list == 0 then return 0 end
  storage.nh_lane_tpl = storage.nh_lane_tpl or {}
  storage.nh_lane_tpl[own.index] = list
  return #list
end

function lanes.clear_template(own)
  if storage.nh_lane_tpl then storage.nh_lane_tpl[own.index] = nil end
end

-- Kampfbeginn: Vorlage auf den neuen Gegner legen (je Art die eigenen Geschütze).
function lanes.apply_template(own, enemy, box)
  local tpl = lanes.template(own)
  if not (tpl and box and own.valid and enemy.valid) then return 0 end
  local n = 0
  local grouped = lanes.group_turrets(own)
  -- Bündel kommen wieder als ein Aufruf (alle Arten zusammen → wieder ein Bündel)
  local bundles, order = {}, {}
  for _, e in pairs(tpl) do
    local turrets = {}
    local pool = e.group and (grouped[e.group] or {})
      or own.surface.find_entities_filtered{name = e.name, force = own.force}
    for _, t in pairs(pool) do
      -- Geschütze, die schon eine Linie (gegen einen anderen Gegner) haben, behalten sie
      if t.unit_number and not (storage.nh_pline_of and storage.nh_pline_of[t.unit_number]) then
        turrets[#turrets + 1] = t
      end
    end
    if #turrets > 0 then
      local key = e.bundle and ("b" .. e.bundle) or (#order + 1)
      local b = bundles[key]
      if not b then
        b = {e = e, turrets = {}}
        bundles[key] = b
        order[#order + 1] = key
      end
      for _, t in pairs(turrets) do b.turrets[#b.turrets + 1] = t end
    end
  end
  for _, key in ipairs(order) do
    local b = bundles[key]
    lanes.add(own.force, own, enemy, abs(b.e.from, box), abs(b.e.to, box), b.turrets, b.e.mode, nil, b.e.group)
    n = n + 1
  end
  return n
end

-- Herkunft einer Linie von `from` nach `to`: Fokus = gegen die Zeichenrichtung; Breitseite = links davon (sonst
-- rechts, falls links hinten wäre). Hinten rastet ein. Gibt Vektor, „eingerastet“ und das (evtl. gedrehte) Ende.
local function origin_of(mode, from, to)
  local dx, dy = to.x - from.x, to.y - from.y
  local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
  -- Sperrfeuer: Rechteck, Schüsse von vorne
  if mode == "zone" then return lanes.vec(0), false, to end
  if mode == "broadside" or mode == "sweep" then
    local o = {x = dy / len, y = -dx / len}
    if blocked(o) then o = {x = -o.x, y = -o.y} end
    local a, clamped = lanes.clamp(angle_of(o.x, o.y))
    return lanes.vec(a), clamped, to
  end
  local a, clamped = lanes.clamp(angle_of(-dx, -dy))
  local o = lanes.vec(a)
  return o, clamped, {x = from.x - o.x * len, y = from.y - o.y * len}
end

-- Linien setzen: `turrets` von `own` gegen `enemy`, je Geschützart eine eigene Linie (leicht versetzt, damit man
-- alle sieht). Gibt Anzahl Geschütze und „eingerastet“ zurück.
function lanes.add(force, own, enemy, from, to, turrets, mode, auto, group)
  mode = mode or "focus"
  from, to = stretch(mode, from, to)
  local origin, clamped, to2 = origin_of(mode, from, to)
  local groups, order = {}, {}
  -- Kampflinie: alle ihre Geschütze auf EINER Linie (Name "grp:<id>", Beschriftung = Name der Kampflinie)
  local g = group and lanes.group(own.index, group)
  for _, t in pairs(turrets) do
    if t.valid and t.unit_number then
      local key = g and (lanes.GROUP .. g.id) or t.name
      if not groups[key] then
        groups[key] = {}
        order[#order + 1] = key
      end
      table.insert(groups[key], t)
    end
  end
  table.sort(order)
  local all, of = lines()
  local n = 0
  -- Mehr als BUNDLE_MAX Arten: ein Bündel (dicker Balken statt vieler Linien), ohne Versatz
  local bundle = not g and mode ~= "zone" and #order > BUNDLE_MAX and ((storage.nh_pline_next or 0) + 1) or nil
  for i, name in ipairs(order) do
    -- Versatz quer zur Linie: 0, +0,8, −0,8, +1,6 …
    local k = (mode == "zone" or bundle) and 0 or (i % 2 == 0 and 1 or -1) * math.floor(i / 2) * 0.8
    local dx, dy = to2.x - from.x, to2.y - from.y
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local px, py = -dy / len * k, dx / len * k
    storage.nh_pline_next = (storage.nh_pline_next or 0) + 1
    local id = storage.nh_pline_next
    local l = {force = force.name, own = own.index, enemy = enemy.index, surface = enemy.surface.index,
      from = {x = from.x + px, y = from.y + py}, to = {x = to2.x + px, y = to2.y + py}, origin = origin,
      mode = mode, name = name, auto = auto or nil, turrets = {}, slot_i = mode == "zone" and (i - 1) or nil,
      id = id, bundle = bundle}
    if g then
      l.group, l.label, l.kinds = g.id, g.label, {}
      for _, t in pairs(groups[name]) do l.kinds[t.name] = true end
    end
    for _, t in pairs(groups[name]) do
      detach(t.unit_number)
      l.turrets[t.unit_number] = true
      of[t.unit_number] = id
      n = n + 1
    end
    if mode == "broadside" then slots(l, groups[name]) end
    all[id] = l
    draw(l)
  end
  return n, clamped
end

-- ===== Gegenfeuer „zufällig von der Seite“ =====
-- Je Plattform zwei Seiten (Winkel), alle SHIFT Ticks neu. Gibt einen Einheitsvektor (zeigt zum Angreifer).
function lanes.side_dir(f, platform)
  f.sides = f.sides or {}
  local s = f.sides[platform.index]
  if not s or game.tick >= s.until_tick then
    s = {until_tick = game.tick + SHIFT, a = {}}
    for i = 1, 2 do s.a[i] = (math.random() * 2 - 1) * SIDE_MAX end
    f.sides[platform.index] = s
  end
  return lanes.vec(s.a[math.random(1, #s.a)])
end

-- ===== Werkzeug (aus der Gefechtsleiste) =====
-- Modus „Fokus“/„Breitseite“ in der Gefechtsleiste an, Waffe wählen → Werkzeug in der Hand, Ansicht beim Gegner.
-- Linie ZIEHEN (Maus gedrückt halten): Start = wo man drückt, Ende = wo man loslässt (Factorio 2.1 liefert beides),
-- mit Vorschau während des Ziehens. Rechts ziehen (oder Umschalt) = Linie dieser Waffe löschen.
-- storage.nh_lane_pick[player] = {own, enemy, name ("*" = alle Waffen), mode, preview = {Zeichnungen}}
local function picks()
  storage.nh_lane_pick = storage.nh_lane_pick or {}
  return storage.nh_lane_pick
end

local function clear_preview(st)
  for _, o in pairs(st and st.preview or {}) do
    if o.valid then o.destroy() end
  end
  if st then st.preview = nil end
end

local function say(player, text, color)
  player.create_local_flying_text{text = text, create_at_cursor = true, color = color, time_to_live = 150}
end
local BLUE, ORANGE, GREY = {r = 0.4, g = 0.9, b = 1}, {r = 1, g = 0.6, b = 0.3}, {r = 0.8, g = 0.8, b = 0.8}

-- Altlasten: Linien früherer Versionen (auf beiden Schiffen gezeichnet) entfernen. Einmal je Spielstand.
function lanes.migrate()
  if storage.nh_lane_draw then
    for _, list in pairs(storage.nh_lane_draw) do
      for _, o in pairs(list) do
        if o.valid then o.destroy() end
      end
    end
    storage.nh_lane_draw = nil
  end
  storage.nh_lanes = nil
  storage.nh_lane_rev = nil
  storage.nh_lane_last = nil
  if storage.nh_lane_pick then
    for i, p in pairs(storage.nh_lane_pick) do
      if p.marks then
        for _, o in pairs(p.marks) do
          if o.valid then o.destroy() end
        end
        storage.nh_lane_pick[i] = nil
      end
    end
  end
end

-- Werkzeug scharf machen (Gefechtsleiste): gibt den Namen des Werkzeugs für die Hand zurück.
function lanes.arm(player, own, enemy, name, mode)
  local st = picks()[player.index]
  clear_preview(st)
  picks()[player.index] = {own = own.index, enemy = enemy.index, name = name}
  return TOOL_OF[mode] or lanes.TOOL
end

-- Wechselfeuer je Schiff und Geschützart: storage.nh_alternate[own.index][name] = true.
function lanes.alternate(own_index, name)
  local s = storage.nh_alternate and storage.nh_alternate[own_index]
  return s and s[name] or false
end
function lanes.set_alternate(own_index, names, on)
  storage.nh_alternate = storage.nh_alternate or {}
  local s = storage.nh_alternate[own_index] or {}
  for _, n in pairs(names) do s[n] = on or nil end
  storage.nh_alternate[own_index] = next(s) and s or nil
end

local function state(player, event)
  local st = picks()[player.index]
  local own = st and player.force.platforms[st.own]
  local enemy
  if own and own.valid then
    for _, e in pairs(lanes.enemies_of(own)) do
      if e.valid and e.index == st.enemy then enemy = e end
    end
  end
  if not (enemy and enemy.valid) then return nil end
  if event and event.surface ~= enemy.surface then return st, own, nil end
  return st, own, enemy
end

-- Geschütze der gewählten Waffe(n) auf dem eigenen Schiff.
local function turrets_of(own, name)
  local gid = lanes.group_id(name)
  if gid then return lanes.group_turrets(own)[gid] or {} end
  local out = {}
  local filter = {type = lanes.TYPES, force = own.force}
  if name ~= "*" then filter = {name = name, force = own.force} end
  for _, t in pairs(own.surface.find_entities_filtered(filter)) do
    if t.unit_number then out[#out + 1] = t end
  end
  return out
end

local function ends(event)
  local from = event.position
  local to = event.cursor_position
  if not (from and to) then
    -- Ersatz ohne Start/Ende: Diagonale des Rahmens
    local a = event.area
    from, to = a.left_top, a.right_bottom
  end
  return {x = from.x, y = from.y}, {x = to.x, y = to.y}
end

-- Vorschau während des Ziehens (send_pre_selection_events; „best effort“, im Mehrspieler evtl. lückenhaft).
function lanes.on_preview(event)
  if not MODE_OF[event.item] then return end
  local mode = kind_of(event)
  local player = game.get_player(event.player_index)
  local st = player and picks()[player.index]
  if not st then return end
  clear_preview(st)
  if mode == "delete" or not (event.position and event.cursor_position) then return end
  local from, to = ends(event)
  if (to.x - from.x) ^ 2 + (to.y - from.y) ^ 2 < 1 then return end
  from, to = stretch(mode, from, to)
  local o, clamped, to2 = origin_of(mode, from, to)
  local color = clamped and {r = 1, g = 0.6, b = 0.3, a = 0.9} or {r = 1, g = 1, b = 1, a = 0.9}
  local list = {}
  local function line(a, b, w)
    list[#list + 1] = rendering.draw_line{color = color, width = w or 2, from = a, to = b, surface = event.surface,
      players = {player}, dash_length = 0.8, gap_length = 0.4}
  end
  if mode == "zone" then
    local lt = {x = math.min(from.x, to.x), y = math.min(from.y, to.y)}
    local rb = {x = math.max(from.x, to.x), y = math.max(from.y, to.y)}
    local rt, lb = {x = rb.x, y = lt.y}, {x = lt.x, y = rb.y}
    line(lt, rt) line(rt, rb) line(rb, lb) line(lb, lt)
    st.preview = list
    return
  end
  line(from, to2)
  if mode == "sweep" then
    local dx, dy = to2.x - from.x, to2.y - from.y
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local ux, uy = dx / len, dy / len
    for _, e in pairs{{to2, ux, uy}, {from, -ux, -uy}} do
      local tip, vx, vy = e[1], e[2], e[3]
      local hx, hy = tip.x - vx * 1.2, tip.y - vy * 1.2
      line({hx - vy * 0.7, hy + vx * 0.7}, tip, 2)
      line({hx + vy * 0.7, hy - vx * 0.7}, tip, 2)
    end
    local m = {x = (from.x + to2.x) / 2, y = (from.y + to2.y) / 2}
    line({x = m.x + o.x * 3, y = m.y + o.y * 3}, m, 1.5)
  elseif mode == "broadside" then
    for i = 0, 4 do
      local s = (i + 0.5) / 5
      local p = {x = from.x + (to2.x - from.x) * s, y = from.y + (to2.y - from.y) * s}
      line({x = p.x + o.x * 3, y = p.y + o.y * 3}, p, 1.5)
    end
  else
    local dx, dy = to2.x - from.x, to2.y - from.y
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local ux, uy = dx / len, dy / len
    local hx, hy = to2.x - ux * 1.5, to2.y - uy * 1.5
    line({hx - uy * 0.8, hy + ux * 0.8}, to2, 2)
    line({hx + uy * 0.8, hy - ux * 0.8}, to2, 2)
  end
  st.preview = list
end

function lanes.on_cancel(event)
  if not MODE_OF[event.item] then return end
  clear_preview(picks()[event.player_index])
end

-- `kind`: "select" (ziehen), "alt" (Umschalt+ziehen), "delete" (rechts ziehen)
function lanes.on_selected(event, kind)
  if not MODE_OF[event.item] then return false end
  local mode = kind == "alt" and alt_mode(event) or mode_for(event.item, kind)
  local player = game.get_player(event.player_index)
  if not player then return true end
  local st, own, enemy = state(player, event)
  clear_preview(st)
  if not st then
    say(player, {"nomad-hive.lane-pick-first"}, ORANGE)
    return true
  end
  if not enemy then say(player, {"nomad-hive.lane-not-enemy"}, ORANGE) return true end
  local turrets = turrets_of(own, st.name)
  if mode == "delete" then
    local n = 0
    for _, t in pairs(turrets) do
      if lanes.line(t, enemy) then detach(t.unit_number) n = n + 1 end
    end
    say(player, {"nomad-hive.lane-cleared", n}, GREY)
    return true
  end
  local from, to = ends(event)
  if (to.x - from.x) ^ 2 + (to.y - from.y) ^ 2 < 9 then
    say(player, {"nomad-hive.lane-drag"}, ORANGE)
    return true
  end
  if #turrets == 0 then say(player, {"nomad-hive.bar-none"}, ORANGE) return true end
  local n, clamped = lanes.add(player.force, own, enemy, from, to, turrets, mode, nil, lanes.group_id(st.name))
  say(player, clamped and {"nomad-hive.lane-clamped", n} or {"nomad-hive.lane-set", n}, clamped and ORANGE or BLUE)
  return true
end

return lanes
