-- Hive-Fenster (Wunsch des Users): ein Fenster mit Reitern „Missionen“, „Schilde“, „Satelliten“, geöffnet über den
-- Knopf oben links (player.gui.top). Das Fenster bleibt stehen; jede Sekunde wird nur der Inhalt des gewählten
-- Reiters neu aufgebaut.

local config = require("scripts.config")
local shields = require("scripts.shields")
local sats = require("scripts.satellites")
local sites = require("scripts.hive-sites")
local threat = require("scripts.threat")
local missions = require("scripts.missions")
local lootfly = require("scripts.loot-fly")
local slotbar = require("scripts.slot-bar")

local windows = {}

local TOP = "nh_top_main"
local MAIN = "nh_main"
local TABS = {"missions", "shields", "satellites"}
local RANGES = {{5, "5s"}, {60, "1m"}, {600, "10m"}, {3600, "1h"}}
local BARS, BAR_W, BAR_H = 90, 3, 120

local C_CHARGE = {r = 0.30, g = 0.60, b = 1.00}
local C_USE = {r = 0.95, g = 0.40, b = 0.30}
local C_STORE = {r = 0.30, g = 0.85, b = 0.55}
local C_OK = {r = 0.45, g = 0.90, b = 0.45}
local C_BAD = {r = 1.00, g = 0.40, b = 0.30}
local C_WARN = {r = 1.00, g = 0.75, b = 0.30}

local function state(player)
  storage.nh_win = storage.nh_win or {}
  local s = storage.nh_win[player.index]
  if not s then s = {range = 60, tab = 1}; storage.nh_win[player.index] = s end
  return s
end

local function mw(w)
  if w >= 1e6 then return string.format("%.2f MW", w / 1e6) end
  return string.format("%.0f kW", w / 1e3)
end
local function mj(j) return string.format("%.0f MJ", j / 1e6) end
local function minutes(ticks) return tostring(math.max(1, math.ceil(ticks / 3600))) end
local function loc_name(parent) return config.loc_name(sites.location(parent)) end

local function ensure_button(player)
  local top = player.gui.top
  for _, old in pairs{"nh_top_shield", "nh_top_sat"} do if top[old] then top[old].destroy() end end
  if not top[TOP] then
    top.add{type = "sprite-button", name = TOP, sprite = "item/nh-hive-core", style = "slot_button",
      tooltip = {"nomad-hive.win-main-tooltip"}, tags = {nh = "win_main"}}
  end
end

-- Schiff des Spielers: das, auf dem er steht, sonst das mit den meisten Schildgeneratoren.
local function ship_of(player)
  local p = player.surface.platform
  if p and p.valid then return p end
  local best, n
  for _, q in pairs(player.force.platforms) do
    if q.valid and q.hub then
      local c = q.surface.count_entities_filtered{name = "nh-shield-generator", force = q.force}
      if c > 0 and (not n or c > n) then best, n = q, c end
    end
  end
  return best
end

local function section(parent, caption)
  local head = parent.add{type = "frame", style = "subheader_frame"}
  head.style.horizontally_stretchable = true
  head.add{type = "label", caption = caption, style = "subheader_caption_label"}
  local body = parent.add{type = "flow", direction = "vertical"}
  body.style.padding = {4, 8, 8, 8}
  body.style.vertical_spacing = 4
  return body
end

-- „Ansehen“ erst, wenn die Force die Basis aufgedeckt hat; vorher nur eine grobe Peilung vom Startpunkt aus
-- (User: „Scouten nützt nichts“ – die Basen stehen jetzt irgendwo im Gelände).
local DIR8 = {"e", "se", "s", "sw", "w", "nw", "n", "ne"}
local function view_or_bearing(parent, player, st)
  if not (st.surface and st.surface.valid and st.base_at) then return end
  local at = st.base_at
  if player.force.is_chunk_charted(st.surface, {math.floor(at.x / 32), math.floor(at.y / 32)}) then
    parent.add{type = "button", caption = {"nomad-hive.win-view"}, tooltip = {"nomad-hive.win-view-tooltip"},
      tags = {nh = "win_view", surface = st.surface.index, x = at.x, y = at.y}}
    return
  end
  local d = math.sqrt(at.x * at.x + at.y * at.y)
  local k = (math.floor(math.atan2(at.y, at.x) / (math.pi / 4) + 0.5) % 8) + 1
  local rough = math.floor(d / 50 + 0.5) * 50
  local l = parent.add{type = "label", caption = {"nomad-hive.win-bearing", {"nomad-hive.dir8-" .. DIR8[k]}, rough},
    tooltip = {"nomad-hive.win-bearing-tooltip"}}
  l.style.font_color = {r = 1, g = 0.8, b = 0.4}
