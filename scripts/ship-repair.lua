-- Reparaturknopf (User 2026-12-07: „Knopf, der das Schiff wieder so herstellt, wie es vor dem Kampf war; in den
-- Optionen abschaltbar, Kosten anpassbar“, Kosten mit dem normalen Reparaturset).
-- Was im Kampf zerstört wurde, bekommt schon einen Geist (combat.on_died_rebuild → rebuild_ghost); diese Geister merkt
-- sich das Modul je Plattform (storage.nh_repair_ghosts[platform.index][unit_number] = Geist). Der Knopf (Hub-Leiste,
-- nur außerhalb des Kampfes) stellt sie sofort wieder hin und heilt alle beschädigten Gebäude der Plattform.
-- Kosten (config.SHIP_REPAIR, Einstellung nh-repair-cost in %): je Gebäude das Gebäude selbst in gleicher Qualität,
-- Reparatursets jeder Qualität nach ihrer Haltbarkeit (normal zuerst), beides + surcharge. Bezahlt aus Hub, Beute-Lager, Figur an Bord.
-- Reicht es nicht, wird repariert, was bezahlbar ist; der Rest bleibt Geist (Drohnen bauen ihn wie bisher).
local config = require("scripts.config")
local loottab = require("scripts.loot-tab")

local repair = {}

-- von combat.lua gesetzt (combat lädt dieses Modul, nicht umgekehrt)
repair.in_fight = nil

local function marks()
  storage.nh_repair_ghosts = storage.nh_repair_ghosts or {}
  return storage.nh_repair_ghosts
end

function repair.enabled() return config.opt("ship-repair") end

-- Kostenfaktor (Einstellung in %, 0 = gratis) inkl. Sofort-Zuschlag
local function factor()
  local pct = config.opt("repair-cost")
  if type(pct) ~= "number" then pct = 100 end
  return pct / 100 * (1 + config.SHIP_REPAIR.surcharge)
end

local function price(n, f)
  if n <= 0 or f <= 0 then return 0 end
  return math.max(1, math.floor(n * f + 0.5))
end

-- Aus combat.rebuild_ghost: Geist eines im Kampf zerstörten Gebäudes merken
function repair.mark(platform, ghost)
  if not (platform and platform.valid and ghost and ghost.valid and ghost.unit_number) then return end
  local m = marks()
  m[platform.index] = m[platform.index] or {}
  m[platform.index][ghost.unit_number] = ghost
end

local function item_of(ghost)
  local items = ghost.ghost_prototype.items_to_place_this
  local it = items and items[1]
  return it and it.name, it and (it.count or 1)
end

