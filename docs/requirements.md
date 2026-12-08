# Requirements: Nomad Hive

Anforderungskatalog im Format des AI Unified Process (https://github.com/AI-Unified-Process). Stand 2026-12-08,
nachträglich aus dem gebauten Mod (Version 1.0.0) und den Entscheidungen des Users (CLAUDE.md) erhoben.
Status „Implemented“ = gebaut und headless getestet; „Verified“ = zusätzlich im Spiel bestätigt (noch nicht gepflegt);
„Open“ = geplant oder Idee. Begriffe siehe [glossary.md](glossary.md).

## Functional Requirements

### Hive und Welt

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-001 | Zwei Hive-Mütter | Als Spieler möchte ich zwei feste Hive-Mütter (Gleba-Hive als Mini-Boss, Haupt-Hive hinter Aquilo) vorfinden, damit das Spiel ein klares Endziel hat. | High | Implemented |
| FR-002 | Sieg über den Hive | Als Spieler möchte ich nach Zerstörung beider Mütter einen Sieg erhalten und optional weiterspielen, damit ich das Ende selbst bestimme. | High | Implemented |
| FR-003 | Gestaffelte Wachen der Mütter | Als Spieler möchte ich, dass die Mütter erst nach einer Zeit nach Entdeckung (Gleba 60 min, Haupt-Hive 180 min + Fortschritt 6) aufwachen, damit ich mich vorbereiten kann. | High | Implemented |
| FR-004 | Hive-Plätze je Planet | Als Spieler möchte ich je Planet drei Missions-Plätze („Nauvis 1“ …) vorfinden, damit Missionen feste, erreichbare Orte haben. | High | Implemented |
| FR-005 | Plätze an ERM-Heimatwelten | Als Spieler mit ERM möchte ich auch an Char/Erde/Aiur Plätze vorfinden, deren Missionen gegen die jeweilige Rasse gehen, damit die Fraktionswelten Inhalt haben. | Medium | Implemented |
| FR-006 | Entdeckung des Hive | Als Spieler möchte ich den Hive mit Nomad sofort, ohne Nomad beim ersten echten Abflug entdecken, damit der Gegner zum richtigen Zeitpunkt auftaucht. | High | Implemented |
| FR-007 | Fortschrittsstufe | Als Spieler möchte ich, dass Missionen, Überfälle und Beute nach meiner Fortschrittsstufe 0–8 (hergestellte Wissenschaftspakete) skalieren, damit der Gegner mit mir wächst. | High | Implemented |
| FR-008 | Bedrohung | Als Spieler möchte ich, dass Hive und Fraktionen umso stärker werden, je mehr Hive-Wissenschaft ich erforsche (Bedrohung 0–12), damit Hive-Technik einen Preis hat. | High | Implemented |
| FR-009 | Hive-Basen weit weg | Als Spieler möchte ich Hive-Basen weit weg vom Startpunkt mit Sperrzone für weiche Landungen, damit ich nicht direkt neben dem Feind lande. | Medium | Implemented |
| FR-010 | Basis wehrt sich | Als Spieler möchte ich, dass eine Basis sich mit Kasernen, Fahrzeug-Wachen und Wellen verteidigt und Fernbeschuss mit einem Zerstörtrupp beantwortet, damit Angriffe auf Basen fordernd sind. | High | Implemented |
| FR-011 | Wachstum per Baudrohnen | Als Spieler möchte ich, dass Basen wachsen (Mütter/Kolonien endlos, Missionen gedeckelt) und Zerstörtes langsam (nach 2 min, eines je 20 s, höchstens halber Bestand) wiederaufbauen, damit „kaputt ist kaputt“ grundsätzlich gilt. | High | Implemented |
| FR-012 | Hive-Skilltree | Als Spieler möchte ich, dass der Hive sich über einen Skilltree (4 Äste, 30 Stufen) weiterentwickelt und ich Knoten erst durch Entschlüsseln mit Hive-Daten sehe, damit seine Entwicklung spürbar und erforschbar ist. | Medium | Implemented |
| FR-013 | Hive-Labore | Als Spieler möchte ich in Basen Hive-Labore mit Paketen aller Art und Qualität erbeuten, damit Basisangriffe Forschung bringen. | Medium | Implemented |
| FR-014 | Beißer gegen Hive | Als Spieler möchte ich, dass Beißer und Hive sich gegenseitig bekämpfen, damit die Welt lebendig wirkt. | Low | Implemented |
| FR-015 | Kolonien | Als Spieler möchte ich, dass der Hive mit Kolonieschiffen Kolonien gründet, die Schiffe/Invasionen bauen und mit dem Alter stärker werden, damit Untätigkeit Folgen hat. | High | Implemented |
| FR-016 | Hive-Schwarm räumt Plätze | Als Spieler möchte ich, dass ein Missions-Platz nach Ablauf (Standard 10 h) vom Schwarm geräumt wird oder ich ihn selbst rufe, damit alte Plätze verschwinden und ich gewarnt werde. | Medium | Implemented |
| FR-017 | Assimilierte Truppen | Als Spieler möchte ich, dass Hive-Bodentruppen zu 20 % Hive und zu 80 % assimilierte Beißer/ERM-Einheiten sind, damit die Gegner abwechslungsreich sind. | Medium | Implemented |

### Angriffe

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-020 | Forschungs-Angriffe | Als Spieler möchte ich, dass bestimmte Forschungen (Gießerei, Kernkraft, Fusion …) mit Vorwarnung einen Hive-Angriff auslösen, damit Fortschritt Gegenwehr erzeugt. | High | Implemented |
| FR-021 | Hive-Fertigung | Als Spieler möchte ich, dass jede Mutter/Kolonie immer nur ein Schiff je Force zugleich fertigt (20–40 min) und das angekündigt wird, damit Angriffe planbar sind. | High | Implemented |
| FR-022 | Startkampf | Als Spieler möchte ich als ersten Gegner einen kleinen Späher bekommen, den mein Startschiff schafft, damit ich den Kampf lerne. | High | Implemented |
| FR-023 | Invasionen | Als Spieler möchte ich, dass der Hive Planeten per Landekapsel, Absturz oder weicher Landung angreift und Vorposten mit Wellen baut, militärische Ziele zuerst, damit auch meine Planeten-Fabrik bedroht ist. | High | Implemented |
| FR-024 | Überfälle | Als Spieler möchte ich alle 45–75 min Überfälle (auch von ERM-Fraktionen aus dem Orbit) mit themenbezogener Zufallsbeute erleben, damit es regelmäßig Kampf und Belohnung gibt. | High | Implemented |
| FR-025 | Gegenschläge | Als Spieler möchte ich, dass der Hive nach meinen Angriffen zurückschlägt, damit Angriffe ein Risiko haben. | Medium | Implemented |
| FR-026 | Verbände | Als Spieler möchte ich, dass größere Gegner als Verband (Flaggschiff + Begleiter, im späten Spiel mehrere große Schiffe) kommen, damit Kämpfe sich steigern. | Medium | Implemented |

### Schiffskampf

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-030 | Kampf zwischen Plattformen | Als Spieler möchte ich, dass ein Hive-Schiff als echte Plattform an meinem Ort erscheint (10 s Vorwarnung) und per Skript auf mich feuert, damit der Kampf sichtbar und echt ist. | High | Implemented |
| FR-031 | Feuern per Klick | Als Spieler möchte ich eine Waffenart in der Gefechtsleiste wählen und Ziele anklicken oder einrahmen, damit ich den Kampf steuere. | High | Implemented |
| FR-032 | Auto-Zielen | Als Spieler möchte ich per Forschung (oder Einstellung) automatisch feuern lassen, damit lange Kämpfe nicht ermüden. | High | Implemented |
| FR-033 | Schusslinien | Als Spieler möchte ich je Geschützart Linien ziehen (Fokus, Breitseite, Sperrfeuer, Schwenk, Wechselfeuer), damit ich aus verschiedenen Winkeln feuern kann. | High | Implemented |
| FR-034 | Kampflinien-Gruppen und Vorlagen | Als Spieler möchte ich Geschütze in Gruppen einteilen und Linien als Vorlage je Schiff speichern, mit der jeder Kampf beginnt, damit ich nicht jedes Mal neu plane. | Medium | Implemented |
| FR-035 | Feuerleitung des Hive | Als Spieler möchte ich, dass der Hive mit wechselnden Taktiken (Fokus, Breitseite, Zange, Front) und eigenen Linien schießt, die ich sehen kann, damit Gegner nicht immer gleich handeln. | Medium | Implemented |
| FR-036 | Schilde | Als Spieler möchte ich Schilde (Akku, Kondensator, Generator) mit Blase, Überlast und Ausfall haben, deren Zustand ich sehe, damit Verteidigung planbar ist. | High | Implemented |
| FR-037 | Schilde überladen | Als Spieler möchte ich Generatoren kurz überladen (6 s, keine Überlast, 40 s Pause), damit ich schwere Salven abfangen kann. | Medium | Implemented |
| FR-038 | Warnung vor schweren Schüssen | Als Spieler möchte ich schwere Hive-Schüsse 4 s vorher rot auf ihrer Linie sehen, damit ich reagieren kann. | Medium | Implemented |
| FR-039 | Treffer und Streuung | Als Spieler möchte ich, dass Schüsse nicht verfehlen, sondern ungenau sind, das erste Gebäude im Weg treffen und Qualität/Geschützstärke wirken, damit der Kampf nachvollziehbar ist. | High | Implemented |
| FR-040 | Spezial-Waffen im Kampf | Als Spieler möchte ich Flammenwerfer, Raketen-Salven, Railgun (durchschlägt), Mauerbrecher-Mörser und Spezialmunition echt wirken sehen, damit jede Waffe einen Zweck hat. | Medium | Implemented |
| FR-041 | Hub als Schwachpunkt | Als Spieler möchte ich, dass ein Hive-Schiff mit seinem Hub fällt (Hubs mit 5-fachem Leben, Hive-Hubs nehmen doppelten Schaden), damit es ein klares Ziel gibt. | High | Implemented |
| FR-042 | Wehrlos geplündert | Als Spieler ohne Geschütze möchte ich, dass der Hive 20 % plündert und abzieht, statt mich zu zerstören, damit frühe Fehler nicht das Spiel beenden. | High | Implemented |
| FR-043 | Feindliche Enterer | Als Spieler möchte ich, dass der Hive mit Drohnen und Soldaten in Landekapseln entert (am Rand, ab Fortschritt 6 überall), damit ich Bordverteidigung brauche. | Medium | Implemented |
| FR-044 | Selbst entern | Als Spieler möchte ich Truppen per Enterkapsel (Abwurfstation, Kapsel-Vorlagen, Landestelle wählen) auf das Gegnerschiff schicken, damit ich Schiffe auch von innen besiege. | Medium | Implemented |
| FR-045 | Gefechtsleiste | Als Spieler möchte ich eine Gefechtsleiste mit Gegnern, eigenem Zustand, Waffenwahl, Linien-Schaltern und Entern sehen, damit ich den Kampf an einer Stelle steuere. | High | Implemented |
| FR-046 | Wracks und Bergung | Als Spieler möchte ich, dass gut erhaltene Hive-Schiffe als Wrack bleiben (60 s), das ich mit Drohnen berge und in dessen Kisten versteckte Beute liegt, damit präzises Kämpfen belohnt wird. | Medium | Implemented |
| FR-047 | Raumstationen | Als Spieler möchte ich Hive- und Fraktions-Stationen (Ring, Stern, Spindel, Gitter) bekämpfen, deren Kapseln einzeln fallen, damit Orbit-Ziele anders als Schiffe sind. | Medium | Implemented |
| FR-048 | Wiederaufbau nach Kampf | Als Spieler möchte ich, dass zerstörte eigene Gebäude im Kampf Geister hinterlassen und fehlende Teile aus Figuren/Logistik in den Hub kommen, damit Reparatur leicht ist. | Medium | Implemented |
| FR-049 | Sammel-Reparatur | Als Spieler möchte ich per Forschung mehrere Gebäude zugleich reparieren (3/6/12), damit Reparatur im All schnell geht. | Medium | Implemented |
| FR-050 | Schiffsstatus-Sender | Als Spieler möchte ich ein Gebäude, das Ort, Kampf, Gegner, Enterer und Schild-% als Signal ausgibt, damit ich mein Schiff per Schaltung automatisieren kann. | Low | Implemented |
| FR-051 | Gebäude-Qualität auf Hive-Schiffen | Als Spieler möchte ich, dass Hive-Gebäude mit 10 % höhere Qualität haben (klassenabhängig bis legendär), damit Kampf und Bergung abwechslungsreich sind. | Medium | Implemented |
| FR-052 | Alter Frontalkampf | Als Spieler möchte ich die Schusslinien abschalten und frontal kämpfen können, damit einfache Kämpfe möglich bleiben. | Low | Implemented |

### Missionen und Einsätze

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-060 | Mehrphasige Missionen | Als Spieler möchte ich Missionen mit Phasen (Orbit-Ziel, Töten, Lager, Halten, Tresor, Basis) und Ketten ab Stufe 2 spielen, damit Einsätze spannend sind. | High | Implemented |
| FR-061 | Missions-Arten | Als Spieler möchte ich verschiedene Arten (u. a. Startrampe mit Countdown, Gefängnis, Stadt, Schutz) spielen, damit Missionen sich unterscheiden. | High | Implemented |
| FR-062 | Zwischenfälle | Als Spieler möchte ich während einer Mission Zwischenfälle (Verstärkung, Fluchtschiff, Selbstzerstörer, Gefangene, Blitz-Bonus) erleben, damit Missionen nicht vorhersehbar sind. | Medium | Implemented |
| FR-063 | Missions-Länge | Als Spieler möchte ich kurze (weniger Phasen, Beute × 0,6) und lange (Zusatzphasen, Beute × 2) Missionen erhalten, damit es Abwechslung gibt. | Low | Implemented |
| FR-064 | Missions-Beute je Art | Als Spieler möchte ich zur Missionsart passende Beute (Bonus-Gebäude in Qualität, Hive-Waffen, Kerne) erhalten, damit sich jede Art lohnt. | High | Implemented |
| FR-065 | Außenposten anfordern | Als Spieler möchte ich Außenposten (leicht/mittel/schwer, jeder 10. Boss) selbst anfordern, damit ich Kampf und Beute nach Bedarf bekomme. | Medium | Implemented |
| FR-066 | Fraktions-Missionen | Als Spieler mit ERM möchte ich, dass Missionen und Außenposten gleich oft gegen Hive und jede aktive Rasse gehen, mit echten ERM-Basen und Toren, damit Fraktionen Teil des Spiels sind. | Medium | Implemented |
| FR-067 | Hive-Fenster | Als Spieler möchte ich ein Fenster mit Reitern Einsätze, Plätze, Hive, Verlauf, damit ich Angebote, laufende Einsätze und den Zustand des Hive überblicke. | High | Implemented |
| FR-068 | Hinfliegen | Als Spieler möchte ich aus Karte oder Leiste zu einem Einsatzort fliegen und dort halten, damit ich nicht den Flugplan umbauen muss. | Medium | Implemented |
| FR-069 | Erster Auftrag | Als Spieler möchte ich einen ersten Auftrag (Silo + 3 Satelliten als Belohnung) bekommen, danach Aufträge der Zivilschiffe, damit der Einstieg geführt ist. | Medium | Implemented |
| FR-070 | Spurenbuch | Als Spieler möchte ich Spuren (aus Aufträgen, Funk, Wrack-Logbuch, Händler, Scan) sammeln und per Satellit zu einem Platz schicken, um dort eine Mission zu öffnen, damit Erkundung belohnt wird. | Medium | Implemented |
| FR-071 | Funde | Als Spieler möchte ich auf Planeten zufällige Funde (Dorf, Absturzstelle, Lager, Brutstätte, Erzfeld, Funkbake, Schmuggler) entdecken, sobald ich das Gebiet kartiere, damit Erkundung Inhalte hat. | Medium | Implemented |
| FR-072 | Siedlungen befreien | Als Spieler möchte ich besetzte Dörfer und Städte (Mauer, Tore, Verteidigung, Bewohner) befreien, damit ich Ruf gewinne. | Medium | Implemented |
| FR-073 | Stadt verteidigen | Als Spieler möchte ich eine Stadt gegen Wellen verteidigen (Uhr läuft nur bei Anwesenheit, Belohnung nach überlebendem Anteil), damit es auch Verteidigungs-Missionen gibt. | Medium | Implemented |
| FR-074 | Signal anpeilen | Als Spieler möchte ich mit Hive-Daten ein Signal anpeilen und so eine Spur auf einem Wunsch-Planeten erhalten, damit ich Missionen gezielt suchen kann. | Low | Open |
| FR-075 | Decoder für Hive-Daten | Als Spieler möchte ich Hive-Daten decodieren, um Schiffe oder Missionsinhalte vorab zu erfahren, damit ich mich vorbereiten kann. | Low | Open |

### Eigene Truppen

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-080 | Kaserne | Als Spieler möchte ich eine Kaserne (auch im All, Besatzung 25 → 50) mit echten Upgrades (Tempo, Module, Produktivität, Qualität), damit ich Truppen erzeuge. | High | Implemented |
| FR-081 | Truppenarten | Als Spieler möchte ich Soldaten, Drohnen, Fahrzeuge, Robot-Army-Droiden und Flugzeuge (Flughafen, bis 25 Flugzeuge) einsetzen, damit ich am Boden kämpfen kann. | High | Implemented |
| FR-082 | Truppen-Leiste | Als Spieler möchte ich Truppen je Art auswählen und Befehle (Angriff, Patrouille, Halten, Stopp, Folgen, Wache, Einsteigen, Aussteigen) geben, damit ich sie steuere. | High | Implemented |
| FR-083 | Aussteigen bei Landung | Als Spieler möchte ich, dass Besatzung bei T.H.U.D-Landung aus- und beim Abheben wieder einsteigt und bei Enterern an Bord ausfällt, damit Truppen das Schiff begleiten. | Medium | Implemented |
| FR-084 | Bodenabwurf | Als Spieler möchte ich Truppen aus dem Orbit per Kapsel auf einen Planeten werfen und per Kapsel zurückholen, damit ich ohne Landung angreife. | Medium | Implemented |
| FR-085 | Gefangene befreien | Als Spieler möchte ich befreite Gefangene als eigene Soldaten erhalten, damit Rettung belohnt wird. | Low | Implemented |

### Beute und Wirtschaft

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-090 | Hive-Kerne und -Daten | Als Spieler möchte ich Hive-Kerne erbeuten, zu Hive-Daten und Hive-Wissenschaft verarbeiten, damit Siege Forschung bringen. | High | Implemented |
| FR-091 | Hive-Waffen | Als Spieler möchte ich Hive-Waffen nur als Fund (Tresor, Boss, Wrack, Händler) in Qualität nach Fortschritt erhalten, damit sie besonders bleiben. | High | Implemented |
| FR-092 | Beute-Pool | Als Spieler möchte ich Beute nach Rohwert mit vielen Gebäuden und ohne Schrott (plus lustige Fass-Mengen) erhalten, damit Beute nützlich ist. | High | Implemented |
| FR-093 | Beute fliegt sichtbar | Als Spieler möchte ich Beute sichtbar in meinen Hub/ins Lager fliegen sehen, damit Belohnung spürbar ist. | Medium | Implemented |
| FR-094 | Beute-Lager | Als Spieler möchte ich ein endloses Lager je Force mit Suche, Stapel-Entnahme (Hand/Hub/alles), Zurücklegen, Einfügen in Gebäude per Klick und einstellbarer Größe, damit Beute das Inventar nicht sprengt. | High | Implemented |
| FR-095 | Bergung | Als Spieler möchte ich Hive-Gebäude bergen (Gebäude selbst oder Zutaten in derselben Qualität, Bergungskisten am Boden), damit Zerstörung Material bringt. | Medium | Implemented |
| FR-096 | Händler | Als Spieler möchte ich Händler mit 8 Waren und einem Sonderangebot, Lieferung per Kapsel und Rabatt durch Protoss-Kristalle, damit ich Beute tauschen kann. | Medium | Implemented |
| FR-097 | Fraktions-Beute | Als Spieler möchte ich Fraktions-Gebäude (zufällige Gebäude, auch gesperrte), Kristalle, Organe und Bergungsgut erbeuten, damit Fraktionen eigene Belohnungen haben. | Medium | Implemented |
| FR-098 | Zivilschiffe | Als Spieler möchte ich Zivilschiffe (Frachter, Linienschiff, Forschung, Bergung) treffen, ansehen, ignorieren oder angreifen und ihnen im Notruf helfen, damit das All belebt ist. | Medium | Implemented |
| FR-099 | Sonderhandel | Als Spieler möchte ich von Zivilschiffen mehrere Angebote (Verkauf, Söldner, Karte, Wrack, Gesuch) annehmen oder ablehnen, bezahlt aus Hub/Figur/Lager, damit Handel abwechslungsreich ist. | Medium | Implemented |
| FR-100 | Aufträge als Verträge | Als Spieler möchte ich Aufträge mit Frist und Sonderziel (Fracht, Crew, Daten, Wrack) annehmen, mit Bonus bei Pünktlichkeit und Abzug bei Verspätung, damit Aufträge verbindlich sind. | Medium | Implemented |
| FR-101 | Ruf | Als Spieler möchte ich einen Ruf (Abschuss −, Rettung +, erholt sich), der Händlerpreise, Kopfgeldjäger und Schmuggler beeinflusst, damit mein Verhalten Folgen hat. | Medium | Implemented |
| FR-102 | Kopfgeldjäger | Als Spieler möchte ich von Kopfgeldjägern gejagt werden (je nach Ruf häufiger) und mich mit Hive-Kernen freikaufen können, damit schlechter Ruf Druck erzeugt. | Low | Implemented |
| FR-103 | Schwarzmarkt | Als Spieler mit schlechtem Ruf möchte ich Schmuggler mit Händler-Ware, Hive-Waffen und Söldnern finden, damit schlechter Ruf auch Vorteile hat. | Low | Implemented |
| FR-104 | Der Wanderer | Als Spieler möchte ich einem riesigen Wanderer-Schiff begegnen, damit es seltene Höhepunkte gibt. | Low | Implemented |

### Satelliten

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-110 | Satelliten-Silo | Als Spieler möchte ich Satelliten von einem Silo auf der Plattform zu jedem freigeschalteten Ort schicken (Treibstoff/Reisezeit nach Entfernung), damit ich ohne Flug aufklären kann. | Medium | Implemented |
| FR-111 | Sicht und Scan | Als Spieler möchte ich live durch einen Satelliten sehen, ihn steuern und Sektoren scannen, damit ich Ziele finde. | Medium | Implemented |
| FR-112 | Satelliten-Upgrades | Als Spieler möchte ich Satelliten verbessern (Optik, Antrieb, Scan, Signal, Treibstoff, Clusterbombe), damit sie mit mir wachsen. | Low | Implemented |
| FR-113 | Satelliten abschießbar | Als Spieler möchte ich, dass Satelliten über Hive-Orten abgeschossen werden können, damit Aufklärung ein Risiko hat. | Low | Implemented |

### Start und Bedienung

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-120 | Startarten | Als Spieler möchte ich als Nomad, Vanilla oder Kolonisator-Flotte starten und optional Game Over beim Verlust des Mutterschiffs wählen, damit ich meinen Spielstil wähle. | High | Implemented |
| FR-121 | Kolonisator-Start mit echten Entwürfen | Als Spieler möchte ich beim Kolonisator-Start echte generierte Schiffe statt Platzhaltern bekommen, damit der Start gut aussieht. | Low | Open |
| FR-122 | T.H.U.D von Anfang an | Als Spieler möchte ich T.H.U.D-Landungen von Beginn an und eine feste Hub-Leiste (Deck, Notlandung, Landeplatz, Landen) nutzen, damit Landungen einfach sind. | High | Implemented |
| FR-123 | Schwimmfundament | Als Spieler möchte ich per Forschung auch auf Wasser landen (Fundament wird gelegt), damit ich mehr Landeplätze habe. | Low | Implemented |
| FR-124 | Einstellungen für jeden Stil | Als Spieler möchte ich Angriffe, Invasionen, Überfälle, Missionen, Händler, Enterer, Wachstum, Klick-Feuer, Sieg, Häufigkeit, Stärke, Schonfrist, Beute, Truppen-Höchstzahl, Schilde ab Start u. v. m. einstellen, damit jeder so spielen kann, wie er will. | High | Implemented |
| FR-125 | Tipps und Beschreibungen | Als Spieler möchte ich zu jedem System einen Tipps-&-Tricks-Eintrag und zu jeder Forschung Icon und Text finden, damit ich die Mod ohne Wiki verstehe. | High | Implemented |
| FR-126 | Meldungsstufen | Als Spieler möchte ich einstellen, wie viele Chat-Meldungen ich bekomme, damit der Chat nicht überläuft. | Medium | Implemented |
| FR-127 | Zeitraffer | Als Spieler möchte ich die Zeitabstände der Mod skalieren, damit das Tempo zu mir passt. | Low | Implemented |

### Werkzeuge für Entwicklung und Test

| ID | Title | User Story | Priority | Status |
|----|-------|------------|----------|--------|
| FR-130 | Schiffs-Generator | Als Mod-Entwickler möchte ich Hive-, Fraktions-, Sonder-, Stations-, Wanderer-Schiffe, Basen, Funde und Siedlungen per Python generieren, damit es viel Vielfalt ohne Handarbeit gibt. | High | Implemented |
| FR-131 | Vorschau | Als Mod-Entwickler möchte ich alle Entwürfe, Missionen und Beute in einer HTML-Vorschau sehen, damit ich sie ohne Spiel prüfe. | Medium | Implemented |
| FR-132 | Balance-Arena | Als Mod-Entwickler möchte ich Seiten (Hive, Verbündete, Beißer, ERM-Rassen) in einer Arena gegeneinander kämpfen lassen, damit ich Balance messe. | Medium | Implemented |
| FR-133 | Remote-Befehle | Als Mod-Entwickler möchte ich über Remote-Schnittstelle und Chat-Befehle alles auslösen (Schiffe, Missionen, Überfälle, Funde, Beute …), damit ich headless testen kann. | High | Implemented |
| FR-134 | Leistungsprofil | Als Mod-Entwickler möchte ich die Laufzeit je Teil im Log messen, damit ich Leistungsprobleme finde. | Medium | Implemented |
| FR-135 | Veröffentlichungs-Build | Als Mod-Entwickler möchte ich ein Build-Skript, das ein Zip ohne test-ships/, tools/, .git mit Beschreibung und Namensnennung erzeugt, damit ich die Mod veröffentlichen kann. | High | Open |

## Non-Functional Requirements

| ID | Title | Requirement | Category | Priority | Status |
|----|-------|-------------|----------|----------|--------|
| NFR-001 | Tick-Kosten im Kampf | Ein laufender Schiffskampf darf im Mittel höchstens 2 ms je Tick kosten (gemessen mit `[nh-prof]`). | Performance | High | Implemented |
| NFR-002 | Keine Planeten-Suchen im Takt | Wiederkehrende Logik darf keine `find_entities` über ganze Planeten ausführen; Hive-Orte laufen auf 5 s verteilt. | Performance | High | Implemented |
| NFR-003 | Erzeugungs-Spitzen | Ein Hive-Schiff zu erzeugen darf höchstens 250 ms, ein später Verband höchstens 1,2 s in einem Tick kosten. | Performance | Medium | Implemented |
| NFR-004 | Mehrspieler | Alle Zustände liegen je Force in `storage`; die Mod ist deterministisch und desync-frei. | Reliability | High | Implemented |
| NFR-005 | Speicherstände | Neue Versionen laden alte Spielstände ohne Fehler (Migrationen, Rückfälle für alte Daten). | Reliability | High | Implemented |
| NFR-006 | Fehlerfreie Testläufe | Headless-Testläufe und der Release-Test ohne test-ships enden ohne Lua-Fehler. | Reliability | High | Implemented |
| NFR-007 | Zweisprachig | Jeder sichtbare Text liegt in Deutsch und Englisch vor. | Usability | High | Implemented |
| NFR-008 | Erklärt im Spiel | 100 % der Systeme haben einen Tipps-&-Tricks-Eintrag, 100 % der Forschungen ein eigenes Icon und Beschreibung. | Usability | High | Implemented |
| NFR-009 | Abschaltbar | Jedes große System (Angriffe, Invasionen, Überfälle, Missionen, Händler, Zivil, Funde, Schwarm, Stationen, Verbände, Wracks, Zwischenfälle …) ist per Einstellung abschaltbar. | Usability | High | Implemented |
| NFR-010 | Balance-Ziel | Jede Gegner-Klasse gewinnt in der Arena 50–85 % der Kämpfe gegen die Referenzflotte ihrer Stufe. | Balance | Medium | Implemented |
| NFR-011 | Wiederaufbau-Tempo | Hive-Wiederaufbau beginnt frühestens 2 min nach Zerstörung und baut höchstens ein Gebäude je 20 s. | Balance | Medium | Implemented |
| NFR-012 | Zahlen zentral | Alle Spielzahlen stehen in `config.lua`, alle Einstellungen werden über `config.opt` gelesen. | Maintainability | Medium | Implemented |
| NFR-013 | Generator-Laufzeit | Ein vollständiger Generator-Lauf endet in höchstens 30 min und bricht bei unmöglichen Vorgaben ab statt zu hängen. | Maintainability | Low | Implemented |

## Constraints

| ID | Title | Constraint | Category | Source | Priority | Status |
|----|-------|------------|----------|--------|----------|--------|
| C-001 | Spielversion | Factorio 2.1 mit Space Age. | Platform | info.json | High | Implemented |
| C-002 | Pflicht-Mod Thud | Thud ist feste Abhängigkeit; dessen GUI und Prototyp-Änderungen sind nicht änderbar. | Platform | info.json | High | Implemented |
| C-003 | Optionale Mods | Nomad, AAI-Fahrzeuge, Robot Army, Heavy Gun/Scattergun Turret, Bob's Warfare, Repair Turret, Shield Generators, Aircraft-space-age, ERM (Zerg, Protoss, Rote Armee) sind optional; ohne sie muss alles spielbar sein. | Platform | info.json | High | Implemented |
| C-004 | Lua-Laufzeit | Nur die Factorio-Lua-API (keine Dateien, kein Netz, deterministisch). | Technical | | High | Implemented |
| C-005 | Fremde Einstellungen | Einstellungen und GUIs anderer Mods sind nicht schreibbar; Eingriffe nur über Remote-Schnittstellen. | Technical | | Medium | Implemented |
| C-006 | Testschiffe ohne Lizenz | Die Space-Warfare-Blaupausen (test-ships/) dürfen nie veröffentlicht, gezippt oder gepusht werden. | Legal | | High | Implemented |
| C-007 | Grafik-Lizenz | CMA Graphics (CC0) brauchen Namensnennung bei Veröffentlichung; sonst nur eigene, per Skript erzeugte Grafiken. | Legal | graphics/cma/README.txt | High | Open |
| C-008 | Prototyp-Präfix | Alle Prototypen beginnen mit `nh-`, interner Name `nomad-hive`, Force `nomad-hive`. | Technical | | Medium | Implemented |
| C-009 | Große Datentabellen | Generierte Entwürfe als Text-Stücke speichern (Lua-Registergrenze). | Technical | | Medium | Implemented |
