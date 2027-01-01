-- Erste Icon-Ebene eines fremden Prototyps als {icon, icon_size}. Andere Mods ersetzen `icon` (Stahlkiste, Figur,
-- Flüssigkeiten …) durch `icons`; wer nur `icon` liest, lädt dann nicht („Key "icon" not found“, Meldung TMemory 2027-01-01).
return function(proto)
  local layer = proto.icons and proto.icons[1] or proto
  return {icon = layer.icon, icon_size = layer.icon_size or proto.icon_size or 64}
end
