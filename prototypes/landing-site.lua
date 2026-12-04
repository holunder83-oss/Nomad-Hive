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
