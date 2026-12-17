-- Spezialmunition im Schiffskampf (User, 2026-12-03: „Spezialmunitionen scheinen im All nicht zu funktionieren“).
-- Bisher schoss fremde/besondere Munition nach ihrer Kategorie wie Standardmunition (Säure-, Gift-, Brand-, AP-Kugeln
-- wie Durchschlagsmunition, Spezialgranaten wie die einfache Granate, Artillerie immer die Standardgranate).
-- Jetzt je Munition das echte Geschoss:
--   Kugeln/Schrot: nh-shot-a-<munition> mit den echten Treffer-Effekten der Munition (Schaden × SPRAY_SALVO, wie die
--     übrigen Streufeuer-Kugeln, s. prototypes/projectiles.lua).
--   Raketen/Granaten/sonstige Einzelgeschosse: das Geschoss der Munition, Salven-Kopie nh-salvo-<geschoss> (× SALVO).
--   Artillerie: das Geschoss der Munition.
-- Zuordnung als mod-data "nh-ammo-shots": [munition] = {projectile, spray, category}.
local SPRAY_SALVO = 3
local SALVO = 4

-- Einzelwert oder Liste → Liste (Arrays erkennt man am ersten Index)
local function list(x)
  if type(x) ~= "table" then return {} end
  if x[1] ~= nil then return x end
  return {x}
end

local function scale_damage(t, k)
  if type(t) ~= "table" then return end
  if t.type == "damage" and t.damage and t.damage.amount then t.damage.amount = t.damage.amount * k end
  for _, v in pairs(t) do scale_damage(v, k) end
end

-- Erste Lieferung der Munition (instant mit Treffer-Effekten oder Geschoss).
local function delivery_of(ammo)
  for _, at in pairs(list(ammo.ammo_type)) do
    for _, action in pairs(list(at.action)) do
      for _, d in pairs(list(action.action_delivery)) do
        if d.type == "instant" and d.target_effects then return d, at end
        if (d.type == "projectile" or d.type == "artillery") and d.projectile then return d, at end
      end
    end
  end
end

