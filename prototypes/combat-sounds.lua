-- Schuss-Sounds im Schiffskampf (User 2026-12-06: „Kontrolliere, ob alle Geschütze im All Sound-Effekte haben“).
-- Im Kampf schießen die Türme nicht selbst (Skript, scripts/combat.lua) – ihr eigener Schuss-Sound fehlte daher, Laser,
-- Plasma, Tesla und Puls waren ganz stumm. Jetzt: je Geschütz (auch aus Mods) ein Sound-Prototyp
-- "nh-shot-<geschütz>" aus seinen attack_parameters.sound; fehlt der, nimmt das Skript "nh-shot-kind-<art>".
-- Dazu ein Treffer-Sound für die Schildblase (nh-shield-hit, Tesla-Ablenkung).

local SA = "__space-age__/sound/entity/"
local function files(path, n, volume)
  local v = {}
  for i = 1, n do v[#v + 1] = {filename = path .. "-" .. i .. ".ogg", volume = volume} end
  return v
end

local AGG = {max_count = 4, remove = true, count_already_playing = true}
local function snd(name, variations)
  return {type = "sound", name = name, variations = variations, aggregation = AGG,
    audible_distance_modifier = 2}
end

local out = {
  snd("nh-shot-kind-bullet", files("__base__/sound/fight/gun-turret-gunshot", 4, 0.35)),
  snd("nh-shot-kind-shotgun-shell", files("__base__/sound/fight/pump-shotgun", 6, 0.4)),
  snd("nh-shot-kind-cannon-shell", files("__base__/sound/fight/tank-cannon", 5, 0.45)),
  snd("nh-shot-kind-rocket", {{filename = "__base__/sound/fight/rocket-launcher.ogg", volume = 0.5}}),
  snd("nh-shot-kind-nh-mortar", files("__base__/sound/fight/throw-grenade", 5, 0.6)),
  snd("nh-shot-kind-railgun", files(SA .. "railgun-turret/railgun-turret-gunshot", 5, 0.6)),
  snd("nh-shot-kind-laser", files("__base__/sound/fight/laser", 3, 0.4)),
  snd("nh-shot-kind-plasma", {{filename = "__base__/sound/fight/laser-beam.ogg", volume = 0.5, speed = 0.7}}),
  snd("nh-shot-kind-pulse", {{filename = "__base__/sound/fight/pulse.ogg", volume = 0.4}}),
  snd("nh-shot-kind-tesla", {{filename = SA .. "tesla-turret/tesla-turret-chain-beam.ogg", volume = 0.5}}),
  snd("nh-shot-kind-beam", {{filename = "__base__/sound/fight/electric-beam.ogg", volume = 0.5}}),
  snd("nh-shot-kind-thermal", {{filename = "__base__/sound/fight/laser-beam.ogg", volume = 0.45, speed = 1.3}}),
  snd("nh-shot-kind-sniper", files("__base__/sound/fight/heavy-gunshot", 4, 0.5)),
  snd("nh-shot-kind-artillery", files("__base__/sound/fight/artillery-shoots", 2, 0.6)),
  -- Landekapsel (scripts/drop-pods.lua): Aufsetzen und Triebwerk der echten Frachtkapsel
  snd("nh-pod-impact", files("__base__/sound/procession/cargo-pod-ground-land", 3, 0.8)),
  snd("nh-pod-jet", files("__base__/sound/procession/cargo-pod-jet-burst", 5, 0.6)),
  snd("nh-shield-hit-sound", files(SA .. "tesla-turret/tesla-turret-beam-deflection", 6, 0.35)),
}

-- Eigener Sound je Geschütz: LayeredSound → erste Ebene; Sound = {filename} oder {variations}
local function plain(s)
  if type(s) ~= "table" then return end
  if s.layers then s = s.layers[1] end
  if s and s.filename then return {{filename = s.filename, volume = s.volume, speed = s.speed}} end
  local v = s and (s.variations or (s[1] and s))
  if type(v) ~= "table" then return end
  local list = {}
  for _, x in ipairs(v) do
    if type(x) == "table" and x.filename then list[#list + 1] = {filename = x.filename, volume = x.volume, speed = x.speed} end
  end
  if #list > 0 then return list end
end
for _, kind in pairs{"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "turret"} do
  for name, t in pairs(data.raw[kind] or {}) do
    local v = t.attack_parameters and plain(t.attack_parameters.sound)
    if v then out[#out + 1] = snd("nh-shot-" .. name, v) end
  end
end
data:extend(out)

local hit = data.raw.explosion["nh-shield-hit"]
if hit then hit.sound = {variations = files(SA .. "tesla-turret/tesla-turret-beam-deflection", 6, 0.3), aggregation = AGG} end
