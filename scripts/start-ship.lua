-- Start-Schiff aus einer Blaupause (User 2026-12-10: „Hive Destroyer als Starterschiff einfügen, mit vollen Tanks, und
-- Mod-Option, mit ihm zu starten“). Baut die Blaupause (scripts/start-ship-blueprints.lua) als echte Gebäude auf eine neue
-- Plattform im Orbit von Nauvis: Fundament direkt, Gebäude als Geister über build_blueprint (Rezepte, Filter, Kabel
-- bleiben), dann revive. Danach jeder Lagertank voll mit der Flüssigkeit seines Rohrnetzes (Thruster-Treibstoff/-Oxidator,
-- Wasser, geschmolzenes Metall …). Gebäude aus fehlenden Mods (z. B. Heavy Gun Turret) fallen beim Import weg.

local config = require("scripts.config")
local BLUEPRINTS = require("scripts.start-ship-blueprints")

local ship = {}

-- Flüssigkeit eines Lagertanks: Filter seines Rohrnetzes, sonst die Flüssigkeit der Maschinen, die über Rohre daran
-- hängen (Rezept-Zutat oder -Ergebnis, Breitensuche bis 200 Gebäude).
-- Filter (Name, Tabelle oder LuaFluidPrototype) → Name
local function fname(f)
  if not f then return nil end
  if type(f) == "string" then return f end
  return f.name
end

