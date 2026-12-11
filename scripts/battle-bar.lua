-- Gefechtsleiste (User, 2026-12-02: „während dem Schiffskampf eine Minibar, die alle verfügbaren Geschütze
-- anzeigt“): solange ein Schiff der Force kämpft, oben am Bildschirm je Gegner eine Zeile mit allen eigenen
-- Geschützen, ein Feld je Art: Anzahl, Farbe = bereit (grau alle, gelb teils, rot keins), Balken = Munition bzw.
-- Ladung, Tooltip mit Details. Dazu Lage (Feind-Geschütze, Hub) und Knöpfe Zielen/Ansehen.
-- Jede Sekunde aus gui.tick; neu gebaut nur bei geänderter Zusammensetzung, sonst Werte in place (Tooltips
-- flackern sonst). Platz verschiebbar, je Spieler gemerkt.

local config = require("scripts.config")
local combat = require("scripts.combat")
local lanes = require("scripts.lanes")
local lanewin = require("scripts.lane-window")
local shields = require("scripts.shields")
local allies = require("scripts.allies")
local podwin = require("scripts.pod-window")
local prof = require("scripts.prof")
local podst = require("scripts.pod-stations")

-- Meldung, wenn keine Abwurfstation bereit ist (keine gebaut / alle laden nach)
local function station_text(own)
  local ready, all, wait = podst.status(own)
  if all == 0 then return {"nomad-hive.pw-no-station"} end
  if #ready == 0 then return {"nomad-hive.pw-station-wait", wait or 0} end
end

local bar = {}

local NAME = "nh_battle_bar"
local TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}
local COLUMNS = 12
local BAR_COLOR = {ready = {r = 0.3, g = 0.9, b = 0.3}, reload = {r = 1, g = 0.6, b = 0.15}}

local function pstate(index)
  storage.nh_battle_bar = storage.nh_battle_bar or {}
  local s = storage.nh_battle_bar[index]
  if not s then
    s = {}
    storage.nh_battle_bar[index] = s
  end
  return s
end

