-- Landekapsel der Hive-Invasion: fällt im Bogen vom Himmel (Artillerie-Projektil, groß, ohne Schaden); beim
-- Aufschlag spawnt das Skript Soldaten und Drohnen (scripts/invasions.lua, Effekt "nh-drop-pod").

local pod = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
pod.name = "nh-drop-pod"
pod.reveal_map = false
pod.picture.scale = 1.2
pod.picture.tint = {r = 1, g = 0.4, b = 0.35}
pod.shadow.scale = 1.2
pod.action = {
  type = "direct",
  action_delivery = {
    type = "instant",
    target_effects = {
      {type = "script", effect_id = "nh-drop-pod"},
      {type = "create-entity", entity_name = "big-explosion"},
      {type = "create-entity", entity_name = "medium-scorchmark-tintable", check_buildability = true}
    }
  }
}
pod.final_action = nil

data:extend{pod}
