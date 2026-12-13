# 🏁 Rallye 3D – Schotterpiste

Der Branch `feature/godot-port` enthält Rallye 3D als natives Godot-Spiel (GDScript) und die ursprüngliche Browserfassung mit [Three.js](https://threejs.org/).

Fahre drei Runden über eine Schotterpiste durch den Wald, drifte mit der Handbremse durch die Kurven und jage deine Bestzeit.

## Mit Godot spielen

1. Den Godot-Branch mit `git clone --branch feature/godot-port https://github.com/kafka4711/Rally-Game.git` klonen. In einem vorhandenen Klon von `turboturke/rallye-spiel` mit `git fetch origin` und `git switch feature/godot-port` zum Godot-Branch wechseln.
2. In Godot **4.7.2** im Projektmanager **Importieren** wählen und `godot/project.godot` öffnen.
3. **F5** startet das Hauptmenü. Unter **Garage** das Auto wählen und mit **Fahren** das Rennen beginnen.

Mit Godot im Suchpfad genügt im Repository auch `godot --path godot`. Alle Szenen, Texturen und Fahrzeugdaten sind enthalten. Das Spiel läuft offline. Godot speichert Rekorde pro Fahrzeug, Fahrzeugwahl und Lenkhilfe in `user://rallye.cfg`. Die Browserfassung verwendet weiterhin ihren eigenen lokalen Speicher.

Für einen Godot-Webexport im Editor die zur Engine-Version passenden Exportvorlagen installieren und unter **Projekt → Exportieren → Web** exportieren. Den erzeugten Ordner über einen Webserver bereitstellen. Für den direkten Start per Doppelklick steht die Browserfassung zur Verfügung.

## Browserfassung spielen

**Lokal:** `index.html` im Browser öffnen (Doppelklick genügt – kein Server und keine Installation nötig).

**Online:** Über GitHub Pages (Settings → Pages → Branch `main`, Ordner `/ (root)`).

Voraussetzung ist ein Browser mit WebGL-Unterstützung (alle aktuellen Browser).

## Steuerung

| Taste            | Aktion                          |
|------------------|---------------------------------|
| ↑ / W            | Gas                             |
| ↓ / S            | Bremsen / Rückwärts             |
| ← → / A D        | Lenken                          |
| Leertaste        | Handbremse (Drift)              |
| C                | Kamera wechseln (Verfolger, weit, Cockpit, Motorhaube) |
| V (halten)       | Nach hinten schauen (in jeder Kameraperspektive) |
| R                | Zurück zum letzten Checkpoint   |
| P / Esc          | Pause                           |
| M                | Ton an/aus                      |
| ↑ ↓ + Enter (in Menüs) | Menüpunkt wählen (Fahren, Garage, Weiterfahren, Neustart, Hauptmenü) |
| ← → (in der Garage) | Auto wählen                  |
| Maus ziehen (in der Garage) | Um das Auto drehen     |
| Esc / Enter (in der Garage) | Zurück ins Hauptmenü   |
| ← → / Enter (in den Einstellungen) | Lenkhilfe an/aus |

## Features

- Prozeduraler Mischwald aus Fichten und Birken mit verzweigten Stämmen, Rindentexturen und einzeln gezeichneten Nadeln und Blättern. Baumformen und Texturen entstehen in `js/forest.js` aus festen Zufallswerten.
- 3D-Grafik mit Echtzeit-Schatten, Nebel und Bergpanorama
- Hügeliges Gelände mit Kuppen, über die das Auto springt
- Leitpfosten, die beim Anfahren umfliegen
- Zuschauer an Start, Checkpoints und engen Kurven, die beim Vorbeifahren jubeln; einzelne stehen auf der Piste und springen vor dem Auto hinter das Absperrband; Richtungstafeln, Strohballen, Pavillons, Felsen und Büsche
- Rallyeauto mit lenkenden, drehenden Rädern, das in Kurven wankt und beim Bremsen nickt
- Startmenü mit „Fahren“, „Garage“ und „Einstellungen“ (Lenkhilfe an/aus: mit Lenkhilfe lenkt das Auto beim Driften von selbst gegen, ohne fängt man Drifts selbst ab); Pausemenü mit Weiterfahren, Neustart, Einstellungen und Rückkehr ins Hauptmenü
- Zwei Autos zur Wahl (in der Garage mit ← →, das Auto lässt sich mit der Maus von allen Seiten ansehen): ein Gruppe-B-Allradler nach dem Vorbild des S1 E2 und ein kompakter Fronttriebler nach dem Vorbild des Corsa B GSi mit Rallyefahrwerk
- Realistische Fahrphysik mit vier Rädern, Federung und Reifenschlupf (siehe unten)
- Lackierung in Weiß, Gelb und Grau
- Vier Untergründe mit unterschiedlicher Haftung. Auf Schotter liegen lose Steine zwischen den verdichteten Radspuren. Asphalt zeigt feine Körnung und abgeriebene Markierungen, am Bankett geht der Splitt in Gras über.
- Die prozeduralen Pistentexturen entstehen in `js/surfaceMaterials.js`. Aus demselben Höhenfeld werden die Tangentenraum-Normalen für das Bump-Mapping abgeleitet. Godot nutzt zusätzlich die Höhe für Parallax-Mapping auf Schotter, Bankett und Asphalt. Eine Rauheitskarte bestimmt, wie die einzelnen Stellen Licht reflektieren.
- Reifenspuren und Staubwolken
- Start-/Zielbogen, Checkpoint-Tore, Leitpfosten und Wald
- Vier Kameraperspektiven, darunter eine Cockpit-Ansicht (First Person) mit Armaturenbrett, mitdrehendem Lenkrad, Drehzahlmesser, Tacho und Überrollkäfig
- Rundenzeiten, Falschfahr-Warnung und Minikarte
- Synthetischer Motorsound (Web Audio API)
- Rekorde (beste Runde, bestes Rennen) werden im Browser gespeichert

## Fahrzeuge und Physik

Im Spiel tragen die Autos neutrale Namen, ohne Marken und Logos.

### Gruppe B (Vorbild: S1 E2, Gruppe B 1985)

| Wert | Im Spiel |
|---|---|
| Gewicht | 1090 kg + Fahrer |
| Motor | 2,1-l-Fünfzylinder-Turbo, ca. 350 kW (≈ 480 PS) bei 8000/min, ca. 480 Nm |
| Antrieb | Allrad (38 % vorne / 62 % hinten, Mittel- und Achsdifferentiale mit Sperre), 6 Gänge, automatisch geschaltet |
| Radstand | 2224 mm |
| 0–100 km/h | ca. 3,1 s auf Asphalt (Werksangabe), im Spiel ca. 3,5 s auf Asphalt und 4,2 s auf Schotter |
| Höchstgeschwindigkeit | ca. 215 km/h (Rallye-Übersetzung) |

### Kompakt 16V (Vorbild: Corsa B GSi 16V, 1993–1994, mit Rallyefahrwerk)

| Wert | Im Spiel |
|---|---|
| Gewicht | 975 kg + Fahrer + Überrollkäfig (1085 kg) |
| Motor | 1,6-l-Vierzylinder-Sauger, 16 Ventile, 80 kW (109 PS) bei 6000/min, 150 Nm bei 3800/min |
| Antrieb | Frontantrieb, offenes Differential, 5 Gänge (Übersetzungen des Seriengetriebes), automatisch geschaltet |
| Radstand | 2443 mm, Länge 3,73 m, Breite 1,61 m |
| Fahrwerk | Rallyefahrwerk: straffere Federn und Dämpfer, ca. 30 mm höher, Schotterreifen 185/65 R14 |
| 0–100 km/h | Serie 9,5 s; im Spiel ca. 9,8 s auf Asphalt (schwerer durch Käfig) und 11 s auf Schotter |
| Höchstgeschwindigkeit | Serie 195 km/h, im Spiel ca. 194 km/h |

Typisch Fronttriebler: Mit Gas schiebt er über die Vorderräder, beim Gaswegnehmen in der Kurve dreht das Heck leicht ein, und das kurveninnere Hinterrad wird in schnellen Kurven fast entlastet. Aus engen Kehren dreht das entlastete innere Vorderrad durch (offenes Differential).

Quellen der Seriendaten: [auto-data.net](https://www.auto-data.net/en/opel-corsa-b-1.6i-16v-gsi-109hp-2120), [ultimatespecs.com](https://www.ultimatespecs.com/car-specs/Opel/3339/Opel-Corsa-B-16-GSi-16v.html). Getriebe: Übersetzungen des F13 laut [gearboxlist.com](https://gearboxlist.com/opel/f13/) (Werte eines 1,4-l-Corsa, für den GSi nicht bestätigt).

### Fahrzeugmodelle

Beide Autos verwenden fertige 3D-Modelle. Die Originaldateien liegen nicht im Repository (siehe `.gitignore`), sondern in `models/`.

| Auto | Vorlage | Urheber | Lizenz |
|---|---|---|---|
| Gruppe B | [„Audi Sport Quattro S1 Group B“](https://sketchfab.com/3d-models/audi-sport-quattro-s1-group-b-2c3209a22a274cc389ce3b0c77caed6a) von [Mona x Supercars](https://sketchfab.com/Car2022) (`models/audi_quattro_race_car.glb`). Laut den Metadaten der Datei stammt das Modell ursprünglich aus [„Audi Quattro Race Car“](https://sketchfab.com/3d-models/audi-quattro-race-car-2242b1502ab6476f8a7df89b2b09d715) | [Nieve5677](https://sketchfab.com/iori308408) (Urheber laut Datei), hochgeladen von [Mona x Supercars](https://sketchfab.com/Car2022) | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) |
| Kompakt 16V | [„Opel Corsa B 3door 1998“](https://sketchfab.com/3d-models/opel-corsa-b-3door-1998-e79106fd735340a8a295f381ce58e7c8) (`models/Opel_Corsa_(Mk2)_(B)_3door_1998.obj`) | [Nieve5677](https://sketchfab.com/niev) | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) |

Änderungen für das Spiel (Pflichtangabe nach CC BY): Dreiecke stark reduziert, Räder und Lenkrad als eigene Teile, alle Marken- und Sponsorenlogos aus Textur und Geometrie entfernt, Lackierung des Gruppe-B-Autos von Orange und Rot auf Gelb umgefärbt, Kennzeichen und Startnummern ersetzt.

Die Blender-Skripte in `tools/` wandeln die Vorlagen in Datendateien um (`js/model<Name>Data.js`). Farben, Kennzeichen (Kompakt: K XU 400) und Startnummern setzen `js/bodyGroupB.js` und `js/bodyCompact.js`. Neu erzeugen (Blender 4.x):

```
Blender -b --factory-startup -P tools/convert_groupb.py -- models/audi_quattro_race_car.glb js/modelGroupBData.js
Blender -b --factory-startup -P tools/convert_compact.py -- "models/Opel_Corsa_(Mk2)_(B)_3door_1998.obj" js/modelCompactData.js
```

### Physikmodell

Das Modell rechnet mit vier einzelnen Rädern:

- **Fahrwerk:** Federn, Stabilisatoren und Dämpfer lassen die Karosserie wanken und nicken. Daraus und aus den Wankzentren ergibt sich die Last auf jedem Rad. Das entlastete kurveninnere Rad hat weniger Haftung.
- **Reifen:** Schräglaufwinkel und Längsschlupf teilen sich die Haftung (kombinierter Schlupf nach Pacejka). Stark belastete Reifen haften pro Kilogramm etwas schlechter.
- **Räder und Antrieb:** Die Räder drehen sich wirklich: Sie drehen durch, wenn zu viel Moment ankommt, und blockieren mit der Handbremse. Kupplung, Automatikgetriebe, Turboloch und Sperrdifferentiale verteilen das Motormoment.
- **Lenkung:** Wie bei einem locker gehaltenen Lenkrad drehen die Vorderräder durch den Nachlauf ein Stück in die Fahrtrichtung. Das fängt Drifts ab.

Getriebeübersetzungen, Fahrwerks- und Reifenwerte sind plausible Schätzungen.

## Projektstruktur

```
index.html          Einstiegspunkt
css/style.css       HUD und Menüs
lib/three.min.js    Three.js r149 (MIT-Lizenz)
js/utils.js         Hilfsfunktionen
js/input.js         Tastatureingabe
js/track.js         Streckenverlauf, Untergründe, Baumpositionen, Minikarte
js/cars.js          Fahrzeugdaten (Motor, Getriebe, Fahrwerk, Reifen)
js/car.js           Fahrzeugphysik (vier Räder, Fahrwerk, Antriebsstrang)
js/carGeometry.js   Modelldaten entpacken
js/carModel.js      3D-Modell eines Autos (Räder, Wanken/Nicken, Kameras), Karosserie aus js/body*.js
js/modelBody.js     Karosserie aus einem fertigen 3D-Modell (Materialien, Räder, Kennzeichen, Startnummern)
js/bodyGroupB.js    Gruppe B: Farben, Startnummer, Kamerapunkte
js/bodyCompact.js   Kompaktwagen: Farben, Kennzeichen, Startnummer, Kamerapunkte
js/model*Data.js    3D-Modelle als Daten (erzeugt von tools/convert_*.py)
js/carSelect.js     Fahrzeugauswahl in der Garage
js/settings.js      Einstellungen (Lenkhilfe)
js/menu.js          Menüpunkte (Hauptmenü, Pause, Ergebnis) und Kamera der Garage
js/world.js         3D-Szenerie: Licht, Boden, Piste, Tore, Bäume, Berge
js/effects.js       Staubpartikel und Reifenspuren
js/scenery.js       Zuschauer und Streckendeko
js/audio.js         Motorsound
js/game.js          Spielablauf, Kamera, HUD
tools/              Umwandlung von 3D-Modellen (Blender-Skripte, nicht Teil des Spiels)
```

Three.js wird bewusst als klassische Skriptdatei (`lib/three.min.js`) eingebunden statt als ES-Modul. So funktioniert das Spiel auch direkt per Doppelklick aus dem Dateisystem.

## An der Godot-Fassung mitarbeiten

Die Hauptszene ist `godot/main.tscn`. Die Skripte in `godot/scripts/` trennen Vierradphysik (`car.gd`), Streckenabfragen und Höhenmodell (`course.gd`), Rennablauf (`game.gd`), Darstellung und Audio. Die Physik behält den Maßstab von 10,5 Streckeneinheiten pro Meter und rechnet bei 60 Physiktakten pro Sekunde mit vier Teilschritten pro Takt.

Die gepackten Godot-Szenen unter `godot/assets/` übernehmen Geometrien, Materialien, Lackierungen, Kennzeichen, Startnummern und Platzierung aus der Browserfassung. Gleiche Objekte verwenden Godots `MultiMesh`. Die Fahrzeugmodelle wurden zusätzlich in das Godot-Szenenformat umgewandelt. Urheber, Lizenzen und frühere Bearbeitungen stehen oben unter **Fahrzeugmodelle**. Die Ziele und Prioritäten stehen weiterhin in [ROADMAP.md](ROADMAP.md).

**Fahrphysik und Rennen prüfen** (aus dem Repository-Verzeichnis):

```sh
godot --headless --path godot --script ../tools/godot/check_physics.gd
godot --path godot --script ../tools/godot/check_race.gd
```

Der Physiktest vergleicht Beschleunigung, Höchstgeschwindigkeit und ein Fahrmanöver mit der JavaScript-Referenz. Der Renntest fährt mit Tastatureingaben drei Runden auf der Strecke und prüft Menübedienung, Pause, Fahrzeugwechsel und Rekorde mit einem temporären Spielstand.

**Szenen nach Änderungen an den Original-Assets neu erzeugen.** Nur für diese Konvertierung werden Node.js und `@napi-rs/canvas` benötigt. Vom Repository-Verzeichnis aus in einer POSIX-Shell:

```sh
work=$(mktemp -d)
npm install --prefix "$work" --no-save @napi-rs/canvas
NODE_PATH="$work/node_modules" node tools/godot/export.cjs "$work"
godot --path godot --script ../tools/godot/pack.gd -- "$work"
cp "$work/course.json" godot/assets/course.json
```

Der letzte Godot-Lauf benötigt einen Grafiktreiber, um die Instanztransformationen zu speichern. Die erzeugten Ressourcen werden eingecheckt, damit der nächste Spielstart direkt aus dem Fork funktioniert.

## Strecke anpassen

Die Strecke wird in `js/track.js` über `TRACK_DEF.controlPoints` definiert. Die Punkte werden automatisch zu einer geschlossenen, glatten Kurve verbunden – einfach Punkte verschieben oder ergänzen. Piste, Tore, Bäume und Minikarte passen sich automatisch an.