-- Kämpfe, an denen ein Schiff der Force beteiligt ist: {own, enemy}, feste Reihenfolge.
local function fights_of(force)
  local list = {}
  for _, f in pairs(combat.list()) do
    for _, pair in pairs{{f.a, f.b}, {f.b, f.a}} do
      local own, enemy = pair[1], pair[2]
      if own.valid and enemy.valid and own.force == force then list[#list + 1] = {own = own, enemy = enemy} end
    end
  end
  table.sort(list, function(x, y)
    if x.own.index ~= y.own.index then return x.own.index < y.own.index end
    return x.enemy.index < y.enemy.index
  end)
  return list
end

-- Dieselben Kämpfe je eigenem Schiff gebündelt (User, 2026-12-03: „Schiffe werden doppelt gezeigt“ – zwei
-- Hive-Schiffe = zwei Kämpfe, aber die Geschütze und ihre Abklingzeiten gehören dem eigenen Schiff):
-- {own, enemies = {enemy, ...}}, gleiche Reihenfolge wie fights_of.
local function ships_of(force)
  local list, by = {}, {}
  for _, fight in pairs(fights_of(force)) do
    local s = by[fight.own.index]
    if not s then
      s = {own = fight.own, enemies = {}}
      by[fight.own.index] = s
      list[#list + 1] = s
    end
    s.enemies[#s.enemies + 1] = fight.enemy
  end
  return list
end

-- Alle Geschütze eines Schiffs, je Prototyp zusammengefasst.
local function survey(platform)
  local groups, order = {}, {}
  for _, t in pairs(platform.surface.find_entities_filtered{type = TYPES, force = platform.force}) do
    local g = groups[t.name]
    if not g then
      g = {name = t.name, type = t.type, count = 0, ready = 0, fill = 0, cap = 0, ammo = {}, ammo_order = {},
        power = combat.power_of(t), empty_slots = 0, sample = t}
      groups[t.name] = g
      order[#order + 1] = g
    end
    g.count = g.count + 1
    if t.type == "ammo-turret" then
      local inv = t.get_inventory(defines.inventory.turret_ammo)
      if inv then
        for i = 1, #inv do
          local s = inv[i]
          if s.valid_for_read then
            if not g.ammo[s.name] then g.ammo_order[#g.ammo_order + 1] = s.name end
            g.ammo[s.name] = (g.ammo[s.name] or 0) + s.count
            g.fill = g.fill + s.count
            g.cap = g.cap + s.prototype.stack_size
            g.stack = g.stack or s.prototype.stack_size
            local shot = combat.shot_of(s.name)
            if i == 1 and shot then
              g.ready = g.ready + 1
              g.shot = g.shot or shot
            end
          else
            g.empty_slots = g.empty_slots + 1
          end
        end
      end
    elseif t.type == "artillery-turret" then
      -- Artillerie: erster Stapel = Granaten (Roboter-Granaten zählen nicht)
      local inv = t.get_inventory(defines.inventory.artillery_turret_ammo)
      local s = inv and inv[1]
      if s and s.valid_for_read then
        if not g.ammo[s.name] then g.ammo_order[#g.ammo_order + 1] = s.name end
        g.ammo[s.name] = (g.ammo[s.name] or 0) + s.count
        g.fill = g.fill + s.count
        g.cap = g.cap + s.prototype.stack_size
        if not s.name:find("robot") then g.ready = g.ready + 1 end
      else
        g.cap = g.cap + 15
      end
      g.artillery = true
    elseif t.type == "electric-turret" then
      local size = t.electric_buffer_size or 0
      g.fill = g.fill + t.energy
      g.cap = g.cap + size
      if t.energy >= config.LASER_ENERGY then g.ready = g.ready + 1 end
    else
      g.melee = true
    end
  end
  local unlocked = combat.auto_unlocked(platform.force)
  for _, g in pairs(order) do
    g.cap = g.cap + g.empty_slots * (g.stack or 100)
    g.ratio = g.cap > 0 and math.min(1, g.fill / g.cap) or 0
    if not g.melee then
      -- Abklingzeit und Befehlslage (combat.group): Nachladen, wartende Salve, Automatik
      g.every = combat.cooldown(g.sample, g.shot)
      local st = combat.group(platform, g.name)
      g.reload = math.max(0, (st.ready_at or 0) - game.tick)
      g.reload_ratio = 1 - math.min(1, g.reload / g.every)
      g.queued = st.queued or false
      g.unlocked = unlocked
      g.auto_on = unlocked and st.auto ~= false
    end
    g.role = combat.role(g.sample, g.shot)
    g.sample = nil
  end
  -- Fernkampf-Geschütze zuerst, dann nach Anzahl.
  table.sort(order, function(x, y)
    if (x.melee or false) ~= (y.melee or false) then return not x.melee end
    if x.count ~= y.count then return x.count > y.count end
    return x.name < y.name
  end)
  return order
end

local function cadence(g)
  return g.every or config.FIRE_TICKS
end

local function slot_style(g)
  if g.melee or g.ready == g.count then return "slot_button" end
  if g.ready > 0 then return "yellow_slot_button" end
  return "red_slot_button"
end

local function tooltip(g)
  local proto = prototypes.entity[g.name]
  local head = {"", "[font=default-bold]", proto and proto.localised_name or g.name, " ×", g.count, "[/font]"}
  local lines = {}
  local function line(x) lines[#lines + 1] = x end
  -- Localised Strings haben höchstens 20 Parameter: Zeilen in Blöcken zu 8 verschachteln.
  local function result()
    local t = head
    for i = 1, #lines, 8 do
      local block = {""}
      for j = i, math.min(#lines, i + 7) do
        block[#block + 1] = "\n"
        block[#block + 1] = lines[j]
      end
      t = {"", t, block}
    end
    return t
  end
  -- Rolle der Waffe im Schiffskampf (User 2026-12-03: „mach alle einzigartig“)
  if g.role then line({"nomad-hive.role-" .. g.role}) end
  if g.melee then
    line({"nomad-hive.bar-melee"})
    return result()
  end
  if g.reload > 0 then line({"nomad-hive.bar-reload", string.format("%.0f", math.ceil(g.reload / 60))})
  else line({"nomad-hive.bar-loaded"}) end
  if g.queued then line({"nomad-hive.bar-queued"}) end
  line({"nomad-hive.bar-ready", g.ready, g.count})
  if g.type == "ammo-turret" or g.type == "artillery-turret" then
    if #g.ammo_order > 0 then
      local parts = {}
      for _, name in pairs(g.ammo_order) do parts[#parts + 1] = "[item=" .. name .. "] " .. g.ammo[name] end
      line({"nomad-hive.bar-ammo", table.concat(parts, "  ")})
    end
    if g.ready < g.count then line({"nomad-hive.bar-noammo", g.count - g.ready}) end
  else
    line({"nomad-hive.bar-energy", math.floor(g.ratio * 100 + 0.5)})
    if g.ready < g.count then
      line({"nomad-hive.bar-nopower", g.count - g.ready,
        math.floor(config.LASER_ENERGY / 1000 + 0.5)})
    end
  end
  line({"nomad-hive.bar-power", string.format("%.1f", g.power)})
  line({"nomad-hive.bar-cadence", string.format("%g", cadence(g) / 60)})
  if g.unlocked then line(g.auto_on and {"nomad-hive.bar-auto-on"} or {"nomad-hive.bar-auto-off"})
  else line({"nomad-hive.bar-auto-locked"}) end
  line({"nomad-hive.bar-click-fire"})
  if g.unlocked then line({"nomad-hive.bar-click-auto"}) end
  return result()
end

local function sprite_of(name)
  if helpers.is_valid_sprite_path("entity/" .. name) then return "entity/" .. name end
  return "item/gun-turret"
end

local function section_name(ship)
  return "s_" .. ship.own.index
end

local function enemy_row(enemy)
  return "e_" .. enemy.index
end

local state_base
-- Dazu „Schiff n % intakt“ (grün mit Wrack-Symbol, solange ein Wrack möglich ist; User 2026-12-05)
local function state_plain(info)
  local base = state_base(info)
  if not (info and info.standing and info.starts_in <= 0) then return base end
  local pct = math.floor(info.standing * 100 + 0.5)
  -- eigene Zeile (kein Umbruch mitten im Satz, User 2026-12-10: „Symbole und Texte überschneiden sich“)
  return {"", base, "\n", info.wreck_ok and {"nomad-hive.bar-standing-wreck", pct,
    math.floor(config.wreck_chance(info.standing) * 100 + 0.5)} or {"nomad-hive.bar-standing", pct}}
end
-- Laufendes Notprotokoll mit Uhr (scripts/emergency.lua) in einer eigenen Zeile darunter
local EMG_LINE = {escape = true, ransom = true, scuttle = true, reinforce = true, berserk = true}
local function state_caption(info)
  local text = state_plain(info)
  local e = info and info.emergency
  if e and not e.done and e.left and EMG_LINE[e.kind] then
    return {"", text, "\n", {"nomad-hive.bar-emg-" .. e.kind, e.left}}
  end
  return text
end

-- Schwellen-Balken (User 2026-12-08): aktive Schilde des Gegners gegen HUB_SHIELD_GATE; blau = Hub geschützt, rot = offen
local function pct(v) return math.floor(v * 100 + 0.5) end
local function gate_fill(bar, info)
  local g = info and info.starts_in <= 0 and info.gate
  bar.visible = g and true or false
  if not g then return end
  local gate = config.HUB_SHIELD_GATE
  bar.value = math.max(0, math.min(1, g.cover))
  bar.caption = g.open and {"nomad-hive.bar-gate-open", pct(g.cover), pct(info.hub_share or 1)}
    or {"nomad-hive.bar-gate", pct(g.cover), pct(gate)}
  bar.style.color = g.open and {r = 1, g = 0.3, b = 0.2} or {r = 0.25, g = 0.55, b = 1}
  bar.tooltip = {"nomad-hive.bar-gate-tooltip", pct(gate)}
end
local state_core
state_base = function(info)
  local core = state_core(info)
  if info and info.fleet and info.starts_in <= 0 then
    return {"", core, "  ", {"nomad-hive.bar-fleet", info.fleet[1], info.fleet[2]}}
  end
  return core
end
state_core = function(info)
  if not info then return "" end
  if info.starts_in > 0 then return {"nomad-hive.gui-fight-starts", info.starts_in} end
  -- Schutz durch Schilde zeigt der Schwellen-Balken darunter (info.gate) → hier nicht doppelt
  if info.hub and (info.hub_shielded or 0) > 0 and not info.gate then
    local cover = info.hub_shielded
    return {"nomad-hive.bar-enemy-shielded", info.turrets, math.floor(info.hub * 100 + 0.5),
      math.floor(cover * 100 + 0.5), math.floor((info.hub_share or 0) * 100 + 0.5)}
  end
  if info.hub then
    return {"nomad-hive.bar-enemy", info.turrets, math.floor(info.hub * 100 + 0.5)}
  end
  return {"nomad-hive.bar-enemy-nohub", info.turrets}
end

-- Schusslinien-Knöpfe: aktiver Modus eingedrückt, mit Haken und farbig.
-- Linienarten (Knopf-Name, Text, Hakenfarbe); Sperrfeuer/Schwenk User 2026-12-05
local LANE_BTN = {
  {mode = "focus", name = "nh_lane_focus", key = "bar-lanes", color = "0.4,0.9,1", tool = "nh-lane-tool"},
  {mode = "broadside", name = "nh_lane_broadside", key = "bar-broadside", color = "1,0.75,0.2", tool = "nh-broadside-tool"},
  {mode = "zone", name = "nh_lane_zone", key = "bar-zone", color = "1,0.45,0.8", tool = "nh-zone-tool"},
  {mode = "sweep", name = "nh_lane_sweep", key = "bar-sweep", color = "0.5,1,0.4", tool = "nh-sweep-tool"},
}
-- Wechselfeuer gilt für die gewählte Waffe, ohne Wahl für alle Waffen des Schiffs
local function alt_names(ps, own, groups)
  local gid = ps.sel and ps.sel.platform == own.index and lanes.group_id(ps.sel.name)
  if gid then
    local g = lanes.group(own.index, gid)
    local out = {}
    for k in pairs(g and g.counts or {}) do out[#out + 1] = k end
    return out
  end
  if ps.sel and ps.sel.platform == own.index and ps.sel.name and ps.sel.name ~= "*" then return {ps.sel.name} end
  local out = {}
  for _, g in pairs(groups or survey(own)) do out[#out + 1] = g.name end
  return out
end
local function alt_on(ps, own, groups)
  local names = alt_names(ps, own, groups)
  if #names == 0 then return false end
  for _, n in pairs(names) do if not lanes.alternate(own.index, n) then return false end end
  return true
end

local function group_buttons(grow, ps, own)
  for _, e in pairs(lanes.groups(own.index)) do
    local b = grow["g" .. e.id]
    if b then
      local on = ps.sel and ps.sel.platform == own.index and ps.sel.name == lanes.GROUP .. e.id
      b.toggled = on and true or false
      b.caption = on and {"", "[color=1,0.85,0.3]✔ ", e.label, "[/color]"} or e.label
    end
  end
end

-- Enterkapseln (scripts/pod-window.lua): Knopf je Kapsel, Zahl = Einheiten, die gerade an Bord bereitstehen
local function pod_ready(own, e)
  local have = {}
  for _, k in pairs(allies.board_kinds(own)) do have[k.name] = k.count end
  local n = 0
  for unit, c in pairs(e.counts or {}) do n = n + math.min(c, have[unit] or 0) end
  return n
end
local function pod_buttons(prow, ps, own, enemy)
  local ready, all, wait = podst.status(own)
  local left = #ready
  if prow.nh_left then
    prow.nh_left.caption = all == 0 and {"nomad-hive.pw-no-station-short"}
      or wait and {"nomad-hive.pw-left-wait", 0, all, wait} or {"nomad-hive.pw-left", left, all}
  end
  for _, e in pairs(podwin.pods(own.index)) do
    local b = prow["p" .. e.id]
    if b then
      local on = ps.pod and ps.pod.platform == own.index and ps.pod.id == e.id
      local n = pod_ready(own, e)
      b.toggled = on and true or false
      b.enabled = (n > 0 and left ~= 0) or on == true
      b.caption = {"", on and "[color=1,0.6,0.4]✔ " or "", e.label, " (", n, ")", on and "[/color]" or ""}
    end
  end
end

local function lane_buttons(head, ps, groups)
  if not head.nh_lane_broadside then return end
  if ps.lane_mode == true then ps.lane_mode = "focus" end  -- Stand mit einem Schalter (Version 7)
  local active = ""
  for _, d in pairs(LANE_BTN) do
    local b = head[d.name]
    if b and b.toggled ~= (ps.lane_mode == d.mode) then b.toggled = ps.lane_mode == d.mode end
    if ps.lane_mode == d.mode then active = {"", "[color=" .. d.color .. "]", {"nomad-hive." .. d.key}, "[/color]"} end
  end
  if head.nh_lane_active and ps.lane_shown ~= (ps.lane_mode or "") then
    ps.lane_shown = ps.lane_mode or ""
    head.nh_lane_active.caption = active
  end
  local a = head.nh_lane_alt
  local owner = a and game.get_player(head.player_index)
  local own = owner and owner.force.platforms[a.tags.platform]
  if a and own and own.valid then
    local on = alt_on(ps, own, groups)
    if a.toggled ~= on then a.toggled = on end
  end
end

-- Linien-Vorlage: Knopf in der Leiste links am Hub-Fenster unter dem Satelliten-Knopf (scripts/gui.lua), je Schiff
-- eine eigene Vorlage (User, 2026-12-05: „Knopf im Hub, damit jedes Schiff seine eigene Vorlage hat, nicht oben am
-- Rand“). Da ab Auto-Zielen (config.AUTO_TECH) und mit Schusslinien.
local TPL_BUTTON = "nh_top_tpl"  -- alter Knopf oben (wird entfernt)

function bar.tpl_available(force)
  local tech = force.technologies[config.AUTO_TECH]
  return lanes.enabled() and tech and tech.researched or false
end

-- Knopf für die Hub-Leiste (scripts/gui.lua) an `parent` hängen.
function bar.add_tpl_button(parent, player, platform)
  -- Enterkapseln: sobald das Schiff Besatzung hat oder Kapseln gespeichert sind
  if #allies.board_kinds(platform) > 0 or #podwin.pods(platform.index) > 0 then
    parent.add{type = "sprite-button", sprite = "item/" .. podwin.TOOL, style = "tool_button",
      tooltip = {"nomad-hive.pw-button-tooltip"}, tags = {nh = "bb_podwin", platform = platform.index}}
  end
  -- Kampflinien-Fenster immer (auch ohne Kampf, User); der Vorlagen-Teil darin erst mit Auto-Zielen
  if not lanes.enabled() then return end
  local has = lanes.template(platform) ~= nil
  parent.add{type = "sprite-button", sprite = "item/nh-lane-tool", style = "tool_button", toggled = has,
    tooltip = {"nomad-hive.bar-template-tooltip"}, tags = {nh = "bb_tpl", platform = platform.index}}
end

function bar.tpl_button(player)
  local b = player.gui.top[TPL_BUTTON]
  if b then b.destroy() end
end


-- Werte eines Felds setzen (beim Bau und bei jeder Aktualisierung).
local TOOL = "nh-fire-control"
-- Feuer-Werkzeug mit dem Symbol der gewählten Waffe (prototypes/fire-tools.lua), "*" = allgemeines Werkzeug.
local function tool_for(name)
  local t = name ~= "*" and TOOL .. "-" .. name
  return t and prototypes.item[t] and t or TOOL
end
local function is_tool(name)
  return name == TOOL or (name ~= nil and name:sub(1, #TOOL + 1) == TOOL .. "-")
end
-- Feuer- oder Schusslinien-Werkzeug (Auswahl bleibt bestehen)
local OVER_TOOL = "nh-overcharge-tool"
local function any_tool(name)
  return is_tool(name) or (name ~= nil and lanes.is_tool(name)) or name == OVER_TOOL or name == podwin.TOOL
end
local MAX_TARGETS = 30

-- Gewählte Waffe des Spielers (ps.sel = {platform, enemy, name}; name "*" = alle).
local function is_selected(ps, ship, g)
  local s = ps and ps.sel
  return s ~= nil and not g.melee and s.platform == ship.own.index and (s.name == "*" or s.name == g.name)
end

-- Streifen über dem Knopf (User: „anzeigen, wer schon im Fokusfeuer ist und umgekehrt“): blau = Fokus-Linie,
-- orange = Breitseite, nichts = keine eigene Linie.
local LANE_COLOR = {focus = {r = 0.3, g = 0.75, b = 1}, broadside = {r = 1, g = 0.7, b = 0.15},
  zone = {r = 1, g = 0.45, b = 0.8}, sweep = {r = 0.5, g = 1, b = 0.4}}
-- Nur bei Änderung schreiben (Leistung 2026-12-06: Stil, Größe und Tooltip jede Sekunde neu kosteten ~0,1 ms je
-- Feld). `cache` = pstate.cells (je Spieler, in storage, damit Mehrspieler gleich bleibt), Schlüssel = Element-Index.
local function cell_key(g, selected, mode)
  local ammo = {}
  for _, n in pairs(g.ammo_order or {}) do ammo[#ammo + 1] = n .. "=" .. (g.ammo[n] or 0) end
  return table.concat({g.count, g.ready, g.fill or 0, math.ceil((g.reload or 0) / 60),
    math.floor((g.reload_ratio or 0) * 20), math.floor((g.ratio or 0) * 100 + 0.5), tostring(g.queued),
    tostring(g.melee), tostring(selected), tostring(mode), table.concat(ammo, ";")}, "|")
end

local function fill_cell(cell, g, selected, mode, cache)
  if cache then
    local k = cell_key(g, selected, mode)
    if cache[cell.index] == k then return end
    cache[cell.index] = k
  end
  local b, p = cell.nh_b, cell.nh_p
  local l = cell.nh_l
  if l then
    l.visible = mode ~= nil
    l.value = 1
    if mode then l.style.color = LANE_COLOR[mode] end
    l.style.width = 36
    l.style.bar_width = 4
    l.tooltip = mode and {"nomad-hive.bar-lane-" .. mode} or nil
  end
  b.style = slot_style(g)
  b.number = g.count
  b.tooltip = tooltip(g)
  b.toggled = selected or false
  -- Balken = Nachladen (grün = feuerbereit)
  p.value = g.reload_ratio or 0
  p.visible = not g.melee
  p.style.color = (g.reload_ratio or 0) >= 1 and BAR_COLOR.ready or BAR_COLOR.reload
  p.style.width = 36
  p.style.bar_width = 4
end

local function place(player, frame)
  local ps = pstate(player.index)
  if ps.location then
    frame.location = ps.location
    return
  end
  local res, scale = player.display_resolution, player.display_scale
  frame.location = {x = math.max(4, math.floor(res.width / 2 - 260 * scale)), y = math.floor(56 * scale)}
end

-- Eingeklappt (User 2026-12-06: „Knopf fürs Einklappen; wenn ein neues Schiff kommt, muss es ausgeklappt wieder
-- auftauchen“): eine Zeile mit Zahl der Gegner und Aufklapp-Knopf. ps.folded = Gegner beim Einklappen.
local function enemy_key(list)
  local ids = {}
  for _, ship in pairs(list) do
    for _, enemy in pairs(ship.enemies) do ids[#ids + 1] = enemy.index end
  end
  table.sort(ids)
  return ids
end

local function build_folded(player, list, frame)
  local row = frame.add{type = "flow", name = "nh_folded", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 6
  local drag = row.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.width = 16
  drag.style.height = 24
  drag.drag_target = frame
  row.add{type = "label", caption = {"nomad-hive.bar-folded", #enemy_key(list)}, style = "bold_label"}
  local spacer = row.add{type = "empty-widget", style = "draggable_space_header"}
  spacer.style.minimal_width = 8
  spacer.style.height = 24
  spacer.drag_target = frame
  row.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/expand",
    tooltip = {"nomad-hive.bar-unfold-tooltip"}, tags = {nh = "bb_fold"}}
end

-- Breite der Textzeilen je Gegner (User 2026-12-06: „das Kampffenster wird im Kampf immer breiter wegen dem Text“)
local STATE_WIDTH = 440

-- Eigenes Schiff als blauer Balken (User 2026-12-06: „Kampf-Fenster links im Hub nicht mehr nötig, im Kampffenster
-- einen blauen Balken für unser eigenes Schiff“): Hub-Leben, Text mit Schilden (aktiv/ausgefallen, Speicher)
local function own_state(own)
  local hub = own.hub
  local v = hub and hub.valid and hub.max_health > 0 and hub.health / hub.max_health or 0
  local st = shields.status(own)
  local text
  if st then
    text = {"nomad-hive.bar-own-shields", math.floor(v * 100 + 0.5), st.active, st.failed,
      st.battery_max > 0 and math.floor(st.battery / st.battery_max * 100 + 0.5) or 0}
    -- Zu wenige Akkus für die Generatoren (config.SHIELD_SUPPLY): Wirkungsgrad anhängen
    if st.eff and st.eff < 1 then text = {"", text, {"nomad-hive.bar-own-supply", math.floor(st.eff * 100)}} end
  else
    text = {"nomad-hive.bar-own", math.floor(v * 100 + 0.5)}
  end
  return v, text, (st and (st.active .. "/" .. st.failed .. "/" .. math.floor(st.battery / 1e6) .. "/" .. math.floor((st.eff or 1) * 100)) or "")
    .. "|" .. math.floor(v * 200)
end

local function own_row(section, own)
  local row = section.add{type = "flow", name = "nh_own", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 6
  row.style.left_padding = 22
  local v, text = own_state(own)
  local bar = row.add{type = "progressbar", name = "nh_own_bar", value = v, tooltip = {"nomad-hive.bar-own-tooltip"}}
  bar.style.width = 160
  bar.style.color = {r = 0.25, g = 0.55, b = 1}
  row.add{type = "label", name = "nh_own_txt", caption = text}
end

local function own_update(section, own, ps)
  local row = section.nh_own
  if not row then return end
  local v, text, key = own_state(own)
  if ps.cells[row.index] == key then return end
  ps.cells[row.index] = key
  row.nh_own_bar.value = v
  row.nh_own_txt.caption = text
end

local function build(player, list, data)
  local ps = pstate(player.index)
  ps.cells = {}
  ps.lane_shown = nil
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  place(player, frame)
  if ps.folded then
    build_folded(player, list, frame)
    return frame
  end
  local body = frame.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 4
  for i, ship in pairs(list) do
    local d = data[i]
    local section = body.add{type = "flow", name = section_name(ship), direction = "vertical"}
    section.style.vertical_spacing = 2
    local head = section.add{type = "flow", name = "nh_head", direction = "horizontal"}
    head.style.vertical_align = "center"
    head.style.horizontal_spacing = 6
    local drag = head.add{type = "empty-widget", style = "draggable_space_header"}
    drag.style.width = 16
    drag.style.height = 24
    drag.drag_target = frame
    head.add{type = "label", caption = ship.own.name, style = "bold_label"}
    local spacer = head.add{type = "empty-widget", style = "draggable_space_header"}
    spacer.style.horizontally_stretchable = true
    spacer.style.minimal_width = 8
    spacer.style.height = 24
    spacer.drag_target = frame
    if lanes.enabled() then
      -- Schusslinien (User: „mit den zwei Knöpfen war es ok, nur nicht klar, was gewählt ist“): Fokus/Breitseite
      -- als Schalter, der aktive mit Haken und eingedrückt, daneben der Hinweis (lane_caption)
      -- Leiste zu lang (User, 2026-12-05): Linienarten als Symbol-Knöpfe, die aktive eingedrückt + Name daneben
      -- nur freigeschaltete Arten (Forschungen nh-lanes-*, Breitseite immer; User 2026-12-10)
      for _, d in pairs(LANE_BTN) do
        if lanes.unlocked(player.force, d.mode) then head.add{type = "sprite-button", name = d.name, style = "tool_button", sprite = "item/" .. d.tool,
          tooltip = {"nomad-hive." .. d.key .. "-tooltip"}, tags = {nh = "bb_lanes", platform = ship.own.index, mode = d.mode}} end
      end
      head.add{type = "label", name = "nh_lane_active"}.style.minimal_width = 0
      if lanes.unlocked(player.force, "alternate") then
        head.add{type = "sprite-button", name = "nh_lane_alt", style = "tool_button", sprite = "virtual-signal/signal-shuffle",
          tooltip = {"nomad-hive.bar-alternate-tooltip"}, tags = {nh = "bb_alt", platform = ship.own.index}}
      end
      head.add{type = "sprite-button", style = "tool_button_red", sprite = "utility/trash",
        tooltip = {"nomad-hive.bar-lanes-clear-tooltip"}, tags = {nh = "bb_clear", platform = ship.own.index}}
      lane_buttons(head, ps)
    end
    if shields.generator_list(ship.own)[1] then
      -- Schilde überladen (User): Werkzeug in die Hand, Ansicht aufs eigene Schiff
      head.add{type = "sprite-button", name = "nh_overcharge", style = "tool_button_blue", sprite = "item/nh-shield-generator",
        tooltip = {"nomad-hive.bar-overcharge-tooltip", config.SHIELD_OVERCHARGE.time,
          math.floor(config.SHIELD_OVERCHARGE.cost * 100), config.SHIELD_OVERCHARGE.cooldown},
        tags = {nh = "bb_over", platform = ship.own.index}}
    end
    if lanes.enabled() then
      head.add{type = "checkbox", name = "nh_hide_auto", state = ps.hide_auto == true,
        caption = {"nomad-hive.bar-hide-auto"}, tooltip = {"nomad-hive.bar-hide-auto-tooltip"},
        tags = {nh = "bb_hide_auto"}}
    end
    head.add{type = "button", style = "red_button", caption = {"nomad-hive.bar-fire-all"},
      tooltip = {"nomad-hive.bar-fire-all-tooltip"}, tags = {nh = "bb_all", platform = ship.own.index}}
    if i == 1 then
      head.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/collapse",
        tooltip = {"nomad-hive.bar-fold-tooltip"}, tags = {nh = "bb_fold"}}
    end
    own_row(section, ship.own)
    -- je Gegner eine Zeile: Name, Lage, Ansehen (mit gewählter Waffe: Ziel-Ansicht dorthin wechseln)
    for j, enemy in pairs(ship.enemies) do
      local row = section.add{type = "flow", name = enemy_row(enemy), direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 6
      row.style.left_padding = 22
      -- Name und Lage untereinander, Lage mit Zeilenumbruch (feste Breite)
      local texts = row.add{type = "flow", direction = "vertical"}
      texts.style.vertical_spacing = 0
      local nl = texts.add{type = "label", caption = {"nomad-hive.bar-against", enemy.name}}
      nl.style.maximal_width = STATE_WIDTH
      local st = texts.add{type = "label", name = "nh_state", caption = state_caption(d.infos[j])}
      st.style.single_line = false
      -- feste Breite: mit nur maximal_width meldet Factorio die Höhe mehrzeiliger Labels zu klein → Balken und
      -- Waffen-Knöpfe lagen über dem Text
      st.style.width = STATE_WIDTH
      local gb = texts.add{type = "progressbar", name = "nh_gate"}
      gb.style.width = STATE_WIDTH
      -- Beschriftung steht im Balken: Standard-Balken ist zu dünn, Text ragte über den Rand
      gb.style.bar_width = 20
      gb.style.top_margin = 2
      gate_fill(gb, d.infos[j])
      local fill = row.add{type = "empty-widget"}
      fill.style.horizontally_stretchable = true
      -- Entern: Besatzung der Kasernen aufs Feindschiff (allies.board)
      local ready = allies.board_ready(ship.own)
      row.add{type = "sprite-button", name = "nh_board", style = "tool_button_red", sprite = "entity/nh-ally-soldier",
        number = ready > 0 and ready or nil, enabled = ready > 0,
        tooltip = {"nomad-hive.bar-board-tooltip", ready},
        tags = {nh = "bb_board", platform = ship.own.index, enemy = enemy.index}}
      row.add{type = "button", caption = {"nomad-hive.gui-view"}, tooltip = {"nomad-hive.bar-view-tooltip"},
        tags = {nh = "bb_view", platform = ship.own.index, enemy = enemy.index}}
    end
    if #d.groups == 0 then
      section.add{type = "label", caption = {"nomad-hive.bar-none"}, style = "bold_red_label"}
    else
      local grid = section.add{type = "table", name = "nh_grid", column_count = math.min(COLUMNS, #d.groups)}
      local modes = lanes.modes_of(ship.own)
      grid.style.horizontal_spacing = 2
      grid.style.vertical_spacing = 2
      for _, g in pairs(d.groups) do
        local cell = grid.add{type = "flow", name = "t_" .. g.name, direction = "vertical"}
        cell.style.vertical_spacing = 0
        cell.add{type = "progressbar", name = "nh_l"}
        cell.add{type = "sprite-button", name = "nh_b", sprite = sprite_of(g.name),
          tags = not g.melee and {nh = "bb_fire", platform = ship.own.index, name = g.name} or nil}
        cell.add{type = "progressbar", name = "nh_p"}
        fill_cell(cell, g, is_selected(ps, ship, g), modes[g.name])
      end
    end
    -- Kampflinien des Schiffs (Kampflinien-Fenster im Hub): wählen, dann mit der Linienart ziehen
    local glist = lanes.enabled() and lanes.groups(ship.own.index) or {}
    if #glist > 0 then
      local grow = section.add{type = "flow", name = "nh_groups", direction = "horizontal"}
      grow.style.horizontal_spacing = 4
      grow.style.left_padding = 22
      for _, e in pairs(glist) do
        grow.add{type = "button", name = "g" .. e.id, caption = e.label, style = "button",
          tooltip = {"nomad-hive.bar-group-tooltip", e.label}, tags = {nh = "bb_grp", platform = ship.own.index, group = e.id}}
      end
      group_buttons(grow, ps, ship.own)
    end
    -- Enterkapseln: wählen, dann auf dem Feindschiff die Landestelle anklicken
    local plist = podwin.pods(ship.own.index)
    if #plist > 0 then
      local prow = section.add{type = "flow", name = "nh_pods", direction = "horizontal"}
      prow.style.horizontal_spacing = 4
      prow.style.left_padding = 22
      prow.style.vertical_align = "center"
      -- Ein-/Ausklappen der Kapsel-Zeile (User 2026-12-06: „muss während des Kampfs versteckbar sein“), je Spieler
      local hidden = ps.pods_hidden
      prow.add{type = "sprite-button", style = "tool_button", sprite = "item/" .. podwin.TOOL,
        tooltip = {hidden and "nomad-hive.pw-row-show" or "nomad-hive.pw-row-hide"},
        tags = {nh = "bb_podfold"}}
      prow.add{type = "label", name = "nh_left"}
      if hidden then
        prow.add{type = "label", caption = {"nomad-hive.pw-row-hidden", #plist}}
      else
        for _, e in pairs(plist) do
          prow.add{type = "button", name = "p" .. e.id, caption = e.label, style = "button",
            tooltip = {"nomad-hive.pw-pod-tooltip", e.label, podwin.size(e)},
            tags = {nh = "bb_pod", platform = ship.own.index, pod = e.id}}
        end
        pod_buttons(prow, ps, ship.own, ship.enemies[1])
      end
    end
  end
  return frame
end

-- Signatur: welche Kämpfe, welche Geschütz-Arten – ändert sie sich, wird neu gebaut.
-- VERSION: bei Änderungen am Aufbau hochzählen, damit eine Leiste aus einem alten Spielstand neu gebaut wird.
local VERSION = 17  -- 5: „Schusslinien“, 6: „Breitseite“, 7: ein Schalter, 8: wieder zwei, 9: Streifen, 10: Vorlage
local function signature(list, data, folded)
  local parts = {"v" .. VERSION .. (lanes.enabled() and "L" or "") .. (folded and "F" or "")}
  for i, ship in pairs(list) do
    parts[#parts + 1] = section_name(ship)
    for _, enemy in pairs(ship.enemies) do parts[#parts + 1] = enemy_row(enemy) end
    for _, g in pairs(data[i].groups) do parts[#parts + 1] = g.name end
    if lanes.enabled() then
      for _, e in pairs(lanes.groups(ship.own.index)) do parts[#parts + 1] = "g" .. e.id .. "=" .. e.label end
    end
    for _, e in pairs(podwin.pods(ship.own.index)) do parts[#parts + 1] = "p" .. e.id .. "=" .. e.label end
  end
  return table.concat(parts, ",")
end

-- Klick in der Leiste (aus gui.on_click): Feld = Salve dieser Art (Rechtsklick: Automatik an/aus),
-- „Feuer!“ = alle Arten. Nur für Schiffe der eigenen Force.
local function ranged_names(own)
  local names = {}
  for _, g in pairs(survey(own)) do
    if not g.melee then names[#names + 1] = g.name end
  end
  return names
end

local function say(player, text, color)
  player.create_local_flying_text{text = text, create_at_cursor = true, color = color, time_to_live = 120}
end

-- Klick in der Leiste (aus gui.on_click), User 2026-12-02: „erst Waffe auswählen, dann aufs Ziel klicken“.
-- Linksklick auf ein Feld = diese Waffe wählen (nochmal = abwählen), „Alle“ = alle Waffen; das Feuer-Werkzeug kommt
-- in die Hand und die Ansicht springt zum Feindschiff. Rechtsklick = Automatik an/aus (nach der Forschung).
-- Vorlage im Kampf speichern (Kampflinien-Fenster, Knopf „Vorlage speichern“)
local function save_template(player, own)
  do
    local ps = pstate(player.index)
    local enemy
    for _, f in pairs(fights_of(player.force)) do
      if f.own == own and (not enemy or f.enemy.index == (ps.sel and ps.sel.enemy or ps.last_enemy)) then
        enemy = f.enemy
      end
    end
    if not enemy then
      -- User: „wenn man nicht im Kampf ist, soll stehen, dass man im Kampf sein muss“
      say(player, {"nomad-hive.bar-template-nofight"}, {r = 1, g = 0.6, b = 0.3})
      return
    end
    local n = lanes.save_template(own, enemy)
    say(player, n > 0 and {"nomad-hive.bar-template-saved", n} or {"nomad-hive.bar-template-none"},
      n > 0 and {r = 0.4, g = 0.9, b = 1} or {r = 1, g = 0.6, b = 0.3})
  end
end
lanewin.on_save_template = save_template
lanewin.tpl_available = function(force) return bar.tpl_available(force) end

-- Hub-Knopf: links = Kampflinien-Fenster, rechts = Vorlage löschen
local function on_template(event, player)
  local own = player.force.platforms[event.element.tags.platform]
  if not (own and own.valid) then return end
  if event.button == defines.mouse_button_type.right then
    lanes.clear_template(own)
    say(player, {"nomad-hive.bar-template-cleared"}, {r = 0.8, g = 0.8, b = 0.8})
  else
    lanewin.open(player, own)
  end
end

function bar.on_click(event, player)
  local tags = event.element.tags
  if tags.nh == "bb_tpl" then return on_template(event, player) end
  if tags.nh == "bb_hide_auto" then
    local ps = pstate(player.index)
    ps.hide_auto = event.element.state or nil
    lanes.visibility_tick()
    return
  end
  if tags.nh == "bb_podfold" then
    local ps = pstate(player.index)
    ps.pods_hidden = not ps.pods_hidden or nil
    bar.tick()
    return
  end
  if tags.nh == "bb_podwin" then
    local own = player.force.platforms[tags.platform]
    if own and own.valid then podwin.open(player, own) end
    return
  end
  if tags.nh == "bb_fold" then
    local ps = pstate(player.index)
    if ps.folded then ps.folded = nil
    else ps.folded = enemy_key(ships_of(player.force)) end
    bar.tick()
    return
  end
  local own = player.force.platforms[tags.platform]
  if not (own and own.valid and combat.in_fight(own)) then return end
  local ps = pstate(player.index)
  local enemies = {}
  for _, fight in pairs(fights_of(player.force)) do
    if fight.own == own then enemies[#enemies + 1] = fight.enemy end
  end
  if tags.nh == "bb_alt" then
    if not lanes.unlocked(player.force, "alternate") then return end
    local names = alt_names(ps, own)
    local on = not alt_on(ps, own)
    lanes.set_alternate(own.index, names, on)
    say(player, {on and "nomad-hive.bar-alternate-on" or "nomad-hive.bar-alternate-off", #names},
      {r = 0.9, g = 0.9, b = 0.5})
    bar.tick()
    return
  end
  if tags.nh == "bb_board" then
    local enemy
    for _, e in pairs(enemies) do if e.index == tags.enemy then enemy = e end end
    if not enemy then return end
    local info = combat.fight_info(own, enemy)
    if info and info.starts_in > 0 then
      say(player, {"nomad-hive.gui-fight-starts", info.starts_in}, {r = 1, g = 0.8, b = 0.3})
      return
    end
    if allies.pods_left(own) == 0 then
      say(player, station_text(own), {r = 1, g = 0.6, b = 0.3})
      return
    end
    local n, used = allies.board(own, enemy, {all = true})
    say(player, n > 0 and {"nomad-hive.bar-boarded-pods", n, used} or {"nomad-hive.bar-board-none"},
      n > 0 and {r = 1, g = 0.5, b = 0.3} or {r = 1, g = 0.6, b = 0.3})
    bar.tick()
    return
  end
  if tags.nh == "bb_pod" then
    if ps.pod and ps.pod.platform == own.index and ps.pod.id == tags.pod then
      ps.pod = nil
      local cs = player.cursor_stack
      if cs and cs.valid_for_read and cs.name == podwin.TOOL then player.clear_cursor() end
      bar.tick()
      return
    end
    local enemy = enemies[1]
    local want = ps.sel and ps.sel.enemy or ps.last_enemy
    for _, e in pairs(enemies) do if e.index == want then enemy = e end end
    if not enemy then return end
    ps.sel = nil
    ps.pod = {platform = own.index, id = tags.pod}
    ps.last_enemy = enemy.index
    if player.surface ~= enemy.surface then
      if not player.force.is_chunk_charted(enemy.surface, {0, 0}) then player.force.chart_all(enemy.surface) end
      local center = enemy.hub and enemy.hub.valid and enemy.hub.position or {x = 0, y = 0}
      player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = center}
      pcall(function() player.zoom = 0.6 end)
    end
    if player.clear_cursor() and player.cursor_stack and player.cursor_stack.set_stack{name = podwin.TOOL} then
      say(player, {"nomad-hive.pw-pick"}, {r = 1, g = 0.6, b = 0.4})
    else
      ps.pod = nil
    end
    bar.tick()
    return
  end
  if tags.nh == "bb_clear" then
    local n = lanes.clear_own(own)
    say(player, {"nomad-hive.bar-lanes-cleared", n}, {r = 0.8, g = 0.8, b = 0.8})
    bar.tick()
    return
  end
  if tags.nh == "bb_over" then
    -- Schilde überladen: Waffe abwählen, Ansicht aufs eigene Schiff, Werkzeug in die Hand
    ps.sel = nil
    if player.surface ~= own.surface then
      local center = own.hub and own.hub.valid and own.hub.position or {x = 0, y = 0}
      player.set_controller{type = defines.controllers.remote, surface = own.surface, position = center}
      pcall(function() player.zoom = 0.6 end)
    end
    if player.clear_cursor() and player.cursor_stack and player.cursor_stack.set_stack{name = OVER_TOOL} then
      say(player, {"nomad-hive.bar-overcharge-pick"}, {r = 0.6, g = 1, b = 1})
    end
    bar.tick()
    return
  end
  if tags.nh == "bb_lanes" then
    -- Fokus/Breitseite an (nochmal = aus); das Werkzeug in der Hand wechselt gleich mit. Ohne Waffe: alle Waffen.
    if not lanes.unlocked(player.force, tags.mode) then return end
    ps.lane_mode = ps.lane_mode ~= tags.mode and tags.mode or nil
    lanes.visibility_tick()
    local name = ps.sel and ps.sel.platform == own.index and ps.sel.name
    local enemy
    local want = ps.sel and ps.sel.enemy or ps.last_enemy
    for _, e in pairs(enemies) do if e.index == want then enemy = e end end
    enemy = enemy or enemies[1]
    if name and enemy then
      bar.select(player, own, enemy, name)
    elseif ps.lane_mode and enemy then
      bar.select(player, own, enemy, "*")
    end
    bar.tick()
    return
  end
  if tags.nh == "bb_view" then
    local enemy
    for _, e in pairs(enemies) do if e.index == tags.enemy then enemy = e end end
    if not enemy then return end
    if ps.sel and ps.sel.platform == own.index then
      bar.select(player, own, enemy, ps.sel.name)  -- Waffe bleibt gewählt, Ansicht wechselt zum anderen Gegner
    else
      if not player.force.is_chunk_charted(enemy.surface, {0, 0}) then player.force.chart_all(enemy.surface) end
      local center = enemy.hub and enemy.hub.valid and enemy.hub.position or {x = 0, y = 0}
      player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = center}
      ps.last_enemy = enemy.index
    end
    return
  end
  if tags.nh == "bb_fire" and event.button == defines.mouse_button_type.right then
    if combat.auto_unlocked(player.force) then combat.toggle_auto(own, tags.name)
    else player.print({"nomad-hive.bar-auto-locked"}) end
    bar.tick()
    return
  end
  local name = tags.nh == "bb_all" and "*" or tags.name
  if tags.nh == "bb_grp" then
    name = lanes.GROUP .. tags.group
    -- Kampflinie gibt es nur mit Linie: ohne gewählte Linienart Fokus
    if not ps.lane_mode then ps.lane_mode = lanes.unlocked(player.force, "focus") and "focus" or "broadside" end
  end
  if ps.sel and ps.sel.platform == own.index and ps.sel.name == name then
    -- abwählen
    ps.sel = nil
    local cs = player.cursor_stack
    if cs and cs.valid_for_read and any_tool(cs.name) then player.clear_cursor() end
    bar.tick()
    return
  end
  -- Gegner: der zuletzt angesehene/gewählte, sonst der erste
  local enemy = enemies[1]
  local want = ps.sel and ps.sel.enemy or ps.last_enemy
  for _, e in pairs(enemies) do if e.index == want then enemy = e end end
  if enemy then bar.select(player, own, enemy, name) end
end

-- Waffe `name` ("*" = alle) von `own` wählen: Ansicht zum Feindschiff, Feuer-Werkzeug in die Hand.
function bar.select(player, own, enemy, name)
  local ps = pstate(player.index)
  ps.sel = {platform = own.index, enemy = enemy.index, name = name}
  ps.last_enemy = enemy.index
  -- Kamera immer zum Feindschiff (User: „direkt zu diesem Schiff gehen mit der Kamera“), zentriert auf den Hub,
  -- auch wenn man schon in der Fernansicht woanders hinschaut. Zoom so, dass das Schiff ins Bild passt.
  -- nur beim ersten Mal kartieren (chart_all bei jeder Waffenwahl kostete Zeit)
  -- Schaut man schon auf dieses Schiff, bleibt die Kamera, wo sie ist (User: Waffenwechsel „fummelig“).
  if player.surface ~= enemy.surface then
    if not player.force.is_chunk_charted(enemy.surface, {0, 0}) then player.force.chart_all(enemy.surface) end
    local center = enemy.hub and enemy.hub.valid and enemy.hub.position or {x = 0, y = 0}
    player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = center}
    pcall(function() player.zoom = 0.6 end)
  end
  -- Werkzeug erst nach dem Wechsel in die Hand (der Wechsel leert sie). Linien-Modus: Schusslinien-Werkzeug.
  local mode = lanes.enabled() and ps.lane_mode or nil
  local tool = mode and lanes.arm(player, own, enemy, name, mode) or tool_for(name)
  local ok = player.clear_cursor() and player.cursor_stack and player.cursor_stack.set_stack{name = tool}
  if ok then
    say(player, mode and {"nomad-hive.lane-drag-" .. mode} or {"nomad-hive.bar-pick-target"}, {r = 1, g = 0.85, b = 0.3})
  else
    ps.sel = nil
    player.print({"nomad-hive.bar-no-tool"})
  end
  bar.tick()
end

-- Kampf-Fenster „Zielen“ (gui.lua): alle Waffen des eigenen Schiffs gegen `enemy` wählen.
function bar.select_against(player, enemy)
  for _, fight in pairs(fights_of(player.force)) do
    if fight.enemy == enemy then
      bar.select(player, fight.own, enemy, "*")
      return true
    end
  end
  return false
end

-- Feuer-Werkzeug: Klick auf ein Gebäude des Feindschiffs = gewählte Waffe(n) feuern dorthin. Rechtsklick = abwählen.
-- Schilde überladen: eigene Generatoren unter dem Klick/Rahmen
local function on_overcharge(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local platform = event.surface.platform
  if not (platform and platform.force == player.force) then
    say(player, {"nomad-hive.bar-overcharge-own"}, {r = 1, g = 0.6, b = 0.3})
    return
  end
  local a = event.area
  local cx, cy = (a.left_top.x + a.right_bottom.x) / 2, (a.left_top.y + a.right_bottom.y) / 2
  local r = math.max(2, math.sqrt((a.right_bottom.x - a.left_top.x) ^ 2 + (a.right_bottom.y - a.left_top.y) ^ 2) / 2)
  local n, waiting, wait, empty = shields.overcharge(event.surface, {x = cx, y = cy}, r, player.force)
  if n > 0 then
    say(player, {"nomad-hive.bar-overcharge-done", n, config.SHIELD_OVERCHARGE.time}, {r = 0.6, g = 1, b = 1})
  elseif waiting > 0 then
    say(player, {"nomad-hive.bar-overcharge-wait", wait}, {r = 1, g = 0.6, b = 0.3})
  elseif empty > 0 then
    say(player, {"nomad-hive.bar-overcharge-empty"}, {r = 1, g = 0.6, b = 0.3})
  else
    say(player, {"nomad-hive.bar-overcharge-none"}, {r = 1, g = 0.6, b = 0.3})
  end
end

-- Enterkapsel: Klick auf das Feindschiff = Landestelle
local function on_pod(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local ps = pstate(player.index)
  local own = ps.pod and player.force.platforms[ps.pod.platform]
  local pod = own and own.valid and podwin.pod(own.index, ps.pod.id)
  if not pod then return end
  local enemy = event.surface.platform
  local fighting = enemy and combat.fight_of(own, enemy)
  if not fighting then
    say(player, {"nomad-hive.pw-not-enemy"}, {r = 1, g = 0.6, b = 0.3})
    return
  end
  local info = combat.fight_info(own, enemy)
  if info and info.starts_in > 0 then
    say(player, {"nomad-hive.gui-fight-starts", info.starts_in}, {r = 1, g = 0.8, b = 0.3})
    return
  end
  if allies.pods_left(own) == 0 then
    say(player, station_text(own), {r = 1, g = 0.6, b = 0.3})
    return
  end
  local a = event.area
  local at = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  local n = allies.board(own, enemy, {counts = pod.counts, at = at})
  say(player, n > 0 and {"nomad-hive.pw-launched", pod.label, n} or {"nomad-hive.bar-board-none"},
    n > 0 and {r = 1, g = 0.5, b = 0.3} or {r = 1, g = 0.6, b = 0.3})
  bar.tick()
end

function bar.on_selected(event, alt)
  if event.item == OVER_TOOL then
    on_overcharge(event)
    return true
  end
  if event.item == podwin.TOOL then
    on_pod(event)
    return true
  end
  if not is_tool(event.item) then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  local ps = pstate(player.index)
  local sel = ps.sel
  local own = sel and player.force.platforms[sel.platform]
  if alt or not (own and own.valid) then
    ps.sel = nil
    player.clear_cursor()
    bar.tick()
    return true
  end
  local enemy = event.surface.platform
  if not (enemy and enemy.valid and combat.fight_of(own, enemy)) then
    say(player, {"nomad-hive.bar-no-target"}, {r = 1, g = 0.6, b = 0.3})
    return true
  end
  -- Ziele (User, 2026-12-02: „jedes Gebäude, das man anzielt, einzeln als Ziel erfassen“): Klick = genau das Gebäude
  -- unter der Maus; Rahmen ziehen = jedes Gebäude darin einzeln (höchstens MAX_TARGETS), die Salve verteilt sich.
  local a = event.area
  local cx, cy = (a.left_top.x + a.right_bottom.x) / 2, (a.left_top.y + a.right_bottom.y) / 2
  local dragged = (a.right_bottom.x - a.left_top.x) > 1 or (a.right_bottom.y - a.left_top.y) > 1
  local function ok(e)
    return e.valid and e.force == enemy.force and e.is_entity_with_health and e.type ~= "unit"
  end
  local targets = {}
  if dragged then
    for _, e in pairs(event.entities) do
      if ok(e) and #targets < MAX_TARGETS then targets[#targets + 1] = e end
    end
  else
    local best, bd
    for _, e in pairs(event.entities) do
      if ok(e) then
        local d = (e.position.x - cx) ^ 2 + (e.position.y - cy) ^ 2
        if not bd or d < bd then best, bd = e, d end
      end
    end
    if not best then
      -- daneben geklickt: nächstes Gebäude in 2 Feldern
      for _, e in pairs(event.surface.find_entities_filtered{position = {cx, cy}, radius = 2, force = enemy.force}) do
        if ok(e) then
          local d = (e.position.x - cx) ^ 2 + (e.position.y - cy) ^ 2
          if not bd or d < bd then best, bd = e, d end
        end
      end
    end
    targets[1] = best
  end
  if #targets == 0 then
    say(player, {"nomad-hive.bar-no-target"}, {r = 1, g = 0.6, b = 0.3})
    return true
  end
  local names = sel.name == "*" and ranged_names(own) or {sel.name}
  if #names == 0 then
    say(player, {"nomad-hive.bar-none"}, {r = 1, g = 0.4, b = 0.3})
    return true
  end
  local before, wait = {}, nil
  for _, name in pairs(names) do
    local g = combat.group(own, name)
    before[name] = g.ready_at or 0
    local left = (g.ready_at or 0) - game.tick
    if left > 0 then wait = math.min(wait or left, left) end
  end
  -- Markierung vor dem Feuern zeichnen (die Salve kann das Ziel sofort zerstören)
  for _, e in pairs(targets) do
    rendering.draw_circle{color = {r = 1, g = 0.2, b = 0.1}, radius = 1.2, width = 3, target = e,
      surface = event.surface, players = {player}, time_to_live = 90}
  end
  combat.fire(own, names, targets)
  -- Rückmeldung am Mauszeiger: gefeuert / lädt nach / kann nicht feuern (Munition, Strom, Kampf noch nicht frei)
  local fired = 0
  for _, name in pairs(names) do
    if (combat.group(own, name).ready_at or 0) ~= before[name] then fired = fired + 1 end
  end
  if fired > 0 then
    say(player, {"nomad-hive.bar-fired", fired}, {r = 1, g = 0.35, b = 0.2})
  elseif wait then
    say(player, {"nomad-hive.bar-fires-in", math.ceil(wait / 60)}, {r = 1, g = 0.8, b = 0.3})
  else
    local info = combat.fight_info(own, enemy)
    if info and info.starts_in > 0 then
      say(player, {"nomad-hive.gui-fight-starts", info.starts_in}, {r = 1, g = 0.8, b = 0.3})
    else
      say(player, {"nomad-hive.bar-cant-fire"}, {r = 1, g = 0.4, b = 0.3})
    end
  end
  bar.tick()
  return true
end

-- Für Tests (headless gibt es keine Spieler): was die Leiste der Force zeigen würde.
function bar.report(force)
  local out = {}
  for _, ship in pairs(ships_of(force)) do
    local groups = {}
    for _, g in pairs(survey(ship.own)) do
      groups[#groups + 1] = {name = g.name, count = g.count, ready = g.ready, ratio = g.ratio, melee = g.melee,
        cadence = cadence(g), power = g.power, tooltip = tooltip(g), style = slot_style(g), tool = tool_for(g.name)}
    end
    local enemies, states = {}, {}
    for j, enemy in pairs(ship.enemies) do
      enemies[j] = enemy.name
      states[j] = state_caption(combat.fight_info(ship.own, enemy))
    end
    out[#out + 1] = {own = ship.own.name, enemies = enemies, states = states, groups = groups,
      sig = signature({ship}, {{groups = groups}})}
  end
  return out
end

-- Jede Sekunde (gui.tick).
function bar.tick()
  local cache = {}  -- je Force einmal rechnen
  for _, player in pairs(game.connected_players) do
    prof.timed("b:tpl", bar.tpl_button, player)
    local force = player.force
    local entry = cache[force.index]
    if not entry then
      local list = ships_of(force)
      local data = {}
      for i, ship in pairs(list) do
        local infos = {}
        for j, enemy in pairs(ship.enemies) do infos[j] = prof.timed("b:info", combat.fight_info, ship.own, enemy) end
        data[i] = {groups = prof.timed("b:survey", survey, ship.own), infos = infos}
      end
      entry = {list = list, data = data, sig = signature(list, data), ids = enemy_key(list)}
      cache[force.index] = entry
    end
    local frame = player.gui.screen[NAME]
    local ps = pstate(player.index)
    -- Auswahl endet, wenn das Feuer-Werkzeug nicht mehr in der Hand ist oder der Kampf vorbei ist.
    if ps.sel then
      local cs = player.cursor_stack
      local own = force.platforms[ps.sel.platform]
      if not (cs and cs.valid_for_read and any_tool(cs.name)) or not (own and own.valid and combat.in_fight(own)) then
        ps.sel = nil
      end
    end
    if ps.pod then
      local cs = player.cursor_stack
      local own = force.platforms[ps.pod.platform]
      if not (cs and cs.valid_for_read and cs.name == podwin.TOOL) or not (own and own.valid and combat.in_fight(own)) then
        ps.pod = nil
      end
    end
    -- Eingeklappt: ein neuer Gegner (nicht unter denen beim Einklappen) klappt die Leiste wieder auf
    if ps.folded then
      local seen = {}
      for _, id in pairs(ps.folded) do seen[id] = true end
      for _, id in pairs(entry.ids) do
        if not seen[id] then ps.folded = nil break end
      end
    end
    local sig = ps.folded and (entry.sig .. "|F" .. #entry.ids) or entry.sig
    if ps.pods_hidden then sig = sig .. "|P" end
    if #entry.list == 0 then
      ps.folded = nil
      if frame then
        ps.location = frame.location
        frame.destroy()
      end
      ps.sig = nil
    elseif not frame or ps.sig ~= sig then
      if frame then ps.location = frame.location end
      build(player, entry.list, entry.data)
      ps.sig = sig
    elseif ps.folded then
      ps.location = frame.location
    else
      ps.location = frame.location
      local body = frame.children[1]
      for i, ship in pairs(entry.list) do
        local section = body[section_name(ship)]
        local d = entry.data[i]
        if section then
          for j, enemy in pairs(ship.enemies) do
            local row = section[enemy_row(enemy)]
            if row then
              -- Lage-Text nur bei Änderung neu setzen (Leistung)
              local st = row.children[1].nh_state
              local k = d.infos[j] and helpers.table_to_json(d.infos[j]) or ""
              ps.cells = ps.cells or {}
              if ps.cells[st.index] ~= k then
                ps.cells[st.index] = k
                st.caption = state_caption(d.infos[j])
                local gb = row.children[1].nh_gate
                if gb then gate_fill(gb, d.infos[j]) end
              end
              local bb = row.nh_board
              if bb then
                local ready = allies.board_ready(ship.own)
                if ps.cells[bb.index] ~= ready then
                  ps.cells[bb.index] = ready
                  bb.number = ready > 0 and ready or nil
                  bb.enabled = ready > 0
                  bb.tooltip = {"nomad-hive.bar-board-tooltip", ready}
                end
              end
            end
          end
          ps.cells = ps.cells or {}
          own_update(section, ship.own, ps)
          local head = section.nh_head
          if head then prof.timed("b:lanes", lane_buttons, head, ps, d.groups) end
          if section.nh_groups then prof.timed("b:groups", group_buttons, section.nh_groups, ps, ship.own) end
          if section.nh_pods then prof.timed("b:pods", pod_buttons, section.nh_pods, ps, ship.own, ship.enemies[1]) end
          if section.nh_grid then
            local modes = lanes.modes_of(ship.own)
            for _, g in pairs(d.groups) do
              local cell = section.nh_grid["t_" .. g.name]
              if cell then
                ps.cells = ps.cells or {}
                fill_cell(cell, g, is_selected(ps, ship, g), modes[g.name], ps.cells)
              end
            end
          end
        end
      end
    end
  end
end

return bar
