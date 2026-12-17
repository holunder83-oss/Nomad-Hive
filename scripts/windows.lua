-- Hive-Fenster (Wunsch des Users): Knöpfe oben links (player.gui.top) – Hive-Kern = Missionen, Satellit =
-- Satelliten (User, 2026-12-04: „Satelliten-Knopf nicht im Missionsmenü, sondern oben neben dem Hive-Knopf“).
-- Zwei eigene Fenster; das Hive-Fenster hat Reiter (Missionen, Aufträge, Hive, Verlauf, 2026-12-05); der Inhalt
-- wird alle 5 s neu aufgebaut.

local config = require("scripts.config")
local shieldnet = require("scripts.shield-net")
local sats = require("scripts.satellites")
local sites = require("scripts.hive-sites")
local threat = require("scripts.threat")
local missions = require("scripts.missions")
local lootfly = require("scripts.loot-fly")
local slotbar = require("scripts.slot-bar")
local swarm = require("scripts.swarm")
local skills = require("scripts.hive-skills")
local civil = require("scripts.civil")
local menace = require("scripts.menace")
local intel = require("scripts.intel")
local groundops = require("scripts.ground-ops")

local windows = {}

local TOP = "nh_top_main"
local TOP_SAT = "nh_top_sat"
local MAIN = "nh_main"
-- Schilde haben ein eigenes Fenster je Schiff (scripts/shield-net.lua, Knopf am Hub).
-- Je Fenster: Name im Bildschirm, Titel, Inhalt (FILL weiter unten)
local WINDOWS = {missions = {name = MAIN, title = {"nomad-hive.win-main-title"}},
  satellites = {name = "nh_sat_win", title = {"nomad-hive.win-tab-satellites"}}}

local C_CHARGE = {r = 0.30, g = 0.60, b = 1.00}
local C_OK = {r = 0.45, g = 0.90, b = 0.45}
local C_BAD = {r = 1.00, g = 0.40, b = 0.30}
local C_WARN = {r = 1.00, g = 0.75, b = 0.30}

local function state(player)
  storage.nh_win = storage.nh_win or {}
  local s = storage.nh_win[player.index]
  if not s then s = {range = 60, tab = 1}; storage.nh_win[player.index] = s end
  return s
end

local function minutes(ticks) return tostring(math.max(1, math.ceil(ticks / 3600))) end
local function loc_name(parent) return config.loc_name(sites.location(parent)) end

-- Satelliten-Knopf erst, wenn die Force Satelliten erforscht hat (oder schon welche fliegen).
local function sat_unlocked(force)
  local t = force.technologies["nh-recon-satellite"]
  return (t and t.researched) or #sats.report(force) > 0
end

