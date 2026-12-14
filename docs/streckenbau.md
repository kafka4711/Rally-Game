# Wertungsprüfungen in Godot

Im Hauptmenü öffnet **Streckenauswahl** die Karten mit Fahrbahn, Streckenlänge, Höhenprofil und Start/Ziel. Enter, die Bestätigungstaste am Gamepad oder ein Mausklick wählt die markierte Strecke aus. Nach der Wahl von Wetter, Tageszeit und gegebenenfalls Distanz beginnt die Fahrt mit **Rennen starten**. **Fahren** startet die zuletzt gewählte Strecke. Auf der Schotterpiste und in der Eifel sind 1 bis 99 Runden möglich. Voreingestellt sind drei. Auf den offenen Prüfungen zählt die Zeit vom Startsignal bis zum Überqueren der Ziellinie. Ein Reset setzt das Auto an das letzte gültige Tor, während die Uhr weiterläuft.

![Die Auswahl zeigt Pikes Peak mit Streckenkarte, Landsat-Aufnahme und Höhenprofil.](streckenauswahl.jpg)

## Recherche und Auswahl

| Strecke | Variante und Charakter | Stand |
| --- | --- | --- |
| Maryhill Loops, Washington | Kurzer Asphaltanstieg mit eng aufeinanderfolgenden Kehren auf der Strecke der Oregon Trail Rally. [Etappenführer](https://dirtfish.com/rally/ara/oregon-trail-rally-stage-guide/) | Spielbar, eigener oberer Abschnitt |
| Pikes Peak, Colorado | Klassisches US-Bergrennen mit Einzelstart. Waldanstieg, Kehren über der Baumgrenze und Gipfel auf rund 4.300 m. [Veranstalter](https://ppihc.org/about/) | Spielbar, klassische Schotterfassung |
| Ouninpohja, Finnland | Schnelle Schotterprüfung mit Kuppen. Für einen Nachbau sind genaue Scheitel und Landungen entscheidend. [WRC](https://www.wrc.com/en/news/stage-of-the-year-meet-the-2025-nominees) | Recherchiert |
| Fafe, Portugal | Confurco, ein Asphaltabschnitt und der Sprung bei Pedra Sentada eignen sich als wiedererkennbare Kontrollstellen. [Zuschauerkarte des Veranstalters](https://www.rallydeportugal.pt/content.aspx?eid=15516&menuid=5534) | Recherchiert |
| Col de Turini, Frankreich | Die Monte-Carlo-Prüfung zwischen La Bollène-Vésubie und Moulinet überquert den Pass. Enge Kehren, wechselnder Winterbelag und historische Nachtfahrten prägen die Wahl der Ausgabe. [Streckenbeschreibung](https://acm.mc/engages-parcours-fan-zones-ce-quil-faut-savoir-avant-le-94e-rallye-monte-carlo/), [historische Nachtprüfung](https://acm.mc/archives-rmch/rallye-monte-carlo-historique/fan-experience/videos/) | Recherchiert |

### Maryhill Loops

Der Etappenführer von 2021 nennt für die damalige vollständige Bergprüfung 2,88 Meilen. Für den kurzen Einstieg nutzen wir einen 2.753 m langen Ausschnitt auf der historischen Straße. Die Zeitnahme beginnt bei 45,716433° N, 120,798767° W und endet bei 45,725383° N, 120,806600° W. Das Modell steigt von 266 auf 401 m. Diese beiden Zeitnahmepunkte wurden für das Spiel gewählt. [Maryhill Museum](https://www.maryhillmuseum.org/outside/historic-maryhill-loops-road), [Etappenführer](https://dirtfish.com/rally/ara/oregon-trail-rally-stage-guide/)

Das Straßenregister lässt im oberen Abschnitt Kehren aus. Daher wurde die Mitte der sichtbaren Asphaltfläche im georeferenzierten NAIP-Orthofoto an 128 Punkten von Hand erfasst. Zum Gegenlesen dienen das Luftbild im Rallyeprogramm und Rennfotos für Straßenrand, Bewuchs und Farben. Im Spiel markieren vier Windräder die Hochfläche. Straßenbreite (6,2 m), Bewuchs und Möblierung sind angenähert. [Rallyeprogramm, S. 9](https://di-uploads-pod12.s3.us-east-1.amazonaws.com/wilsonvillesubaru/uploads/2023/05/2023-OTR-PROGRAM-FINAL-32pg-5-9-23-1752-Single-Web.pdf#page=9), [Rennfotos](https://dirtfish.com/rally/ara/the-only-true-asphalt-stage-in-the-whole-ara/)

### Pikes Peak · Klassik

Der Veranstalter nennt 12,42 Meilen (19,99 km) und 156 Kurven. Das Modell misst horizontal 19.679 m bei 2.862 m Start- und 4.295 m Zielhöhe. Der Start liegt beim Fahrerlager bei 38,921883° N, 105,036665° W, das Ziel auf dem Gipfel bei 38,839785° N, 105,044682° W. Kartenauflösung, geglättete Straßenachse, horizontale Messung und angenäherte Zeitnahmepunkte begrenzen den Vergleich. Die Kontrolltore der Spielzeitnahme sind eine eigene Messgröße. [Renndaten](https://ppihc.org/about/), [Übersichtskarten des Veranstalters](https://ppihc.org/wp-content/uploads/2025-Media-Guide.pdf#page=9)

Die durchgehende Mittellinie stammt aus den TIGER/Line-Straßendaten für El Paso und Teller County. Die Liniensegmente wurden am Gipfel verbunden und am Fahrerlager beschnitten. Rund 13 km nach dem Start schneidet die amtliche Linie eine Kehre quer über den Hang ab. Die Ersatzpunkte in `pikes_kehre.csv` folgen der im NAIP-Orthofoto erkennbaren Fahrbahn. Ein Landsat-Bild zeigt das Massiv im größeren Maßstab. Archivfotos dienten als Referenz für den historischen Schotter, den Übergang vom Nadelwald ins offene Felsgelände und die Farbpalette. Die Strecke verbindet den kartierten Straßenverlauf mit dem Belag der Schotterära. Die 8 m Spielbreite und die Ausstattung bilden keine bestimmte Austragung jahrgangsgetreu ab. [Rennhistorie](https://ppihc.org/history/), [Fotos von Bob Jackson](https://manitouspringsheritagecenter.org/bob-jackson-photographs-pikes-peak-hill-climb/), [NASA Landsat](https://svs.gsfc.nasa.gov/2095/)

### Eifel · Mühlenbach

Die 5,20 km lange Runde ist frei entworfen. Die [Bilder der EifelSchleife am Freilinger See](https://www.ahrtal.com/de/touren/eifelschleife-freilinger-see-gemein/tour.html) gaben die Idee für den Feldweg zwischen Getreide und Wald. Für Fachwerk, helle Putzflächen, Fensterläden und dunkle Dächer dienten die [Ortsansichten von Monreal](https://www.eifel.info/en/pois/monreal-die-fachwerkidylle-im-romantischen-elztal) als Orientierung. Alle Modelle und Texturen entstanden im Projekt. Die Fotos sind ausschließlich Sichtreferenzen.

| Abschnitt | Verlauf |
| --- | --- |
| 0–830 m | Schotterweg mit Feldkuppe, Getreide, Pflugfurchen, Weidezäunen und Rundballen |
| 830–1.150 m | Asphalt durch Mühlenbach mit zwei Kurven, Kapelle, Höfen und beidseitigen Bürgersteigen |
| 1.150–1.410 m | Linksbogen und Anstieg auf Schotter |
| 1.410–1.950 m | Mischwald mit mehreren kurzen Richtungswechseln |
| 1.950–2.400 m | Offener Anstieg auf 506 m Spielhöhe |
| 2.400–5.200 m | Südschleife über den Kamm, durch ein zweites Waldstück und über Felder zur Startlinie |

Zum Neubau in der Python-Umgebung aus dem folgenden Abschnitt genügen diese Befehle. Die fertigen Ressourcen sind im Projekt enthalten und das Spiel läuft offline.

```sh
python tools/stages/eifel.py
godot --headless --editor --path godot --import
godot --headless --path godot --script ../tools/godot/check_stages.gd -- --fahren eifel
```

1. In `tools/stages/eifel.py` beschreibt `BENDS` jeden Bogen durch Anfang, Ende und neue Richtung. Die Richtung wechselt entlang eines halben Kosinusbogens. `PROFILE` liefert die Höhen für einen kubischen Spline. Die Südschleife folgt den Stützpunkten in `guides`. Ein kubischer Spline übernimmt die Tangente an beiden Anschlüssen und wird nach Bogenlänge abgetastet. Das zyklische Höhenprofil schließt die 1.040 Abschnitte zu je etwa fünf Metern. Die Startposition ist nur in der Vorschau doppelt enthalten. In den beiden Dorfkurven interpoliert ein kubischer Hermite-Spline die Achse mit ihren Tangenten. Fahrgitter und Bordsteine erhalten dort alle 50 cm einen gemeinsamen Querschnitt. Streckenpunkte, Tore und Geister bleiben im ursprünglichen Raster.
2. Die Fahrbahn ist 5,30 m breit. Das Gelände übernimmt die Randpunkte des Straßenquerschnitts. Die fünf Indexlisten enthalten Gelände, loses Bankett, Schotter, Asphalt und Bürgersteig. Die Ortsgrenzen in `VILLAGE` steuern auch `asphalt_segments` für Reifen, Minikarte und Beifahrer. Der 1,25 m breite Seitenstreifen umfasst Rinne, Bord und Pflaster. Am Bord steigen Gelände und Radkontakt um 12 cm, an Einfahrten um 2 cm.
3. `godot/stages/eifel/countryside.gd` setzt die Modelle nach Entfernung vom Start und seitlichem Abstand zur Achse. Positive Abstände liegen rechts in Fahrtrichtung. `farm.gd` erzeugt die Gebäudeteile und die Hofausstattung. `signs.gd` baut die Tafeln und Piktogramme aus Polygonen. Die Verkehrsschilder dienen der Orientierung. Für die Wertung gelten die Kontrolltore. Die Straße und ihre Objekte verwenden dieselbe Skala von 10,5 Einheiten pro Meter.
4. Der Zufallsstartwert hält die Bepflanzung stabil. Die Nahreihen des Getreides verwenden eine selbst erzeugte Ährentextur. Bei großen Abständen übernimmt der Boden die Farbe der jeweiligen Parzelle. Die Bäume nutzen das bestehende LOD-System. Die Dorflichter leuchten bei Dämmerung und werden in der Entfernung ausgeblendet.
5. Nach Änderungen an den Bögen auch Schildausrichtung, Gebäudeabstände und Hofzufahrten prüfen. Für das Menübild die Spielansicht bei 905 m aus `capture_landscapes.gd` als `godot/stages/eifel.jpg` ablegen. Bei Änderungen des Streckenverlaufs, die alte Geister ungültig machen, eine neue `record_id` vergeben. Der Rundkurs verwendet `eifel_ring`, damit Bestzeiten und Geister der offenen Prüfung getrennt bleiben.

#### Verwitterung der Dorfobjekte

Die [FHWA beschreibt die Alterung von Schildfolien](https://highways.dot.gov/safety/other/visibility/minimum-sign-retroreflectivity-requirements) durch Sonne und Wetter und zeigt [verschmutzte Richtungstafeln](https://highways.dot.gov/safety/rwd/keep-vehicles-road/horizontal-curve/low-cost-treatments-horizontal-curve-safety-2016-4). Als Orientierung für den bodennahen Spritzwasserbereich dient die [Sockeldokumentation von Caparol, Seite 8](https://www.caparol.de/caparol_pim_import/caparol_de/broschueren/pdfs/296113_CAP-24183_BRO_Capatect_Sockel.pdf#page=8).

Die Funktion `weathering()` in `tools/stages/eifel.py` erzeugt die nahtlos wiederholbare Textur `patina.png`. Rot enthält fleckige Verfärbungen, Grün senkrechte Ablaufspuren und Blau einzelne Spritzer. Die Mipmaps beim Import aktiviert lassen, damit feine Punkte in der Ferne ruhig bleiben.

- Bei Schildern trägt UV2 die halben Abmessungen, bei Kreisen nur den Radius und bei Dreiecken zwei Nullen. Der Shader berechnet daraus den Abstand zu Rand und Unterkante. Die Platzierung verschiebt die Maske für jedes Schild. Die Beschriftung übernimmt das Szenenlicht und bleibt lesbar.
- Gebäude, Mauern, Zäune, Laternen und Schilderpfosten erhalten eine gemeinsame Spritzwasserzone in den unteren rund 30 Zentimetern mit vereinzelten Spritzern darüber. Der lokale Ursprung der Modelle muss dafür auf Bodenhöhe liegen. Die Alterung ist statisch und benötigt keine Aktualisierung pro Bild.

## Werkzeug und Quelldaten der US-Prüfungen

Die fertigen Godot-Ressourcen liegen unter `godot/stages/`. Python wird nur zum Erzeugen dieser Dateien gebraucht. Beide Straßenachsen liegen als lesbarer CSV im Repository. Für einen erneuten Bau reichen die zwei Höhenraster und die mitgelieferten CSV- und JSON-Dateien. Die verwendeten USGS-Raster haben eine Auflösung von einer Bogensekunde (rund 30 m), NAD83-Lagebezug und Höhenwerte in Metern. Die Straße wird alle fünf Meter abgetastet. Einzelne Bodenwellen, historische Querneigungen und Sprungkuppen lassen sich aus einem solchen Raster nur begrenzt ableiten. [USGS 3DEP](https://www.usgs.gov/3d-elevation-program)

Im Projektverzeichnis, getestet mit Python 3.9 und Godot 4.7.2:

```sh
python3 -m venv /tmp/rallye-strecken
. /tmp/rallye-strecken/bin/activate
python -m pip install -r tools/stages/requirements.txt
curl -fL 'https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/n46w121/USGS_1_n46w121.tif' -o /tmp/maryhill.tif
curl -fL 'https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/n39w106/USGS_1_n39w106.tif' -o /tmp/pikes.tif
python tools/stages/build.py maryhill /tmp/maryhill.tif
python tools/stages/build.py pikes_peak /tmp/pikes.tif
godot --headless --editor --path godot --import
```

Die USGS-Links liefern die jeweils aktuelle Kachel. SHA-256 der verwendeten Dateien vom 11. Dezember 2026:

| Datei | SHA-256 |
| --- | --- |
| n46w121 (Maryhill) | `381c387d279478b15711cfb503c92952bb8a48fd9272d66a4cb503ffee8d20a8` |
| n39w106 (Pikes Peak) | `07642987ebac3a57193be0e77b083ed2be116b76f8eaebebaad04e2aa4a183ae` |

Für eine erneute Extraktion der Pikes-Peak-Mittellinie die Dateien [El Paso](https://www2.census.gov/geo/tiger/TIGER2024/ROADS/tl_2024_08041_roads.zip) und [Teller](https://www2.census.gov/geo/tiger/TIGER2024/ROADS/tl_2024_08119_roads.zip) herunterladen und `python tools/stages/extract_pikes.py /pfad/tl_2024_08041_roads.zip /pfad/tl_2024_08119_roads.zip` aufrufen. Das Skript folgt festen LINEARIDs, prüft die Anschlussknoten und setzt die von Hand erfasste Kehre zwischen zwei bekannte Punkte.

Für das Orthofoto den Vorgang `exportImage` mit `bboxSR=4326`, `imageSR=4326`, `adjustAspectRatio=false`, `format=jpg` und `f=image` verwenden. Die Koordinaten stehen in der Reihenfolge West, Süd, Ost, Nord. [USGS-NAIP-Bilddienst](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage)

| Ausschnitt | bbox | Pixel |
| --- | --- | --- |
| Maryhill, Mittellinie und Menübild | -120.824,45.714,-120.794,45.733 | 1800 × 1140 |
| Pikes Peak, korrigierte Kehre | -105.075,38.861,-105.063,38.870 | 1440 × 1080 |

## Landschaft, Luftbildfarben und Bildkontrolle

Der Nahbereich nutzt Bodenproben für Granitsplitt, Trockenrasen und Waldboden. Relief und Farbe entstehen aus denselben Körnern und Halmen. Die Pflanzentextur enthält einzeln gezeichnete Halme, Samenstände und verzweigte Sträucher. Beim Streckenbau verteilt Godot diese Pflanzen in Gruppen, legt im Hochgebirge Geröllfelder an und lässt die Nadelwaldgruppen zur Baumgrenze hin auslaufen. Ein eigener Geländering aus dem Höhenraster ergänzt die Fernsicht. Der Ring endet spätestens zehn Kilometer außerhalb des Fahrgeländes oder am Rand der verfügbaren Kachel.

Für Maryhill und Pikes Peak enthält das Spiel eine zusätzliche, verkleinerte NAIP-Farbkarte (USDA, Public Domain in den USA). Der Ausschnitt deckt das metrische Fahrgelände ab. Bei der Aufbereitung erhält ein 24 m breiter Korridor um die Mittellinie seine Farbe vom angrenzenden Hang. So scheint die fotografierte moderne Straße an den Kurven der historischen Variante weniger durch. Die Aufbereitung läuft ausschließlich beim Bauen. [USGS-Bilddienst](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer), [Datenrechte](https://catalog.data.gov/dataset/national-agriculture-imagery-program-naip-imagery)

Die Werkzeuge laufen in derselben Python-Umgebung wie der Streckenkonverter. Der erste Aufruf von `land_cover.py` gibt die vollständige Downloadadresse mit Ausschnitt und Pixelmaßen aus. Das JPEG unter dem angegebenen lokalen Dateinamen speichern und den zweiten Aufruf ausführen.

```sh
python tools/stages/land_cover.py maryhill
python tools/stages/land_cover.py maryhill /tmp/maryhill-naip.jpg
python tools/stages/land_cover.py pikes_peak
python tools/stages/land_cover.py pikes_peak /tmp/pikes-naip.jpg
python tools/stages/bake_landscape.py
python tools/stages/bake_foliage.py
godot --headless --editor --path godot --import
godot --path godot --script ../tools/godot/capture_landscapes.gd -- /tmp/rallye-fotos
```

Der Fotolauf startet die Spielszene und nimmt sieben feste Positionen mit der Verfolgerkamera auf. Für visuelle Änderungen den Befehl vor und nach jedem Durchgang mit getrennten Zielverzeichnissen ausführen. In der Gesamtansicht lassen sich Horizont, Baumgrenze und erkennbare Fahrspur vergleichen. In Originalgröße fallen Wiederholungen, kantige Pflanzensilhouetten oder flimmernde Körnung auf. Die Aufnahmen zeigen das Spiel mit ausgeblendetem HUD. [Vorher-Nachher-Vergleich](landschaft-vergleich.jpg)

## Eine weitere Prüfung hinzufügen

1. **Ausgabe und Abschnitt festlegen.** Veranstalterkarte und Streckenbuch für Fahrtrichtung, Zeitkontrollen und Vergleichslänge sichern. Datiertes Rennmaterial für Oberfläche, Fahrbahnbreite, Vegetation und markante Stellen heranziehen. Jahr, Ausschnitt, Datenrechte und Abweichungen hier festhalten. Fotos aus Archiven dienen als Sichtreferenz. Für mitgelieferte Daten die Weiterverwendung prüfen.
2. **Mittellinie erfassen.** Unter `tools/stages/sources/<id>.csv` je Zeile `lon,lat` in Dezimalgrad (WGS84), vom Start bis zum Ziel. Ein- und Ausfahrten enger Kehren mit mehreren Punkten belegen. Die Linie in einem GIS über ein georeferenziertes Orthofoto legen. Abzweige, benachbarte Serpentinen und Zeitkontrollen einzeln prüfen. Für eine andere Richtung oder Streckenvariante eine eigene dauerhafte ID vergeben, damit Rekorde und Geister zugeordnet bleiben.
3. **Höhen und Umgebung bestimmen.** Ein georeferenziertes GeoTIFF in Metern beschaffen, das die gesamte Linie samt Geländerand umfasst. Kacheln ggf. vorab mosaikieren. Für kurze Wellen oder Sprünge hochaufgelöste Geländedaten bevorzugen. In `tools/stages/sources/<id>.json` eine der mitgelieferten Beschreibungen kopieren. `surface` unterstützt `asphalt` oder `gravel`, `biome` unterstützt `steppe` oder `alpine`. `road_width`, `grid_m`, `margin_m` und `profile_sigma_m` stehen in Metern. `seed` stabilisiert den Bewuchs. `landmarks` enthält aktuell Windräder als `["wind", lon, lat]`.
4. **Ressourcen bauen.** `python tools/stages/build.py <id> /pfad/hoehen.tif` erzeugt Beschreibung/Profil und `<id>_mesh.json`. Der Konverter projiziert die Linie in ein lokales metrisches System (Ost = +X, Süd = +Z), glättet die Lage leicht und tastet das Höhenraster bilinear ab. Die Profilglättung ist separat einstellbar. Fahrbahn, Bankett und Gelände teilen Kanten und bilden ein Dreiecksnetz. Die Physik interpoliert auf denselben Dreiecken wie die Darstellung. Je 30 m Vor- und Auslauf liegen außerhalb der Wertungsdistanz.
5. **Im Menü veröffentlichen.** Die neue Beschreibungsdatei in `STAGES` in `godot/stages/catalog.gd` aufnehmen. Optional ein freigegebenes Foto als `godot/stages/<id>.jpg` speichern und `photo_credit` vor dem Bau in die Quellbeschreibung eintragen. Das Menü zeigt Karte, Höhenprofil und Kennzahlen aus den berechneten Daten. In Godot entsprechen 10,5 Welteinheiten einem Meter.
6. **Prüfen und einchecken.** Lage und Höhe an Start, Ziel und markanten Kurven mit unabhängigen Quellen vergleichen. Im Spiel die engste Kehre, Fahrbahnrand, Rücksetzen, Zielfahrt, Ergebnis und Wiederladen der Bestzeit prüfen. Auswahl, Fahrtrichtung und Rekordtrennung werden automatisch geprüft. Für eine neue Variante die Datenfälle im Streckentest ergänzen. Quelldateien, Generatoränderungen und erzeugte Ressourcen zusammen einchecken.

```sh
godot --headless --path godot --script ../tools/godot/check_stages.gd
godot --headless --path godot --script ../tools/godot/check_stages.gd -- --fahren maryhill
godot --headless --path godot --script ../tools/godot/check_stages.gd -- --fahren pikes_peak
```

Die Fahrprüfung lenkt und beschleunigt ein Gruppe-B-Auto über die regulären Eingaben. Sie endet am Ergebnisbildschirm und meldet das nächste erwartete Tor, falls das Fahrzeug stecken bleibt. Die Prüffahrten dienen der Befahrbarkeit. Als Referenz für historische Rennzeiten sind sie ungeeignet.
