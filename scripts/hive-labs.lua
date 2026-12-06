-- Hive-Labore (User, 2026-12-04): Hive-Basen und Außenposten (ab „mittel“, in „leicht“ nur selten) können Labore
-- (normales Labor oder Biolabor) enthalten, gefüllt mit Wissenschaftspaketen aller Art in zufälliger Qualität.
-- Plündern: Labor zerstören → die Pakete fallen heraus (wie Beute, beim Drüberlaufen aufgesammelt). Ist die Basis
-- zerstört, schütten die übrigen Labore ihren Inhalt ebenfalls aus. Wiederaufbau durch Hive-Drohnen gibt es nicht.
local config = require("scripts.config")
local loottab = require("scripts.loot-tab")

local labs = {}

local function cfg() return config.HIVE_LABS end

-- Wie viele Labore für diese Art Basis? `kind` = leicht/mittel/schwer/boss (Außenposten), mission, colony, mother.
local function lab_count(kind)
  local c = cfg()
  if math.random() >= (c.chance[kind] or 0) then return 0 end
  local r = c.count[kind] or {1, 1}
  return math.random(r[1], r[2])
end

-- Labor mit Paketen füllen (User, 2026-12-04: „können alle möglichen sein, in jeglicher Qualität“): 2–4 zufällige
-- Sorten aus allem, was das Labor annimmt (auch Mod-Pakete, Hive-Wissenschaft), je Sorte eine gewürfelte Qualität
-- (Gewichte wie bei Hive-Waffen-Funden, Boss/Mutter besser). Menge × Faktor der Basis-Art.
local function fill(lab, tier, kind)
  local c = cfg()
  local inv = lab.get_inventory(defines.inventory.lab_input)
  if not inv then return end
  local list = {}
  for _, name in pairs(lab.prototype.lab_inputs or {}) do
    if prototypes.item[name] then list[#list + 1] = name end
  end
  if #list == 0 then return end
  local want = math.min(#list, math.random(c.kinds[1], c.kinds[2]))
  local mult = (c.amount_mult[kind] or 1) * (lab.name == "biolab" and c.biolab_mult or 1)
  local bonus = c.quality_bonus[kind] or 0
  for _ = 1, want do
    local name = table.remove(list, math.random(#list))
    local n = math.max(1, math.floor(math.random(c.amount[1], c.amount[2]) * mult))
    inv.insert{name = name, count = math.min(n, prototypes.item[name].stack_size),
      quality = config.hive_weapon_quality(tier, bonus)}
  end
end

-- Labore in die Basis bei `at` stellen (Radius `clear` = Ausdehnung + 10). Gibt die Anzahl zurück.
function labs.place(surface, at, clear, kind, tier)
  if not (surface and surface.valid) then return 0 end
  local n = lab_count(kind)
  -- Basen mit eigenen Laboren (Generator, z. B. Mission „Forschungslabor“): davon einige füllen statt neue zu setzen.
  local own = surface.find_entities_filtered{type = "lab", force = config.FORCE,
    area = {{at.x - clear, at.y - clear}, {at.x + clear, at.y + clear}}}
  if #own > 0 then
    n = math.min(#own, math.max(n, cfg().own_min))
    for i = 1, n do fill(table.remove(own, math.random(#own)), tier, kind) end
    return n
  end
  if n == 0 then return 0 end
  local c = cfg()
  local placed = 0
  for i = 1, n do
    local name = "lab"
    local bio = c.biolab_chance[kind] or 0
    if tier >= c.biolab_tier then bio = bio + c.biolab_late end
    if prototypes.entity["biolab"] and math.random() < bio then name = "biolab" end
    if prototypes.entity[name] then
      local a = (i + math.random()) / n * 2 * math.pi
      local d = clear * (0.25 + 0.3 * math.random())
      local pos = surface.find_non_colliding_position(name, {at.x + math.cos(a) * d, at.y + math.sin(a) * d}, 20, 1)
      local lab = pos and surface.create_entity{name = name, position = pos, force = config.FORCE}
      if lab then
        fill(lab, tier, kind)
        placed = placed + 1
      end
    end
  end
  return placed
end

-- Hive-Labor zerstört: Pakete fallen heraus (lootbar), Geist weg (kein leerer Wiederaufbau).
function labs.on_died(event)
  local e = event.entity
  if not (e and e.valid and e.type == "lab" and e.force.name == config.FORCE) then return end
  local inv = e.get_inventory(defines.inventory.lab_input)
  if not inv then return end
  -- Spieler zerstört es: Pakete direkt ins Beute-Lager
  local killer = event.force
  if killer and killer.valid and not config.is_ai(killer) and killer.name ~= "enemy" and killer.name ~= "neutral"
    and loottab.drop(killer, e.surface, e.position, inv.get_contents()) then
    inv.clear()
    return
  end
  for _, it in pairs(inv.get_contents()) do
    e.surface.spill_item_stack{position = e.position, stack = {name = it.name, count = it.count, quality = it.quality},
      enable_looted = true, allow_belts = false}
  end
  inv.clear()
end

function labs.on_post_died(event)
  local g = event.ghost
  if g and g.valid and g.force.name == config.FORCE then g.destroy() end
end

-- Basis zerstört: übrige Hive-Labore auf der Oberfläche schütten aus und fallen.
function labs.release(surface, force)
  if not (surface and surface.valid) then return end
  for _, lab in pairs(surface.find_entities_filtered{type = "lab", force = config.FORCE}) do
    if lab.valid then lab.die(force) end
  end
end

return labs