local function ensure_button(player)
  local top = player.gui.top
  if top["nh_top_shield"] then top["nh_top_shield"].destroy() end
  -- Alte Spielstände: früherer Satelliten-Knopf ohne Tags
  if top[TOP_SAT] and not (top[TOP_SAT].tags and top[TOP_SAT].tags.v2) then top[TOP_SAT].destroy() end
  if not top[TOP] then
    top.add{type = "sprite-button", name = TOP, sprite = "item/nh-hive-core", style = "slot_button",
      tooltip = {"nomad-hive.win-main-tooltip"}, tags = {nh = "win_main"}}
  end
  local want = sat_unlocked(player.force)
  if want and not top[TOP_SAT] then
    top.add{type = "sprite-button", name = TOP_SAT, sprite = "item/nh-recon-satellite", style = "slot_button",
      tooltip = {"nomad-hive.win-sat-tooltip"}, tags = {nh = "win_sat", v2 = true}}
    -- direkt rechts neben den Hive-Knopf
    local idx = top[TOP].get_index_in_parent()
    pcall(top.swap_children, idx + 1, top[TOP_SAT].get_index_in_parent())
  elseif not want and top[TOP_SAT] then
    top[TOP_SAT].destroy()
  end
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
local function objective_line(parent, obj, phase_state, st, site_name)
  local row = parent.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  row.style.left_padding = 26
  local done = obj.done
  local mark_ = row.add{type = "label", caption = done and mark("done") or mark("todo")}
  mark_.style.minimal_width = 22
  local key = obj.k == "orbit" and (obj.station and "orbit-station" or ("orbit-" .. (obj.label or "escort")))
    or (obj.label and (obj.k .. "-" .. obj.label) or obj.k)
  local text = colored(row, {"nomad-hive-mobj." .. key}, done and C_DIM or nil)
  text.style.width = 230
  if done and (obj.lost or obj.failed) then  -- Tresor gesprengt (Zwischenfall Selbstzerstörung)
    colored(row, {"nomad-hive.win-obj-lost"}, C_BAD)
    return
  end
  if done then
    colored(row, {"nomad-hive.win-obj-done"}, C_OK)
    if obj.k == "seize" and obj.vault_ready then
      row.add{type = "button", caption = {"nomad-hive.vault-send"}, tooltip = {"nomad-hive.vault-send-tooltip"},
        style = "green_button", tags = {nh = "vault_send", parent = site_name}}
    end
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
    -- Countdown (Startrampe): läuft ab → Schiff startet
    if obj.launched then colored(row, {"nomad-hive.win-obj-launched"}, C_BAD)
    elseif obj.countdown then colored(row, {"nomad-hive.win-obj-countdown", clock(obj.countdown)}, C_WARN) end
  elseif obj.k == "camps" then
    local total = math.max(1, obj.total or 0)
    local gone = math.max(0, (obj.total or 0) - (obj.alive or 0))
    bar(row, gone / total, C_BAD)
    colored(row, {"nomad-hive.win-obj-count", gone, obj.total or 0})
  elseif obj.k == "hold" then
    bar(row, (obj.have or 0) / math.max(1, obj.need or 1), C_CHARGE)
    colored(row, {"", clock(obj.have or 0), " / ", clock(obj.need or 0)})
    if phase_state ~= "active" then colored(row, {"nomad-hive.win-obj-later"}, C_DIM) end
  elseif obj.k == "defend" then  -- Stadt verteidigen: Uhr, stehende Häuser, nächste Welle
    bar(row, (obj.have or 0) / math.max(1, obj.need or 1), C_CHARGE)
    colored(row, {"", clock(obj.have or 0), " / ", clock(obj.need or 0)})
    if obj.houses0 then
      local share = (obj.houses or 0) / math.max(1, obj.houses0)
      colored(row, {obj.label == "terran" and "nomad-hive.win-terran-houses" or "nomad-hive.win-town-houses", math.floor(share * 100 + 0.5)}, share < 0.6 and C_BAD or C_OK)
    end
    if phase_state ~= "active" then colored(row, {"nomad-hive.win-obj-later"}, C_DIM)
    elseif obj.idle then colored(row, {"nomad-hive.win-town-idle"}, C_DIM)
    elseif obj.wave_in then colored(row, {"nomad-hive.win-town-wave", math.max(0, obj.wave_in)}, C_WARN) end
    if phase_state == "active" and obj.from then  -- Terraner-Basis: angekündigte Richtungen
      colored(row, {obj.final and "nomad-hive.win-terran-last" or "nomad-hive.win-terran-from", obj.from}, obj.final and C_BAD or C_WARN)
    end
  elseif obj.k == "base" then
    colored(row, {"nomad-hive.win-buildings", st.base or 0}, C_WARN)
  elseif obj.k == "seize" then
    bar(row, (obj.have or 0) / math.max(1, obj.need or 1), C_CHARGE)
    local left = math.max(0, (obj.need or 0) - (obj.have or 0))
    colored(row, {"nomad-hive.win-obj-left", clock(left)}, C_WARN)
    if obj.contested then colored(row, {"nomad-hive.win-obj-contested"}, C_BAD)
    elseif obj.idle and phase_state == "active" then colored(row, {"nomad-hive.win-obj-idle"}, C_DIM) end
    local icons = row.add{type = "flow", direction = "horizontal"}
    for _, it in pairs(obj.vault or {}) do
      if prototypes.item[it[1]] then
        icons.add{type = "sprite", sprite = "item/" .. it[1], tooltip = {"", prototypes.item[it[1]].localised_name, " x", it[2]}}
      end
    end
  end
end