-- Flüssigkeit eines Lagertanks: Filter seines Rohrnetzes; sonst über die Rohre angeschlossene Gebäude: feste
-- Anschluss-Filter (Triebwerk) entscheiden sofort, Maschinen mit Rezept liefern Kandidaten (Eingang → flüssige
-- Zutaten, Ausgang → flüssige Ergebnisse), genommen wird, was bei allen passt (Eisschmelze + Treibstoff-Werk = Wasser).
local function fluid_of(tank)
  local ok, f = pcall(tank.get_fluid_segment_filter, 1)
  if ok and f then return fname(f) end
  local seen, queue, from, head = {[tank.unit_number] = true}, {tank}, {}, 1
  local common
  while queue[head] and head <= 300 do
    local e = queue[head]
    head = head + 1
    local okn, groups = pcall(function() return e.fluidbox_neighbours end)
    groups = okn and groups or {}
    if e ~= tank and e.type ~= "pipe" and e.type ~= "pipe-to-ground" and e.type ~= "storage-tank" then
      local prev = from[e.unit_number]
      local rec = (e.type == "assembling-machine" or e.type == "furnace") and e.get_recipe()
      for i, group in pairs(groups) do
        for _, n in pairs(group) do
          if n == prev then
            local okp, pr = pcall(e.get_fluid_box_prototype, i)
            pr = okp and pr and (pr.object_name and pr or pr[1]) or nil
            local filt = pr and pr.filter
            if filt then return fname(filt) end
            if rec then
              local set = {}
              local pt = pr and pr.production_type
              if pt ~= "output" then for _, it in pairs(rec.ingredients) do if it.type == "fluid" then set[it.name] = true end end end
              if pt ~= "input" then for _, it in pairs(rec.products) do if it.type == "fluid" then set[it.name] = true end end end
              if not common then common = set
              else for k in pairs(common) do if not set[k] then common[k] = nil end end end
            end
          end
        end
      end
      goto continue  -- nicht durch Maschinen hindurch weitersuchen
    end
    for _, group in pairs(groups) do
      for _, n in pairs(group) do
        if n.valid and n.unit_number and not seen[n.unit_number] then
          seen[n.unit_number] = true
          from[n.unit_number] = e
          queue[#queue + 1] = n
        end
      end
    end
    ::continue::
  end
  return common and next(common) or nil
end

local function fill_tanks(surface, force)
  local filled, unknown = 0, 0
  for _, tank in pairs(surface.find_entities_filtered{type = "storage-tank", force = force}) do
    local name = fluid_of(tank)
    if name and prototypes.fluid[name] then
      local cap = tank.get_fluid_segment_capacity(1)
      pcall(tank.set_fluid_segment_fluid, 1, {name = name, amount = cap})
      filled = filled + 1
    else
      unknown = unknown + 1
    end
  end
  return filled, unknown
end

-- Gebäude aus Mods, die fehlen (Heavy Gun Turret …), aus der Blaupause nehmen – sonst scheitert der ganze Import.
-- Kabel zu ihnen fallen mit weg.
local function clean(text)
  local raw = helpers.decode_string(text:sub(2))
  local data = raw and helpers.json_to_table(raw)
  local bp = data and data.blueprint
  if not bp then return text end
  local keep, gone, list = {}, 0, {}
  for _, e in pairs(bp.entities or {}) do
    if prototypes.entity[e.name] then keep[e.entity_number] = true list[#list + 1] = e else gone = gone + 1 end
  end
  if gone == 0 then return text end
  bp.entities = list
  if bp.wires then
    local w = {}
    for _, c in pairs(bp.wires) do if keep[c[1]] and keep[c[3]] then w[#w + 1] = c end end
    bp.wires = w
  end
  log("[nh-start] Blaupause: " .. gone .. " Gebäude aus fehlenden Mods entfernt")
  return "0" .. helpers.encode_string(helpers.table_to_json(data))
end

-- Blaupause `key` als Plattform der Force bauen. Gibt die Plattform (oder nil, Grund) zurück.
function ship.build(force, key, name)
  local bp = BLUEPRINTS[key]
  if not bp then return nil, "no-blueprint" end
  local inv = game.create_inventory(1)
  local stack = inv[1]
  local result = stack.import_stack(clean(bp))
  if result == -1 or not stack.is_blueprint then inv.destroy() return nil, "import " .. tostring(result) end
  local p = force.create_space_platform{name = name or "Hive Destroyer", planet = "nauvis",
    starter_pack = "space-platform-starter-pack"}
  if not p then inv.destroy() return nil, "platform" end
  p.apply_starter_pack()
  local surface = p.surface
  -- Lage: der Hub der Blaupause liegt auf dem echten Hub
  local hub = p.hub
  local hub_bp
  for _, e in pairs(stack.get_blueprint_entities() or {}) do
    if e.name == "space-platform-hub" then hub_bp = e.position end
  end
  hub_bp = hub_bp or {x = 0, y = 0}
  local ox, oy = hub.position.x - hub_bp.x, hub.position.y - hub_bp.y
  -- Fundament: Felder der Blaupause (ganze Felder), Hub-Fundament bleibt
  local tiles = {}
  for _, t in pairs(stack.get_blueprint_tiles() or {}) do
    tiles[#tiles + 1] = {name = t.name, position = {t.position.x + ox, t.position.y + oy}}
  end
  surface.set_tiles(tiles, true, false, true, false)
  -- build_blueprint setzt die Mitte der Blaupause auf `position` → erst probeweise bauen, Versatz an einem
  -- Gebäude messen und ggf. verschoben neu bauen
  local function build_at(pos)
    return stack.build_blueprint{surface = surface, force = force, position = pos,
      build_mode = defines.build_mode.forced, skip_fog_of_war = false} or {}
  end
  -- Bezug: ein Gebäude, das nur einmal in der Blaupause steht (nicht der Hub, der steht schon)
  local count, ref = {}, nil
  local list = stack.get_blueprint_entities() or {}
  for _, e in pairs(list) do count[e.name] = (count[e.name] or 0) + 1 end
  for _, e in pairs(list) do
    if count[e.name] == 1 and e.name ~= "space-platform-hub" then ref = e break end
  end
  local ghosts = build_at({0, 0})
  if ref then
    for _, g in pairs(ghosts) do
      if g.valid and g.type == "entity-ghost" and g.ghost_name == ref.name then
        local dx = (ref.position.x + ox) - g.position.x
        local dy = (ref.position.y + oy) - g.position.y
        if math.abs(dx) > 0.01 or math.abs(dy) > 0.01 then
          for _, o in pairs(ghosts) do if o.valid then o.destroy() end end
          build_at({dx, dy})
        end
        break
      end
    end
  end
  inv.destroy()
  local built, failed = 0, 0
  for _, g in pairs(surface.find_entities_filtered{type = "entity-ghost", force = force}) do
    local ok, revived = pcall(g.revive, {raise_revive = true})
    if ok and revived then built = built + 1 else failed = failed + 1 if g.valid then g.destroy() end end
  end
  for _, g in pairs(surface.find_entities_filtered{type = "tile-ghost", force = force}) do g.destroy() end
  -- Module der Blaupause (User 2026-12-10: „die Level-1-Module werden nicht eingesetzt“): revive legt nur
  -- Lieferaufträge (item-request-proxy) für Bauroboter an → Module direkt in die Maschinen, Auftrag weg.
  local modules = 0
  for _, px in pairs(surface.find_entities_filtered{type = "item-request-proxy", force = force}) do
    local target = px.proxy_target
    if target and target.valid then
      for _, plan in pairs(px.insert_plan or {}) do
        local id = plan.id or {}
        for _, pos in pairs(plan.items and plan.items.in_inventory or {}) do
          local inv = target.get_inventory(pos.inventory)
          local slot = inv and inv[(pos.stack or 0) + 1]
          if slot and not slot.valid_for_read
            and slot.set_stack{name = id.name, quality = id.quality or "normal", count = pos.count or 1} then
            modules = modules + (pos.count or 1)
          end
        end
      end
    end
    px.destroy()
  end
  local filled, unknown = fill_tanks(surface, force)
  log(string.format("[nh-start] Startschiff %s: %d Gebäude, %d nicht baubar, %d Module, %d Tanks voll, %d ohne Flüssigkeit",
    key, built, failed, modules, filled, unknown))
  return p
end

-- Rezepte freischalten (User 2026-12-10: „Schmiede-Rezepte, Crusher-Rezepte und das Rezept für Soldaten müssen beim
-- Hive-Zerstörer-Start erforscht sein“): alle Rezepte der Kategorien `cats` (Gießerei, Brecher), die Rezepte, die auf
-- dem Schiff eingestellt sind, und `extra`. Wissenschaftspakete nie. Eine Forschung gilt als erforscht, wenn alle
-- ihre Rezepte dabei sind (sonst nur die Rezepte selbst, damit nichts anderes mit freikommt).
function ship.unlock(force, surface, cats, extra, techs)
  local want = {}
  local function is_pack(r)
    for _, pr in pairs(r.products or {}) do
      local it = pr.type == "item" and prototypes.item[pr.name]
      if it and (it.type == "tool" or pr.name:find("science%-pack")) then return true end
    end
  end
  for _, tn in pairs(techs or {}) do
    local t = prototypes.technology[tn]
    for _, eff in pairs(t and t.effects or {}) do
      if eff.type == "unlock-recipe" then want[eff.recipe] = true end
    end
  end
  local catset = {}
  for _, c in pairs(cats or {}) do catset[c] = true end
  for name, r in pairs(prototypes.recipe) do
    local list = r.categories or {}
    for _, c in pairs(list) do
      local cn = type(c) == "string" and c or c.name
      if catset[cn] and not r.hidden and not is_pack(r) then want[name] = true end
    end
  end
  for _, e in pairs(surface.find_entities_filtered{type = {"assembling-machine", "furnace"}, force = force}) do
    local r = e.get_recipe()
    if r and not is_pack(r) then want[r.name] = true end
  end
  for _, name in pairs(extra or {}) do if prototypes.recipe[name] then want[name] = true end end
  -- Forschungen, deren freigeschaltete Rezepte alle gewollt sind
  local techs = 0
  for name, t in pairs(force.technologies) do
    local recipes, all = 0, true
    for _, eff in pairs(t.prototype.effects or {}) do
      if eff.type == "unlock-recipe" then
        recipes = recipes + 1
        if not want[eff.recipe] then all = false end
      end
    end
    if recipes > 0 and all and not t.researched then t.researched = true techs = techs + 1 end
  end
  local n = 0
  for name in pairs(want) do
    local r = force.recipes[name]
    if r and not r.enabled then r.enabled = true end
    n = n + 1
  end
  log(string.format("[nh-start] %d Rezepte frei, %d Forschungen erforscht", n, techs))
end

ship.fill_tanks = fill_tanks
return ship
