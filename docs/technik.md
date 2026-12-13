# Technik und Werkzeuge

Alle Befehle gehen vom Stammverzeichnis des Repositorys aus.

## Grafikpipeline und Farbabstimmung

Auf dem Desktop rendert Godot 4.7.2 mit Forward+. Temporale Kantenglättung (TAA) beruhigt feine Konturen während der Fahrt. SSAO betont den Kontakt zwischen Fahrzeug, Bühne und Boden. Screen-Space-Reflexionen ergänzen die Spiegelungen auf Lack und Metall. Bloom lässt helle Lichtquellen leicht überstrahlen. Auf der Strecke ergänzt dünner volumetrischer Nebel den Tiefennebel in der Ferne. Der Webexport und die Mobilkonfiguration nutzen Compatibility mit 2× MSAA. [Dieselben Kamerapositionen in beiden Renderern](forward-plus.jpg)

Die LUT verstärkt vor allem gedeckte Farbtöne und erhöht den Mitteltonkontrast leicht. Grau bleibt neutral. Die Farbanpassung erfolgt nach dem Tonemapping der 3D-Szene. HUD und Menüs liegen darüber. Das RGB-Raster mit 33 × 33 × 33 Einträgen ist als verlustfreie Texture3D eingebunden und lässt sich mit `python tools/godot/bake_color_lut.py` (Pillow) neu erzeugen. [Vergleichsbilder aus dem Spiel](farbabstimmung.jpg)

Das indirekte Werkstattlicht ist mit drei Lichtreflexionen vorberechnet. Boden, Decke, Wände und Bühnenbleche haben eigene UV2-Koordinaten für den Lichtatlas. Lichtproben entlang der Bühne beleuchten das Fahrzeug beim Wechsel. Direkte Beleuchtung und lokale Reflexionssonde bleiben dynamisch.

Nach einem Umbau erzeugt `godot --path godot --script ../tools/godot/bake_workshop_gi.gd` die temporäre Szene `res://workshop/gi_backszene.tscn`. Im Godot-Editor diese Szene öffnen, den Knoten **Raumlicht** auswählen und **Lightmaps backen** anklicken. Das Spiel lädt den aktualisierten Atlas aus `workshop/raumlicht.exr` und die Flächenzuordnung und Lichtproben aus `workshop/raumlicht.lmbake`. Beide Dateien gehören mit den Import-Einstellungen ins Repository.

Auf der Schotterpiste stehen Fichten, Kiefern und Birken in unterschiedlich dichten Beständen. Das Spiel überblendet die detaillierten Äste und Zweigflächen über 24 m in vorgerenderte Fernansichten. Die Entfernung für den Beginn des Übergangs lässt sich zwischen 36 und 168 m einstellen. Die Fernansichten entstehen mit `tools/godot/bake_forest_lod.gd`. Schotter, Asphalt und Bankett lesen Normalen und Parallax-Höhen aus demselben prozeduralen Relief. [Fahraussichten der drei Strecken](landschaft-vergleich.jpg)

Beim Wechsel zwischen Rennen, Garage und Hauptmenü schließt sich eine siebenblättrige Iris. In der Garage öffnet sie sich für die Kamerafahrt zur Hebebühne. [Garageneinfahrt ansehen](garageneinfahrt.webp)

### Kontaktschatten und Wiesen am Streckenrand

| Bisheriges Bankett | Bankett mit Kontaktschatten und GPU-Gras |
| --- | --- |
| [![Niedrige Kamera am Waldrundkurs vor der Änderung. Zwischen dünnen Halmen und einzelnen Büschen ist die Bodenkante sichtbar.](spielbilder/bankett-vorher.jpg)](spielbilder/bankett-vorher.jpg) | [![Gleiche Kameraposition mit zusammenhängendem Übergang zur Schotterpiste und einzelnen gebogenen Halmen im Vordergrund.](spielbilder/bankett-nachher.jpg)](spielbilder/bankett-nachher.jpg) |

