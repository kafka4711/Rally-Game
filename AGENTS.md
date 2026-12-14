# Rallye 3D

Das Spiel läuft in Godot 4.7.2 mit GDScript. Einstiegspunkt ist `godot/project.godot`. Aus dem Repository mit `godot --path godot` starten. Der Desktop verwendet Forward+, der Webexport Compatibility. Das Spiel muss offline funktionieren. Spieltexte und Kommentare sind deutsch, Bezeichner englisch. Keine Telemetrie oder externen Laufzeitabhängigkeiten einführen.

## Fahrphysik

- Fahrzeugdaten beider Autos werden in `godot/assets/vehicles.json` gepflegt. Motor, Übersetzungen, Reifen, Federung und Trägheiten sind in SI-Einheiten angegeben. Fahrzeugpositionen, sichtbare Modellmaße und Streckenhöhen verwenden 10,5 Streckeneinheiten pro Meter.
- In der horizontalen Ebene zeigt `(cos(heading), sin(heading))` nach vorne. Lokal ist +X vorne und +Z rechts, Godots Y-Achse zeigt nach oben. Reihenfolge der Räder ist vorne links, vorne rechts, hinten links, hinten rechts.
- `godot/scripts/car.gd` integriert Raddrehzahlen, Reifenkräfte, Hub-, Nick-, Wank- und Gierbewegung. Die Reifen fragen über `course.gd` bzw. `stages/stage_course.gd` Höhe, Steigung und Belag am jeweiligen Kontakt ab. Kräfte wirken nur bei positiver Radlast. Bei Änderungen an Federwegen, Schwerpunkten oder Reifenwerten die Annahmen und aussagekräftige Messwerte in der README dokumentieren.
- `godot/workshop/setup.gd` wendet die Garage-Abstimmung auf eine Kopie der Fahrzeugdaten an. Rennfahrzeuge, Prüfstand und Menüfahrer verwenden denselben Antrieb. `vehicle_motion.gd` interpoliert Modell, Räder und Kamera zwischen den Physiktakten. Aufgezeichnete Geister und bestehende Spielstände beim Ändern der Datenformate berücksichtigen.

## Rennen, Modelle und Strecken

- `godot/scripts/game.gd` organisiert Menüs, Garage, Rennstart, Pause und Wertung. Auf dem Rundkurs zählen drei Runden mit geordneten Checkpoints. Bei den Bergprüfungen gilt die gerichtete Überquerung aller Tore bis zum Ziel.
- `godot/scripts/controls.gd` verarbeitet Tastatur, Gamepad und die Touch-Steuerung aus `touch.gd`. Gas und Bremse liegen zwischen 0 und 1. Die Einstellungen und Rekorde werden lokal je nach Fahrzeug und Strecke gespeichert.
- `godot/scripts/pacenotes.gd` erzeugt die Beifahrer-Ansagen aus Streckenverlauf und Höhenprofil, auf Rundkurs und Bergprüfungen. Ändert sich eine Strecke, passt sich der Aufschrieb selbst an.
- Modelle liegen unter `godot/assets/`. Fahrzeugnamen und Lackierungen im Spiel bleiben neutral. Für neue Assets eigene prozedurale Arbeiten oder eindeutig frei lizenzierte Vorlagen verwenden. Urheber, Lizenz und Bearbeitungen in der README dokumentieren. Quellen und Bauverfahren neuer Strecken gehören in [docs/streckenbau.md](docs/streckenbau.md).
- Viele gleichartige Objekte über MultiMesh zeichnen. Keine Geometrien, Materialien oder Texturen pro Bild neu erzeugen.

## Zusammenarbeit

1. Einen offenen Roadmap-Punkt oder ein Issue beanspruchen. Falls nötig ein Issue anlegen und dort die Bearbeitung vermerken. Bereits beanspruchte Arbeiten auslassen.
2. Einen Branch `feature/<kurzname>`, `fix/<kurzname>` oder `docs/<kurzname>` anlegen. Ein Pull Request behandelt ein Feature oder einen Fehler. Nie direkt nach `main` pushen.
3. Änderungen am zentralen Spielablauf klein halten. Vor dem Pull Request auf den aktuellen Stand von `main` rebasen. Im Pull Request Änderungen, Zweck, Issue und Tests dokumentieren. Keine persönlichen Daten in Commits, Code oder Issues.
4. Ziele, Wünsche und Prioritäten der [Roadmap](ROADMAP.md) gehören dem Maintainer. Status aktualisieren und neue Vorschläge unter „Vorschläge von Mitwirkenden“ eintragen.

## Testen

Aus dem Repository-Verzeichnis:

```sh
godot --headless --path godot --script ../tools/godot/check_physics.gd
godot --headless --path godot --script ../tools/godot/check_workshop.gd
godot --headless --path godot --script ../tools/godot/check_race.gd
godot --path godot --fixed-fps 120 --script ../tools/godot/check_vehicle_motion.gd
```

Der Physiktest prüft beide Autos auf ebener Strecke, mit geteiltem Belag sowie auf Bodenwelle und Kuppe. Bei Fahrwerksänderungen auch Garage, Unfallschäden, Menüfahrer und Bergprüfungen prüfen. Der Renntest fährt drei Runden, zählt die Tore und lädt die gespeicherten Rekorde erneut. Bei einer manuellen Fahrt zusätzlich Pause, Neustart, Checkpoint-Reset, Kameras, Ton, Kollisionen, Untergrundwechsel und Bildrate prüfen. Im Pull Request angeben, welche Fahrten automatisiert oder von Hand geprüft wurden.