end

local function colored(parent, caption, color, font)
  local l = parent.add{type = "label", caption = caption}
  if color then l.style.font_color = color end
  if font then l.style.font = font end
  return l
end

------------------------------------------------------------------------------------------------- Missionen

local ROLE = {mother = "win-role-mother", colony = "win-role-colony", mission = "win-role-mission"}

local function site_row(parent, player, name, st)
  local row = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  row.style.horizontally_stretchable = true
  local top = row.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  top.add{type = "sprite", sprite = st.role == "mother" and "item/nh-hive-core" or
    (st.role == "mission" and "item/nh-hive-data" or "entity/nh-barracks")}
  colored(top, loc_name(name), nil, "default-bold")
  colored(top, {"nomad-hive." .. ROLE[st.role]}, st.role == "mother" and C_BAD or C_WARN)
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  view_or_bearing(top, player, st)
  local info = row.add{type = "flow", direction = "horizontal"}
  info.style.horizontal_spacing = 16
  colored(info, {"nomad-hive.win-buildings", st.base})
  colored(info, st.station and {"nomad-hive.win-station-up"} or {"nomad-hive.win-station-down"}, st.station and C_BAD or C_OK)
  if st.growth then colored(info, {"nomad-hive.win-growth", st.growth.modules, st.growth.max}) end
  if st.no_land then colored(info, {"nomad-hive.win-zone", st.no_land}) end
  if st.founded_at then colored(info, {"nomad-hive.win-since", minutes(game.tick - st.founded_at)}) end
  if st.role == "mission" then
    colored(row, {"nomad-hive.win-reward"}, C_OK)
  end
end

-- Missions-Karten (mehrstufige Missionen, scripts/missions.lua) --------------------------------------------------

local C_DIM = {r = 0.70, g = 0.70, b = 0.70}
local C_HEAD = {r = 1.00, g = 0.85, b = 0.55}

local function clock(ticks)
  local s = math.max(0, math.floor(ticks / 60))
  if s >= 3600 then
    return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor((s % 3600) / 60), s % 60)
  end
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function sprite_ok(path) return path and helpers.is_valid_sprite_path(path) end

-- Zeichen für Phasen/Ziele als Rich-Text-Bild, sonst einfacher Text (falls ein Sprite fehlt).
local MARKS = {done = {"utility/check_mark_green", "virtual-signal/signal-check", "+"},
  active = {"virtual-signal/right-arrow", "virtual-signal/signal-right-arrow", ">"},
  todo = {"virtual-signal/signal-dot", "-"}}
