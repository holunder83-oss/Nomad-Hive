-- Leiste oben am Bildschirm: angepinnte Mission (siehe unten). Früher stand sie automatisch auf jedem Platz;
-- „Mission abbrechen“ (zwei Klicks, 5 s) und „Planetenoberfläche löschen“ laufen weiter über bar.on_click
-- (Knöpfe im Missions-Fenster).

local config = require("scripts.config")
local sites = require("scripts.hive-sites")
local missions = require("scripts.missions")
local swarm = require("scripts.swarm")

local bar = {}
local NAME = "nh_slot_bar"
local CONFIRM = 5 * 60

local function confirm()
  storage.nh_slot_confirm = storage.nh_slot_confirm or {}
  return storage.nh_slot_confirm
end

-- Angepinnte Mission (User, 2026-12-03: „die Mission muss mir nicht die ganze Zeit oben angezeigt werden – im
-- Missions-Fenster kann man seine gewünschte Mission anpinnen“): Die Leiste erscheint nur noch für die angepinnte
-- Mission, dafür überall, mit Phase und den Zielen der aktiven Phase. Abbrechen/Löschen gibt es im Missions-Fenster.
local function pins()
  storage.nh_mission_pin = storage.nh_mission_pin or {}
  return storage.nh_mission_pin
end

function bar.pinned(player) return pins()[player.index] end

function bar.toggle_pin(player, parent)
  pins()[player.index] = pins()[player.index] ~= parent and parent or nil
  bar.tick()
end

local function mm(ticks) return string.format("%d:%02d", math.floor(ticks / 3600), math.floor(ticks / 60) % 60) end

-- Ziel-Zeile: Text + Zustand (wie im Missions-Fenster, kompakt).
local function objective(o, active)
  local key = o.k == "orbit" and (o.station and "orbit-station" or ("orbit-" .. (o.label or "escort")))
    or (o.label and (o.k .. "-" .. o.label) or o.k)
  local text = {"nomad-hive-mobj." .. key}
  local state = ""
  if o.done then
    state = {"nomad-hive.win-obj-done"}
  elseif o.k == "orbit" then
    if o.eta then state = active and {"nomad-hive.win-obj-eta", mm(o.eta)} or {"nomad-hive.win-obj-later"}
    else state = {"nomad-hive.win-obj-ships", o.alive or 0} end
  elseif o.k == "kill" then
    state = ((o.total or 0) - (o.left or 0)) .. " / " .. (o.total or 0)
  elseif o.k == "camps" then
    state = ((o.total or 0) - (o.alive or 0)) .. " / " .. (o.total or 0)
  elseif o.k == "seize" and not o.done then
    -- Tresor: Restzeit statt Prozent (User, 2026-12-04)
    local left = math.ceil(math.max(0, (o.need or 0) - (o.have or 0)) / 60)
    state = o.contested and {"nomad-hive.vault-bar-contested", left} or {"nomad-hive.vault-bar-left", left}
  elseif o.k == "hold" or o.k == "seize" then
    state = math.floor(100 * (o.have or 0) / math.max(1, o.need or 1)) .. " %"
  end
  return {"", o.done and "[color=0.5,0.9,0.5]✔[/color] " or "• ", text, "  [color=0.75,0.75,0.75]", state, "[/color]"},
    key .. ":" .. (type(state) == "string" and state or serpent.line(state))
end

