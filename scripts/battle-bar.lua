-- Gefechtsleiste (User, 2026-12-02: „während dem Schiffskampf eine Minibar, die alle verfügbaren Geschütze
-- anzeigt“): solange ein Schiff der Force kämpft, oben am Bildschirm je Gegner eine Zeile mit allen eigenen
-- Geschützen, ein Feld je Art: Anzahl, Farbe = bereit (grau alle, gelb teils, rot keins), Balken = Munition bzw.
-- Ladung, Tooltip mit Details. Dazu Lage (Feind-Geschütze, Hub) und Knöpfe Zielen/Ansehen.
-- Jede Sekunde aus gui.tick; neu gebaut nur bei geänderter Zusammensetzung, sonst Werte in place (Tooltips
-- flackern sonst). Platz verschiebbar, je Spieler gemerkt.

local config = require("scripts.config")
local combat = require("scripts.combat")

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

local function state_caption(info)
  if not info then return "" end
  if info.starts_in > 0 then return {"nomad-hive.gui-fight-starts", info.starts_in} end
  if info.hub and (info.hub_shielded or 0) > 0 then
    return {"nomad-hive.bar-enemy-shielded", info.turrets, math.floor(info.hub * 100 + 0.5), info.hub_shielded}
  end
  if info.hub then
    return {"nomad-hive.bar-enemy", info.turrets, math.floor(info.hub * 100 + 0.5)}
  end
  return {"nomad-hive.bar-enemy-nohub", info.turrets}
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
local MAX_TARGETS = 30

-- Gewählte Waffe des Spielers (ps.sel = {platform, enemy, name}; name "*" = alle).
local function is_selected(ps, ship, g)
  local s = ps and ps.sel
  return s ~= nil and not g.melee and s.platform == ship.own.index and (s.name == "*" or s.name == g.name)
end

local function fill_cell(cell, g, selected)
  local b, p = cell.nh_b, cell.nh_p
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