local mark_cache = {}
local function mark(state)
  if not mark_cache[state] then
    local opts = MARKS[state]
    mark_cache[state] = opts[#opts]
    for i = 1, #opts - 1 do
      if sprite_ok(opts[i]) then mark_cache[state] = "[img=" .. opts[i] .. "]" break end
    end
  end
  return mark_cache[state]
end

local function wrap(label, width)
  label.style.single_line = false
  label.style.maximal_width = width or 760
  return label
end

-- Beute als Symbole mit Anzahl.
local function loot_row(parent, list, caption)
  if not list or #list == 0 then return end
  local row = parent.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 2
  if caption then colored(row, caption, C_OK) end
  for _, it in pairs(list) do
    local name, count = it.name or it[1], it.count or it[2]
    local quality = it.quality and prototypes.quality[it.quality]
    if prototypes.item[name] then
      local b = row.add{type = "sprite-button", sprite = "item/" .. name, number = count, style = "transparent_slot",
        tooltip = quality and {"", prototypes.item[name].localised_name, " (", quality.localised_name, ") × ", tostring(count)}
          or {"", prototypes.item[name].localised_name, " × ", tostring(count)}}
      if quality then b.quality = quality end
    end
  end
end

local function bar(parent, value, color, width)
  local b = parent.add{type = "progressbar", value = math.max(0, math.min(1, value))}
  b.style.width = width or 180
  if color then b.style.color = color end
  return b
end

-- Eine Zeile je Ziel: Text, Zustand, ggf. Fortschrittsbalken.
local function objective_line(parent, obj, phase_state, st)
  local row = parent.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  row.style.left_padding = 26
  local done = obj.done
  local mark_ = row.add{type = "label", caption = done and mark("done") or mark("todo")}
  mark_.style.width = 18
  local key = obj.k == "orbit" and (obj.station and "orbit-station" or ("orbit-" .. (obj.label or "escort")))
    or ((obj.k == "kill" or obj.k == "seize") and (obj.k .. "-" .. obj.label) or obj.k)
  local text = colored(row, {"nomad-hive-mobj." .. key}, done and C_DIM or nil)
  text.style.width = 230
  if done then
    colored(row, {"nomad-hive.win-obj-done"}, C_OK)
    return
  end
  if obj.k == "orbit" then
    if obj.eta then
      colored(row, phase_state == "active" and {"nomad-hive.win-obj-eta", clock(obj.eta)} or {"nomad-hive.win-obj-later"}, C_WARN)
    elseif phase_state ~= "active" and not obj.station then
      colored(row, {"nomad-hive.win-obj-later"}, C_DIM)
    else
      colored(row, {"nomad-hive.win-obj-ships", obj.alive or 0}, C_BAD)
    end
  elseif obj.k == "kill" then
    local total = math.max(1, obj.total or 0)
    local gone = math.max(0, (obj.total or 0) - (obj.left or 0))
    bar(row, gone / total, C_BAD)
    colored(row, {"nomad-hive.win-obj-count", gone, obj.total or 0})
  elseif obj.k == "camps" then
    local total = math.max(1, obj.total or 0)
    local gone = math.max(0, (obj.total or 0) - (obj.alive or 0))
    bar(row, gone / total, C_BAD)
    colored(row, {"nomad-hive.win-obj-count", gone, obj.total or 0})
  elseif obj.k == "hold" then
    bar(row, (obj.have or 0) / math.max(1, obj.need or 1), C_CHARGE)
    colored(row, {"", clock(obj.have or 0), " / ", clock(obj.need or 0)})
    if phase_state ~= "active" then colored(row, {"nomad-hive.win-obj-later"}, C_DIM) end
  elseif obj.k == "base" then
    colored(row, {"nomad-hive.win-buildings", st.base or 0}, C_WARN)
  elseif obj.k == "seize" then
    bar(row, (obj.have or 0) / math.max(1, obj.need or 1), C_CHARGE)
    colored(row, {"", clock(obj.have or 0), " / ", clock(obj.need or 0)})
    if obj.contested then colored(row, {"nomad-hive.win-obj-contested"}, C_BAD) end
    local icons = row.add{type = "flow", direction = "horizontal"}
    for _, it in pairs(obj.vault or {}) do
      if prototypes.item[it[1]] then
        icons.add{type = "sprite", sprite = "item/" .. it[1], tooltip = {"", prototypes.item[it[1]].localised_name, " x", it[2]}}
      end
    end
  end
end

-- Schiff, das „Kurs setzen“ bewegt: das, auf dem der Spieler steht, sonst das größte der Force.
local function course_platform(player)
  local p = player.surface.platform
  if p and p.valid and p.force == player.force then return p end
  local best, n
  for _, q in pairs(player.force.platforms) do
    if q.valid and q.hub and q.surface then
      local c = q.surface.count_entities_filtered{force = q.force}
      if not n or c > n then best, n = q, c end
    end
  end
  return best
end

local function mission_card(parent, player, name, st)
  local pr = st.progress
  local frame = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  frame.style.horizontally_stretchable = true
  -- Abstände gehen nur an Flows, nicht am Rahmen selbst
  local card = frame.add{type = "flow", direction = "vertical"}
  card.style.horizontally_stretchable = true
  card.style.vertical_spacing = 6
  -- Kopf: Symbol, Name, Ort, Phase, Knöpfe
  local top = card.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  top.style.horizontal_spacing = 10
  local icon = (pr and sprite_ok(pr.icon)) and pr.icon or "item/nh-hive-data"
  top.add{type = "sprite-button", sprite = icon, style = "slot_button", enabled = false}
  local names = top.add{type = "flow", direction = "vertical"}
  names.style.vertical_spacing = 0
  local head = (pr and pr.type == "kolonie") and {"nomad-hive.mission-colony-title"}
    or (st.mission and {"nomad-hive-mission." .. st.mission}) or loc_name(name)
  colored(names, head, C_HEAD, "default-large-bold")
  local sub = {"", loc_name(name)}
  if pr then
    sub[#sub + 1] = "  ·  "
    sub[#sub + 1] = pr.done and {"nomad-hive.win-mission-done"} or {"nomad-hive.win-phase-of", math.min(pr.phase, pr.count), pr.count}
    if pr.chain then
      sub[#sub + 1] = "  ·  "
      sub[#sub + 1] = {"nomad-hive.slot-bar-chain", pr.chain.leg, pr.chain.legs}
    end
  end
  if st.founded_at then
    sub[#sub + 1] = "  ·  "
    sub[#sub + 1] = {"nomad-hive.win-since", minutes(game.tick - st.founded_at)}
  end
  colored(names, sub, C_DIM)
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  if not (pr and pr.done) then
    top.add{type = "button", caption = {"nomad-hive.win-course"}, tooltip = {"nomad-hive.win-course-tooltip"},
      tags = {nh = "win_course", location = sites.location(name)}}
  end
  view_or_bearing(top, player, st)
  if pr and not pr.done and st.role == "mission" then
    top.add{type = "button", caption = {"nomad-hive.slot-bar-abort"}, tooltip = {"nomad-hive.slot-bar-abort-tooltip"},
      style = "red_button", tags = {nh = "slot_abort", parent = name}}
  end
  -- Lagebericht
  if pr and pr.type == "kolonie" then
    wrap(colored(card, {"nomad-hive.mission-colony-text"}, C_DIM))
  elseif st.mission then
    wrap(colored(card, {"nomad-hive-mission-text." .. st.mission}, C_DIM))
  end
  if not pr then
    colored(card, {"nomad-hive.win-reward"}, C_OK)
    return
  end
  -- Gesamtfortschritt
  local done_phases = pr.done and pr.count or (pr.phase - 1)
  local total_bar = bar(card, done_phases / pr.count, C_OK)
  total_bar.style.horizontally_stretchable = true
  total_bar.style.maximal_width = 4000
  -- Phasen
  local list = card.add{type = "flow", direction = "vertical"}
  list.style.vertical_spacing = 2
  for idx, ph in ipairs(pr.phases) do
    local head = list.add{type = "flow", direction = "horizontal"}
    head.style.vertical_align = "center"
    head.style.horizontal_spacing = 6
    local sym = mark(ph.state)
    local m = head.add{type = "label", caption = sym}
    m.style.width = 18
    if ph.state == "active" then m.style.font_color = C_WARN end
    colored(head, {"", {"nomad-hive.win-phase", idx}, ": ", {"nomad-hive-mphase." .. ph.key}},
      ph.state == "done" and C_DIM or (ph.state == "active" and C_WARN or nil), "default-bold")
    if ph.loot then
      local f2 = head.add{type = "empty-widget"}
      f2.style.horizontally_stretchable = true
      loot_row(head, ph.loot, ph.state == "done" and {"nomad-hive.win-phase-loot-got"} or {"nomad-hive.win-phase-loot"})
    end
    if ph.state == "active" then
      local t = wrap(colored(list, {"nomad-hive-mphase-text." .. ph.key}, C_DIM), 700)
      t.style.left_padding = 26
    end
    if ph.state ~= "done" then
      for _, obj in ipairs(ph.objectives) do objective_line(list, obj, ph.state, st) end
    end
  end
  -- Belohnung und Lage
  local def = st.base_kind and config.SHIPS[st.base_kind]
  local final = {}
  if pr.type == "kolonie" then
    for _, it in pairs(config.BASE_LOOT) do final[#final + 1] = it end
  else
    for _, it in pairs(config.MISSION.loot) do final[#final + 1] = it end
    for _, it in pairs(def and def.loot or {}) do final[#final + 1] = it end
    for _, it in pairs(pr and pr.bonus or {}) do final[#final + 1] = it end
  end
  loot_row(card, final, pr.chain and pr.chain.leg < pr.chain.legs and {"nomad-hive.win-chain-reward", pr.chain.legs}
    or {"nomad-hive.win-mission-reward"})
  local info = card.add{type = "flow", direction = "horizontal"}
  info.style.horizontal_spacing = 16
  colored(info, {"nomad-hive.win-buildings", st.base}, C_DIM)
  if st.tier then colored(info, {"nomad-hive.win-mission-tier", st.tier}, C_HEAD) end
  colored(info, st.station and {"nomad-hive.win-station-up"} or {"nomad-hive.win-station-down"}, st.station and C_BAD or C_OK)
  if st.no_land then colored(info, {"nomad-hive.win-zone", st.no_land}, C_DIM) end
  if st.growth then colored(info, {"nomad-hive.win-growth", st.growth.modules, st.growth.max}, C_DIM) end
end

local function fill_missions(body, player)
  local force = player.force
  local shown = {mother = {}, mission = {}, colony = {}}
  local leftover = {}
  for _, name in pairs(sites.list()) do
    local st = sites.status(name)
    local running = st and st.progress and not st.progress.done
    if st and force.is_space_location_unlocked(sites.location(name)) then
      if running or (st.progress and not st.destroyed) then
        table.insert(shown.mission, {name = name, st = st})
      elseif not st.destroyed then
        table.insert(shown[st.role], {name = name, st = st})
      elseif st.role ~= "mother" and not st.wiped then
        leftover[#leftover + 1] = {name = name, st = st}
      end
    end
  end
  -- Missionen: aktive zuerst, dann nach Phase
  table.sort(shown.mission, function(a, b)
    local pa, pb = a.st.progress, b.st.progress
    return (pa and pa.phase or 0) > (pb and pb.phase or 0)
  end)
  local ov = sites.mission_overview()
  local mb = section(body, {"nomad-hive.win-head-missions", ov.open, ov.max})
  if ov.next_in then colored(mb, {"nomad-hive.win-next-signal", minutes(ov.next_in)}, C_DIM) end
  -- Beute, die im Orbit wartet (niemand war da, als sie fällig wurde)
  for _, name in pairs(config.SLOTS) do
    local wait = lootfly.waiting_at(sites.location(name))
    if #wait > 0 then loot_row(mb, wait, {"nomad-hive.win-loot-waiting", loc_name(name)}) end
  end
  if #shown.mission == 0 then
    colored(mb, {"nomad-hive.win-no-missions"})
  end
  for _, e in ipairs(shown.mission) do mission_card(mb, player, e.name, e.st) end
  -- Erledigte Plätze, deren Oberfläche noch steht (User: „Planetenoberfläche löschen“)
  if #leftover > 0 then
    local lb = section(body, {"nomad-hive.win-head-leftover", #leftover})
    for _, e in ipairs(leftover) do
      local row = lb.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 10
      local n = colored(row, loc_name(e.name), nil, "default-bold")
      n.style.width = 200
      local fill = row.add{type = "empty-widget"}
      fill.style.horizontally_stretchable = true
      row.add{type = "button", style = "red_button", enabled = not e.st.wipe,
        caption = e.st.wipe and {"nomad-hive.slot-bar-wipe-pending"} or {"nomad-hive.slot-bar-wipe"},
        tooltip = {"nomad-hive.slot-bar-wipe-tooltip"}, tags = {nh = "slot_wipe", parent = e.name}}
    end
  end
  for _, role in ipairs{"colony", "mother"} do
    if #shown[role] > 0 then
      local b = section(body, {"nomad-hive.win-head-" .. role, #shown[role]})
      for _, e in ipairs(shown[role]) do site_row(b, player, e.name, e.st) end
    end
  end
  -- Abgeschlossene Missionen
  local log_ = missions.log()
  if #log_ > 0 then
    local lb = section(body, {"nomad-hive.win-head-done", #log_})
    for _, e in ipairs(log_) do
      local row = lb.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 10
      row.add{type = "label", caption = mark("done")}
      local head = (e.type == "kolonie" or not (e.kind and config.SHIPS[e.kind] and config.SHIPS[e.kind].mission))
        and {(e.type == "kolonie") and "nomad-hive.mission-colony-title" or "nomad-hive.mission-generic-title"}
        or {"nomad-hive-mission." .. e.kind}
      local n = colored(row, head, nil, "default-bold")
      n.style.width = 200
      local w = colored(row, {"nomad-hive.win-done-line", loc_name(e.parent), minutes(e.took), minutes(game.tick - e.done)}, C_DIM)
      w.style.width = 330
      loot_row(row, e.loot)
    end
  end
  local ships = sites.spotted_ships(force)
  if #ships > 0 then
    local b = section(body, {"nomad-hive.win-head-ships"})
    for _, cs in pairs(ships) do
      colored(b, {"nomad-hive.win-colony-ship", loc_name(cs.parent), minutes(math.max(0, cs.rest))}, C_BAD)
    end
  end
  local pending = threat.pending(force)
  if #pending > 0 then
    local b = section(body, {"nomad-hive.win-head-production"})
    for _, t in pairs(pending) do
      local who = t.hive and (sites.is_mother(t.hive) and loc_name(t.hive) or {"nomad-hive.colony-at", loc_name(t.hive)}) or "?"
      colored(b, {"nomad-hive.win-production", threat.ship_name(t.kind), who, minutes(t.rest),
        t.invasion and {"nomad-hive.win-invasion"} or ""}, t.invasion and C_BAD or nil)
    end
  end
end

------------------------------------------------------------------------------------------------- Schilde

local function series(hist, field, seconds)
  local n = #hist
  local from = math.max(1, n - seconds + 1)
  local count = n - from + 1
  local out = {}
  for i = 1, BARS do
    local a = from + math.floor((i - 1) * count / BARS)
    local b = from + math.floor(i * count / BARS) - 1
    local sum, cnt = 0, 0
    for k = a, math.max(a, math.min(b, n)) do
      local h = hist[k]
      if h then sum = sum + (h[field] or 0); cnt = cnt + 1 end
    end
    out[i] = cnt > 0 and sum / cnt or 0
  end
  return out
end

local function header_card(parent, title, big, sub, value, color)
  local card = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  card.style.width = 250
  colored(card, title, nil, "default-bold")
  colored(card, big, color, "default-large-bold")
  local bar = card.add{type = "progressbar", value = math.max(0, math.min(1, value))}
  bar.style.horizontally_stretchable = true
  bar.style.color = color
  colored(card, sub, {r = 0.7, g = 0.7, b = 0.7})
end

local function graph(parent, title, values, style, fmt, color, range_label)
  local card = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  colored(card, title, color, "default-bold")
  local maxv = 0
  for _, v in pairs(values) do if v > maxv then maxv = v end end
  local body = card.add{type = "flow", direction = "horizontal"}
  local axis = body.add{type = "flow", direction = "vertical"}
  axis.style.height = BAR_H
  axis.style.width = 58
  colored(axis, fmt(maxv))
  local mid = axis.add{type = "empty-widget"}
  mid.style.vertically_stretchable = true
  colored(axis, fmt(maxv / 2))
  local mid2 = axis.add{type = "empty-widget"}
  mid2.style.vertically_stretchable = true
  colored(axis, "0")
  local area = body.add{type = "frame", style = "deep_frame_in_shallow_frame"}
  local bars = area.add{type = "flow", direction = "horizontal"}
  bars.style.vertical_align = "bottom"
  bars.style.horizontal_spacing = 0
  bars.style.height = BAR_H
  bars.style.width = BARS * BAR_W
  for _, v in ipairs(values) do
    local b = bars.add{type = "empty-widget", style = style}
    b.style.width = BAR_W
    b.style.height = maxv > 0 and math.max(1, math.floor(v / maxv * BAR_H)) or 1
  end
  local t = card.add{type = "flow", direction = "horizontal"}
  t.style.left_padding = 62
  colored(t, "-" .. range_label, {r = 0.6, g = 0.6, b = 0.6})
  local sp = t.add{type = "empty-widget"}
  sp.style.horizontally_stretchable = true
  colored(t, {"nomad-hive.win-now"}, {r = 0.6, g = 0.6, b = 0.6})
end

local function fill_shields(body, player)
  local p = ship_of(player)
  local st = p and shields.status(p)
  local b = section(body, {"nomad-hive.win-shield-title", p and p.name or "-"})
  if not st then
    colored(b, {"nomad-hive.win-shield-none"})
    return
  end
  local use = st.feed + st.hits
  local net = st.charge - st.hits
  local cards = b.add{type = "flow", direction = "horizontal"}
  cards.style.horizontal_spacing = 8
  local peak = math.max(st.charge, use, 1)
  header_card(cards, {"nomad-hive.win-head-charge"}, mw(st.charge), {"nomad-hive.win-sub-charge"}, st.charge / peak, C_CHARGE)
  header_card(cards, {"nomad-hive.win-head-use"}, mw(use), {"nomad-hive.win-sub-use", mw(st.feed), mw(st.hits)}, use / peak, C_USE)
  local missing = st.battery_max - st.battery
  local sub
  if missing > 1e5 and net > 1000 then sub = {"nomad-hive.gui-shield-full-in", minutes(missing / net * 60)}
  elseif net < -1000 and st.battery > 0 then sub = {"nomad-hive.gui-shield-empty-in", tostring(math.ceil(st.battery / -net))}
  else sub = {"nomad-hive.win-sub-store", mj(st.battery_max)} end
  header_card(cards, {"nomad-hive.win-head-store"}, mj(st.battery),
    sub, st.battery_max > 0 and st.battery / st.battery_max or 0, C_STORE)

  local ranges = b.add{type = "flow", direction = "horizontal"}
  ranges.style.horizontal_spacing = 4
  local sel = state(player).range
  local sel_label = "1m"
  for _, r in ipairs(RANGES) do
    local btn = ranges.add{type = "button", caption = r[2], tags = {nh = "win_range", sec = r[1]},
      style = r[1] == sel and "green_button" or "button"}
    btn.style.width = 70
    if r[1] == sel then sel_label = r[2] end
  end

  local hist = shields.history(p.surface)
  local graphs = b.add{type = "flow", direction = "horizontal"}
  graphs.style.horizontal_spacing = 8
  graph(graphs, {"nomad-hive.win-graph-charge"}, series(hist, "c", sel), "nh_bar_charge", mw, C_CHARGE, sel_label)
  graph(graphs, {"nomad-hive.win-graph-use"}, series(hist, "u", sel), "nh_bar_use", mw, C_USE, sel_label)
  graph(graphs, {"nomad-hive.win-graph-store"}, series(hist, "s", sel), "nh_bar_store", mj, C_STORE, sel_label)

  -- Generatoren einzeln (wie die Verbraucher-Liste im Stromnetz-Fenster).
  local gens = shields.generator_list(p)
  local lb = section(body, {"nomad-hive.win-head-gens", st.active, st.failed})
  local table_ = lb.add{type = "table", column_count = 2}
  table_.style.horizontal_spacing = 16
  for i, g in ipairs(gens) do
    local cell = table_.add{type = "flow", direction = "horizontal"}
    cell.style.vertical_align = "center"
    cell.add{type = "sprite-button", sprite = "item/nh-shield-generator", style = "slot_button", number = i}
    local col = cell.add{type = "flow", direction = "vertical"}
    local bar = col.add{type = "progressbar", value = g.cap > 0 and g.buf / g.cap or 0}
    bar.style.width = 200
    bar.style.color = g.failed and C_BAD or C_CHARGE
    local state_text = g.failed and {"nomad-hive.win-gen-down"} or (g.powered and {"nomad-hive.win-gen-up"} or {"nomad-hive.win-gen-nopower"})
    colored(col, {"", mj(g.buf), " / ", mj(g.cap), " – ", state_text, " – ", {"nomad-hive.win-gen-radius", g.radius}},
      g.failed and C_BAD or (g.powered and nil or C_WARN))
  end
  local surface = p.surface
  local nb = surface.count_entities_filtered{name = "nh-shield-battery", force = p.force}
  local nc = surface.count_entities_filtered{name = "nh-shield-capacitor", force = p.force}
  local store = section(body, {"nomad-hive.win-head-storage"})
  local row = store.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  if nb > 0 then
    row.add{type = "sprite-button", sprite = "item/nh-shield-battery", style = "slot_button", number = nb}
    colored(row, {"nomad-hive.win-line-battery"})
  end
  if nc > 0 then
    row.add{type = "sprite-button", sprite = "item/nh-shield-capacitor", style = "slot_button", number = nc}
    colored(row, {"nomad-hive.win-line-capacitor"})
  end
  if st.charge < 1000 and missing > 1e5 then colored(store, {"nomad-hive.gui-shield-no-surplus"}, C_WARN) end
end

------------------------------------------------------------------------------------------------- Satelliten

local function fill_satellites(body, player)
  local report = sats.report(player.force)
  local b = section(body, {"nomad-hive.win-sat-title"})
  if #report == 0 then
    colored(b, {"nomad-hive.win-sat-none"})
    return
  end
  for _, r in pairs(report) do
    local row = b.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
    row.style.horizontally_stretchable = true
    local top = row.add{type = "flow", direction = "horizontal"}
    top.style.vertical_align = "center"
    top.add{type = "sprite", sprite = "item/nh-recon-satellite"}
    colored(top, config.loc_name(r.location), nil, "default-bold")
    local fill = top.add{type = "empty-widget"}
    fill.style.horizontally_stretchable = true
    top.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
      tags = {nh = "sat_control", location = r.location}}
    colored(row, r.scanning and {"nomad-hive.win-sat-scanning"} or {"nomad-hive.win-sat-life", string.format("%.1f", r.hours)},
      r.danger and C_BAD or nil)
    if r.danger then colored(row, {"nomad-hive.win-sat-danger"}, C_BAD) end
    for _, name in pairs(r.ships) do colored(row, {"nomad-hive.gui-sat-ship", name}, C_WARN) end
  end
end

------------------------------------------------------------------------------------------------- Fenster

local FILL = {missions = fill_missions, shields = fill_shields, satellites = fill_satellites}

local function build(player)
  local old = player.gui.screen[MAIN]
  if old then old.destroy() end
  local f = player.gui.screen.add{type = "frame", name = MAIN, direction = "vertical"}
  local bar = f.add{type = "flow", direction = "horizontal"}
  bar.drag_target = f
  bar.add{type = "label", caption = {"nomad-hive.win-main-title"}, style = "frame_title"}.drag_target = f
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = f
  bar.add{type = "sprite-button", sprite = "utility/close", style = "frame_action_button", tags = {nh = "win_close"}}
  local inner = f.add{type = "frame", style = "inside_deep_frame", direction = "vertical"}
  local pane = inner.add{type = "tabbed-pane", name = "pane"}
  for _, key in ipairs(TABS) do
    local tab = pane.add{type = "tab", caption = {"nomad-hive.win-tab-" .. key}}
    local scroll = pane.add{type = "scroll-pane", name = key, direction = "vertical"}
    scroll.style.maximal_height = 720
    scroll.style.minimal_width = 820
    pane.add_tab(tab, scroll)
  end
  pane.selected_tab_index = state(player).tab
  f.auto_center = true
  return f
end

local function refresh(player)
  local f = player.gui.screen[MAIN]
  if not f then return end
  local pane = f.children[2] and f.children[2].pane
  if not pane then return end
  local idx = pane.selected_tab_index or 1
  state(player).tab = idx
  local key = TABS[idx]
  local scroll = pane[key]
  if not scroll then return end
  scroll.clear()
  -- Fehler im Fenster nicht zum Absturz werden lassen: als Text anzeigen (und ins Log).
  local ok, err = pcall(FILL[key], scroll, player)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    scroll.add{type = "label", caption = "Fehler: " .. tostring(err)}
  end
end

function windows.open(player, tab)
  if tab then state(player).tab = tab end
  local ok, err = pcall(build, player)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    player.print("Nomad Hive: Fenster-Fehler – " .. tostring(err))
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() end
    return
  end
  refresh(player)
end

function windows.tick()
  slotbar.tick()
  for _, player in pairs(game.connected_players) do
    ensure_button(player)
    if player.gui.screen[MAIN] then
      local idx = state(player).tab
      -- Schilde jede Sekunde, die anderen Reiter alle 5 s.
      if TABS[idx] == "shields" or game.tick % 300 < 60 then refresh(player) end
    end
  end
end

-- Reiter gewechselt (User, 2026-12-03: „wenn man auf Missionen oder Satelliten drückt, wartet man manchmal 5 s“):
-- der neue Reiter wurde erst beim nächsten 5-s-Takt gefüllt. Jetzt sofort.
function windows.on_tab_changed(event)
  local el = event.element
  if not (el and el.valid and el.name == "pane") then return end
  local player = game.get_player(event.player_index)
  if player and player.gui.screen[MAIN] then refresh(player) end
end

function windows.on_click(event)
  if slotbar.on_click(event) then return true end
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "win_main" then
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() else windows.open(player) end
  elseif tags.nh == "win_shield" then
    windows.open(player, 2)
  elseif tags.nh == "win_sat" then
    windows.open(player, 3)
  elseif tags.nh == "win_close" then
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() end
  elseif tags.nh == "win_range" then
    state(player).range = tags.sec
    refresh(player)
  elseif tags.nh == "win_view" then
    local surface = game.surfaces[tags.surface]
    if surface then
      player.set_controller{type = defines.controllers.remote, surface = surface, position = {tags.x, tags.y}}
    end
  elseif tags.nh == "win_course" then
    -- Vorübergehender Halt im Flugplan des Schiffs (Spieler steht darauf, sonst das größte), sofort losfliegen.
    local p = course_platform(player)
    if not p then
      player.print({"nomad-hive.win-course-none"})
    else
      local ok = pcall(function()
        local sch = p.get_schedule()
        local idx = sch.add_record{station = tags.location, temporary = true}
        sch.go_to_station(idx)
        p.paused = false
      end)
      if ok then
        player.print({"nomad-hive.win-course-set", p.name, config.loc_name(tags.location)})
      else
        player.print({"nomad-hive.win-course-fail", p.name})
      end
    end
  else
    return false
  end
  return true
end

return windows
