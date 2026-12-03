-- Landekapsel des Händlers (User, 2026-12-03: „der Kauf soll in einer Landekapsel ankommen, nicht einfach ins Schiff
-- fliegen“): Artillerie-Projektil wie die Invasions-Kapsel, goldfarben, ohne Schaden; beim Aufschlag neben dem Hub
-- legt scripts/trader.lua die Ware in den Hub (Effekt "nh-trade-pod").
local pod = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
pod.name = "nh-trade-pod"
pod.reveal_map = false
pod.picture.scale = 1.0
pod.picture.tint = {r = 1, g = 0.85, b = 0.35}
pod.shadow.scale = 1.0
pod.action = {
  type = "direct",
  action_delivery = {
    type = "instant",
    target_effects = {
      {type = "script", effect_id = "nh-trade-pod"},
      {type = "create-entity", entity_name = "explosion"}
    }
  }
}
pod.final_action = nil
data:extend{pod}