local function build(player, list, data)
  local ps = pstate(player.index)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  place(player, frame)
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
    head.add{type = "button", style = "red_button", caption = {"nomad-hive.bar-fire-all"},
      tooltip = {"nomad-hive.bar-fire-all-tooltip"}, tags = {nh = "bb_all", platform = ship.own.index}}
    -- je Gegner eine Zeile: Name, Lage, Ansehen (mit gewählter Waffe: Ziel-Ansicht dorthin wechseln)
    for j, enemy in pairs(ship.enemies) do
      local row = section.add{type = "flow", name = enemy_row(enemy), direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 6
      row.style.left_padding = 22
      row.add{type = "label", caption = {"nomad-hive.bar-against", enemy.name}}
      row.add{type = "label", name = "nh_state", caption = state_caption(d.infos[j])}
      local fill = row.add{type = "empty-widget"}
      fill.style.horizontally_stretchable = true
      row.add{type = "button", caption = {"nomad-hive.gui-view"}, tooltip = {"nomad-hive.bar-view-tooltip"},
        tags = {nh = "bb_view", platform = ship.own.index, enemy = enemy.index}}
    end
    if #d.groups == 0 then
      section.add{type = "label", caption = {"nomad-hive.bar-none"}, style = "bold_red_label"}
    else
      local grid = section.add{type = "table", name = "nh_grid", column_count = math.min(COLUMNS, #d.groups)}
      grid.style.horizontal_spacing = 2
      grid.style.vertical_spacing = 2
      for _, g in pairs(d.groups) do
        local cell = grid.add{type = "flow", name = "t_" .. g.name, direction = "vertical"}
        cell.style.vertical_spacing = 0
        cell.add{type = "sprite-button", name = "nh_b", sprite = sprite_of(g.name),
          tags = not g.melee and {nh = "bb_fire", platform = ship.own.index, name = g.name} or nil}
        cell.add{type = "progressbar", name = "nh_p"}
        fill_cell(cell, g, is_selected(ps, ship, g))
      end
    end
  end
  return frame
end

-- Signatur: welche Kämpfe, welche Geschütz-Arten – ändert sie sich, wird neu gebaut.
-- VERSION: bei Änderungen am Aufbau hochzählen, damit eine Leiste aus einem alten Spielstand neu gebaut wird.
local VERSION = 4
local function signature(list, data)
  local parts = {"v" .. VERSION}
  for i, ship in pairs(list) do
    parts[#parts + 1] = section_name(ship)
    for _, enemy in pairs(ship.enemies) do parts[#parts + 1] = enemy_row(enemy) end
    for _, g in pairs(data[i].groups) do parts[#parts + 1] = g.name end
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
function bar.on_click(event, player)
  local tags = event.element.tags
  local own = player.force.platforms[tags.platform]
  if not (own and own.valid and combat.in_fight(own)) then return end
  local ps = pstate(player.index)
  local enemies = {}
  for _, fight in pairs(fights_of(player.force)) do
    if fight.own == own then enemies[#enemies + 1] = fight.enemy end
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
  if ps.sel and ps.sel.platform == own.index and ps.sel.name == name then
    -- abwählen
    ps.sel = nil
    local cs = player.cursor_stack
    if cs and cs.valid_for_read and is_tool(cs.name) then player.clear_cursor() end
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
  if not player.force.is_chunk_charted(enemy.surface, {0, 0}) then player.force.chart_all(enemy.surface) end
  local center = enemy.hub and enemy.hub.valid and enemy.hub.position or {x = 0, y = 0}
  player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = center}
  pcall(function() player.zoom = 0.6 end)
  -- Werkzeug erst nach dem Wechsel in die Hand (der Wechsel leert sie).
  local ok = player.clear_cursor() and player.cursor_stack and player.cursor_stack.set_stack{name = tool_for(name)}
  if ok then
    say(player, {"nomad-hive.bar-pick-target"}, {r = 1, g = 0.85, b = 0.3})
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
function bar.on_selected(event, alt)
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
    local force = player.force
    local entry = cache[force.index]
    if not entry then
      local list = ships_of(force)
      local data = {}
      for i, ship in pairs(list) do
        local infos = {}
        for j, enemy in pairs(ship.enemies) do infos[j] = combat.fight_info(ship.own, enemy) end
        data[i] = {groups = survey(ship.own), infos = infos}
      end
      entry = {list = list, data = data, sig = signature(list, data)}
      cache[force.index] = entry
    end
    local frame = player.gui.screen[NAME]
    local ps = pstate(player.index)
    -- Auswahl endet, wenn das Feuer-Werkzeug nicht mehr in der Hand ist oder der Kampf vorbei ist.
    if ps.sel then
      local cs = player.cursor_stack
      local own = force.platforms[ps.sel.platform]
      if not (cs and cs.valid_for_read and is_tool(cs.name)) or not (own and own.valid and combat.in_fight(own)) then
        ps.sel = nil
      end
    end
    if #entry.list == 0 then
      if frame then
        ps.location = frame.location
        frame.destroy()
      end
      ps.sig = nil
    elseif not frame or ps.sig ~= entry.sig then
      if frame then ps.location = frame.location end
      build(player, entry.list, entry.data)
      ps.sig = entry.sig
    else
      ps.location = frame.location
      local body = frame.children[1]
      for i, ship in pairs(entry.list) do
        local section = body[section_name(ship)]
        local d = entry.data[i]
        if section then
          for j, enemy in pairs(ship.enemies) do
            local row = section[enemy_row(enemy)]
            if row then row.nh_state.caption = state_caption(d.infos[j]) end
          end
          if section.nh_grid then
            for _, g in pairs(d.groups) do
              local cell = section.nh_grid["t_" .. g.name]
              if cell then fill_cell(cell, g, is_selected(ps, ship, g)) end
            end
          end
        end
      end
    end
  end
end

return bar
