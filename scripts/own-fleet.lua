-- Eigene Flotte (User 2026-12-10: „wie können wir verbündete Flotten machen?“ → „1 wäre supergeil“): mehrere eigene
-- Plattformen bilden einen Verband. Ein Führungsschiff fliegt nach seinem Flugplan, die Begleiter fliegen im Verband
-- mit: Sie sind angehalten (paused) und stehen jeden Tick auf derselben Strecke an derselben Stelle wie das
-- Führungsschiff (space_connection/distance/speed), am Ziel auf demselben Ort (space_location). So kommen alle
-- gleichzeitig an und kämpfen gemeinsam (combat.engage_all greift jedes Schiff am Ort an). Flieht das Führungsschiff
-- aus einem Kampf, flieht der Verband mit.
-- storage.nh_own_fleet[Führungs-Index] = {force = Index, members = {[Index] = {was_paused = bool}}}
-- Aufnehmen nur am selben Ort (beide stehen); Verlassen: Begleiter bleibt stehen (wie vorher pausiert) bzw. fliegt
-- unterwegs nach seinem eigenen Flugplan weiter. Führungsschiff weg (zerstört, T.H.U.D-Landung) → Verband aufgelöst.

local config = require("scripts.config")

local fleet = {}
local NAME = "nh_own_fleet_window"

local function all()
  storage.nh_own_fleet = storage.nh_own_fleet or {}
  return storage.nh_own_fleet
end

local function same_loc(a, b)
  return a.space_location and b.space_location and a.space_location.name == b.space_location.name
end

-- Führungsschiff, dem `platform` folgt (Plattform) oder nil
function fleet.leader_of(platform)
  for li, f in pairs(all()) do
    if f.members[platform.index] then
      local lead = game.forces[f.force] and game.forces[f.force].platforms[li]
      return lead
    end
  end
end

