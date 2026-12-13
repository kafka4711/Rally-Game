# AGENTS.md

Anleitung für KI-Agenten (und Menschen), die an **Rallye 3D** mitarbeiten. Lies diese Datei vollständig, bevor du Code änderst.

## Projekt in Kürze

- 3D-Rallyespiel im Browser: drei Runden auf einer Schotterpiste, Driftphysik, Checkpoints, Rekorde.
- Reines JavaScript + [Three.js r149](https://threejs.org/) (WebGL). **Kein Build-Schritt, keine npm-Abhängigkeiten.**
- Start: `index.html` im Browser öffnen (Doppelklick). Online über GitHub Pages.
- Ziele und Prioritäten stehen in [ROADMAP.md](ROADMAP.md). Die Roadmap gehört dem Maintainer.

## Feste Regeln

1. **Klassische Skripte, keine ES-Module.** Alle Dateien in `js/` werden per `<script>` in `index.html` geladen und teilen sich globale Namen. ES-Module (`import`/`export`, `type="module"`) funktionieren nicht per Doppelklick aus dem Dateisystem (`file://`). Neue Dateien in der richtigen Reihenfolge in `index.html` eintragen: Abhängigkeiten zuerst.
2. **Three.js bleibt bei r149** (`lib/three.min.js`, globales `THREE`). Ab r150 gibt es keine klassische Build-Datei mehr. `lib/` niemals bearbeiten. Prüfe API-Namen gegen r149, nicht gegen die aktuelle Doku (z. B. `texture.encoding` statt `colorSpace`).
3. **Keine externen Abhängigkeiten zur Laufzeit** (kein CDN, keine Schriftarten-Server). Das Spiel muss offline laufen.
4. **Sprache:** Alle Texte, die Spieler sehen, und alle Code-Kommentare auf **Deutsch**. Bezeichner im Code auf Englisch.
5. **Assets prozedural erzeugen** (Canvas-Texturen, Grundkörper). Wenn doch Dateien nötig sind: eigene Werke oder eindeutig freie Lizenz (CC0/MIT), Quelle und Lizenz in der README vermerken. Keine Inhalte aus anderen Spielen nachbauen.
6. **Kleine, fokussierte Änderungen.** Ein Pull Request = ein Roadmap-Punkt oder ein Bugfix.

## Architektur

| Datei | Verantwortung | Globale Namen |
|---|---|---|
| `js/utils.js` | Hilfsfunktionen (clamp, lerp, Zufall mit Seed, Zeitformat) | `Utils` |
| `js/input.js` | Tastatur, Abfrage pro Frame | `Input`, `NO_INPUT`, `GAME_KEYS` |
| `js/track.js` | Streckenverlauf, Untergründe, Baumpositionen, Minikarte (2D) | `Track`, `TRACK_DEF`, `SURFACES` |
| `js/terrain.js` | Höhenkarte: Hügel, Pistenprofil mit Kuppen, `heightAt`/`gradientAt` | `Terrain`, `TERRAIN` |
| `js/cars.js` | Fahrzeugdaten aller Autos (Motor, Getriebe, Fahrwerk, Reifen, Maße) | `CARS`, `DEFAULT_CAR`, `WORLD_SCALE`, `GRAVITY` |
| `js/car.js` | Fahrphysik mit vier Rädern und Fahrwerk (in der Ebene, plus Hangabtrieb) | `Car`, `PHYSICS`, `NO_SLOPE` |
| `js/carGeometry.js` | Modelldaten entpacken (`decodeMeshes`), Seitenprojektion für Aufkleber | `CarGeometry` |
| `js/carModel.js` | 3D-Modell eines Autos: Räder, Wanken/Nicken, Cockpit- und Motorhaubenkamera; Karosserie aus `CAR_BODIES[spec.model]` | `CarModel`, `CAR_BODIES` |
| `js/modelBody.js` | Karosserie aus einem fertigen 3D-Modell: Materialien, Räder, Lenkrad, Kennzeichen, Startnummern | `buildModelBody` |
| `js/modelGroupBData.js` | 3D-Modell des Gruppe-B-Autos mit bereinigter Lackierung (erzeugt von `tools/convert_groupb.py`, nicht von Hand bearbeiten) | `GROUP_B_MODEL_DATA` |
| `js/bodyGroupB.js` | Gruppe-B-Auto: Farben, Startnummer, Kamerapunkte (Meter) | `GROUP_B_BODY` |
| `js/modelCompactData.js` | 3D-Modell des Kompaktwagens als Daten (erzeugt von `tools/convert_compact.py`, nicht von Hand bearbeiten) | `COMPACT_MODEL_DATA` |
| `js/bodyCompact.js` | Kompaktwagen: Farben, Kennzeichen, Startnummer, Kamerapunkte (Meter) | `COMPACT_BODY` |
| `js/forest.js` | Baumformen, Rinde und Zweigtexturen für den instanzierten Mischwald | `Forest`, `TreeMesh`, `FOREST` |
| `js/surfaceMaterials.js` | Kachelbare Texturen für die vier Untergründe, Höhenfeld, Normalen und Rauheit | `SurfaceTile`, `SURFACE_TILES`, `tileNoise` |
| `js/world.js` | 3D-Szenerie: Himmel, Licht, Boden, Piste, Tore, Bäume, Berge | `World`, `makeTexture` |
| `js/effects.js` | Staubpartikel (Shader) und Reifenspuren (InstancedMesh) | `Dust`, `SkidMarks` |
| `js/posts.js` | Umfahrbare Leitpfosten (Treffer, Flugphase, Liegenbleiben) | `MarkerPosts`, `POST` |
| `js/scenery.js` | Streckendeko: jubelnde Zuschauer mit Absperrband (einzelne auf der Piste springen vor dem Auto weg, `reset()` beim Neustart), Richtungstafeln und Strohballen an engen Kurven, Pavillons, Felsen, Büsche; liefert Kollisionskreise (`colliders`) | `TrackScenery`, `SCENERY` |
| `js/audio.js` | Synthetischer Motorsound (Web Audio), Zylinderzahl und Turbo aus `car.spec` | `EngineSound` |
| `js/settings.js` | Einstellungen (Lenkhilfe), gespeichert im Browser (`rallye.settings`) | `Settings`, `SETTINGS` |
| `js/carSelect.js` | Fahrzeugauswahl in der Garage (← →), gespeichert im Browser | `CarSelection` |
| `js/menu.js` | Menüpunkte (Pfeiltasten, Enter, Maus) für Hauptmenü, Pause und Ergebnis; Garagen-Kamera mit Maus-Drehung | `MenuList`, `GarageOrbit`, `MENU_ITEMS`, `MENU_HINT`, `GARAGE_VIEW` |
| `js/game.js` | Zustandsautomat, Spielschleife, Kamera, HUD, Rundenwertung | `Game` |

**Trennung von Logik und Darstellung:** Physik und Rennlogik (`car.js`, `track.js`, Teile von `game.js`) laufen in 2D und kennen kein `THREE`. Die 3D-Klassen lesen nur deren Zustand. Diese Trennung bitte beibehalten.

### Koordinaten

- 2D-Physik `(x, y)` entspricht in 3D `(x, h, y)`. Die Y-Achse in 3D zeigt nach oben, `h = terrain.heightAt(x, y)` ist die Bodenhöhe.
- Gelände: Die Fahrphysik bleibt in der Ebene und bekommt die Hangabtriebskraft über `slope`. Höhe, Sprünge und Landung berechnet `Game.updateVertical` (`car.z`, `car.vz`, `car.airborne`). Nick- und Wankwinkel am Hang kommen aus `Game.alignToGround` (`car.groundPitch`, `car.groundRoll`). Alles, was auf dem Boden steht, muss seine Höhe über `heightAt` holen.
- Maßstab: **1 Meter = `WORLD_SCALE` (10,5) Welt-Einheiten.** Die Piste ist 150 Einheiten (≈ 14 m) breit.
- Fahrtrichtung `heading`: vorne = `(cos h, sin h)`, rechts = `(-sin h, cos h)`. Ein größerer Winkel bedeutet eine Rechtskurve.
- 3D-Objekte entlang der Fahrtrichtung: `rotation.y = -heading`. Lokal gilt +X = vorne, +Z = rechts.

### Fahrphysik (`car.js`)

- Jedes Auto ist ein Eintrag in `CARS` (`js/cars.js`). Ein `Car` bekommt seine Daten im Konstruktor (`new Car(CARS.groupB)`) und hält sie in `car.spec`. Physikwerte sind in **SI-Einheiten** (m, kg, s, N, Nm) angegeben. Erst beim Schreiben von `x`, `y`, `vx` und `vy` wird in Welt-Einheiten umgerechnet. Code außerhalb von `car.js` liest Fahrzeugwerte nur über `car.spec`.
- Modell: vier Räder mit eigener Radlast. Längs- und Querlastverlagerung laufen zum Teil über die Achsgeometrie (Wankzentren, `antiPitch`) und zum Teil über Wank- und Nickbewegung der Karosserie (Federraten, Stabilisatoren, Dämpfung). `car.bodyRoll`/`car.bodyPitch` steuern auch die Darstellung.
- Reifen: kombinierter Schlupf (Längsschlupf und Schräglaufwinkel teilen sich die Haftung, Form nach Pacejka), Lastempfindlichkeit. Die Räder drehen sich (`car.wheelOmega`): Antrieb, Bremse und Reifenkraft bestimmen die Drehzahl, daraus entstehen Durchdrehen und Blockieren. Die Raddrehzahl wird implizit integriert, damit es auch bei kleinen Geschwindigkeiten stabil bleibt.
- Antrieb: Drehmomentkurve, Turbo (optional), schleifende Kupplung beim Anfahren, Automatik, Momentenverteilung vorne/hinten (`frontDriveShare`: 1 = Frontantrieb) und Sperrdifferentiale (`centerLock`, `diffLockFront`, `diffLockRear`; 0 = offen).
- Lenkung: Mit Lenkhilfe (`car.steerAssist`, Standard, Einstellung im Menü) dreht der Nachlauf die Räder zum Teil in die Bewegungsrichtung der Vorderachse (`steerAlign`), wie bei locker gehaltenem Lenkrad; das Auto lenkt beim Driften von selbst gegen. Ohne Lenkhilfe lenkt nur der Fahrer; beim Gegenlenken in die Rutschrichtung reicht der Einschlag bis zum Driftwinkel plus `counterSteerMargin`, damit sich Drifts auch bei Tempo abfangen lassen. Tuning-Ziele gelten mit Lenkhilfe.
- Gerechnet wird in festen Teilschritten von 1/240 s (`PHYSICS`).
- Der Untergrund wirkt nur über `SURFACES[...].mu` (Haftreibung) und `.roll` (Rollwiderstand).
- Tuning-Ziele, die nach jeder Physikänderung noch stimmen müssen (Gruppe B): 0–100 km/h auf Schotter etwa 4 s, Höchstgeschwindigkeit etwa 215 km/h, kein Aufschaukeln oder Zittern im Stand, ein Lenkimpuls bei 120–200 km/h klingt ohne Dreher ab. Weitere Autos haben ihre Zielwerte im Kommentar ihres Eintrags in `CARS`.
- Keine echten Marken- oder Sponsorennamen und keine Logos im Spiel. Die Autos tragen neutrale Namen (`spec.name`), die Vorbilder stehen nur in Kommentaren und in der README.

### Ein Auto hinzufügen

1. Eintrag in `CARS` (`js/cars.js`) mit allen Werten wie bei den vorhandenen Autos, Vorbild und Zielwerte als Kommentar.
2. Karosserie als eigene Datei `js/body<Name>.js`, die sich in `CAR_BODIES` einträgt (`build(shell, spec)` liefert Kamerapunkte, Räder und den Innenraum). In `index.html` nach `carModel.js` laden. Fertige 3D-Modelle (Lizenz prüfen!) werden mit einem Blender-Skript in `tools/` in eine Datendatei `js/model<Name>Data.js` umgewandelt (siehe `tools/convert_*.py`, gemeinsame Helfer in `tools/model_export.py`): ein Rad als eigenes Teil, Logos aus Geometrie und Textur entfernen, Dreieckszahl reduzieren (Richtwert unter 100 000). Die Karosserie-Datei ruft dann nur `buildModelBody` mit Farben und Kamerapunkten auf. Quelle, Urheber und Lizenz in die README.
3. Fahrphysik prüfen: 0–100 km/h, Höchstgeschwindigkeit, Lenkimpuls bei hohem Tempo, Lastwechsel in der Kurve, Stillstand.
4. Rekorde werden pro Auto gespeichert (`rallye.records` → `{ <id>: { bestLap, bestRace } }`).

### Spielzustände (`game.js`)

`menu → countdown → racing → finished`. Zusätzlich `garage` und `settings` (aus `menu`, Esc zurück) und `paused`, erreichbar aus `countdown` und `racing`. Die Einstellungen aus der Pause sind eine Unterseite von `paused` (`pauseSettings`), das Spiel bleibt dabei eingefroren. In `menu`, `paused` und `finished` zeigt `MenuList` die Punkte aus `MENU_ITEMS`; ↑ ↓ wählt, Enter bzw. Klick führt `Game.menuAction` aus (Fahren, Garage, Weiterfahren, Neustart, Hauptmenü).

### Rundenwertung

Die Strecke besteht aus etwa 600 Stützpunkten (`track.points`). Checkpoints sind Indizes bei 25 %, 50 % und 75 %. Eine Runde zählt erst, wenn alle Checkpoints in der richtigen Reihenfolge durchfahren wurden und das Auto danach Index 0 erreicht. Wer daran etwas ändert, muss prüfen, dass Abkürzungen nicht belohnt werden.

## Zusammenarbeit mehrerer Agenten

Damit sich parallel arbeitende Agenten nicht in die Quere kommen:

1. **Aufgabe beanspruchen.** Nimm einen offenen Punkt aus `ROADMAP.md` oder ein GitHub-Issue. Lege für ihn ein Issue an, falls es noch keins gibt, und kommentiere dort, dass du ihn bearbeitest. Punkte, die schon jemand bearbeitet, fasst du nicht an.
2. **Eigener Branch pro Aufgabe.** Benennung: `feature/<kurzname>`, `fix/<kurzname>` oder `docs/<kurzname>`. Niemals direkt auf `main` pushen.
3. **Konfliktzonen beachten.** `js/game.js` und `index.html` werden von fast allen Features berührt. Halte Änderungen dort minimal und lagere neue Logik in eigene Dateien bzw. Klassen aus (z. B. `js/ghost.js`). Hänge sie dann nur mit wenigen Zeilen ein.
4. **Vor dem Pull Request auf den aktuellen Stand von `main` rebasen** und Konflikte selbst lösen.
5. **Pull-Request-Beschreibung:** Was wurde geändert, warum, welcher Roadmap-Punkt bzw. welches Issue (`Closes #12`) und wie getestet (siehe unten).
6. **Die Roadmap verändern:** Den Status eines Punkts darfst du ändern (`[ ]` → `[~]` → `[x]`) und neue Vorschläge im Abschnitt „Vorschläge von Mitwirkenden“ eintragen. Die Abschnitte des Maintainers und die Prioritäten änderst du **nicht**.

## Testen

Es gibt keine automatischen Tests und keinen Build. Prüfe deine Änderung vor jedem Pull Request so:

1. `index.html` im Browser öffnen. Die Konsole (F12) muss frei von Fehlern und Warnungen sein.
2. Ein komplettes Rennen fahren, also drei Runden. Checkpoint- und Rundenmeldungen, Ergebnisbildschirm und gespeicherte Rekorde prüfen (nach dem Neuladen noch da?).
3. Pause (P/Esc), Neustart (Enter), Checkpoint-Reset (R), Kamerawechsel (C) und Ton (M) ausprobieren.
4. Von der Piste abkommen: Wiese bremst ab, Bäume blockieren, „Falsche Richtung!“ erscheint, wenn man umdreht.
5. Bildrate prüfen: Es soll weiterhin flüssig laufen (Ziel 60 FPS auf einem durchschnittlichen Laptop).
6. Falls möglich zusätzlich in einem zweiten Browser testen (Chrome/Edge und Firefox).

Wer keinen Browser bedienen kann, prüft mindestens die Syntax (`node --check js/<datei>.js`) und schreibt in den Pull Request, dass nicht manuell getestet wurde.

## Stil

- 2 Leerzeichen Einrückung, Semikolons, einfache Anführungszeichen, `'use strict';` am Dateianfang.
- Klassen für Systeme, Konstanten in `GROSSBUCHSTABEN` als Objekt am Dateianfang (wie `CARS`, `SURFACES`).
- Spielwerte (Grip, Geschwindigkeit, Rundenzahl …) gehören in diese Konstanten, nicht als Zahl mitten in den Code.
- Pro Frame nichts unnötig neu erzeugen (keine neuen Geometrien, Materialien oder Texturen in `update`/`render`).
- Für viele gleiche Objekte `THREE.InstancedMesh` verwenden und `frustumCulled = false` setzen, wenn die Instanzen über die ganze Welt verteilt sind.

## Nicht tun

- Kein Framework, Bundler oder `package.json` einführen, ohne dass es in der Roadmap steht.
- `lib/three.min.js` weder aktualisieren noch ersetzen.
- Keine Telemetrie, kein Tracking, keine Netzwerkaufrufe.
- Keine persönlichen Daten in Commits, Code oder Issues.

## Godot-Fassung in diesem Fork

- Einstiegspunkt ist `godot/project.godot` (Godot 4.7.2, GDScript, Compatibility-Renderer). Mit `godot --path godot` starten. Die obigen JavaScript- und Three.js-Regeln gelten für die Browserfassung.
- Für Änderungen am Fahrverhalten die Fahrzeugdaten, Einheiten und Schrittweite mit der Referenz in `js/car.js` und `js/cars.js` abgleichen. `tools/godot/check_physics.gd` prüft beide Fahrzeuge, `tools/godot/check_race.gd` fährt ein vollständiges Rennen über Tastatureingaben.
- Die Szenen unter `godot/assets/` und die gemeinsame Datendatei `course.json` stammen aus dem in der README beschriebenen Konverter. Modell- und Streckenänderungen an der Quelle oder im Konverter vornehmen und die Ressourcen neu erzeugen.
