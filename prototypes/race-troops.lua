-- Truppen der Fraktionen (scripts/race-troops.lua): Ausbildungs-Items, Rezepte, Bauplan-Forschungen und Fund-Items.
-- Läuft nach airport.lua (Flughafen da?) und vor barracks-upgrades.lua (Produktivität/Qualität der Ausbildung).
if not mods["enemyracemanager"] then return end
local RT = require("scripts.race-troops")

local airport = data.raw["assembling-machine"]["nh-ally-airport"] ~= nil
local BLUEPRINT = "__base__/graphics/icons/blueprint.png"

-- Icons eines Prototyps auf `size` Pixel Kantenlänge (Grundmaß des Ziel-Icons), verschoben um x, y
local function fit(proto, size, x, y)
  local out = {}
  for _, l in ipairs(proto.icons or {{icon = proto.icon, icon_size = proto.icon_size or 64}}) do
    local s = l.icon_size or proto.icon_size or 64
    local k = size / 64  -- Original-Ebene füllt 32 Einheiten (64 px × 0,5)
    local old = l.scale or (32 / s)
    local sh = l.shift or {0, 0}
    out[#out + 1] = {icon = l.icon, icon_size = s, scale = old * k, tint = l.tint, floating = true,
      shift = {x + (sh[1] or sh.x or 0) * k, y + (sh[2] or sh.y or 0) * k}}
  end
  return out