-- Begleiter eines Führungsschiffs (Liste von Plattformen)
function fleet.members(leader)
  local f = all()[leader.index]
  local out = {}
  if not f then return out end
  local force = leader.force
  for mi in pairs(f.members) do
    local m = force.platforms[mi]
    if m and m.valid then out[#out + 1] = m end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function release(member, rec)
  if not (member and member.valid) then return end
  -- unterwegs: eigener Flugplan geht weiter; am Ort: wie vor dem Beitritt
  if member.space_connection then member.paused = false else member.paused = rec and rec.was_paused or false end
end

-- `member` verlässt seinen Verband
function fleet.leave(member)
  for li, f in pairs(all()) do
    local rec = f.members[member.index]
    if rec then
      f.members[member.index] = nil
      release(member, rec)
      if next(f.members) == nil then all()[li] = nil end
      return true
    end
  end
  return false
end

-- Verband eines Führungsschiffs auflösen
function fleet.dissolve(leader_index)
  local f = all()[leader_index]
  if not f then return end
  local force = game.forces[f.force]
  for mi, rec in pairs(f.members) do release(force and force.platforms[mi], rec) end
  all()[leader_index] = nil
end

-- `member` folgt `leader`. Gibt true oder einen Grund (Text-Schlüssel) zurück.
function fleet.join(leader, member)
  if not (leader and leader.valid and member and member.valid) then return "of-err-invalid" end
  if leader == member then return "of-err-self" end
  if leader.force ~= member.force then return "of-err-invalid" end
  if not same_loc(leader, member) then return "of-err-place" end
  if fleet.leader_of(leader) then return "of-err-leader-follows" end
  -- war das neue Mitglied selbst Führungsschiff: seine Begleiter wechseln mit
  local own = all()[member.index]
  fleet.leave(member)
  local f = all()[leader.index] or {force = leader.force.index, members = {}}
  all()[leader.index] = f
  f.members[member.index] = {was_paused = member.paused}
  member.paused = true
  if own then
    all()[member.index] = nil
    for mi, rec in pairs(own.members) do f.members[mi] = rec end
  end
  return true
end

-- Jeden Tick (control.lua): Begleiter an die Stelle des Führungsschiffs setzen. Wenige Schreibzugriffe je Begleiter.
function fleet.tick()
  local list = storage.nh_own_fleet
  if not list or next(list) == nil then return end
  for li, f in pairs(list) do
    local force = game.forces[f.force]
    local lead = force and force.platforms[li]
    if not (lead and lead.valid and lead.hub and lead.hub.valid) or (lead.scheduled_for_deletion or 0) > 0 then
      fleet.dissolve(li)
    else
      local loc, con = lead.space_location, lead.space_connection
      for mi in pairs(f.members) do
        local m = force.platforms[mi]
        if not (m and m.valid and m.hub and m.hub.valid) or (m.scheduled_for_deletion or 0) > 0 then
          f.members[mi] = nil
        else
          if not m.paused then m.paused = true end
          if loc then
            if not (m.space_location and m.space_location.name == loc.name) then m.space_location = loc end
          elseif con then
            if not (m.space_connection and m.space_connection.name == con.name) then m.space_connection = con end
            m.distance = lead.distance
            m.speed = lead.speed
          end
        end
      end
      if next(f.members) == nil then list[li] = nil end
    end
  end
end

-- ===== Fenster (Knopf in der Hub-Leiste, scripts/gui.lua) =====
local function close(player)
  local fr = player.gui.screen[NAME]
  if fr then fr.destroy() end
end
fleet.close = close

local function build(player, own)
  local old = player.gui.screen[NAME]
  local loc = old and old.location
  if old then old.destroy() end
  if not (own and own.valid) then return end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical", tags = {own = own.index}}
  if loc then frame.location = loc else frame.auto_center = true end
  player.opened = frame
  local title = frame.add{type = "flow", direction = "horizontal"}
  title.drag_target = frame
  title.add{type = "label", caption = {"nomad-hive.of-title", own.name}, style = "frame_title", ignored_by_interaction = true}
  local drag = title.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  title.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close", tags = {nh = "of_close"}}
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.minimal_width = 420
  local function text(caption, style)
    local l = inner.add{type = "label", caption = caption, style = style}
    l.style.single_line = false
    l.style.maximal_width = 520
    return l
  end
  local lead = fleet.leader_of(own)
  if lead then
    -- Dieses Schiff ist Begleiter
    text({"nomad-hive.of-follows", lead.name}, "bold_label")
    text({"nomad-hive.of-follows-hint"})
    inner.add{type = "button", caption = {"nomad-hive.of-leave"}, tags = {nh = "of_leave", own = own.index}}
    return
  end
  text({"nomad-hive.of-hint"})
  local members = fleet.members(own)
  text({"nomad-hive.of-head-members", #members}, "bold_label")
  if #members == 0 then text({"nomad-hive.of-none"}) end
  for _, m in pairs(members) do
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.add{type = "label", caption = "• " .. m.name}
    local sp = row.add{type = "empty-widget"}
    sp.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.of-dismiss"}, tags = {nh = "of_dismiss", own = own.index, member = m.index}}
  end
  -- andere eigene Schiffe am selben Ort, die noch keinem Verband folgen
  local cands = {}
  for _, p in pairs(player.force.platforms) do
    if p.valid and p ~= own and p.hub and p.hub.valid and not fleet.leader_of(p) and same_loc(own, p) then
      cands[#cands + 1] = p
    end
  end
  table.sort(cands, function(a, b) return a.name < b.name end)
  text({"nomad-hive.of-head-here"}, "bold_label")
  if not own.space_location then text({"nomad-hive.of-travel"}) end
  if #cands == 0 and own.space_location then text({"nomad-hive.of-none-here"}) end
  for _, p in pairs(cands) do
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    local n = #fleet.members(p)
    row.add{type = "label", caption = n > 0 and {"nomad-hive.of-with-fleet", p.name, n} or ("• " .. p.name)}
    local sp = row.add{type = "empty-widget"}
    sp.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.of-take"}, tags = {nh = "of_take", own = own.index, member = p.index}}
  end
end
fleet.open = build

-- Knopf in der Hub-Leiste: sobald die Force mehr als ein Schiff hat oder dieses Schiff in einem Verband ist
function fleet.add_button(parent, player, platform)
  local count = 0
  for _, p in pairs(player.force.platforms) do if p.valid and p.hub then count = count + 1 end end
  local lead = fleet.leader_of(platform)
  local n = #fleet.members(platform)
  if count < 2 and not lead and n == 0 then return end
  parent.add{type = "sprite-button", sprite = "item/space-platform-foundation", style = "tool_button",
    toggled = lead ~= nil or n > 0, number = n > 0 and n or nil,
    tooltip = lead and {"nomad-hive.of-button-follows", lead.name} or {"nomad-hive.of-button-tooltip", n},
    tags = {nh = "of_open", platform = platform.index}}
end

function fleet.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and type(tags.nh) == "string" and tags.nh:sub(1, 3) == "of_") then return false end
  local player = game.get_player(event.player_index)
  local own = tags.own and player.force.platforms[tags.own]
  if tags.nh == "of_close" then
    close(player)
  elseif tags.nh == "of_open" then
    local p = player.force.platforms[tags.platform]
    if player.gui.screen[NAME] then close(player) elseif p then build(player, p) end
  elseif tags.nh == "of_take" and own then
    local m = player.force.platforms[tags.member]
    local ok = fleet.join(own, m)
    if ok == true then
      config.tell(player.force, {"nomad-hive.of-joined", m.name, own.name})
    else
      player.print({"nomad-hive." .. ok})
    end
    build(player, own)
  elseif tags.nh == "of_dismiss" and own then
    local m = player.force.platforms[tags.member]
    if m and fleet.leave(m) then config.tell(player.force, {"nomad-hive.of-left", m.name, own.name}) end
    build(player, own)
  elseif tags.nh == "of_leave" and own then
    local lead = fleet.leader_of(own)
    if fleet.leave(own) and lead then config.tell(player.force, {"nomad-hive.of-left", own.name, lead.name}) end
    build(player, own)
  end
  return true
end

function fleet.on_closed(event)
  if event.element and event.element.valid and event.element.name == NAME then
    local player = game.get_player(event.player_index)
    if player then close(player) end
  end
end

-- Für Tests/Remote: Übersicht aller Verbände
function fleet.status()
  local out = {}
  for li, f in pairs(all()) do
    local force = game.forces[f.force]
    local lead = force and force.platforms[li]
    local names = {}
    for mi in pairs(f.members) do
      local m = force and force.platforms[mi]
      names[#names + 1] = m and m.valid and m.name or ("#" .. mi)
    end
    out[#out + 1] = {leader = lead and lead.valid and lead.name or ("#" .. li), members = names}
  end
  return out
end

return fleet
