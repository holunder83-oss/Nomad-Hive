-- Hive-Fassungen der Kegel-Geschütze (User 2026-12-11: „alle Hive-Geschütze 360°“): Railgun (72°), Scattergun-Mod
-- (20°–180°), Bobs Plasma (120°) schießen in Hive-Basen sonst nur nach vorne; 100 Panzer zerlegten den Außenring
-- Abschnitt für Abschnitt, weil die Nachbarn nicht seitlich helfen konnten. Kopie `nh-360-<name>` ohne turn_range,
-- sonst gleich (Name, Bild, Bergung = das Original). Nur scripts/hive-ships.lua setzt sie (Boden, Hive-Force) und
-- dreht sie nach außen. Ausnahme (User 2026-12-11: „Railguns größerer Winkel, aber nicht 360°“): WIDE = eigener Kegel.
local WIDE = {["railgun-turret"] = 1 / 3}  -- 120°

local TYPES = {"ammo-turret", "electric-turret", "fluid-turret"}

for _, kind in pairs(TYPES) do
  local list = {}
  for name, p in pairs(data.raw[kind] or {}) do
    local ap = p.attack_parameters
    if ap and ap.turn_range and ap.turn_range < 1 and not name:find("^nh%-360%-") then list[#list + 1] = p end
  end
  for _, p in pairs(list) do
    local c = table.deepcopy(p)
    c.name = "nh-360-" .. p.name
    c.attack_parameters.turn_range = WIDE[p.name]
    c.localised_name = p.localised_name or {"entity-name." .. p.name}
    c.localised_description = p.localised_description or {"entity-description." .. p.name}
    local item = p.minable and (p.minable.result or (p.minable.results and p.minable.results[1]
      and p.minable.results[1].name))
    if item then c.placeable_by = {item = item, count = 1} end
    c.next_upgrade = nil
    c.hidden = true
    c.hidden_in_factoriopedia = true
    c.factoriopedia_alternative = p.name
    data:extend{c}
  end
end
