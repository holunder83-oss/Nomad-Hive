-- Leistungsmessung (remote profile(true)): prof.timed(label, fn, ...) summiert die Skriptzeit je Teil auf,
-- prof.dump() schreibt Summen und Aufrufzahl ins Log ("[nh-prof]"). Ohne storage.nh_prof nur ein Funktionsaufruf.
local prof = {}
local acc = {}

function prof.timed(label, fn, ...)
  if not storage.nh_prof then return fn(...) end
  local p = helpers.create_profiler()
  local r = fn(...)
  p.stop()
  local a = acc[label]
  if a then a.p.add(p) a.n = a.n + 1 else acc[label] = {p = p, n = 1} end
  return r
end

function prof.dump()
  local keys = {}
  for k in pairs(acc) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, label in pairs(keys) do
    local a = acc[label]
    log({"", "[nh-prof] ", label, " x", a.n, " sum ", a.p})
  end
  acc = {}
end

return prof
