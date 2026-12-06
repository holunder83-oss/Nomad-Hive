-- Sammel-Reparatur auf Schiffen (User 2026-12-06). Forschung nh-mass-repair-1..3: jede Sekunde werden bis zu
-- config.MASS_REPAIR.count[Stufe] beschädigte Gebäude eines Spieler-Schiffs zugleich repariert, je heal Lebenspunkte,
-- bezahlt mit Reparaturpacks (1 Haltbarkeit je Lebenspunkt, Qualität des Packs = schneller) aus dem Hub oder dem
-- Inventar der Figuren auf dem Schiff. Beschädigte Gebäude kommen über on_entity_damaged in die Liste (kein Absuchen
-- großer Schiffe). storage.nh_repair[platform.index] = {platform, list = {unit_number = entity}}
local config = require("scripts.config")

local rep = {}

local function data()
  storage.nh_repair = storage.nh_repair or {}
  return storage.nh_repair
end

local function level(force)
  local n = 0
  for i = 1, 3 do
    local t = force.technologies["nh-mass-repair-" .. i]
    if t and t.researched then n = i end
  end
  return n
end
rep.level = level

-- Gebäude beschädigt (control.lua on_entity_damaged)
function rep.on_damaged(event)
  local e = event.entity
  if not (e and e.valid and e.unit_number) then return end
  local p = e.surface.platform
  if not p or config.is_ai(e.force) or e.force ~= p.force then return end
  if (e.health or 0) <= 0 then return end
  local d = data()
  local rec = d[p.index]
  if not rec then
    if level(p.force) == 0 then return end
    rec = {platform = p, list = {}}
    d[p.index] = rec
  end
  rec.list[e.unit_number] = e
end

-- Ein Reparaturpack-Stapel: Hub zuerst, dann Figuren auf dem Schiff
local function pack_stack(p)
  local inv = p.hub and p.hub.valid and p.hub.get_inventory(defines.inventory.hub_main)
  local s = inv and inv.find_item_stack("repair-pack")
  if s then return s end
  for _, player in pairs(p.force.connected_players) do
    local c = player.character
    if c and c.valid and c.surface == p.surface then
      local i = c.get_main_inventory()
      s = i and i.find_item_stack("repair-pack")
      if s then return s end
    end
  end
end

-- Jede Sekunde (control.lua)
function rep.tick()
  local C = config.MASS_REPAIR
  for index, rec in pairs(data()) do
    local p = rec.platform
    local lv = p.valid and level(p.force) or 0
    if lv == 0 or not next(rec.list) then
      data()[index] = nil
    else
      local done, budget = 0, C.count[lv]
      for id, e in pairs(rec.list) do
        if done >= budget then break end
        if not (e.valid and e.health and e.max_health) or e.health >= e.max_health then
          rec.list[id] = nil
        else
          local s = pack_stack(p)
          if not s then break end
          local q = s.quality and s.quality.level or 0
          local heal = math.min(e.max_health - e.health, C.heal * (1 + 0.3 * q), s.durability or C.heal)
          e.health = e.health + heal
          -- Haltbarkeit abziehen; leerer Pack verschwindet (drain_durability nimmt einen aus dem Stapel)
          s.drain_durability(heal)
          done = done + 1
          if e.health >= e.max_health then rec.list[id] = nil end
          -- kurzes Funkeln am reparierten Gebäude
          rendering.draw_sprite{sprite = "item/repair-pack", target = e, surface = p.surface, x_scale = 0.5,
            y_scale = 0.5, time_to_live = 40, render_layer = "air-object"}
        end
      end
    end
  end
end

return rep