local function lines(parent)
  local site = sites.get(parent)
  local pr = site and missions.status(site)  -- nicht sites.status: zählt jede Sekunde alle Hive-Gebäude
  local out, sig = {}, {}
  local loc = config.loc_name(sites.location(parent))
  local title = site and site.mission and missions.title(site) or {"nomad-hive.slot-bar-empty"}
  local head
  if not pr then
    head = loc
  elseif pr.done or sites.finished(site) then
    head = pr.aborted and {"nomad-hive.slot-bar-aborted", loc} or {"nomad-hive.slot-bar-won", loc}
  else
    head = {"nomad-hive.slot-bar-phase", loc, math.min(pr.phase, pr.count), pr.count}
    if pr.chain then head = {"", head, "  ·  ", {"nomad-hive.slot-bar-chain", pr.chain.leg, pr.chain.legs}} end
    local ph = pr.phases[pr.phase]
    if ph then
      out[#out + 1] = {"", "[font=default-semibold]", {"nomad-hive-mphase." .. ph.key}, "[/font]"}
      sig[#sig + 1] = ph.key
      for _, o in ipairs(ph.objectives) do
        local l, k = objective(o, true)
        out[#out + 1] = l
        sig[#sig + 1] = k
      end
    end
  end
  -- Hive-Schwarm: Restzeit (Minuten genau, sonst baute die Leiste jede Sekunde neu)
  local left = swarm.left(parent)
  if left then
    out[#out + 1] = {"", "[color=1,0.55,0.35]", {"nomad-hive.swarm-left", swarm.caption(math.ceil(left / 3600) * 3600)}, "[/color]"}
    sig[#sig + 1] = "sw" .. math.ceil(left / 3600)
  end
  sig[#sig + 1] = tostring(pr and pr.phase) .. tostring(pr and pr.done)
  return title, head, out, table.concat(sig, "|")
end

-- Hinfliegen (Missions-Fenster und angepinnte Leiste): Schiff, auf dem der Spieler steht, sonst das größte der Force
function bar.course_platform(player)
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

-- Ist das Schiff schon am Ort (Knopf ausgegraut)?
function bar.course_here(player, location)
  local p = bar.course_platform(player)
  return p and p.space_location and p.space_location.name == location or false
end

-- Vorübergehender Halt im Flugplan, sofort losfliegen. Bei Ankunft hält das Schiff an (paused), damit es dort
-- bleibt, auch wenn im Flugplan ein anderer Planet steht (User 2026-12-06). storage.nh_course_hold[index] = Ort.
function bar.course(player, location)
  local p = bar.course_platform(player)
  if not p then player.print({"nomad-hive.win-course-none"}) return end
  if p.space_location and p.space_location.name == location then return end
  local ok = bar.send(p, location)
  if ok then
    player.print({"nomad-hive.win-course-set", p.name, config.loc_name(location)})
  else
    player.print({"nomad-hive.win-course-fail", p.name})
  end
end

function bar.send(p, location)
  local ok = pcall(function()
    local sch = p.get_schedule()
    -- Wartebedingung: ohne sie fliegt das Schiff im selben Tick weiter, bevor course_tick es am Ziel sieht (User
    -- 2026-12-07: „automatischer Halt bei Mission funktioniert nicht“); das Anhalten selbst macht on_platform_state.
    local idx = sch.add_record{station = location, temporary = true,
      wait_conditions = {{type = "time", compare_type = "or", ticks = 30 * 60}}}
    sch.go_to_station(idx)
    p.paused = false
  end)
  if ok then
    storage.nh_course_hold = storage.nh_course_hold or {}
    storage.nh_course_hold[p.index] = {platform = p, location = location}
  end
  return ok
end

local function course_tick(only)
  for index, h in pairs(storage.nh_course_hold or {}) do
    local p = h.platform
    if only and index ~= only then
      -- nur das Schiff aus dem Ereignis
    elseif not (p and p.valid) then
      storage.nh_course_hold[index] = nil
    elseif p.space_location and p.space_location.name == h.location then
      p.paused = true
      storage.nh_course_hold[index] = nil
      -- Chat: „<Schiff> ist bei <Missionsname> angekommen“ (User 2026-12-06), ohne Mission der Ortsname
      local name = config.loc_name(h.location)
      for _, m in pairs(config.SLOTS) do
        local site = sites.location(m) == h.location and sites.get(m)
        if site and site.mission then name = {"", missions.title(site), " (", config.loc_name(h.location), ")"} end
      end
      config.tell(p.force, {"nomad-hive.win-course-arrived", p.name, name})
    end
  end
end

-- Ankunft sofort im Zustands-Ereignis der Plattform anhalten (control.lua)
function bar.on_platform_state(event)
  local p = event.platform
  if p and p.valid and storage.nh_course_hold and storage.nh_course_hold[p.index] then course_tick(p.index) end
end

local function build(player, parent, title, head, list, here)
  local frame = player.gui.top.add{type = "frame", name = NAME, direction = "horizontal"}
  local flow = frame.add{type = "flow", direction = "vertical"}
  flow.style.vertical_spacing = 0
  flow.add{type = "label", caption = {"", "[img=item/nh-hive-data] ", title}, style = "caption_label"}
  flow.add{type = "label", caption = head}
  for _, l in ipairs(list) do flow.add{type = "label", caption = l} end
  local fill = frame.add{type = "empty-widget"}
  fill.style.width = 8
  local loc = sites.location(parent)
  frame.add{type = "sprite-button", sprite = "utility/go_to_arrow", style = "frame_action_button", enabled = not here,
    tooltip = here and {"nomad-hive.win-course-here"} or {"nomad-hive.win-course-tooltip"},
    tags = {nh = "slot_course", location = loc}}
  frame.add{type = "sprite-button", sprite = "utility/close", style = "frame_action_button",
    tooltip = {"nomad-hive.mission-unpin"}, tags = {nh = "slot_unpin"}}
end

function bar.tick()
  course_tick()
  storage.nh_slot_sig = storage.nh_slot_sig or {}
  for _, player in pairs(game.connected_players) do
    local parent = pins()[player.index]
    if parent and not sites.get(parent) then pins()[player.index] = nil parent = nil end
    local old = player.gui.top[NAME]
    if not parent then
      if old then old.destroy() end
      storage.nh_slot_sig[player.index] = nil
    else
      local ok, err = pcall(function()
        local title, head, list, sig = lines(parent)
        local here = bar.course_here(player, sites.location(parent))
        sig = parent .. "|" .. sig .. (here and "|H" or "")
        if not old or storage.nh_slot_sig[player.index] ~= sig then
          if old then old.destroy() end
          build(player, parent, title, head, list, here)
          storage.nh_slot_sig[player.index] = sig
        end
      end)
      if not ok then
        log("[nomad-hive] Missions-Leiste: " .. tostring(err))
        pins()[player.index] = nil
        if player.gui.top[NAME] then player.gui.top[NAME].destroy() end
      end
    end
  end
end

-- Auch aus dem Missions-Fenster (gleiche Tags). Gibt true zurück, wenn der Klick hierher gehörte.
function bar.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and (tags.nh == "slot_abort" or tags.nh == "slot_wipe" or tags.nh == "slot_unpin"
    or tags.nh == "slot_swarm" or tags.nh == "slot_course")) then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if tags.nh == "slot_course" then bar.course(player, tags.location) bar.tick() return true end
  if tags.nh == "slot_unpin" then pins()[player.index] = nil bar.tick() return true end
  local parent = tags.parent
  if tags.nh == "slot_swarm" then
    -- Schwarm rufen (scripts/swarm.lua): zwei Klicks wie beim Abbrechen
    if (confirm()[player.index] or 0) > game.tick then
      confirm()[player.index] = nil
      local r = swarm.call(parent, player.force)
      if r ~= "ok" then player.print({"nomad-hive.swarm-call-fail-" .. r}) end
    else
      confirm()[player.index] = game.tick + CONFIRM
      player.print({"nomad-hive.swarm-call-confirm"})
    end
  elseif tags.nh == "slot_abort" then
    if (confirm()[player.index] or 0) > game.tick then
      confirm()[player.index] = nil
      local r = sites.abort(parent, player.force)
      if r ~= "ok" then player.print({"nomad-hive.slot-abort-fail-" .. r}) end
    else
      confirm()[player.index] = game.tick + CONFIRM
      player.print({"nomad-hive.slot-abort-confirm"})
    end
  else
    sites.wipe(parent, player.force)
  end
  bar.tick()
  return true
end

return bar
