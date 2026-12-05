# Bauplan: Zivilschiffe, Intel, Satelliten-Plätze, Hive-Schwarm

Stand 2026-12-05, Idee des Users. Gebaut wird **eine Stufe nach der anderen**, nach jeder Stufe Test im Spiel
(mit fertigen Befehlen), Features erst nach Rückmeldung committen. Jede Stufe: Tipps-&-Tricks-Eintrag, de/en-Texte,
Einstellung über `config.opt`, Meldungen über `config.tell`.

## Entscheidungen des Users (fest)

- Schiffe kämpfen nicht automatisch – außer sie greifen selbst an. Händler, Neutrale, Zivile; alles angreifbar.
- **Hive-Schiffe greifen immer an**, auch Zivile. Rettet man ein Zivilschiff früh genug → etwas Beute.
- Bestehende Angriffe bleiben (Forschungs-Angriffe, Hive-Fertigung, Invasionen, Überfälle, Startkampf).
- **Ruf, sehr simpel:** viele Zivile getötet → Kopfgeldjäger (starke Schiffe) + teurer. Gerettet → kleiner Rabatt
  bei Händlern und Zivilen.
- Missionen kommen von Zivilschiffen auf Durchflug an Hauptplaneten.
- **Ablauf eines Platzes:** Intel schaltet einen Platz frei (Nauvis 1–3 …) → Satellit hinschicken → Aufgabe dort
  (Außenposten/Mission) → 10 h Zeit, dann löscht ein Hive-Schwarm die Oberfläche. Außerdem kann man die Oberfläche
  erkunden, dort liegen weitere Funde (Dörfer, Wracks, Lager …). Nach erledigter Aufgabe kann man selbst löschen
  (Menü). 3 Plätze je Planet reichen.
- **Erste Mission** von Anfang an verfügbar, Belohnung: Satelliten-Silo + ein paar Satelliten.
- **Kolonien** bleiben (Schwarm löscht sie nicht) und werden viel stärker als heute, wenn man sie nicht früh ausschaltet.
- **Wiederaufbau-Grenze:** eine Basis baut insgesamt höchstens halb so viele Gebäude nach, wie sie hat.
- Mütter-Entdeckung bleibt wie bisher.
- Alte Knöpfe (Außenposten anfordern, Missionen öffnen) bleiben, zum Testen; dazu Knopf „zufälliges Schiff spawnen“.

## Stufe 0 – Wiederaufbau-Grenze (klein, unabhängig) – FERTIG (dd17608)

- `scripts/hive-growth.lua` growth.tick: Zähler `g.rebuilt`, Grenze `floor(config.GROWTH.rebuild.cap × Gebäude)`
  (cap = 0.5). Gebäude = höchste je gezählte Zahl Hive-Gebäude der Basis (wächst mit Bauteilen, sinkt nicht durch
  Zerstörung). Über der Grenze: Wiederaufbau-Geister löschen statt Material liefern.
- Meldung einmal je Basis „Die Hive gibt den Wiederaufbau bei X auf“.
- Test: `/c remote.call("nomad-hive","open_outpost",...)`, Gebäude zerstören, `growth.status` ansehen.

## Stufe 1 – Friedliche Begegnungen (Grundlage) – FERTIG (8f1fd9a)

Stand: Force nh-civil, Zivilschiffe (scripts/civil.lua), Kontakt-Fenster mit Ansehen/Ignorieren/Angreifen (Handeln und
Mission kommen mit Stufe 2), Hive greift Zivile an + Notruf, Remote/Knöpfe. Der Händler bleibt vorerst auf der
Hive-Force wie bisher. Offen: Generator-Rolle „civil“.


- Neue Forces `nh-civil` (Zivil) und `nh-bounty` (Kopfgeldjäger, später). Waffenruhe gegenseitig mit allen
  Spieler-Forces (`set_cease_fire`), Hive-Force feindlich. Händler bekommt dieselbe Behandlung wie heute.
- `scripts/combat.lua`: Kampf beginnt bei Zivilen nur durch Spieler-Schuss (Gefechtsleiste „Angreifen“) –
  `combat.engage` erst dann. Auto-Zielen und Streufeuer schließen Zivile aus.
- **Dreier-Lage:** Hive greift Zivilschiff an, während der Spieler am Ort ist → zwei getrennte Kämpfe (Hive↔Zivil
  per Skript ohne Gefechtsleiste, Hive↔Spieler normal). Spieler kann das Hive-Schiff angreifen (= Rettung).
