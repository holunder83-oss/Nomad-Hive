# Bauplan Dörfer und Städte (Siedlungen)

User, 2026-12-07: „Was wäre, wenn es Dörfer und Städte gäbe? Organisch große Basen auf Planeten, die man in Missionen
entweder zerstören, verteidigen oder auch ‚stelle xy/h her‘ …“

## Entscheidungen des Users
- **Ort:** auf den Missions-Plätzen (nh-hive-<planet>-<n>), nicht auf den echten Planeten.
- **Bewohner:** alle drei – Zivilisten (Force nh-civil, Markt, Ruf), von der Hive besetzt, Fraktionen (ERM).
- **Herstellen:** Liefervertrag pro Stunde (z. B. 600 Zahnräder/h für 2 h an die Annahmestellen), Bezahlung je
  Stunde, Bonus und Ruf am Ende.
- **Grafik:** eigene Häuser (Pillow), keine Fabrik-Gebäude als Häuser.

## Stufen
1. **Häuser und Generator** (gebaut 2026-12-07): tools/gfx/houses.py (7 Arten × 4 Farben: Hütte, Wohnhaus,
   Wohnblock, Lagerhalle, Rathaus mit Uhrturm, Wachturm, Annahmestelle), prototypes/town.lua
   (nh-town-<art>-<bewohner>, Tönung je Bewohner, Container nh-town-depot), tools/shipgen/settlementgen.py
   (Dorf 12 / Stadt 10 / Großstadt 6: Platz, schlingernde Hauptstraßen, Gassen, Ring; Häuser innen dicht und hoch,
   außen locker; Stadtmauer kurz vor dem Rand mit Toren nur an den Hauptstraßen, Gassen enden davor, Wachtürme an den
   Toren; Verteidigungsplätze `defense` an den Toren, hinter der Mauer und am Platz; Kacheln r = Straße, c = Platz).
2. **Siedlung auf einem Platz bauen + Mission „zerstören“** (gebaut 2026-12-07: scripts/towns.lua, Missions-Arten
   "stadt" = Entwurf mission-stadt und "erm-<rasse>-stadt", config.TOWN chance/faction_chance/rep, Rathaus-Tresor per
   obj.offset, towns.liberate in missions finish, Tipps nh-tips-towns, Locale town.cfg) (Hive-besetzt oder Fraktion): Häuser mit Bewohner-Endung,
   Straßen als Kacheln, Verteidigung je Bewohner auf den `defense`-Plätzen (Hive: Kasernen/Geschütze, Fraktion:
   ERM-Gebäude), Wachen in den Gassen. Phasen: Orbit, Wachtürme, Rathaus einnehmen (Tresor), Rest zerstören.
   Befreit (Hive-besetzt) → wird Zivil-Siedlung mit Markt.
3. **Mission „verteidigen“** (gebaut 2026-12-07: Missions-Art "schutz", Ziel defend, towns.defend_step/wave) (Zivil): Hive-Wellen aus mehreren Richtungen, Zahl stehender Häuser = Erfolg,
   Belohnung nach Anteil, Ruf.
4. **Liefervertrag** (Zivil): Annahmestellen zählen Waren je Stunde (Ziel/h, Dauer 1–3 h), Anzeige im Hive-Fenster,
   Bezahlung je erfüllter Stunde, Bonus am Ende, Ruf. Ware nach Fortschritt aus schon erforschten Rezepten.
5. Feinschliff: Tipps-Eintrag, Vorschau, Balance, Siedlungen als Auftraggeber der Zivilschiffe.
