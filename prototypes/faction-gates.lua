-- Tore der Fraktions-Basen (ERM; User, 2026-12-05: „Nimm die Kollision raus für die Fraktion, ihre Truppen und ihr Tor,
-- aber meine Truppen können nicht durch – wenn das Skript zu aufwändig ist für UPS“).
-- Je Rasse ein Tor wie das Vanilla-Tor, aber statt der Ebenen player/train/is_object mit einer eigenen Ebene
-- nh_gate_<rasse>. Diese Ebene bekommen alle Bodeneinheiten außer denen der Rasse (Truppen, Figuren, Fahrzeuge,
-- Beißer, Hive, andere Rassen): Sie stoßen sich am Tor wie an einer Mauer. Die Einheiten der Rasse laufen durch.
-- Kein Skript, kein Öffnen (die Tore öffnen sich weiter für Spieler/Fahrzeuge der Fraktion, also nie).
-- Fliegende Einheiten (ohne Ebene „player“) bleiben unberührt. Gebaut vom Generator (tools/shipgen/factionbases.py).
if not mods["enemyracemanager"] then return end

local util_mask = require("collision-mask-util")

local RACES = {"zerg", "toss", "redarmy"}
local gate = data.raw.gate and data.raw.gate["gate"]
if not gate then return end

local function layer(race) return "nh_gate_" .. race end
-- Tönung je Rasse fürs Icon (QoL 2026-12-06: die drei Tore glichen sich und dem normalen Tor)
local GATE_TINT = {zerg = {r = 0.75, g = 0.45, b = 1}, toss = {r = 1, g = 0.85, b = 0.35}, redarmy = {r = 1, g = 0.4, b = 0.35}}

for _, race in pairs(RACES) do
  data:extend{{type = "collision-layer", name = layer(race)}}
  local g = table.deepcopy(gate)
  g.name = "nh-faction-gate-" .. race
  g.icons, g.icon = {{icon = "__base__/graphics/icons/gate.png", icon_size = 64, tint = GATE_TINT[race]}}, nil
  g.localised_name = {"entity-name.gate"}
  g.localised_description = {"entity-description.nh-faction-gate"}
  g.placeable_by = {item = "gate", count = 1}
  g.minable = {mining_time = 0.1, result = "gate"}
  g.fast_replaceable_group = nil
  local mask = util_mask.get_mask(gate)
  local layers = {}
  for k, v in pairs(mask.layers or {}) do layers[k] = v end
  layers.player, layers.train, layers.is_object = nil, nil, nil
  layers[layer(race)] = true
  g.collision_mask = {layers = layers}
  g.hidden_in_factoriopedia = true
  data:extend{g}
end

-- Alle Bodeneinheiten außer denen der Rasse stoßen sich an ihrem Tor.
local function race_of(name)
  return name:match("^enemy_erm_(%w+)%-%-")
end
for _, t in pairs{"unit", "character", "car", "spider-vehicle", "segmented-unit"} do
  for name, proto in pairs(data.raw[t] or {}) do
    local mask = util_mask.get_mask(proto)
    if mask.layers and mask.layers.player then
      local own = t == "unit" and race_of(name)
      local copy = table.deepcopy(mask)
      for _, race in pairs(RACES) do
        if race ~= own then copy.layers[layer(race)] = true end
      end
      proto.collision_mask = copy
    end
  end
end