- **Kontakt-Fenster** (neu, `scripts/contact.lua`): Schiff meldet sich per Funk: Handeln / Mission / Ignorieren /
  Angreifen. Verweildauer 5–10 min, dann Abflug.
- Remote/Knopf: `spawn_random` (zufälliges Schiff jeder Art), `spawn_civil`.
- Leistung: Schiff erzeugen kostet 90–215 ms → Zivile nur, wenn ein Spieler-Schiff im Orbit ist, selten
  (config.CIVIL.every), kleine Entwürfe.
- Generator: Rolle „civil“ (Frachter, Liner, Forscher, Bergungsschiff) → **Generator-Sitzung anfragen**; bis dahin
  Platzhalter aus vorhandenen Klassen ohne Hive-Teile.

## Stufe 2 – Zivile Missionen + Ruf – FERTIG (6608b2d)

Stand: Annehmen öffnet die Mission vorerst sofort (Platz wird freigeschaltet) und legt einen Eintrag in
storage.nh_intel an; Stufe 3 macht daraus „erst Satellit hinschicken“. Zivile handeln noch nicht selbst (Preise gelten
beim Händler).


- Zivilschiff auf Durchflug an Hauptplaneten bietet 1–3 Aufträge (Vorschau: Art, Stufe, Belohnung). Annehmen →
  **Intel** (Pin) für einen Platz, keine sofortige Mission mehr. Einstellung „Missionen per Zivilschiff“ (aus = alter
  Weg über mission_tick).
- **Erste Mission:** von Anfang an verfügbar (ohne Zivilschiff), Belohnung Silo + 3 Satelliten, liefert gleich
  einen Pin mit.
- Ruf (`scripts/reputation.lua`): ein Wert je Force. Ziviles Schiff zerstört −, gerettet +. Erholt sich langsam
  von selbst. Preise Händler/Zivile ± (trader.make_offer). Unter Schwelle → Kopfgeldjäger (combat wie
  Forschungs-Angriff, starke Klasse, gute Beute). Anzeige im Händler-Fenster.
- Rettung: Zivilschiff vom Hive angegriffen; Beute nach Restleben (unter 30 % weniger/keine).
- Weitere Zivil-Arten (später, je nach Lust): Bergungsschiff (kauft Bergungsgut), Forscher (Hive-Daten → Intel),
  Söldner (kämpfen mit), Flüchtlinge (→ Soldaten).

## Stufe 3 – Intel, Pins, Satelliten-Silo überholen – FERTIG

Stand: scripts/intel.lua, Spuren im Silo-Fenster oben (mit Quelle/Stufe), Spurenbuch im Hive-Fenster. Noch nicht:
„Schwarm rufen“/Restzeit (Stufe 5), Satelliten beim Händler (Rezept gibt es per Forschung).


- **Intel** (`scripts/intel.lua`): je Force Liste von Pins {Platz, Art, Quelle, seit}. Quellen: Zivil-Missionen,
  Händler (kaufen), Wracks bergen (Logbuch), abgefangener Funkspruch beim Abschuss eines Hive-Schiffs, Funkbaken
  auf Plätzen, später Decoder (Hive-Daten), Gefangene.
- Pin schaltet den Platz auf der Sternenkarte als **Ziel für Satelliten** frei (heute: `targets(force)` nimmt nur
  freigeschaltete Orte → Pins zählen mit, Plätze bleiben bis zum Satelliten gesperrt).
- Satellit am Platz → Oberfläche/Basis wird erst jetzt gebaut (`sites.ensure`), Platz freigeschaltet, T.H.U.D kann
  landen. Ohne Pin: Satellit zu einem Planeten, Sektor-Scan findet mit Chance etwas.
- Silo-Fenster neu (`satellites.lua` fill_panel): Liste der Pins/Plätze mit Restzeit, Start, „Schwarm rufen“.
- Hive-Kolonien: Entdeckung bleibt (Radar/Satellit, scan_tick).
- Nachschub Satelliten: Rezept nach Forschung + Händler.

## Stufe 4 – Funde auf Plätzen – FERTIG (812e845)

Stand: scripts/finds.lua, alle sieben Arten, aufgedeckt beim Kartieren, Kartenmarke + Meldung.


