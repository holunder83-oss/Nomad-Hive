-- Feuer-Werkzeug je Geschützart (User, 2026-12-03: „wenn ich Gatlings auswähle, zeigt der Cursor immer noch das
-- Raketengeschütz – mach das individuell“): nh-fire-control-<turm> mit dem Symbol des Turms, für alle Munitions- und
-- Elektro-Türme aller Mods (deshalb in data-final-fixes). „Alle Waffen“ nutzt weiter nh-fire-control.
local base = data.raw["selection-tool"]["nh-fire-control"]
local tools = {}
for _, kind in pairs{"ammo-turret", "electric-turret", "artillery-turret"} do
  for name, turret in pairs(data.raw[kind] or {}) do
    local icons = turret.icons and table.deepcopy(turret.icons)
      or turret.icon and {{icon = turret.icon, icon_size = turret.icon_size or 64}}
    if icons then
      local t = table.deepcopy(base)
      t.name = "nh-fire-control-" .. name
      t.icons = icons
      t.order = "z[nomad-hive]-a[fire-control]-" .. name
      t.localised_name = {"item-name.nh-fire-control-of", turret.localised_name or {"entity-name." .. name}}
      t.localised_description = {"item-description.nh-fire-control"}
      tools[#tools + 1] = t
    end
  end
end
if #tools > 0 then data:extend(tools) end