**Gerichtete Kontaktschatten.** In Forward+ rekonstruiert ein bildschirmfüllender Shader aus der Kameratiefe die sichtbare Oberfläche. Von dort prüft er einen bis zu 1,2 m langen Strahl in Richtung der aktiven Sonne. Ein nahes Hindernis verdunkelt das HDR-Bild am Kontaktpunkt. Die regulären Schattenkarten decken lange Schatten und Geometrie außerhalb des Bildes ab. Das Verfahren ist eine eigene Umsetzung mit kurzem Strahl. Die Anregung für die Kombination aus Tiefenbild und Schattenkarten stammt aus *Days Gone*. [Bend Studio, Screen Space Shadows](https://www.bendstudio.com/blog/inside-bend-screen-space-shadows/) · [Godot, Tiefenrekonstruktion und bildschirmfüllende Geometrie](https://docs.godotengine.org/en/stable/tutorials/shaders/advanced_postprocessing.html)

Der zusätzliche Durchgang läuft vor Glas und Staub. Bis zu 24 Tiefenproben über höchstens 30 Pixel begrenzen den Aufwand. Ein Abstand zur Empfängerfläche, eine begrenzte Hindernisdicke und die Blende am Bildrand reduzieren Selbstverschattung und Silhouettenfehler. Der Shader schwächt die bereits beleuchtete Farbe moderat ab. Verdeckte oder außerhalb des Bildes liegende Halme können in dieser Kontaktmaske fehlen. Im Compatibility-Renderer übernehmen die regulären Schattenkarten die Beleuchtung.

**Bodenmaterialien.** Schotter, Asphalt und Bankett nutzen kachelbare Datenkarten mit Höhe in Rot, Rauheit in Grün und kleinräumiger Verdeckung in Blau. Die Mulden werden aus Höhenunterschieden in vier Richtungen bestimmt. Die Streckenmaterialien lesen die Karten mit Mipmaps und anisotroper Filterung. Auf dem Rundkurs geht das Bankett außen in das Material derselben Wiese über. Das dünne Straßenband empfängt Schatten, während das darunterliegende Gelände seinen Schatten wirft. So entsteht am Rand kein dunkler Streifen. Nach Änderungen an den Quellmaterialien erzeugt `godot --headless --path godot --script ../tools/godot/bake_ground_contact.gd` die drei Texturen neu.

**GPU-Gras.** Ein wiederverwendetes Halmgitter speichert Wurzeln, Wuchsrichtungen und Blattlängen. Beim Streckenaufbau richtet das Spiel jeden Horst an der Geländeneigung aus. Im Vertexshader durchlaufen die Halme einen Kreisbogen. Gemeinsame Böen ziehen in Weltkoordinaten über benachbarte Zellen, während Halmspitzen einzeln flattern. Die längsten Stängel tragen kleine Ähren. In Maryhill ist das Gras trockener, am Pikes Peak dünnt es bis auf 3.540 m Spielhöhe aus. Auf der Fahrt drücken Wagen und kurzer Nachlauf die Halme zur Seite. Mit wachsendem Abstand richten sie sich wieder auf. Die Vorbilder für räumlich zusammenhängenden Wind, einzeln geformte Halme und eine begrenzte Sichtweite waren diese beiden Veröffentlichungen. [NVIDIA GPU Gems, Rendering Countless Blades of Waving Grass](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-7-rendering-countless-blades-waving-grass) · [GDC, Procedural Grass in Ghost of Tsushima](https://www.youtube.com/watch?v=Ibe1JBF5i5Y)

Die Halme teilen sich MultiMeshes in 36-m-Zellen. Im Nahbereich hat jedes Blatt fünf Dreiecke, für die Ferne steht eine Ein-Dreieck-Silhouette zur Verfügung. Zwischen rund 42 und 63 m zieht der Shader die einzelnen Blätter an die Wurzel zurück. Der Boden und der gröbere Bewuchs bleiben in der Ferne sichtbar.

**Bildprüfung.** Beide Aufnahmen oben stammen aus Godot 4.7.2 mit Forward+ und Metal auf einem Apple M5 Pro. Bei 1280 × 720, fester Kamera und ausgeschaltetem VSync lag die mediane Zeit zwischen gerenderten Bildern in der Fahransicht bei 5,70 ms vorher und 6,25 ms danach. In der Nahansicht waren es 5,36 ms und 5,84 ms. Gemessen wurden jeweils 70 Bilder nach dem Aufwärmen. Der Metal-Treiber lieferte in diesem Lauf keine separaten GPU-Zeitstempel.

Zwei Bildtests prüfen die Effekte unabhängig von den Fahrtests. Der erste schaltet die Schattenkarte aus und kontrolliert, ob der Kontaktschatten beim Drehen der Sonne die Seite wechselt. Der zweite misst die Halmsilhouette über 32 cm, wenn der Wagen über der Wiese steht oder genügend Bodenfreiheit hat.

```sh
godot --path godot --windowed --script ../tools/godot/check_contact_shadows.gd
godot --path godot --windowed --script ../tools/godot/check_meadow.gd
```

## Gruppe B · Vorbild S1 E2, 1985

| Wert | Im Spiel |
|---|---|
| Gewicht | 1090 kg + Fahrer |
| Motor | 2,1-l-Fünfzylinder-Turbo, ca. 350 kW (≈ 480 PS) bei 8000/min, ca. 480 Nm |
| Antrieb | Allrad (38 % vorne / 62 % hinten, Mittel- und Achsdifferentiale mit Sperre), 6 Gänge, wahlweise automatisch oder manuell geschaltet |
| Radstand | 2224 mm |
| 0–100 km/h | ca. 3,1 s auf Asphalt (Werksangabe), im Spiel ca. 3,5 s auf Asphalt und 4,2 s auf Schotter |
| Höchstgeschwindigkeit | ca. 215 km/h (Rallye-Übersetzung) |
| Bremsen | 5500 Nm gesamt, 74 % vorne; von 100 km/h ca. 44 m auf Asphalt (0,89 g) und 52 m auf Schotter (0,75 g) |

## Kompakt 16V · Vorbild Corsa B GSi 16V, 1993–1994, mit Rallyefahrwerk

| Wert | Im Spiel |
|---|---|
| Gewicht | 975 kg + Fahrer + Überrollkäfig (1085 kg) |
| Motor | 1,6-l-Vierzylinder-Sauger, 16 Ventile, 80 kW (109 PS) bei 6000/min, 150 Nm bei 3800/min |
| Antrieb | Frontantrieb, offenes Differential, 5 Gänge (Übersetzungen des Seriengetriebes), wahlweise automatisch oder manuell geschaltet |
| Radstand | 2443 mm, Länge 3,73 m, Breite 1,61 m |
| Fahrwerk | Rallyefahrwerk: straffere Federn und Dämpfer, ca. 30 mm höher, Schotterreifen 185/65 R14 |
| 0–100 km/h | Serie 9,5 s; im Spiel ca. 9,8 s auf Asphalt (schwerer durch Käfig) und 11 s auf Schotter |
| Höchstgeschwindigkeit | Serie 195 km/h, im Spiel ca. 194 km/h |
| Bremsen | 4000 Nm gesamt, 80 % vorne; von 100 km/h ca. 46 m auf Asphalt und 54 m auf Schotter |

Typisch Fronttriebler: Mit Gas schiebt er über die Vorderräder, beim Gaswegnehmen in der Kurve dreht das Heck leicht ein, und das kurveninnere Hinterrad wird in schnellen Kurven fast entlastet. Aus engen Kehren dreht das entlastete innere Vorderrad durch (offenes Differential).

Quellen der Seriendaten: [auto-data.net](https://www.auto-data.net/en/opel-corsa-b-1.6i-16v-gsi-109hp-2120), [ultimatespecs.com](https://www.ultimatespecs.com/car-specs/Opel/3339/Opel-Corsa-B-16-GSi-16v.html). Getriebe: Übersetzungen des F13 laut [gearboxlist.com](https://gearboxlist.com/opel/f13/) (Werte eines 1,4-l-Corsa, für den GSi nicht bestätigt).

## Physikmodell

An jedem Rad fragt die Simulation die Höhe, Neigung und den Belag der Fahrbahn ab. Auf dem Rundkurs folgt sie dem Höhenraster, auf den Bergprüfungen den Dreiecken der Strecke. Die vier Kontakte bewegen sich zwischen zwei Abtastungen mit der gemessenen Höhenänderung weiter. Im normalen Rennbetrieb werden die Kräfte 240-mal pro Sekunde integriert.

- **Fahrwerk.** Das statische Gewicht verteilt sich nach Schwerpunktlage auf beide Achsen. Beim Einfedern kommen Federkraft und eine von der Relativgeschwindigkeit abhängige Dämpferkraft hinzu. Der Stabilisator reagiert auf die Differenz der Federwege einer Achse. Bei starker Kompression wird der Anschlag wirksam. Die Summe der Stützkräfte beschleunigt den Aufbau vertikal, ihre Hebelarme erzeugen Wank- und Nickmomente. Die Raddarstellung folgt dem Federweg.
- **Reifen.** Längsschlupf und Schräglauf teilen sich die verfügbare Haftung. Belag, Radlast und Radschäden bestimmen die übertragbare Kraft jedes Reifens. Beim Bremsen am Straßenrand entsteht dadurch ein Giermoment. Ein abgehobenes Rad liefert weder Traktion noch Rollwiderstand.
- **Kuppen und Landungen.** Versiegt die letzte Stützkraft, folgt der Wagen einer Flugbahn unter Schwerkraft. Beim Aufsetzen federn die Räder einzeln ein. Die Schließgeschwindigkeit beim Wiederkontakt bestimmt den Landestoß.
- **Antrieb und Lenkung.** Drehmomentkurve, Ladedruck, Kupplung, Gangübersetzung und Differenzialsperren bestimmen das Moment an jedem Rad. Die Vorderräder lenken mit unterschiedlichem Kurvenradius ein. Die zuschaltbare Lenkhilfe unterstützt das Gegenlenken beim Drift.

Das Modell ist für Rallyefahrten auf einem Höhenfeld ausgelegt. Es nähert die Aufbaubewegung bei kleinen Nick- und Wankwinkeln an. Reifen und Radträger haben rotierende Trägheit, aber keine eigene vertikale Masse. Reifenkennlinien, nutzbarer Federweg und Dämpfung sind Modellannahmen. Ein fachlicher Bezugspunkt für die Kräftebilanz ist die Beschreibung der vier Fahrwerksanlenkungen am Fahrzeugaufbau. [MathWorks, Vehicle Body 6DOF](https://www.mathworks.com/help/vdynblks/ref/vehiclebody6dof.html)

**Bremsen:** Zur Bremsanlage des S1 E2 (Scheiben, Sättel) waren keine belastbaren Daten zu finden. Die Bremswerte sind deshalb aus der Fahrphysik abgeleitet: Das Bremsmoment liegt deutlich über dem, was die Reifen übertragen können (Gruppe B: ca. 3700 Nm für 1 g), sodass die Räder auf jedem Untergrund blockieren und die Haftung die Verzögerung begrenzt. Die Verteilung folgt der Achslast beim Bremsen (Schwerpunkthöhe und Radstand aus `godot/assets/vehicles.json`), damit die Vorderräder vor den Hinterrädern blockieren. Für Rallyeautos werden als Ausgangspunkt etwa 70 % vorne genannt ([HP Academy, „Rally car brake system design“](https://www.hpacademy.com/forum/brake-system-design-and-optimization/show/rally-car-brake-system-design/)); Hintergrund zur Bremskraftverteilung: [Wikipedia, „Brake bias“](https://en.wikipedia.org/wiki/Brake_bias).

## Am Projekt mitarbeiten

Beim Start zeigt `godot/startup/loading.tscn` den Ladefortschritt bis zum Hauptmenü. Die Startkarte kombiniert den Streckenverlauf der Maryhill Loops mit dem vorhandenen NAIP-Luftbild (USDA, Public Domain in den USA). Die Spielszene ist `godot/main.tscn`. Die Skripte in `godot/scripts/` trennen Vierradphysik (`car.gd`), Streckenabfragen und Höhenmodell (`course.gd`), Rennablauf (`game.gd`), Geisterauto (`ghost_lap.gd` für Aufzeichnung, `ghost.gd` für Speicher und Darstellung), Eingabe von Tastatur und Gamepad (`controls.gd`), Darstellung und Audio. Die Physik behält den Maßstab von 10,5 Streckeneinheiten pro Meter und rechnet bei 60 Physiktakten pro Sekunde mit vier Teilschritten pro Takt.

Die gepackten Modelle liegen in `godot/assets/`. Der Szenenexport liest die Fahrzeugmaße aus `vehicles.json`. Urheber, Lizenzen und frühere Bearbeitungen stehen in der [Projektübersicht](../README.md#quellen-und-lizenzen). Die Ziele und Prioritäten stehen weiterhin in [ROADMAP.md](../ROADMAP.md).

Das Interieur unter `godot/workshop/` ist eine prozedurale Eigenentwicklung des Projekts. Die Werkstatt kombiniert Tageslicht durch ausgesparte Fenster, Arbeitsleuchten und eine lokal begrenzte Reflexionssonde. Lack, Glas, Riffelblech, Holz und Beton erhalten eigene Rauheits- und Reliefverläufe. Die diffuse Verdeckung des Bodens wird aus der Hallengeometrie vorausberechnet. Nach Umbauten lässt sie sich mit `godot --path godot --script ../tools/godot/bake_workshop_floor.gd` neu erzeugen. Das Spiel lädt die fertige Textur aus dem Projekt.

**Fahrphysik und Rennen prüfen** (aus dem Repository-Verzeichnis):

```sh
godot --headless --path godot --script ../tools/godot/check_physics.gd
godot --headless --path godot --script ../tools/godot/check_workshop.gd
godot --path godot --script ../tools/godot/check_race.gd
```

Der Physiktest prüft statische Achslasten, Beschleunigung, Bremsweg ab 100 km/h, asymmetrische Haftung, einen Lenkimpuls bei 150 km/h und die Reaktion auf eine einseitige Welle sowie eine Sprungkuppe. Der Renntest fährt mit Tastatureingaben drei Runden auf der Strecke und prüft Menübedienung, Pause, Fahrzeugwechsel und Rekorde mit einem temporären Spielstand.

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

Der Rundkurs wird in `js/track.js` über `TRACK_DEF.controlPoints` definiert. Die Punkte werden automatisch zu einer geschlossenen, glatten Kurve verbunden – einfach Punkte verschieben oder ergänzen. Piste, Tore, Bäume und Minikarte passen sich automatisch an.

## Fahrzeugmodelle neu importieren

Im Spiel werden die fertigen Godot-Szenen `groupB.scn` und `compact.scn` geladen. Für einen Neuimport wandeln die Blender-Skripte in `tools/` die Vorlagen in Zwischendateien um (`js/model<Name>Data.js`). Farben, Kennzeichen (Kompakt: K XU 400) und Startnummern setzen `js/bodyGroupB.js` und `js/bodyCompact.js`. Neu erzeugen (Blender 4.x):

```
Blender -b --factory-startup -P tools/convert_groupb.py -- models/audi_quattro_race_car.glb js/modelGroupBData.js
Blender -b --factory-startup -P tools/convert_compact.py -- "models/Opel_Corsa_(Mk2)_(B)_3door_1998.obj" js/modelCompactData.js
```

## Einstellungen und Spielstände

Mit Godot im Suchpfad genügt im Repository `godot --path godot`. Alle Szenen, Texturen und Fahrzeugdaten sind enthalten. Das Spiel läuft offline. Godot speichert Rekorde pro Fahrzeug und Strecke, Strecken- und Fahrzeugwahl, Abstimmung je Auto und die Einstellungen aller vier Reiter in `user://rallye.cfg`, den Geist des Rundkurses in `user://rallye_ghost_<auto>.dat` und die beste Bergfahrt in `user://rallye_ghost_<strecke>_<auto>.dat`.

**Einstellungen** sind aus dem Hauptmenü und der Rennpause erreichbar. Unter **Gameplay** lassen sich Fahrhilfen und Kamerabewegung einstellen, unter **Grafik** Baumdetails, interne 3D-Auflösung, Kantenglättung und Bildratenlimit. Auf dem Desktop stehen zusätzlich **Fenstermodus** und **Fensterauflösung** zur Wahl. Beim eingebetteten Spielstart im Godot-Editor gelten die beiden Fensteroptionen für den nächsten Start in einem eigenen Spielfenster. Randloses Vollbild nutzt die Bildschirmauflösung. Beim Zurückwechseln und beim nächsten Start wird die letzte Fenstergröße wiederhergestellt, auch wenn sie am Rahmen geändert wurde. Im Webexport lässt sich bei Browserfreigabe zwischen Browserfenster und Vollbild wechseln. Die Spielfläche folgt der Browsergröße. **Sound** bietet getrennte Pegel für Motor und Turbo sowie eine Klangprobe. Unter **Eingabe** lassen sich die Totzonen für Lenkstick und Pedale sowie die fünf Fahrtasten ändern. Die Pfeiltasten bleiben als zweite Belegung verfügbar. Änderungen wirken sofort und werden gespeichert.

Der Motorraum im Hintergrund ist ein prozedurales Eigenwerk unter der Projektlizenz. Das Bild lässt sich mit `godot --path godot --script ../tools/godot/bake_engine_bay.gd` aus Geometrie, Materialien und Werkstattbeleuchtung neu rendern.

Für einen Godot-Webexport im Editor die zur Engine-Version passenden Exportvorlagen installieren und unter **Projekt → Exportieren → Web** exportieren. Den erzeugten Ordner über einen Webserver bereitstellen.

## Desktop-Pakete bauen

Zum Bauen auf einem Mac Godot 4.7.2 mit den Desktop-Exportvorlagen, Go ab 1.24 und die Xcode Command Line Tools installieren. `python3 tools/release/build.py /pfad/zur/ausgabe` exportiert den aktuellen Commit in einem temporären Projekt. Für eine Folgeversion die Versionsnummer in `godot/release/channel.json` erhöhen und beide ZIPs mit ihren generierten Namen als stabile Release unter dem zugehörigen Tag `vMAJOR.MINOR.PATCH` veröffentlichen.