local shot_base = data.raw.projectile["nh-shot-piercing"]
local map = {}
local new = {}
for name, ammo in pairs(data.raw.ammo or {}) do
  local cat = ammo.ammo_category
  local d = delivery_of(ammo)
  if d and not name:find("^nh%-") and cat ~= "railgun" then
    if cat == "bullet" or cat == "shotgun-shell" then
      local p
      if d.type == "instant" then
        p = table.deepcopy(shot_base)
        p.action = {type = "direct", action_delivery = {type = "instant", target_effects = table.deepcopy(d.target_effects)}}
      elseif data.raw.projectile[d.projectile] then
        p = table.deepcopy(data.raw.projectile[d.projectile])
        p.collision_box = p.collision_box or {{-0.05, -0.25}, {0.05, 0.25}}
        p.hit_at_collision_position = true
      end
      if p then
        p.name = "nh-shot-a-" .. name
        p.hidden = true
        scale_damage(p.action, SPRAY_SALVO)
        scale_damage(p.final_action, SPRAY_SALVO)
        new[#new + 1] = p
        map[name] = {projectile = p.name, spray = true, category = cat}
      end
    elseif d.type == "artillery" or cat == "artillery-shell" then
      if data.raw["artillery-projectile"][d.projectile] then
        map[name] = {projectile = d.projectile, artillery = true, category = cat}
      end
    elseif d.type == "projectile" and data.raw.projectile[d.projectile] then
      local proj = d.projectile
      -- Salven-Kopie (ein Geschoss je Turm trägt den Schaden der Abklingzeit); Atomgeschosse nicht vervielfachen
      if not data.raw.projectile["nh-salvo-" .. proj] and not proj:find("atomic") then
        local p = table.deepcopy(data.raw.projectile[proj])
        p.name = "nh-salvo-" .. proj
        p.hidden = true
        scale_damage(p.action, SALVO)
        scale_damage(p.final_action, SALVO)
        new[#new + 1] = p
      end
      map[name] = {projectile = proj, category = cat}
    end
  end
end
if #new > 0 then data:extend(new) end
data:extend{{type = "mod-data", name = "nh-ammo-shots", data = map}}

-- Schaden je Geschoss (Summe aller Schadens-Effekte) für die Schildblase im Schiffskampf (scripts/shields.lua
-- intercept): Das Geschoss stoppt am Rand der Blase, der Schild zahlt diesen Schaden.
local function sum_damage(t, seen)
  if type(t) ~= "table" or seen[t] then return 0 end
  seen[t] = true
  local n = 0
  if t.type == "damage" and t.damage and t.damage.amount then n = n + t.damage.amount * (t.repeat_count or 1) end
  for _, v in pairs(t) do n = n + sum_damage(v, seen) end
  return n
end
local dmg = {}
for _, kind in pairs{"projectile", "artillery-projectile"} do
  for name, p in pairs(data.raw[kind] or {}) do
    local n = sum_damage(p.action, {}) + sum_damage(p.final_action, {})
    if n > 0 then dmg[name] = n end
  end
end
data:extend{{type = "mod-data", name = "nh-proj-damage", data = dmg}}

-- Schusslinien (User 2026-12-06: „Raketen explodieren nicht, sondern fliegen einfach weiter“): Linien-Schüsse fliegen
-- direction_only und treffen nur, was ihre Kollisionsbox berührt. Vanilla-Raketen und -Laser (und viele Mod-Geschosse)
-- haben keine → flogen durch das ganze Schiff. Jedes Geschoss des Schiffskampfs bekommt eine (Mörser nicht: Bogen).
-- nh-burst- (Raketensalven, User 2026-12-10: „eine Rakete fliegt übers ganze Schiff ohne zu explodieren“) fehlte.
local COMBAT_SHOT = {"^nh%-salvo%-", "^nh%-burst%-", "^nh%-shot%-", "^nh%-laser%-bolt$", "^nh%-plasma%-bolt$", "^nh%-pulse%-bolt$",
  "^nh%-tesla%-bolt$"}
for name, p in pairs(data.raw.projectile) do
  for _, pat in pairs(COMBAT_SHOT) do
    if name:find(pat) then
      if not p.collision_box then p.collision_box = {{-0.15, -0.3}, {0.15, 0.3}} end
      p.hit_at_collision_position = true
      break
    end
  end
end

-- Kugel-Aussehen je Geschützfamilie (User 2026-12-09: „viele Bullets sind nicht wirklich unterscheidbar“): jedes
-- Streufeuer-Geschoss (nh-shot-*) bekommt Kopien <name>--<stil> mit eigener Farbe, Größe und Leuchten. Schaden und
-- Treffer-Effekte bleiben die der Munition; scripts/combat.lua wählt den Stil nach dem Geschütz (bullet_style).
local BULLET_STYLES = {
  std     = {tint = {r = 1, g = 0.85, b = 0.45}, scale = 1,    light = {r = 1, g = 0.8, b = 0.4}},    -- MG-Turm: gelb
  heavy   = {tint = {r = 1, g = 0.45, b = 0.15}, scale = 1.9,  light = {r = 1, g = 0.45, b = 0.1}},   -- schweres MG: dick, orange
  gatling = {tint = {r = 0.55, g = 0.9, b = 1},  scale = 0.75, light = {r = 0.5, g = 0.85, b = 1}},   -- Gatling: dünn, eisblau
  scatter = {tint = {r = 0.9, g = 0.9, b = 0.8}, scale = 0.45, light = nil},                           -- Schrot: kurze Körner
  hive    = {tint = {r = 1, g = 0.2, b = 0.75},  scale = 1.35, light = {r = 1, g = 0.15, b = 0.7}},   -- Hive: magenta
  faction = {tint = {r = 0.45, g = 1, b = 0.35}, scale = 1.2,  light = {r = 0.4, g = 1, b = 0.3}}     -- Fraktionen: grün
}
local function restyle(anim, st)
  if type(anim) ~= "table" then return end
  if anim.layers then
    for _, l in pairs(anim.layers) do restyle(l, st) end
    return
  end
  if anim.filename or anim.filenames or anim.stripes then
    anim.tint = st.tint
    anim.scale = (anim.scale or 1) * st.scale
  else
    for _, v in pairs(anim) do restyle(v, st) end  -- Richtungs-/Varianten-Listen
  end
end
local styled = {}
for name, p in pairs(data.raw.projectile) do
  if name:find("^nh%-shot%-") and not name:find("%-%-") then
    for key, st in pairs(BULLET_STYLES) do
      local c = table.deepcopy(p)
      c.name = name .. "--" .. key
      restyle(c.animation, st)
      if st.light then c.light = {intensity = 0.35, size = 2.5 * st.scale, color = st.light} end
      styled[#styled + 1] = c
    end
  end
end
if #styled > 0 then data:extend(styled) end
-- Schadenstabelle der Schildblase (oben, nh-proj-damage) um die Kopien ergänzen, sonst flögen sie durch jeden Schild
local dmg_md = data.raw["mod-data"] and data.raw["mod-data"]["nh-proj-damage"]
if dmg_md then
  for _, c in pairs(styled) do
    local base = c.name:match("^(.-)%-%-")
    dmg_md.data[c.name] = dmg_md.data[base]
  end
end

-- Geschosse, die Flieger treffen sollen (Ebene „flying“, z. B. ERM Dragoner/Hydralisk), flogen durch unsere Drohnen und
-- Flugzeuge (Ebene nh_drone) hindurch: Truppen schossen endlos auf eine Hive-Drohne, ohne sie zu treffen (2026-12-17).
for _, p in pairs(data.raw.projectile) do
  local layers = p.hit_collision_mask and p.hit_collision_mask.layers
  if layers and layers.flying then layers.nh_drone = true end
end
