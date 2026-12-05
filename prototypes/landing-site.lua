-- Landeplatz wählen (User, 2026-12-03: „der Landen-Knopf sollte auch geeignet sein, die Landestelle auszuwählen“;
-- 2026-12-04: „genau das gleiche wie der Knopf von Thud“): Vorschau-Blaupause wie Thuds thud-landing-preview-blueprint
-- (eigene Kopie, sonst räumt Thud sie als fremde Vorschau ab). scripts/thud-land.lua füllt sie mit dem Schiff.
local blueprint = table.deepcopy(data.raw.blueprint["blueprint"])
blueprint.name = "nh-landing-preview-blueprint"
blueprint.localised_name = {"item-name.nh-landing-preview-blueprint"}
blueprint.flags = {"only-in-cursor", "not-stackable", "spawnable"}
blueprint.hidden = true
blueprint.hidden_in_factoriopedia = true
blueprint.auto_recycle = false
blueprint.draw_label_for_cursor_render = true
blueprint.order = "z[nomad-hive]-a[landing-preview-blueprint]"
-- Schiff in eigenen Farben, wo es landen kann; rot, wo nicht (wie Thud)
local untinted = {0.8, 0.8, 0.8, 1}
local own_colours = {buildable = untinted, buildable_too_far = untinted, ignorable = untinted}
blueprint.build_preview_tints = {entity = own_colours, tile = own_colours}
data:extend{blueprint}

-- Schwimmfundament (User, 2026-12-05: „T.H.U.D soll per Forschung auf Flüssigkeiten landen können – Wasser,
-- Ammoniak und Co.“): Thud lässt keine Landung auf Feldern mit der Ebene water_tile zu (Wasser, Ammoniak-/Öl-Meer,
-- Lava). Mit der Forschung legt „Landeplatz wählen“ (scripts/thud-land.lua) dort vorher Fundament aus – für Thud
-- fester Boden. Die Vorschau braucht dafür eine eigene Kachel, die auch über Wasser grün zeigt.
local thud_preview = data.raw.tile["thud-landing-preview"]
if thud_preview then
  local wet = table.deepcopy(thud_preview)
  wet.name = "nh-landing-preview-wet"
  wet.order = "z[nomad-hive]-b[landing-preview-wet]"
  local item = table.deepcopy(data.raw.item["thud-landing-preview"])
  item.name = wet.name
  item.order = wet.order
  item.place_as_tile = {result = wet.name, condition_size = 1, condition = {layers = {}}}
  data:extend{wet, item}
end

data:extend{{
  type = "technology",
  name = "nh-thud-pontoons",
  -- Aufschüttung (Wasser) + Plattform-Fundament: „Plattform setzt auf Wasser auf“
  icons = {
    {icon = "__base__/graphics/technology/landfill.png", icon_size = 256},
    {icon = "__space-age__/graphics/icons/space-platform-foundation.png", icon_size = 64, scale = 1.1, shift = {44, -44}},
  },
  effects = {{type = "nothing", effect_description = {"nomad-hive.effect-thud-pontoons"}}},
  prerequisites = {"landfill"},
  unit = {count = 250, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}, time = 30},
}}