-- Schiff, das „Kurs setzen“ bewegt: das, auf dem der Spieler steht, sonst das größte der Force.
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
  local head = (pr and pr.outpost) and {"nomad-hive.outpost-title", {"nomad-hive.outpost-diff-" .. pr.outpost}}
    or (pr and pr.ground) and {"nomad-hive-mission." .. pr.type}
    or (pr and pr.type == "kolonie") and {"nomad-hive.mission-colony-title"}
    or (st.mission and {"nomad-hive-mission." .. st.mission}) or loc_name(name)
  local hrow = names.add{type = "flow", direction = "horizontal"}
  hrow.style.vertical_align = "center"
  hrow.style.horizontal_spacing = 8
  colored(hrow, head, C_HEAD, "default-large-bold")
  local ORIGIN_COLOR = {job = {0.45, 0.85, 1}, outpost = {1, 0.8, 0.35}, signal = {1, 0.45, 0.4},
    wanderer = {0.8, 0.6, 1}, ground = groundops.COLOR}
  local o = st.origin or "signal"
  local c = ORIGIN_COLOR[o] or ORIGIN_COLOR.signal
  colored(hrow, {"", "[", {"nomad-hive.win-origin-" .. o}, "]"}, {r = c[1], g = c[2], b = c[3]}, "default-bold").tooltip =
    {"nomad-hive.win-origin-" .. o .. "-tooltip"}
  -- Missions-Länge (kurz / lang mit doppelter Belohnung)
  if pr and pr.length and pr.length ~= "normal" then
    local lc = pr.length == "long" and {r = 1, g = 0.75, b = 0.3} or {r = 0.6, g = 0.85, b = 1}
    colored(hrow, {"", "[", {"nomad-hive.win-length-" .. pr.length}, "]"}, lc, "default-bold").tooltip =
      {"nomad-hive.win-length-" .. pr.length .. "-tooltip"}
  end
  local sub = {"", loc_name(name)}
  if pr then
    sub[#sub + 1] = "  ·  "
    sub[#sub + 1] = pr.done and {"nomad-hive.win-mission-done"} or {"nomad-hive.win-phase-of", math.min(pr.phase, pr.count), pr.count}
    if pr.chain then
      sub[#sub + 1] = "  ·  "
      sub[#sub + 1] = {"nomad-hive.slot-bar-chain", pr.chain.leg, pr.chain.legs}
    end
  end
  -- Vertrag (Auftrag eines Zivilschiffs): Frist und Sonderziel
  local job = st.job
  if job and job.due and not (pr and pr.done) then
    local left = job.due - game.tick
    sub[#sub + 1] = "  ·  "
    sub[#sub + 1] = left > 0 and {"nomad-hive.win-job-due", minutes(left)} or {"nomad-hive.win-job-late"}
  end
  if st.founded_at then
    sub[#sub + 1] = "  ·  "
    sub[#sub + 1] = {"nomad-hive.win-since", minutes(game.tick - st.founded_at)}
  end
  colored(names, sub, C_DIM)
  if job and job.goal then
    colored(names, {"", "[img=utility/check_mark_white] ", {"nomad-hive.job-goal-" .. job.goal}, " (", job.client or "?", ")"},
      {r = 0.45, g = 0.85, b = 1})
  end
  local sw = swarm.left(name)
  if sw then colored(names, {"nomad-hive.swarm-left", swarm.caption(sw)}, C_WARN) end
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  if not (pr and (pr.done or pr.ground)) then  -- Bodeneinsatz: Landekapseln statt Schiff
    local here = slotbar.course_here(player, sites.location(name))
    top.add{type = "button", caption = {"nomad-hive.win-course"}, enabled = not here,
      tooltip = here and {"nomad-hive.win-course-here"} or {"nomad-hive.win-course-tooltip"},
      tags = {nh = "win_course", location = sites.location(name)}}
  end
  view_or_bearing(top, player, st)
  local pinned = slotbar.pinned(player) == name
  top.add{type = "sprite-button", sprite = pinned and "utility/track_button_white" or "utility/track_button",
    style = "frame_action_button", toggled = pinned, tooltip = {pinned and "nomad-hive.mission-unpin" or "nomad-hive.mission-pin"},
    tags = {nh = "slot_pin", parent = name}}
  if pr and not pr.done and st.role == "mission" then
    top.add{type = "button", caption = {"nomad-hive.slot-bar-abort"},
      tooltip = {pr.ground and "nomad-hive.ground-op-abort-tooltip" or "nomad-hive.slot-bar-abort-tooltip"},
      style = "red_button", tags = {nh = pr.ground and "ground_abort" or "slot_abort", parent = name}}
  end
  -- Lagebericht
  if pr and pr.outpost then
    wrap(colored(card, {"nomad-hive.outpost-text-" .. (st.no_ships and "ground" or pr.outpost), st.tier or 0}, C_DIM))
  elseif pr and pr.ground then
    wrap(colored(card, {"nomad-hive-mission-text." .. pr.type}, C_DIM))
  elseif pr and pr.type == "kolonie" then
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
    m.style.minimal_width = 22
    if ph.state == "active" then m.style.font_color = C_WARN end
    colored(head, {"", {"nomad-hive.win-phase", idx}, ": ", {"nomad-hive-mphase." .. ph.key}},
      ph.state == "done" and C_DIM or (ph.state == "active" and C_WARN or nil), "default-bold")
    if ph.loot and not (pr.outpost and ph.state ~= "done") then  -- Außenposten: Beute erst, wenn erhalten
      local f2 = head.add{type = "empty-widget"}
      f2.style.horizontally_stretchable = true
      loot_row(head, ph.loot, ph.state == "done" and {"nomad-hive.win-phase-loot-got"} or {"nomad-hive.win-phase-loot"})
    end
    if ph.state == "active" then
      local t = wrap(colored(list, {"nomad-hive-mphase-text." .. ph.key}, C_DIM), 700)
      t.style.left_padding = 26
    end
    if ph.state ~= "done" then
      for _, obj in ipairs(ph.objectives) do objective_line(list, obj, ph.state, st, name) end
    end
  end
  -- Zwischenfälle (scripts/mission-events.lua): je Zeile Art, Zustand bzw. Uhr
  if pr.events and #pr.events > 0 and not pr.done then
    colored(list, {"nomad-hive.win-mev-title"}, C_HEAD, "default-bold")
    local GOOD = {beaten = true, caught = true, defused = true, freed = true, made = true}
    local BADS = {arrived = true, fled = true, blown = true, missed = true}
    for _, ev in pairs(pr.events) do
      local row = list.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 8
      row.style.left_padding = 26
      local text = colored(row, {"nomad-hive.win-mev-" .. ev.kind, ev.kind == "prisoners" and (ev.count or 0) or (ev.phase or 1)},
        GOOD[ev.state] and C_DIM or nil)
      text.tooltip = {"nomad-hive.win-mev-tip-" .. ev.kind}
      text.style.width = 300
      if ev.left then
        colored(row, {"nomad-hive.win-mev-left", clock(ev.left)}, ev.left < 3600 and C_BAD or C_WARN)
      elseif ev.kind == "prisoners" and ev.state ~= "freed" then
        bar(row, (ev.have or 0) / math.max(1, ev.need or 1), C_CHARGE)
        if ev.contested then colored(row, {"nomad-hive.win-obj-contested"}, C_BAD) end
      elseif ev.state == "waiting" then
        colored(row, {"nomad-hive.win-mev-waiting", ev.phase or 1}, C_DIM)
      elseif ev.state ~= "armed" then
        colored(row, {"nomad-hive.win-mev-" .. ev.state}, GOOD[ev.state] and C_OK or (BADS[ev.state] and C_BAD or C_DIM))
      end
    end
  end
  -- Belohnung und Lage
  local def = st.base_kind and config.SHIPS[st.base_kind]
  local final = {}
  if pr.ground then
    final = st.ground and st.ground.reward or {}
  elseif pr.type == "kolonie" then
    for _, it in pairs(config.BASE_LOOT) do final[#final + 1] = it end
  else
    if not (def and def.foe) then  -- Fraktions-Missionen (ERM): keine Hive-Grundbeute
      for _, it in pairs(config.MISSION.loot) do final[#final + 1] = it end
    end
    for _, it in pairs(config.mission_loot(def)) do final[#final + 1] = it end
    for _, it in pairs(pr and pr.bonus or {}) do final[#final + 1] = it end
  end
  if pr.outpost and not pr.done then
    -- Außenposten (User, 2026-12-03): Belohnung vorher nicht sichtbar, vor allem nicht die Zufalls-Gebäude
    colored(card, {"nomad-hive.win-outpost-reward-hidden"}, C_DIM)
  else
    loot_row(card, final, pr.chain and pr.chain.leg < pr.chain.legs and {"nomad-hive.win-chain-reward", pr.chain.legs}
      or {"nomad-hive.win-mission-reward"})
  end
  local info = card.add{type = "flow", direction = "horizontal"}
  info.style.horizontal_spacing = 16
  colored(info, {"nomad-hive.win-buildings", st.base}, C_DIM)
  if st.tier then colored(info, {"nomad-hive.win-mission-tier", st.tier}, C_HEAD) end
  if not pr.ground then
    if not st.no_ships then colored(info, st.station and {"nomad-hive.win-station-up"} or {"nomad-hive.win-station-down"}, st.station and C_BAD or C_OK) end
    if st.no_land then colored(info, {"nomad-hive.win-zone", st.no_land}, C_DIM) end
  end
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
  -- Reiter (User 2026-12-06: „Aufträge sind jetzt wichtiger, zum ersten Reiter machen“): Aufträge (erster Auftrag,
  -- Ruf, Spuren, laufende Einsätze, wartende Beute) | Außenposten & Plätze (anfordern, erledigte Plätze, Test) | Hive |
  -- Verlauf.
  -- Der gewählte Reiter bleibt beim Neuaufbau alle 5 s erhalten (state(player).hive_tab).
  local log_ = missions.log()
  local tp = body.add{type = "tabbed-pane", tags = {nh = "win_tabs"}}
  local pages = {}
  local function page(key, caption)
    local tab = tp.add{type = "tab", caption = caption}
    local f = tp.add{type = "flow", direction = "vertical"}
    f.style.vertical_spacing = 4
    f.style.horizontally_stretchable = true
    tp.add_tab(tab, f)
    pages[key] = f
    return f
  end
  local running = 0
  for _, e in ipairs(shown.mission) do if not (e.st.progress and e.st.progress.done) then running = running + 1 end end
  -- User 2026-12-10 („sehr verklumpt“): Angebote, Außenposten und laufende Einsätze in eigenen Reitern
  local mpage = page("jobs", {"nomad-hive.win-tabs-offers"})
  local opage = page("outpost", {"nomad-hive.win-tabs-outpost"})
  local rpage = page("running", {"nomad-hive.win-tabs-ops", running})
  local jpage = page("outposts", {"nomad-hive.win-tabs-places", #leftover})
  local hpage = page("hive", {"nomad-hive.win-tabs-hive"})
  local lpage = page("log", {"nomad-hive.win-tabs-log", #log_})
  local want = state(player).hive_tab or 1
  tp.selected_tab_index = math.min(want, #tp.tabs)

  -- ===== Einsätze (User 2026-12-06: Missionen, Aufträge, Außenposten sind dasselbe): oben die Angebote (erster
  -- Auftrag, Aufträge der Zivilschiffe, Außenposten anfordern), darunter alle laufenden Einsätze mit Herkunfts-Schild
  local ab = section(mpage, {"nomad-hive.win-head-offers"})
  civil.fill_jobs(ab, player)
  -- Bodeneinsätze (scripts/ground-ops.lua): nur mit einer Einsatzzentrale
  if #groundops.planets(force) > 0 then groundops.fill_window(player, section(mpage, {"nomad-hive.ground-op-head"})) end
  -- Außenposten anfordern (User 2026-12-03), beliebig viele, nur durch freie Plätze begrenzt
  do
    local os_ = sites.outpost_state()
    local free = #sites.outpost_slots(force)
    local ob = section(opage, {"nomad-hive.win-head-outpost"})
    wrap(colored(ob, {"nomad-hive.win-outpost-intro"}, C_DIM))
    if sites.ground_only(force) then wrap(colored(ob, {"nomad-hive.win-outpost-ground"}, C_DIM)) end
    local row = ob.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8
    for _, d in ipairs{"leicht", "mittel", "schwer"} do
      row.add{type = "button", caption = {"nomad-hive.outpost-diff-" .. d}, enabled = free > 0,
        tooltip = {"nomad-hive.outpost-btn-tooltip-" .. d}, tags = {nh = "win_outpost", diff = d}}
    end
    colored(row, os_.boss_in == 1 and {"nomad-hive.win-outpost-boss-next"} or {"nomad-hive.win-outpost-boss-in", os_.boss_in}, C_DIM)
    local d = os_.done
    colored(ob, {"", {"nomad-hive.win-free-slots", free}, "  ·  ",
      {"nomad-hive.win-outpost-count", os_.total, d.leicht or 0, d.mittel or 0, d.schwer or 0, d.boss or 0}}, C_DIM)
  end
  -- Spurenbuch (User 2026-12-10: „verwirrend“): nur offene Spuren, mit Erklärung und Knopf „Satellit schicken“
  do
    local open = {}
    for _, e in ipairs(intel.list(force)) do if e.state == "pin" then open[#open + 1] = e end end
    if #open > 0 then
      local ib = section(rpage, {"nomad-hive.win-head-intel", #open})
      wrap(colored(ib, {"nomad-hive.win-intel-intro"}, C_DIM), 700)
      for _, e in ipairs(open) do
        local loc = sites.location(e.slot)
        local row = ib.add{type = "flow", direction = "horizontal"}
        row.style.vertical_align = "center"
        row.style.horizontal_spacing = 10
        colored(row, loc_name(e.slot), nil, "default-bold").style.width = 140
        colored(row, {"nomad-hive.intel-source-" .. e.source}, C_DIM).style.width = 230
        colored(row, {"nomad-hive.win-mission-tier", e.tier or 0}, C_HEAD)
        local fill = row.add{type = "empty-widget"}
        fill.style.horizontally_stretchable = true
        local left = sats.flight_left(force, loc)
        if left then
          colored(row, {"nomad-hive.win-intel-flight", string.format("%d:%02d", math.floor(left / 60), left % 60)}, C_WARN)
        else
          row.add{type = "button", style = "green_button", caption = {"nomad-hive.win-intel-send"},
            tooltip = {"nomad-hive.win-intel-send-tooltip"}, tags = {nh = "intel_send", location = loc}}
        end
      end
    end
  end
  local mb = section(rpage, {"nomad-hive.win-head-ops", running})
  local ov = sites.mission_overview()
  if ov.next_in and config.opt("missions") and not (config.opt("civil-missions") and config.opt("civil-ships")) then
    colored(mb, {"nomad-hive.win-next-signal", minutes(ov.next_in)}, C_DIM)
  end
  -- Beute, die im Orbit wartet (niemand war da, als sie fällig wurde)
  for _, name in pairs(config.SLOTS) do
    local wait = lootfly.waiting_at(sites.location(name))
    if #wait > 0 then loot_row(mb, wait, {"nomad-hive.win-loot-waiting", loc_name(name)}) end
  end
  if #shown.mission == 0 then
    colored(mb, {"nomad-hive.win-no-missions"})
  end
  for _, e in ipairs(shown.mission) do mission_card(mb, player, e.name, e.st) end
  -- Erledigte Plätze, deren Oberfläche noch steht (User: „Planetenoberfläche löschen“) → Reiter Außenposten & Plätze
  if #leftover > 0 then
    local lb = section(jpage, {"nomad-hive.win-head-leftover", #leftover})
    for _, e in ipairs(leftover) do
      local row = lb.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 10
      local n = colored(row, loc_name(e.name), nil, "default-bold")
      n.style.width = 200
      local fill = row.add{type = "empty-widget"}
      fill.style.horizontally_stretchable = true
      local sw = swarm.left(e.name)
      if e.st.ground then
        -- Bodeneinsatz vorbei, noch Truppen unten: von selbst geräumt, sobald sie weg sind – oder jetzt aufgeben
        colored(row, {"nomad-hive.ground-op-waiting"}, C_WARN)
        row.add{type = "button", style = "red_button", caption = {"nomad-hive.ground-op-clear"},
          tooltip = {"nomad-hive.ground-op-clear-tooltip"}, tags = {nh = "ground_clear", parent = e.name}}
      elseif config.opt("swarm") and (sw or e.st.wipe) then
        -- Hive-Schwarm statt Löschen (scripts/swarm.lua): Restzeit + „Schwarm rufen“
        if sw then colored(row, {"nomad-hive.swarm-left", swarm.caption(sw)}, C_WARN) end
        row.add{type = "button", style = "red_button", enabled = sw ~= nil and sw > 60 * 60,
          caption = {"nomad-hive.swarm-call"}, tooltip = {"nomad-hive.swarm-call-tooltip"},
          tags = {nh = "slot_swarm", parent = e.name}}
      else
        row.add{type = "button", style = "red_button", enabled = not e.st.wipe,
          caption = e.st.wipe and {"nomad-hive.slot-bar-wipe-pending"} or {"nomad-hive.slot-bar-wipe"},
          tooltip = {"nomad-hive.slot-bar-wipe-tooltip"}, tags = {nh = "slot_wipe", parent = e.name}}
      end
    end
  end

  -- ===== Plätze: erledigte Plätze (Test-Knöpfe „Zufälliges Schiff“/„Zivilschiff“ entfernt, User 2026-12-10;
  -- Remote spawn_random/spawn_civil gibt es weiter)
  if #leftover == 0 then colored(jpage, {"nomad-hive.win-no-places"}, C_DIM) end

  -- ===== Hive: Mütter, Kolonien, Kolonieschiffe, Fertigung, Entwicklung (verdeckt)
  for _, role in ipairs{"mother", "colony"} do
    if #shown[role] > 0 then
      local hb = section(hpage, {"nomad-hive.win-head-" .. role, #shown[role]})
      for _, e in ipairs(shown[role]) do site_row(hb, player, e.name, e.st) end
    end
  end
  local spotted = sites.spotted_ships(force)
  if #spotted > 0 then
    local hb = section(hpage, {"nomad-hive.win-head-ships"})
    for _, cs in pairs(spotted) do
      colored(hb, {"nomad-hive.win-colony-ship", loc_name(cs.parent), minutes(math.max(0, cs.rest))}, C_BAD)
    end
  end
  local pending = threat.pending(force)
  if #pending > 0 then
    local hb = section(hpage, {"nomad-hive.win-head-production"})
    for _, t in pairs(pending) do
      local who = t.hive and (sites.is_mother(t.hive) and loc_name(t.hive) or {"nomad-hive.colony-at", loc_name(t.hive)}) or "?"
      colored(hb, {"nomad-hive.win-production", threat.ship_name(t.kind), who, minutes(t.rest),
        t.invasion and {"nomad-hive.win-invasion"} or ""}, t.invasion and C_BAD or nil)
    end
  end
  -- Hive-Entwicklung (User, 2026-12-04: Mini-Fähigkeitsbaum der Hive); verdeckt, bis entschlüsselt (2026-12-05)
  do
    local sov = skills.overview()
    local sb = section(hpage, {"nomad-hive.win-skills"})
    -- Bedrohung (scripts/menace.lua): Stufe, Fortschritt zur nächsten, Wirkung
    do
      local l, p = menace.level(force), menace.points(force)
      local cap = l >= config.MENACE.max
      colored(sb, {"nomad-hive.win-menace", l, config.MENACE.max,
        cap and "" or {"nomad-hive.win-menace-next", math.floor((p - math.floor(p)) * 100)},
        menace.hive_tiers(force), math.floor(100 * (1 - menace.skill_mult()) + 0.5)},
        l >= 6 and C_BAD or nil, "default-bold").tooltip = {"nomad-hive.win-menace-tooltip", config.MENACE.pack_steps[1],
          config.MENACE.pack_steps[#config.MENACE.pack_steps], math.floor(menace.packs(force))}
    end
    colored(sb, {"nomad-hive.win-skills-hint", config.HIVE_SKILLS.decode}, C_DIM)
    local grid = sb.add{type = "table", column_count = 4}
    grid.style.horizontal_spacing = 16
    grid.style.vertical_spacing = 4
    local unknown_sprite = sprite_ok("utility/questionmark") and "utility/questionmark" or "utility/missing_icon"
    for _, br in ipairs(sov.branches) do
      local col = grid.add{type = "flow", direction = "vertical"}
      col.style.vertical_spacing = 2
      colored(col, {"nomad-hive-skill-branch." .. br.id}, nil, "default-bold")
      for _, nd in ipairs(br.nodes) do
        local row = col.add{type = "flow", direction = "horizontal"}
        row.style.vertical_align = "center"
        row.style.horizontal_spacing = 6
        local n, lv = nd.node, nd.level
        if skills.known(force, n.id) then
          local max = skills.max_of(n)
          local tip = {"", {"nomad-hive-skill." .. n.id}, " ", lv, "/", max}
          if lv > 0 then tip = {"", tip, "\n", skills.effect_text(n, lv)} end
          if lv < max then
            tip = {"", tip, "\n[color=0.6,0.6,0.6]→ ", skills.effect_text(n, lv + 1), "[/color]"}
          end
          if nd.locked then tip = {"", tip, "\n[color=1,0.4,0.3]", {"nomad-hive.win-skills-locked"}, "[/color]"} end
          local btn = row.add{type = "sprite-button", sprite = n.icon, number = lv, style = "slot_button", tooltip = tip}
          btn.style.size = 32
          btn.enabled = lv > 0
          colored(row, {"", {"nomad-hive-skill." .. n.id}, " ", lv, "/", max},
            lv >= max and C_BAD or (lv > 0 and C_WARN or C_DIM))
        else
          local btn = row.add{type = "sprite-button", sprite = unknown_sprite, style = "slot_button",
            tooltip = {"nomad-hive.win-skills-unknown-tip", config.HIVE_SKILLS.decode},
            tags = {nh = "skill_decode", id = n.id}}
          btn.style.size = 32
          colored(row, {"nomad-hive.win-skills-unknown"}, C_DIM)
        end
      end
    end
    local info = not sov.on and {"nomad-hive.win-skills-off"} or sov.done and {"nomad-hive.win-skills-done"}
      or sov.next_in and {"nomad-hive.win-skills-next", minutes(sov.next_in)} or {"nomad-hive.win-skills-wait"}
    colored(sb, info, C_DIM)
  end

  -- ===== Verlauf: abgeschlossene Missionen
  if #log_ == 0 then colored(lpage, {"nomad-hive.win-log-empty"}, C_DIM) end
  if #log_ > 0 then
    local lb = section(lpage, {"nomad-hive.win-head-done", #log_})
    for _, e in ipairs(log_) do
      local row = lb.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 10
      row.add{type = "label", caption = mark("done")}
      local head = e.ground and {"nomad-hive-mission." .. e.type} or e.outpost and {"nomad-hive.outpost-title", {"nomad-hive.outpost-diff-" .. e.outpost}} or (e.type == "kolonie" or not (e.kind and config.SHIPS[e.kind] and config.SHIPS[e.kind].mission))
        and {(e.type == "kolonie") and "nomad-hive.mission-colony-title" or "nomad-hive.mission-generic-title"}
        or {"nomad-hive-mission." .. e.kind}
      local n = colored(row, head, nil, "default-bold")
      n.style.width = 200
      local w = colored(row, {"nomad-hive.win-done-line", loc_name(e.parent), minutes(e.took), minutes(game.tick - e.done)}, C_DIM)
      w.style.width = 330
      loot_row(row, e.loot)
    end
  end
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
    if r.bomb then
      top.add{type = "button", caption = {"nomad-hive.sat-bomb-button"}, style = "red_button",
        tooltip = {"nomad-hive.sat-bomb-button-tooltip"}, tags = {nh = "sat_bomb", location = r.location}}
    end
    if not r.flight then
      top.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
        tags = {nh = "sat_control", location = r.location}}
    end
    if r.flight then
      colored(row, {"nomad-hive.silo-state-flight", string.format("%d:%02d", math.floor(r.flight / 60), r.flight % 60)}, C_WARN)
    else
      colored(row, r.scanning and {"nomad-hive.win-sat-scanning"} or {"nomad-hive.win-sat-active"}, r.danger and C_BAD or nil)
    end
    if r.danger then colored(row, {"nomad-hive.win-sat-danger"}, C_BAD) end
    for _, name in pairs(r.ships) do colored(row, {"nomad-hive.gui-sat-ship", name}, C_WARN) end
  end
end

------------------------------------------------------------------------------------------------- Fenster

local FILL = {missions = fill_missions, satellites = fill_satellites}

local function build(player, key)
  local w = WINDOWS[key]
  local old = player.gui.screen[w.name]
  if old then old.destroy() end
  local f = player.gui.screen.add{type = "frame", name = w.name, direction = "vertical", tags = {nh_win = key}}
  local bar = f.add{type = "flow", direction = "horizontal"}
  bar.drag_target = f
  bar.add{type = "label", caption = w.title, style = "frame_title"}.drag_target = f
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = f
  bar.add{type = "sprite-button", sprite = "utility/close", style = "frame_action_button",
    tags = {nh = "win_close", win = key}}
  local inner = f.add{type = "frame", style = "inside_deep_frame", direction = "vertical"}
  local scroll = inner.add{type = "scroll-pane", name = "body", direction = "vertical"}
  scroll.style.maximal_height = 720
  scroll.style.minimal_width = key == "missions" and 820 or 560
  scroll.style.padding = 8
  f.auto_center = true
  return f
end

local function refresh(player, key)
  local w = WINDOWS[key]
  local f = player.gui.screen[w.name]
  if not f then return end
  local scroll = f.children[2] and f.children[2].body
  if not scroll then return end
  scroll.clear()
  -- Fehler im Fenster nicht zum Absturz werden lassen: als Text anzeigen (und ins Log).
  local ok, err = pcall(FILL[key], scroll, player)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    scroll.add{type = "label", caption = "Fehler: " .. tostring(err)}
  end
end

windows.refresh = refresh

local function refresh_all(player)
  for key in pairs(WINDOWS) do refresh(player, key) end
end

-- `key`: "missions" (Standard) oder "satellites"; alte Aufrufe mit Reiter-Nummer 2 = Satelliten.
function windows.open(player, key)
  if key == 2 then key = "satellites" end
  key = WINDOWS[key] and key or "missions"
  local ok, err = pcall(build, player, key)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    player.print("Nomad Hive: Fenster-Fehler – " .. tostring(err))
    local f = player.gui.screen[WINDOWS[key].name]
    if f then f.destroy() end
    return
  end
  refresh(player, key)
  -- E/Esc schließt (QoL 2026-12-06), wie Beute-Lager und Kampflinien-Fenster
  local f = player.gui.screen[WINDOWS[key].name]
  if f then player.opened = f end
end

function windows.on_closed(event)
  local el = event.element
  if el and el.valid and el.tags and el.tags.nh_win and WINDOWS[el.tags.nh_win] then el.destroy() end
end

local function toggle(player, key)
  local f = player.gui.screen[WINDOWS[key].name]
  if f then f.destroy() else windows.open(player, key) end
end

function windows.tick()
  slotbar.tick()
  shieldnet.tick()
  for _, player in pairs(game.connected_players) do
    ensure_button(player)
    -- Altes Fenster mit Reitern (Spielstand vor 2026-12-04) schließen
    local f = player.gui.screen[MAIN]
    if f and not (f.tags and f.tags.nh_win) then f.destroy() end
    if game.tick % 300 < 60 then refresh_all(player) end
  end
end

-- Früher Reiterwechsel; Fenster haben keine Reiter mehr (Aufruf aus control.lua bleibt harmlos).
-- Reiter des Hive-Fensters merken (Neuaufbau alle 5 s)
function windows.on_tab_changed(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh == "win_tabs") then return end
  local player = game.get_player(event.player_index)
  if player then state(player).hive_tab = el.selected_tab_index end
end

function windows.on_click(event)
  local pel = event.element
  if pel and pel.valid and pel.tags and pel.tags.nh == "slot_pin" then
    local player = game.get_player(event.player_index)
    if player then
      slotbar.toggle_pin(player, pel.tags.parent)
      refresh(player, "missions")
    end
    return true
  end
  if pel and pel.valid and pel.tags and pel.tags.nh == "vault_send" then
    local player = game.get_player(event.player_index)
    local site = player and sites.get(pel.tags.parent)
    if site and site.surface and site.surface.valid then
      local v = site.surface.find_entities_filtered{name = "nh-hive-vault", force = player.force, limit = 1}[1]
      if v then missions.vault_send(player, v) end
      refresh(player, "missions")
    end
    return true
  end
  if pel and pel.valid and pel.tags and pel.tags.nh == "intel_send" then
    local player = game.get_player(event.player_index)
    if player then
      local ok, why = sats.send(player, pel.tags.location)
      if not ok then player.create_local_flying_text{text = {why}, create_at_cursor = true} end
      refresh(player, "missions")
    end
    return true
  end
  if slotbar.on_click(event) then return true end
  if shieldnet.on_click(event) then return true end
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "win_main" then
    toggle(player, "missions")
  elseif tags.nh == "win_shield" then
    shieldnet.open(player, shieldnet.ship_of(player))
  elseif tags.nh == "win_sat" then
    -- Knopf oben: an/aus; Knöpfe im Kampf-Fenster öffnen immer
    if el.name == TOP_SAT then toggle(player, "satellites") else windows.open(player, "satellites") end
  elseif tags.nh == "win_close" then
    local f = player.gui.screen[WINDOWS[tags.win or "missions"].name]
    if f then f.destroy() end
  elseif tags.nh == "win_view" then
    local surface = game.surfaces[tags.surface]
    if surface then
      player.set_controller{type = defines.controllers.remote, surface = surface, position = {tags.x, tags.y}}
    end
  elseif tags.nh == "skill_decode" then
    -- Hive-Entwicklung entschlüsseln (verdeckter Baum)
    local r, have = skills.decode(player, tags.id)
    if r == "ok" then
      player.print({"nomad-hive.win-skills-decoded", {"nomad-hive-skill." .. tags.id}, config.HIVE_SKILLS.decode})
      player.play_sound{path = "utility/research_completed"}
    elseif r == "no-data" then
      player.print({"nomad-hive.win-skills-no-data", config.HIVE_SKILLS.decode, have or 0})
    end
    refresh(player, "missions")
  elseif tags.nh == "win_spawn" then
    local p = player.surface.platform
    local loc = p and p.space_location and p.space_location.name
    if not loc then
      player.print({"nomad-hive.win-spawn-no-orbit"})
    else
      local ok = tags.what == "civil" and civil.spawn(loc) or civil.spawn_random(loc)
      if not ok then player.print({"nomad-hive.win-spawn-failed"}) end
    end
  elseif tags.nh == "win_outpost" then
    -- Planet, an dem der Spieler gerade ist (Schiff im Orbit oder Boden), bevorzugen
    local prefer
    local surf = player.surface
    if surf.platform and surf.platform.space_location then prefer = surf.platform.space_location.name
    elseif surf.planet then prefer = surf.planet.name end
    prefer = prefer and sites.planet_of(prefer:gsub("^nh%-hive%-", ""))
    local m, why = sites.open_outpost(player.force, tags.diff, prefer)
    if not m then player.print({"nomad-hive.outpost-fail-" .. why}) end
    refresh(player, "missions")
  elseif tags.nh == "win_course" then
    slotbar.course(player, tags.location)
  else
    return false
  end
  return true
end

return windows