- Beim Bau eines Platzes zusätzlich 1–3 Funde abseits der Basis (`scripts/finds.lua`), erst beim Scannen/Landen
  gebaut: Dorf (Handel am Boden, manchmal belagert), Absturzstelle (Bergung, Überlebende → Soldaten), Lager/Ruine
  (Kisten, ggf. Wachen), Hive-Brutstätte (früh zerstören, sonst wächst sie), reiches Erzfeld, Funkbake (→ Intel),
  Schmuggler-Versteck (nur bei schlechtem Ruf).
- Kartensymbole (chart_tag) für gefundene Funde.

## Stufe 5 – Hive-Schwarm (Ablauf eines Platzes) – FERTIG (38589e0)

Stand: scripts/swarm.lua wie unten; Einheiten statt eigener Effekte, Evakuierung per thud.take_off + Teleport.


- Timer 10 h ab Freischaltung (config.SWARM.after, Einstellung). Warnungen bei 1 h, 10 min, 1 min (Chat, Hub-Leiste,
  Pin). Kolonien und Mütter ausgenommen.
- Nach erledigter Aufgabe: „Schwarm rufen“ im Silo-/Missions-Fenster (mit Rückfrage) → 30–60 s Vorwarnung.
- Schwarm sichtbar: einige Einheiten/Drohnen + Effekte über die Oberfläche, greifen alles an; dann Evakuierung von
  Spielern/Truppen ins Schiff und `wipe_now` (heute: wartet auf leere Oberfläche – Schwarm erzwingt Evakuierung).
- Bodenbeute: wird nicht mehr automatisch geborgen, wenn der Schwarm kommt (Einstellung).
- Ersetzt das heutige automatische Aufräumen (cleanup_tick) bei aktiver Einstellung.

## Stufe 6 – Kolonien stärker – FERTIG (8ef8046)

- Kolonien wachsen über die heutige Grenze hinaus (hive-growth endless + Stufe steigt mit Alter): mehr Abwehr,
  größere Kolonieschiffe, stärkere Invasionen (threat/invasions mit Kolonie-Alter skalieren). /balance danach.

## Danach (Idee des Users 2026-12-05) – Flottenkämpfe – GEBAUT 2026-12-05 (scripts/fleet.lua)

- Zwei oder mehr Schiffe in einem Kampf, verbunden durch durchsichtige Plattform-Felder → ein Verband.
- Entschieden (User): **nur Gegner** (Hive/Fraktionen) bilden Verbände. Größe normal 1–5 Schiffe, mehr nur bei
  schweren Angriffen, Bossen und Missionen (ohne feste Obergrenze). Verbindung durchsichtig (Schiffe schweben nebeneinander).
- Technik: eine Plattform hat nur einen Hub → jedes weitere Schiff bekommt einen Ersatz-Hub (Fake-Hub, User: „kein
  Problem“), abschießbar, nimmt sein Schiff mit.
- Kampfende ändern (User): heute endet der Kampf, wenn der echte Hub fällt. Im Verband fällt dann nur dieses Schiff
  (der echte Hub gehört dem Schiff, auf dessen Fundament er steht); der Kampf endet erst, wenn alle Schiffe des
  Verbands erledigt sind. Beute/Wrack je Schiff; die Plattform verschwindet erst mit dem letzten.
- Abstände (User): zufällig, aber eher groß – Schiffe stehen weit auseinander (Verteilung zu großen Abständen hin
  gewichtet, kleine Abstände selten).

## Technische Fallen

- Neutrale Force nicht zum Feind machbar → eigene Forces mit cease_fire.
- Oberfläche löschen schiebt Spieler nach Nauvis → vorher evakuieren (people_on).
- Hive-Schiff erzeugen 90–215 ms → Zivile sparsam.
- Mehrspieler: Pins, Ruf, Timer je Force; der Platz ist gemeinsam → Schwarm-Timer = frühester einer Force,
  „Schwarm rufen“ nur, wenn keine andere Force dort eine laufende Aufgabe hat.

## Betroffene Dateien (Überblick)

hive-sites.lua (Plätze, Freischaltung, Aufräumen), missions.lua, satellites.lua (Ziele, Fenster), combat.lua
(Kampfbeginn, Ziele), battle-bar.lua, trader.lua (Preise), hive-growth.lua (Grenze), windows.lua, wrecks.lua (Intel),
neu: contact.lua, reputation.lua, intel.lua, finds.lua, swarm.lua; config.lua, settings.lua, prototypes/tips.lua,
locale de/en.