-- Zahlungsquellen: Hub, Beute-Lager, Figuren auf der Plattform
local function char_invs(platform)
  local out = {}
  for _, p in pairs(platform.force.connected_players) do
    local c = p.character
    if c and c.valid and c.surface == platform.surface then
      local i = c.get_main_inventory()
      if i then out[#out + 1] = i end
    end
  end
  return out
end

local function available(platform, name, quality)
  local item = {name = name, quality = quality}
  local hub = platform.hub
  local inv = hub and hub.valid and hub.get_inventory(defines.inventory.hub_main)
  local n = inv and inv.get_item_count(item) or 0
  n = n + loottab.count(platform.force, name, quality)
  for _, i in pairs(char_invs(platform)) do n = n + i.get_item_count(item) end
  return n
end

local function pay(platform, name, quality, count)
  if count <= 0 then return end
  local hub = platform.hub
  local inv = hub and hub.valid and hub.get_inventory(defines.inventory.hub_main)
  if inv then
    local have = inv.get_item_count{name = name, quality = quality}
    if have > 0 then count = count - inv.remove{name = name, quality = quality, count = math.min(have, count)} end
  end
  if count > 0 then count = count - loottab.take(platform.force, name, count, quality) end
  for _, i in pairs(char_invs(platform)) do
    if count <= 0 then break end
    local have = i.get_item_count{name = name, quality = quality}
    if have > 0 then count = count - i.remove{name = name, quality = quality, count = math.min(have, count)} end
  end
end

-- Reparatursets in jeder Qualität (User 2026-12-07): billigste zuerst, Haltbarkeit je Qualität aus dem Prototyp.
local function qualities()
  local out = {}
  for name, q in pairs(prototypes.quality) do
    if name ~= "quality-unknown" and not q.hidden then out[#out + 1] = q end
  end
  table.sort(out, function(a, b) return a.level < b.level end)
  return out
end

local function pack_hp(quality)
  local p = prototypes.item[config.SHIP_REPAIR.pack]
  local ok, d = pcall(function() return p.get_durability(quality) end)
  return (ok and d and d > 0) and d or config.SHIP_REPAIR.pack_hp
end

-- Lebenspunkte, die die vorhandenen Sets (alle Qualitäten) heilen können
local function pack_capacity(platform)
  local hp = 0
  for _, q in pairs(qualities()) do
    hp = hp + available(platform, config.SHIP_REPAIR.pack, q.name) * pack_hp(q.name)
  end
  return hp
end

-- `hp` Lebenspunkte bezahlen: Sets von normal aufwärts, angebrochenes Set zählt als ganzes
local function pay_packs(platform, hp)
  for _, q in pairs(qualities()) do
    if hp <= 0 then break end
    local per = pack_hp(q.name)
    local n = math.min(available(platform, config.SHIP_REPAIR.pack, q.name), math.ceil(hp / per - 1e-6))
    if n > 0 then
      pay(platform, config.SHIP_REPAIR.pack, q.name, n)
      hp = hp - n * per
    end
  end
end

-- Was wäre zu tun? {ghosts = {[key] = {name, quality, count, list}}, damaged = {...}, hp = n, n = Gebäude}
function repair.plan(platform)
  local out = {kinds = {}, damaged = {}, hp = 0, n = 0}
  local list = marks()[platform.index]
  if list then
    for un, g in pairs(list) do
      if g.valid and g.type == "entity-ghost" then
        local name, cnt = item_of(g)
        if name then
          local q = g.quality.name
          local k = name .. "|" .. q
          local e = out.kinds[k]
          if not e then
            e = {name = name, quality = q, count = 0, ghosts = {}}
            out.kinds[k] = e
          end
          e.count = e.count + cnt
          e.ghosts[#e.ghosts + 1] = {g, cnt}
          out.n = out.n + 1
        end
      else
        list[un] = nil
      end
    end
    if not next(list) then marks()[platform.index] = nil end
  end
  for _, e in pairs(platform.surface.find_entities_filtered{force = platform.force}) do
    if e.valid and e.is_entity_with_health then
      local miss = e.max_health - e.health
      if miss > 0.5 then
        out.damaged[#out.damaged + 1] = e
        out.hp = out.hp + miss
      end
    end
  end
  -- Hub zuerst heilen (fällt er, ist das Schiff verloren)
  table.sort(out.damaged, function(a, b) return (a.type == "space-platform-hub") and b.type ~= "space-platform-hub" end)
  return out
end

-- Kosten als Liste {name, quality, count} (für Tooltip und Bezahlung)
function repair.costs(plan)
  local f, out = factor(), {}
  for _, e in pairs(plan.kinds) do
    local c = price(e.count, f)
    if c > 0 then out[#out + 1] = {name = e.name, quality = e.quality, count = c} end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  local packs = f > 0 and math.ceil(plan.hp * f / pack_hp("normal") - 1e-6) or 0
  if packs > 0 then out[#out + 1] = {name = config.SHIP_REPAIR.pack, count = packs, any_quality = true} end
  return out
end

local function cost_text(list)
  local t = {""}
  for i, c in ipairs(list) do
    if i > 20 then t[#t + 1] = " …" break end
    t[#t + 1] = (i > 1 and "  " or "") .. "[item=" .. c.name .. (c.quality and (",quality=" .. c.quality) or "") .. "]×"
      .. c.count
  end
  return t
end

-- Knopf in der Hub-Leiste (gui.build). Nur eigene Schiffe, nur wenn es etwas zu tun gibt.
function repair.add_button(parent, player, platform, fighting)
  if not repair.enabled() or platform.force ~= player.force or config.is_ai(platform.force) then return end
  local plan = repair.plan(platform)
  if plan.n == 0 and plan.hp <= 0.5 then return end
  local costs = repair.costs(plan)
  local NL = string.char(10)
  local tip
  if fighting then
    tip = {"", {"nomad-hive.repair-tooltip"}, NL, {"nomad-hive.repair-in-fight"}}
  else
    tip = {"", {"nomad-hive.repair-tooltip"}, NL, {"nomad-hive.repair-todo", plan.n, math.floor(plan.hp + 0.5)}, NL,
      #costs > 0 and {"nomad-hive.repair-cost", cost_text(costs)} or {"nomad-hive.repair-free"}}
  end
  local b = parent.add{type = "sprite-button", sprite = "item/repair-pack", style = "tool_button",
    number = plan.n > 0 and plan.n or nil, tooltip = tip, tags = {nh = "ship_repair", platform = platform.index}}
  b.enabled = not fighting
end

-- Reparieren, was bezahlbar ist. Gibt {built, built_all, healed, healed_all} zurück.
function repair.run(platform, player)
  local res = {built = 0, built_all = 0, healed = 0, hp_all = 0}
  if not (platform and platform.valid) then return res end
  local function say(msg)
    if player then config.tell({connected_players = {player}}, msg) end
  end
  if not repair.enabled() then return res end
  if repair.in_fight and repair.in_fight(platform) then say({"nomad-hive.repair-in-fight"}) return res end
  local plan = repair.plan(platform)
  local f = factor()
  res.built_all, res.hp_all = plan.n, plan.hp
  local short = {}
  -- 1) Zerstörte Gebäude: so viele wie bezahlbar, je Sorte
  for _, e in pairs(plan.kinds) do
    local have = f > 0 and available(platform, e.name, e.quality) or math.huge
    local done = 0
    for _, entry in ipairs(e.ghosts) do
      local g, cnt = entry[1], entry[2]
      if g.valid and price(done + cnt, f) <= have then
        local un = g.unit_number
        local _, ent = g.revive{raise_revive = true}
        if ent then
          done = done + cnt
          res.built = res.built + 1
          local list = marks()[platform.index]
          if list then list[un] = nil end
        end
      end
    end
    pay(platform, e.name, e.quality, price(done, f))
    if done < e.count then short[#short + 1] = "[item=" .. e.name .. ",quality=" .. e.quality .. "]" end
  end
  -- 2) Schaden: Reparatursets
  local pack = config.SHIP_REPAIR.pack
  local budget = math.huge
  if f > 0 then budget = pack_capacity(platform) / f end
  local used = 0
  for _, e in ipairs(plan.damaged) do
    if e.valid then
      local miss = e.max_health - e.health
      local h = math.min(miss, budget - used)
      if h > 0 then
        e.health = e.health + h
        used = used + h
        res.healed = res.healed + h
      end
      if used >= budget then break end
    end
  end
  if f > 0 then pay_packs(platform, used * f) end
  if res.healed + 0.5 < plan.hp then short[#short + 1] = "[item=" .. pack .. "]" end
  if #short > 0 then
    say({"nomad-hive.repair-partial", res.built, plan.n, table.concat(short, " ")})
  elseif res.built > 0 or res.healed > 0 then
    say({"nomad-hive.repair-done", res.built, math.floor(res.healed + 0.5)})
  end
  return res
end

function repair.on_platform_removed(index)
  if storage.nh_repair_ghosts then storage.nh_repair_ghosts[index] = nil end
end

return repair
