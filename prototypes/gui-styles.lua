-- GUI-Stile für die Balken-Graphen der Schild-Netz-Übersicht (scripts/windows.lua): schmale farbige Säulen aus
-- __core__/graphics/white-square.png, getönt.

local styles = data.raw["gui-style"].default

local function bar(name, tint)
  styles[name] = {
    type = "empty_widget_style",
    width = 6,
    graphical_set = {base = {filename = "__core__/graphics/white-square.png", position = {0, 0}, size = 1, tint = tint}}
  }
end

bar("nh_bar_charge", {r = 0.25, g = 0.55, b = 1, a = 1})   -- Laden aus Überschuss (blau wie im Stromnetz-Fenster)
bar("nh_bar_use", {r = 0.95, g = 0.35, b = 0.25, a = 1})   -- Verbrauch (Generatoren + Treffer)
bar("nh_bar_store", {r = 0.25, g = 0.85, b = 0.55, a = 1}) -- Schild-Ladung (gespeichert)
