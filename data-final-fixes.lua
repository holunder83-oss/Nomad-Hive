-- Nach allen Mods: Baudrohnen der Hive (prototypes/hive-growth.lua), Fahrzeuge aller Mods fuer die Hive
-- (prototypes/hive-vehicles.lua).
require("prototypes.gui-styles")
require("prototypes.hive-growth")
require("prototypes.vehicle-depot")
require("prototypes.hive-vehicles")
require("prototypes.ally-vehicles")
require("prototypes.ally-wading")  -- Amphibien-Fahrzeuge (Truppen über Wasser/Lava)
require("prototypes.airport")
require("prototypes.race-troops")  -- Truppen der Fraktionen (Zerg, Protoss, Terraner)
require("prototypes.barracks-upgrades")
require("prototypes.fire-tools")
require("prototypes.ammo-shots")
require("prototypes.combat-sounds")  -- Schuss-Sounds im Schiffskampf
require("prototypes.faction-gates")  -- Tore der Fraktions-Basen (nur mit ERM)
require("prototypes.hive-360")  -- Hive-Fassungen der Kegel-Geschütze (rundum)

-- Einsatzzentrale nie auf Plattformen (User 2026-12-14): Thud nimmt allen Kisten die Oberflächen-Bedingungen ab
-- (data/conditions/strip.lua), läuft aber vor uns.
data.raw["assembling-machine"]["nh-command-center"].surface_conditions = {{property = "gravity", min = 0.1}}

