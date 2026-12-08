# Vision: Nomad Hive

## Mission

Nomad Hive ist eine Zusatz-Mod für Factorio 2.1 mit Space Age. Sie gibt dem Spieler einen echten Gegner im All und auf
den Planeten: den **Hive**, eine feindliche Fabrik-Zivilisation, die Schiffe, Drohnen und Soldaten baut, Raumplattformen
jagt und Planeten überfällt. Dazu kommen eine lebendige Welt (Zivilschiffe, Händler, Kopfgeldjäger, Siedlungen,
Fraktionen) und Missionen, deren Beute die eigene Fabrik voranbringt. Die Mod ist für die Mod „Nomad“ (Mutterschiff-
Start) gebaut, aber auch ohne sie spielbar.

## Target users

- **Factorio-Spieler mit Space Age**: wollen im späten Spiel Herausforderung und Kampf statt reinem Fabrikbau.
- **Nomad-Spieler**: wollen, dass ihr Mutterschiff einen Grund zum Kämpfen, Erkunden und Plündern hat.
- **Spieler mit Kampf-Mods (ERM, Robot Army, AAI-Fahrzeuge, Aircraft …)**: wollen, dass diese Mods zusammen ein
  stimmiges Kriegsspiel ergeben.
- **Gelegenheits- und Aufbauspieler**: wollen dieselbe Welt mit weniger Druck (fast alles ist abschaltbar oder in
  Stärke/Häufigkeit einstellbar).
- **Mehrspieler-Gruppen**: wollen die Inhalte je Force (Team) getrennt erleben.
- **Mod-Entwickler (der Autor)**: braucht Werkzeuge zum Testen und Ausbalancieren (Remote-Befehle, Arena, Generator,
  Vorschau, Leistungsmessung).

## Goals

- Ein Gegner, der mit dem Fortschritt des Spielers mitwächst (Fortschrittsstufe 0–8, Bedrohung 0–12) und in jeder
  Phase des Spiels besiegbar, aber spürbar ist.
- Schiffskampf zwischen echten Raumplattformen, den der Spieler taktisch steuert (Schusslinien, Schilde, Entern) und
  der flüssig läuft (ein Kampf darf das Spiel nicht merklich verlangsamen).
- Missionen und Funde, die sich lohnen: Beute, die die Fabrik voranbringt (Gebäude, Qualität, Hive-Waffen,
  Hive-Wissenschaft), statt Schrott.
- Jede Spielweise möglich: alle Systeme einzeln abschaltbar, Häufigkeit/Stärke/Beute einstellbar.
- Jedes System ist im Spiel erklärt (Tipps & Tricks, Beschreibungen, Forschungs-Icons) und in Deutsch und Englisch.
- Die Hive-Schiffe, Basen, Stationen und Siedlungen kommen aus einem Generator und sind vielfältig.

## Scope

### In scope

- Hive-Gegner: zwei Mütter, Kolonien, Plätze je Planet, Fertigung von Schiffen, Angriffe, Invasionen, Überfälle,
  Gegenschläge, Wachstum, Skilltree, Bedrohung, Schwarm.
- Schiffskampf zwischen Plattformen: Feuern per Klick, Schusslinien, Schilde, Enterer, Verbände, Raumstationen, Wracks.
- Missionen (mehrphasig, Zwischenfälle, Länge), Außenposten, Fraktions-Missionen, Städte, Funde, Spurenbuch.
- Eigene Truppen: Kaserne, Soldaten, Drohnen, Fahrzeuge, Flugzeuge, Kapseln (Entern und Bodenabwurf).
- Wirtschaft: Beute-Pool, Beute-Lager, Bergung, Händler, Zivilschiffe mit Sonderhandel und Aufträgen, Ruf,
  Kopfgeldjäger, Schmuggler, Hive-Daten und Hive-Wissenschaft.
- Satelliten (Silo, Sicht, Scan, Clusterbombe).
- Unterstützung der optionalen Mods (Nomad, ERM-Rassen, Robot Army, AAI, Bob's Warfare, Aircraft, Schilde, Repair Turret).
- Generator-Werkzeuge (Python) für Schiffe, Basen, Stationen, Siedlungen, Funde und eine Vorschau.

### Out of scope

- Änderungen an fremden Mods (Thud, ERM, Nomad nur über deren Schnittstellen; Nomad-Änderungen gehören in die Nomad-Mod).
- Gegner aus Mods, die nur für Factorio 2.0 existieren (jungle-raiders, robot-enemies) – erst nach deren Update.
- Veröffentlichung mit den Space-Warfare-Testschiffen (ohne Lizenz, nur lokal).
- Eigene Musik/Sprachausgabe.

## Constraints

- Factorio 2.1 mit Space Age; Lua-Laufzeit von Factorio (deterministisch, mehrspielerfähig, keine Dateizugriffe).
- Pflicht-Abhängigkeit Thud (T.H.U.D-Landungen); alle anderen Mods optional.
- Leistung: Suchen über ganze Planeten (10–25 ms) vermeiden, Arbeit über Ticks verteilen.
- Fremde GUIs und Einstellungen anderer Mods sind nicht änderbar.
- Grafiken nur aus eigenen Skripten oder freien Quellen (CMA Graphics, CC0, Namensnennung).

## Success measures

- Kampftests (Balance-Arena, balance.py): jede Schiffsklasse schlägt die Referenzflotte ihrer Stufe in etwa der Hälfte
  bis fünf Sechsteln der Kämpfe; keine Klasse ist für ihre Stufe chancenlos oder unschlagbar.
- Leistung: ein laufender Schiffskampf bleibt im Profil (`[nh-prof]`) im niedrigen Millisekunden-Bereich je Tick.
- Headless-Testläufe ohne Lua-Fehler, Release-Test ohne test-ships fehlerfrei.
- Jedes System hat einen Tipps-&-Tricks-Eintrag, jede Forschung Icon und de/en-Text (QoL-Check ohne Lücken).
- Spieler-Rückmeldungen im Mod-Portal ohne offene Absturz-Meldungen.