end
local function on_blueprint(proto, tech)
  -- Item: Blaupause 32 Einheiten breit; Forschung: 128
  local out = {{icon = BLUEPRINT, icon_size = 64, scale = tech and 2 or 0.5}}
  for _, l in ipairs(fit(proto, tech and 192 or 48, 0, 0)) do out[#out + 1] = l end
  return out
end

-- Skript-Effekte der ERM-Armee-Zählung ("empop-i" beim Erzeugen, "empop-d" beim Tod) heraus, andere bleiben
local function counts(e)
  if type(e) ~= "table" then return false end
  if e.type == "script" and type(e.effect_id) == "string" and e.effect_id:sub(1, 5) == "empop" then return true end
  for _, v in pairs(e) do if counts(v) then return true end end
  return false
end
local function without_count(e)
  if type(e) ~= "table" then return e end
  local list = {}
  for k, v in pairs(e) do if type(v) == "table" and (type(k) == "number" or tonumber(k)) and not counts(v) then list[#list + 1] = v end end
  if e.type then
    local own = {}
    for k, v in pairs(e) do if type(k) == "string" and not tonumber(k) then own[k] = v end end
    if not counts(own) then list[#list + 1] = own end
  end
  return next(list) and list or nil
end

-- Eigene Kopie der ERM-Einheit
local function own_unit(src, name, u, own_name, desc)
  local c = table.deepcopy(src)
  c.name, c.localised_name, c.localised_description = name, own_name, desc
  c.subgroup = "nh-ally-races"
  c.flags = {"placeable-player", "placeable-off-grid", "not-repairable"}
  c.created_effect = without_count(c.created_effect)
  c.dying_trigger_effect = without_count(c.dying_trigger_effect)
  c.max_health = u.hp or c.max_health
  if u.damage then c.attack_parameters.damage_modifier = (c.attack_parameters.damage_modifier or 1) * u.damage end
  c.healing_per_tick = 0.02
  c.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false}
  c.max_pursue_distance = 40
  c.map_color = {r = 0.3, g = 0.6, b = 1}
  c.friendly_map_color = nil
  -- höchstens 1 x 1 Feld, sonst bleiben sie zwischen Gebäuden stecken (wie unsere Fahrzeuge)
  local box = c.collision_box
  if box then
    local function clamp(v) return math.max(-0.5, math.min(0.5, v)) end
    c.collision_box = {{clamp(box[1][1]), clamp(box[1][2])}, {clamp(box[2][1]), clamp(box[2][2])}}
  end
  return c
end

local out, any = {}, false
-- Forschungskosten je Stufe des Bauplans; `tech` = Forschung des höchsten Pakets
local COST = {
  {count = 100, tech = "military-science-pack"},
  {count = 200, tech = "military-science-pack"},
  {count = 250, tech = "chemical-science-pack", packs = {"chemical-science-pack"}},
  {count = 400, tech = "space-science-pack", packs = {"chemical-science-pack", "space-science-pack"}},
  {count = 600, tech = "utility-science-pack", packs = {"chemical-science-pack", "space-science-pack", "utility-science-pack"}},
}
local function packs(level)
  local l = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"military-science-pack", 1}}
  for _, n in ipairs(COST[level].packs or {}) do l[#l + 1] = {n, 1} end
  return l
end

for race, r in pairs(RT.RACES) do
  local loot = data.raw.item[r.loot]
  local findable = mods[r.mod] ~= nil
  local first
  for _, p in ipairs(mods[r.mod] and r.plans or {}) do
    local effects, title, icon_of, air = {}, nil, nil, false
    for _, u in ipairs(p.units) do
      local unit, item = data.raw.unit[u[1]], data.raw.item[u[1]]
      local src = data.raw.recipe[u[1]]
      local ingredients
      if u.cost then
        ingredients = loot and {{type = "item", name = r.loot, amount = u.loot}} or nil
        for name, n in pairs(u.cost) do
          if ingredients then ingredients[#ingredients + 1] = {type = "item", name = name, amount = n} end
        end
        if ingredients then
          table.sort(ingredients, function(a, b)
            if (a.name == r.loot) ~= (b.name == r.loot) then return a.name == r.loot end
            return a.name < b.name
          end)
        end
      elseif src and src.ingredients and #src.ingredients > 0 then
        ingredients = table.deepcopy(src.ingredients)
      end
      if unit and item and ingredients then
        local name = RT.ITEM .. u[1]
        local unit_name = unit.localised_name or {"entity-name." .. u[1]}
        local own_name = {"entity-name.nh-ally-vehicle", unit_name}
        local icons = fit(item, 64, 0, 0)
        local desc = {"entity-description.nh-ally-race"}
        out[#out + 1] = own_unit(unit, name, u, own_name, desc)
        out[#out + 1] = {type = "item", name = name, localised_name = own_name, localised_description = desc,
          icons = icons, subgroup = "nh-ally-races", order = race .. "-" .. p.level .. "-" .. p.key .. "-" .. u[1],
          stack_size = 10, weight = item.weight and math.min(item.weight, 1000 * 1000) or 200 * 1000}
        out[#out + 1] = {type = "recipe", name = name, localised_name = own_name, localised_description = desc,
          icons = table.deepcopy(icons), categories = {u.air and airport and "nh-ally-airfield" or "nh-ally-training"},
          enabled = false, energy_required = u.time or (src and src.energy_required) or 30, ingredients = ingredients,
          results = {{type = "item", name = name, amount = 1}}, allow_productivity = false, allow_quality = false,
          hide_from_player_crafting = true}
        effects[#effects + 1] = {type = "unlock-recipe", recipe = name}
        title, icon_of, air = title or unit_name, icon_of or item, air or u.air
        first = first or item
        any = true
        if not findable then
          -- Terraner ohne Rote Armee: keine Fundorte → mit der ERM-Forschung der Einheit
          for _, t in pairs(data.raw.technology) do
            for _, e in pairs(t.effects or {}) do
              if e.type == "unlock-recipe" and e.recipe == u[1] then
                table.insert(t.effects, {type = "unlock-recipe", recipe = name})
                break
              end
            end
          end
        end
      end
    end
    if findable and #effects > 0 then
      local plan = RT.PLAN .. p.key
      out[#out + 1] = {type = "technology", name = plan, localised_name = {"nomad-hive.plan-name", title},
        localised_description = {"nomad-hive.plan-tech-desc", title, {"nomad-hive.plan-source-" .. race}},
        icons = on_blueprint(icon_of, true), effects = effects,
        -- gesperrt, aber sichtbar: Der gefundene Bauplan gibt sie frei (scripts/race-plans.lua), dann normal erforschen
        -- (User 2026-12-17: „der Bauplan schaltet die Forschung frei“)
        enabled = false, visible_when_disabled = true,
        prerequisites = {air and airport and "nh-ally-airport" or "nh-ally-barracks", COST[p.level].tech},
        unit = {count = COST[p.level].count, time = 30, ingredients = packs(p.level)}}
      out[#out + 1] = {type = "item", name = plan, localised_name = {"nomad-hive.plan-name", title},
        localised_description = {"nomad-hive.plan-item-desc"}, icons = on_blueprint(icon_of),
        subgroup = "nh-ally-races", order = "z-" .. race .. "-" .. p.level .. "-" .. p.key, stack_size = 1,
        weight = 1000, hidden_in_factoriopedia = true}
    end
  end
  if findable and first then
    out[#out + 1] = {type = "item", name = RT.placeholder(race),
      localised_name = {"nomad-hive.plan-unknown", {"nomad-hive.plan-source-" .. race}},
      localised_description = {"nomad-hive.plan-item-desc"}, icons = on_blueprint(loot or first),
      subgroup = "nh-ally-races", order = "zz-" .. race, stack_size = 10, weight = 1000}
  end
end
if not any then return end

-- Missions-Symbole „Terraner-Basis verteidigen“: Marine, unten rechts die Beute des Angreifers (scripts/terran-base.lua)
local marine = data.raw.item["erm_terran--marine--mk1"]
if marine then
  for foe, item in pairs{hive = "nh-hive-core", zerg = "enemy_erm_zerg--larva_egg", toss = "enemy_erm_toss--crystal",
    redarmy = "enemy_erm_redarmy--organ"} do
    local layers = {}
    local function put(proto, k, shift)
      for _, l in ipairs(proto.icons or {{icon = proto.icon}}) do
        local size = l.icon_size or proto.icon_size or 64
        local sh = l.shift or {0, 0}
        layers[#layers + 1] = {filename = l.icon, size = size, tint = l.tint, flags = {"gui-icon"},
          scale = (l.scale or 32 / size) * 2 * k,
          shift = {shift + (sh[1] or sh.x or 0) / 16 * k, shift + (sh[2] or sh.y or 0) / 16 * k}}
      end
    end
    put(marine, 1, 0)
    if data.raw.item[item] then put(data.raw.item[item], 0.5, 0.5) end
    data:extend{{type = "sprite", name = "nh-mission-terran-" .. foe, layers = layers}}
  end
end

data:extend{{type = "item-subgroup", name = "nh-ally-races", group = "combat", order = "z-nh-allies-x"}}
data:extend(out)
data:extend{{type = "tips-and-tricks-item", name = "nh-tips-race-troops", category = "nomad-hive", order = "m3",
  starting_status = "unlocked", icons = table.deepcopy(on_blueprint(data.raw.item["enemy_erm_toss--controllable--zealot"]
    or data.raw.item["enemy_erm_zerg--controllable--zergling"] or data.raw.item["erm_terran--marine--mk1"])), indent = 1}}