-- ERM Terran: Todes-Auslöser der Asteroiden ("emtrn-asae", 20 %: bis zu 6 Einheiten im Umkreis nehmen halbe
-- Asteroiden-Lebenskraft) entfernen (User 2026-12-10). Auf Plattformen stehen bei uns Enterer/Brut/Besatzung; der
-- Handler prüft unit.valid nicht und stürzte im Flottenkampf ab (custom_attacks.lua:175).
if mods["erm_terran"] then
  local function is_erm(e) return type(e) == "table" and e.type == "script" and e.effect_id == "emtrn-asae" end
  for _, asteroid in pairs(data.raw.asteroid or {}) do
    local d = asteroid.dying_trigger_effect
    if is_erm(d) then
      asteroid.dying_trigger_effect = nil
    elseif type(d) == "table" and d.type ~= nil then
      -- ERM hat per table.insert in einen Einzel-Effekt geschrieben → Zahlen-Einträge wieder heraus
      for i = #d, 1, -1 do if is_erm(d[i]) then table.remove(d, i) end end
    elseif type(d) == "table" and d.type == nil then
      local kept = {}
      for _, e in pairs(d) do if not is_erm(e) then kept[#kept + 1] = e end end
      asteroid.dying_trigger_effect = next(kept) and kept or nil
    end
  end
end

-- Flammenwerfer (auch von Mods): kein Bodenfeuer im leeren All (User 2026-12-13, Screenshot). Trifft ein Strahl gegen
-- Enterer neben das Schiff, brannte es sonst im Weltraum. Am Boden ändert sich nichts.
do
  local seen = {}
  local function no_space_fire(t)
    if type(t) ~= "table" or seen[t] then return end
    seen[t] = true
    if t.type == "create-fire" then
      t.tile_collision_mask = t.tile_collision_mask or {layers = {}}
      t.tile_collision_mask.layers = t.tile_collision_mask.layers or {}
      t.tile_collision_mask.layers.empty_space = true
    end
    for _, v in pairs(t) do no_space_fire(v) end
  end
  for _, s in pairs(data.raw.stream or {}) do
    no_space_fire(s.action)
    no_space_fire(s.initial_action)
  end
end

-- Hive-Wissenschaft (prototypes/hive-science.lua) in jedes Labor, das Weltraum-Wissenschaft annimmt (auch Mod-Labore).
for _, lab in pairs(data.raw.lab or {}) do
  local inputs = lab.inputs or {}
  local space, has = false, false
  for _, i in pairs(inputs) do
    if i == "space-science-pack" then space = true end
    if i == "nh-hive-science-pack" then has = true end
  end
  if space and not has then table.insert(inputs, "nh-hive-science-pack") end
end

-- Namen für unsichtbare Hilfs-Objekte (Geschosse, Strahlen, Satelliten-Auge, Silo-Anschlüsse …), damit nirgends
-- „Unknown key“ erscheint (Karte, Schadensmeldungen, Editor). Sichtbare Gebäude haben eigene Texte.
local HELPER_NAMES = {
  ["nh-hive-power-core"] = {"entity-name.nh-hive-power-core"},
  ["nh-drop-pod"] = {"entity-name.nh-drop-pod"},
  ["nh-trade-pod"] = {"entity-name.nh-trade-pod"},
  ["nh-silo-port-fuel"] = {"entity-name.nh-silo-port", {"fluid-name.thruster-fuel"}},
  ["nh-silo-port-oxidizer"] = {"entity-name.nh-silo-port", {"fluid-name.thruster-oxidizer"}}
}
for _, kind in pairs{"projectile", "artillery-projectile", "beam", "stream", "radar", "electric-energy-interface",
  "storage-tank"} do
  for name, p in pairs(data.raw[kind] or {}) do
    if name:find("^nh%-") and not p.localised_name then
      p.localised_name = HELPER_NAMES[name]
        or (name:find("^nh%-satellite%-eye") and {"entity-name.nh-satellite-eye"})
        or ((kind == "projectile" or kind == "beam" or kind == "stream" or kind == "artillery-projectile")
          and {"entity-name.nh-projectile"}) or nil
    end
  end
end

-- Einstellung „Hive-Wissenschaft nötig“ aus (User, 2026-12-04): das Hive-Paket aus allen Forschungen nehmen.
if settings.startup["nh-hive-science"] and not settings.startup["nh-hive-science"].value then
  for _, tech in pairs(data.raw.technology) do
    local unit = tech.unit
    if unit and unit.ingredients then
      local list = {}
      for _, i in pairs(unit.ingredients) do
        if (i[1] or i.name) ~= "nh-hive-science-pack" then list[#list + 1] = i end
      end
      unit.ingredients = list
    end
  end
end

-- Fraktionsbeute haltbar (User, 2026-12-05): Protoss-Kristalle (Rabatt beim Händler) und Organe der Roten Armee
-- (Händler kauft sie an) verderben nicht mehr – sonst schlüpften aus Kristallen nach 30 min Feinde im Hub. Larveneier
-- genauso (User 2026-12-17: Zutat der Zerg-Truppen).
for _, name in pairs{"enemy_erm_toss--crystal", "enemy_erm_redarmy--organ", "enemy_erm_zerg--larva_egg"} do
  local item = data.raw.item[name]
  if item then
    item.spoil_ticks = nil
    item.spoil_result = nil
    item.spoil_to_trigger_result = nil
  end
end

-- Kartenfarben (QoL 2026-12-06): Hive-Einheiten und -Gebäude magenta statt Beißer-Rot, eigene Schild-Gebäude
-- hellblau, Satelliten-Silo lila wie die Satelliten. Gilt für alle Hive-Fahrzeuge nh-v-*.
do
  local HIVE = {r = 0.8, g = 0.1, b = 0.55}
  local SHIELD = {r = 0.35, g = 0.75, b = 1}
  local SAT = {r = 0.65, g = 0.35, b = 1}
  local own = {["nh-shield-battery"] = SHIELD, ["nh-shield-capacitor"] = SHIELD, ["nh-shield-generator"] = SHIELD,
    ["nh-satellite-launcher"] = SAT, ["nh-pod-station"] = SHIELD, ["nh-ship-status"] = SHIELD,
    ["nh-breaker-mortar"] = SHIELD}
  local hive = {["nh-soldier"] = true, ["nh-drone"] = true, ["nh-barracks"] = true, ["nh-hangar"] = true,
    ["nh-hive-storage"] = true, ["nh-hive-roboport"] = true, ["nh-vehicle-depot"] = true}
  for _, group in pairs(data.raw) do
    for name, p in pairs(group) do
      if type(p) == "table" and type(name) == "string" and (p.max_health or p.collision_box) then
        if own[name] then p.friendly_map_color = p.friendly_map_color or own[name] end
        if hive[name] or name:find("^nh%-v%-") then p.enemy_map_color = HIVE end
      end
    end
  end
end

-- Warnung im Tooltip der Forschungen, die einen Hive-Angriff auslösen (QoL 2026-12-11): Art, Vorlauf, Bedrohung.
-- Originaltext bleibt vorn („?“ = leer, falls die Forschung keine Beschreibung hat).
do
  local SIZE = {"small", "medium", "heavy", "heavy"}
  for name, trig in pairs(require("scripts.triggers")) do
    local tech = data.raw.technology[name]
    if tech then
      local warn = trig.invasion
        and {"nomad-hive.tech-warn-invasion", tostring(trig.prep), {"nomad-hive.tech-warn-inv-" .. trig.invasion}}
        or {"nomad-hive.tech-warn-ship", tostring(trig.prep), {"nomad-hive.tech-warn-" .. (SIZE[trig.tier] or "heavy")}}
      local orig = tech.localised_description or {"?", {"technology-description." .. name}, ""}
      tech.localised_description = {"", orig, "\n\n", warn, "\n", {"nomad-hive.tech-warn-menace"}}
    end
  end
end
