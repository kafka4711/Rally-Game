# Technik und Werkzeuge

Alle Befehle gehen vom Stammverzeichnis des Repositorys aus.

## Grafikpipeline und Farbabstimmung

Auf dem Desktop rendert Godot 4.7.2 mit Forward+. Temporale Kantenglättung (TAA) beruhigt feine Konturen während der Fahrt. SSAO betont den Kontakt zwischen Fahrzeug, Bühne und Boden. Screen-Space-Reflexionen ergänzen die Spiegelungen auf Lack und Metall. Bloom lässt helle Lichtquellen leicht überstrahlen. Auf der Strecke ergänzt dünner volumetrischer Nebel den Tiefennebel in der Ferne. Der Webexport und die Mobilkonfiguration nutzen Compatibility mit 2× MSAA. [Dieselben Kamerapositionen in beiden Renderern](forward-plus.jpg)

Die LUT verstärkt vor allem gedeckte Farbtöne und erhöht den Mitteltonkontrast leicht. Grau bleibt neutral. Die Farbanpassung erfolgt nach dem Tonemapping der 3D-Szene. HUD und Menüs liegen darüber. Das RGB-Raster mit 33 × 33 × 33 Einträgen ist als verlustfreie Texture3D eingebunden und lässt sich mit `python tools/godot/bake_color_lut.py` (Pillow) neu erzeugen. [Vergleichsbilder aus dem Spiel](farbabstimmung.jpg)

Das indirekte Werkstattlicht ist mit drei Lichtreflexionen vorberechnet. Boden, Decke, Wände und Bühnenbleche haben eigene UV2-Koordinaten für den Lichtatlas. Lichtproben entlang der Bühne beleuchten das Fahrzeug beim Wechsel. Direkte Beleuchtung und lokale Reflexionssonde bleiben dynamisch.

Nach einem Umbau erzeugt `godot --path godot --script ../tools/godot/bake_workshop_gi.gd` die temporäre Szene `res://workshop/gi_backszene.tscn`. Im Godot-Editor diese Szene öffnen, den Knoten **Raumlicht** auswählen und **Lightmaps backen** anklicken. Das Spiel lädt den aktualisierten Atlas aus `workshop/raumlicht.exr` und die Flächenzuordnung und Lichtproben aus `workshop/raumlicht.lmbake`. Beide Dateien gehören mit den Import-Einstellungen ins Repository.

Schotter, Asphalt und Bankett lesen Normalen und Parallax-Höhen aus demselben prozeduralen Relief. [Fahraussichten der drei Strecken](landschaft-vergleich.jpg)

Beim Wechsel zwischen Rennen, Garage und Hauptmenü schließt sich eine siebenblättrige Iris. In der Garage öffnet sie sich für die Kamerafahrt zur Hebebühne. [Garageneinfahrt ansehen](garageneinfahrt.webp)

<a id="abenddaemmerung"></a>
### Abenddämmerung

| Maryhill Loops | Pikes Peak oberhalb der Baumgrenze |
| --- | --- |
| [![Die Scheinwerfer des Kompaktwagens treffen in der Linkskurve auf das hohe Gras am rechten Rand.](spielbilder/abendkurve.jpg)](spielbilder/abendkurve.jpg) | [![Streiflicht auf Schotter, Geröll und Leitpfosten auf der Passstraße.](spielbilder/abendpass.jpg)](spielbilder/abendpass.jpg) |

Die Streckenauswahl speichert die Tageszeit als `rennen/daemmerung`. Fehlt der Wert in einem älteren Spielstand, startet der Wagen am Tag. [Twilight](../godot/rendering/twilight.gd) merkt sich die Tageswerte von Rennen und Menüfilm getrennt. Beim Umschalten ändern sich Sonnenstand, Himmelsfarben, Umgebungslicht, Nebel und die Beleuchtung beider Staubeffekte. Die Grafikprofile bestimmen weiterhin, ob Bloom und volumetrischer Nebel aktiv sind. Die Garage verwendet ihre eigene Lichtstimmung.

Pro Auto sitzen zwei [SpotLight3D](https://docs.godotengine.org/en/stable/classes/class_spotlight3d.html) an den aus den Modellen abgelesenen Leuchtenpositionen. Die Lichtquellen folgen der interpolierten Fahrzeugpose einschließlich Nick- und Wankwinkel. Jede Seite wirft einen eigenen Schatten. Auch bei mehreren Zusatzscheinwerfern bleiben es zwei Lichtquellen. Die sichtbaren Linsen leuchten gemeinsam, und die roten Leuchten reagieren auf den Bremsdruck der Simulation. Der Geist erzeugt kein zusätzliches Licht.

Als optische Referenz dient die [asymmetrische Abblendlichtverteilung für Rechtsverkehr von HELLA, Seite 4](https://www.hella.com/resources-soe/assets/documents_global/2170_KI_LED_combination_headlamp_C240_HELLA_EN.pdf#page=4). Die Projektionsmaske ist eine eigene prozedurale Arbeit des Rallye-3D-Projekts unter den Lizenzbedingungen des Projektcodes. Der [Generator](../tools/godot/bake_headlight.gd) kombiniert einen hellen Kern unterhalb der Horizontlinie mit breiterem Nahlicht und hebt die Lichtgrenze zum rechten Bankett an. Die Reichweitengrenze von 85 Metern, die Intensitäten und die Streuung sind für das Spiel abgestimmt. Es liegen keine photometrischen Messdaten der Fahrzeuge zugrunde.

[Godots Lichtprojektoren](https://docs.godotengine.org/en/stable/classes/class_light3d.html#class-light3d-property-light-projector) benötigen Schatten und stehen in Compatibility nicht zur Verfügung. Dort leuchten zwei schmalere, nach unten geneigte Strahler mit Schatten. In Forward+ streut bei hohen Lichteffekten [volumetrischer Nebel](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html) das Licht. Eine geringere zeitliche Gewichtung begrenzt das Nachziehen bei schnellen Richtungswechseln.

Auf einem Apple M5 Pro mit Metal und Forward+ bei 1280 × 720 stieg die mediane Bildzeit im Profil Hoch von 14,67 ms am Tag auf 16,85 ms bei Dämmerung. Im Profil Leistung waren es 4,87 und 5,85 ms. Die Werte stammen aus je einer automatisierten Fahrt mit 70 Bildern zum Aufwärmen und 260 gemessenen Bildern. Zum Wiederholen beim [Grafikbenchmark](../tools/godot/benchmark_graphics.gd) nach dem Profil optional `--daemmerung` angeben.

Der erste Test prüft Auswahl, Spielstand, Fahrzeugwechsel und die Rückkehr zum Tag. Der zweite vergleicht Helligkeiten auf einer Messwand und auf der Straße mit und ohne Pfosten. Er braucht ein Grafikfenster. Der letzte Befehl erzeugt die bereits mitgelieferte Maske bei Bedarf neu.

```sh
godot --headless --path godot --script ../tools/godot/check_twilight.gd
godot --path godot --script ../tools/godot/check_headlights.gd
godot --path godot --rendering-method gl_compatibility --script ../tools/godot/check_headlights.gd
godot --headless --path godot --script ../tools/godot/bake_headlight.gd
```

### Wald und Fernansichten

Fichten bilden lange, tief ansetzende Astquirle. Kiefern tragen eine höhere, offene Krone und an den Birken hängen feine Reiser herab. Der [Baumgenerator](../godot/landscape/canopy.gd) baut Stamm, Äste und Zweige aus einem festen Startwert. Die Normalen folgen der Wölbung der Zweigbüschel. Innen liegende Blätter sind dunkler, von hinten beleuchtete Ränder lassen Licht durch. Das orientiert sich an [SpeedTree zur Beleuchtung von Laub](https://docs.unity.com/en-us/speedtree-modeler/10/lighting-leaves-and-fronds).

Für Forward+ und Compatibility verwenden wir [mehrere vorgerenderte Blickwinkel](https://docs.unity.com/en-us/engine/6000.5/script-reference/unityengine/billboardasset) und einen [stufenlosen Detailwechsel](https://docs.unity.com/en-us/speedtree-runtime-sdk/10/level-of-detail). Der Beginn des Übergangs lässt sich zwischen 36 und 168 m einstellen. Über die folgenden 24 m verteilen komplementäre Pixelmasken die Bildanteile auf das Modell und die Fernansicht. Eine zweite Maske mischt beim Vorbeifahren die benachbarten Blickwinkel. Pro Art enthält der Atlas oben acht Ansichten ohne direkte Beleuchtung und unten die zugehörigen Normalen. Der Shader dreht diese Normalen zur Kamera und berechnet die Beleuchtung im Spiel. Stamm und Fernansicht wiegen sich im gleichen Takt.

Die Texturen liegen fertig im Repository. Nach Änderungen am Generator erzeugen diese Befehle zuerst das Zweigblatt und anschließend die drei Atlanten. Der dritte Schritt benötigt ein Grafikfenster mit Forward+.

```sh
godot --headless --path godot --script ../tools/godot/bake_sprays.gd
godot --headless --path godot --import
godot --path godot --script ../tools/godot/bake_forest_lod.gd
godot --headless --path godot --import
```

### Kontaktschatten und Wiesen am Streckenrand

Die Aufnahmen zeigen denselben Fotopunkt auf dem Waldrundkurs in Godot 4.7.2 mit Forward+ und Metal. In den ersten beiden Zeilen ist links der vorige Grafikstand zu sehen. Für die letzte Zeile wurde im aktuellen Spiel die Geröllgeometrie zusammen mit dem Compute-Kontaktschatten aus- und wieder eingeblendet.

| Ansicht | Vorher oder ausgeschaltet | Aktueller Stand |
| --- | --- | --- |
| Fahrkamera | [![Fahransicht mit locker bewachsenem Rand](spielbilder/fahransicht-vorher.jpg)](spielbilder/fahransicht-vorher.jpg) | [![Fahransicht mit Gras und geometrischem Schotter](spielbilder/fahransicht-grasteppich.jpg)](spielbilder/fahransicht-grasteppich.jpg) |
| Wiese am Leitpfosten | [![Einzelne Grasbüschel mit sichtbarem Boden](spielbilder/bankett-nachher.jpg)](spielbilder/bankett-nachher.jpg) | [![Zusammenhängende Grasdecke am selben Leitpfosten](spielbilder/grasteppich.jpg)](spielbilder/grasteppich.jpg) |
| Bodenkamera auf der Piste | [![Freiliegende Textur der Piste](spielbilder/geroell-aus.jpg)](spielbilder/geroell-aus.jpg) | [![Facettierte Bruchsteine auf dem Feinmaterial](spielbilder/geroell.jpg)](spielbilder/geroell.jpg) |

**Gerichtete Kontaktschatten.** In Rennen und Menüfilm verfolgt ein eigener Compute-Shader den Sonnenstrahl bis zu 48 Bildpunkte durch die Kameratiefe. In jeder 8 × 8 Pixel großen Arbeitsgruppe laden die Threads gemeinsam einen zur Sonne ausgerichteten Streifen in den lokalen GPU-Speicher. Zwischen benachbarten Tiefenproben wird nur innerhalb derselben Oberfläche interpoliert. Auf den ersten vier Bildpunkten kann ein einzelner Treffer einen harten Kontaktschatten erzeugen. Danach glätten vier versetzt aufgebaute Probengruppen den Schatten. Das übernimmt Bends Prinzip der gemeinsam gelesenen Tiefenwerte und der unterschiedlich gewichteten Kontakte. Die Aufteilung in Kacheln und die Integration in Godots HDR-Compositor sind projektspezifisch. [Bend Studio, Vortrag und Referenzcode](https://www.bendstudio.com/blog/inside-bend-screen-space-shadows/) · [Godot, Compositor-Effekte](https://docs.godotengine.org/en/stable/tutorials/rendering/compositor.html)

Der Strahl wächst mit der Kameradistanz von 1,2 auf höchstens 5,5 m. Ein Auslauf am Bildrand und eine Prüfung der Oberflächenneigung begrenzen falsche Treffer. Die regulären Sonnen-Schattenkarten erfassen auch verdeckte und außerhalb des Bildes liegende Objekte. Im Standardmodus wird vor Glas und Staub abgedunkelt. Bei MSAA erfolgt die Multiplikation nach dem abschließenden Auflösen des Farbpuffers und kann dann auch überlagernde transparente Pixel abdunkeln. Die Werkstatt behält den kurzen Fragmentdurchgang für ihr Fensterlicht. Im Compatibility-Renderer werfen die Meshes reguläre Schattenkartenschatten.

**Geröll.** Beim Laden bestimmt das Spiel die freiliegenden Dreiecke von Schotter und Bankett. Eine MultiMesh-Instanz beschreibt eine Dreiecksfläche und einen Startwert für jeweils 20 Steine. Der Vertexshader erzeugt daraus die Position, Ausrichtung, Abmessungen und mineralische Färbung jedes Brockens. In Tiefen-, Schattenkarten- und Farbdurchgang entstehen dieselben geschlossenen Formen. Die Streuung ergibt im Mittel 17 Steine pro Quadratmeter auf Schotter und 25 am Bankett. Maryhills Asphalt bleibt frei. Ab 26 m schrumpft das Geröll allmählich ins Feinmaterial, bei 48 m endet die Geometrie. Die 18-m-Zellen werden getrennt ausgeblendet. Der Kleinschotter ist rein visuell.

**Bodenmaterialien.** Schotter, Asphalt und Bankett nutzen kachelbare Datenkarten mit Höhe in Rot, Rauheit in Grün und kleinräumiger Verdeckung in Blau. Die Mulden werden aus Höhenunterschieden in vier Richtungen bestimmt. Die Streckenmaterialien lesen die Karten mit Mipmaps und anisotroper Filterung. Auf dem Waldrundkurs und im Menüfilm liegen Straße, Bankett und Wiese auf einem gemeinsamen Geländegitter. Am Rundkurs folgt dieses Gitter den Höhen der Fahrphysik. Der seitliche Abstand zur Strecke steuert die Materialmischung. Weltfestes Rauschen bricht den Rand auf. Geröll sitzt auf denselben Dreiecken. In Maryhill und am Pikes Peak teilen sich Fahrbahn und Hang ihre Randpunkte und blenden über dasselbe Bankettmaterial ineinander. Nach Änderungen an den Quellmaterialien erzeugt `godot --headless --path godot --script ../tools/godot/bake_ground_contact.gd` die drei Texturen neu.

**GPU-Gras.** Ein wiederverwendetes Halmgitter speichert Wurzeln, Wuchsrichtungen und Blattlängen. Beim Streckenaufbau richtet das Spiel jeden Horst an der Geländeneigung aus. Im Vertexshader durchlaufen die Halme einen Kreisbogen. Gemeinsame Böen ziehen in Weltkoordinaten über benachbarte Zellen, während Halmspitzen einzeln flattern. Die längsten Stängel tragen kleine Ähren. In Maryhill ist das Gras trockener, am Pikes Peak dünnt es bis auf 3.540 m Spielhöhe aus. Auf der Fahrt drücken Wagen und kurzer Nachlauf die Halme zur Seite. Mit wachsendem Abstand richten sie sich wieder auf. Die Vorbilder für räumlich zusammenhängenden Wind, einzeln geformte Halme und eine begrenzte Sichtweite waren diese beiden Veröffentlichungen. [NVIDIA GPU Gems, Rendering Countless Blades of Waving Grass](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-7-rendering-countless-blades-waving-grass) · [GDC, Procedural Grass in Ghost of Tsushima](https://www.youtube.com/watch?v=Ibe1JBF5i5Y)

Ein Halmfeld enthält 81 versetzt angeordnete Horste mit jeweils 13 bis 18 Halmen. Die Felder überlappen sich am Bankett. Kurze Blätter benötigen ein Dreieck, lange Blätter im Nahbereich drei. Zwischen 25 und 66 m geht die Fläche allmählich auf ein zweites Gitter mit zwei breiteren Halmen pro Horst über. Die Breite ändert sich je nach Abstand und Wurzelposition. So bleibt die Höhe der Wiese beim Übergang erhalten. Das Prinzip, abnehmende Dichte mit Blattbreite auszugleichen, beschreibt [AMD GPUOpen](https://gpuopen.com/learn/mesh_shaders/mesh_shaders-procedural_grass_rendering/). In Godot genügen dafür MultiMeshes und ein Vertexshader.

Die zweite Stufe wirft keine eigenen Schatten. Sie dünnt zwischen 94 und 198 m aus. Seitlich setzt ein lockerer Saum den Bewuchs bis rund 49 m neben dem Fahrbahnrand fort. Hangneigung, Höhenlage und fleckige Bodenfarben bestimmen die weiter entfernte Wiese. Der Renderer schaltet ganze 14-m-Zellen erst ab, wenn der letzte Halm verschwunden ist. Der Schalter für 3D-Gras gilt für beide Stufen.

[Vergleich mit Version 0.2.0 am Pikes Peak und in Maryhill](spielbilder/wald-und-wiesen.jpg). Der Grastest prüft die Silhouette bei gleicher orthogonaler Projektion aus 35, 50, 63, 75, 105, 145 und 215 m Entfernung. In Forward+ und Compatibility bleiben bis zum Messpunkt bei 145 m Halme sichtbar. Bei 215 m ist das Feld vollständig ausgeblendet. In einer automatisierten Fahrt auf der Schotterpiste mit 70 Bildern Vorlauf und 260 Messbildern stieg die mediane Bildzeit von 11,0 auf 14,6 ms (Apple M5 Pro, Forward+, 1280 × 720, VSync aus). Die Messung umfasst die gesamte Szene einschließlich der neuen Bäume.

**Bildprüfung.** Auf dem M5 Pro bei 1280 × 720, fester Fahrkamera und ausgeschaltetem VSync lag die mediane Zeit zwischen gerenderten Bildern bei 6,25 ms im vorherigen Stand und 10,16 ms mit dichter Wiese, Geröll und Compute-Schatten. Am Bankett waren es 5,84 und 9,12 ms. Gemessen wurden jeweils 70 Bilder nach dem Aufwärmen. Es handelt sich um die gesamte Bildzeit an diesen Fotopunkten.

Der Schattentest dreht das Licht bei ausgeschalteten Schattenkarten. Der Grastest prüft, ob die Halme unter dem Fahrzeug nachgeben und sich wieder aufrichten. Der Gerölltest bestimmt zuerst die Steinsilhouette und zählt dann ausschließlich verdunkelte Bodenpixel außerhalb dieser Silhouette. Er prüft die Beiträge der beiden Schattenverfahren getrennt.

```sh
godot --path godot --windowed --script ../tools/godot/check_contact_shadows.gd
godot --path godot --windowed --script ../tools/godot/check_meadow.gd
godot --path godot --windowed --script ../tools/godot/check_scree.gd
godot --path godot --windowed --script ../tools/godot/check_scree.gd -- --msaa
godot --path godot --windowed --rendering-method gl_compatibility --script ../tools/godot/check_scree.gd
```

### Grafikprofile

Im Hauptmenü und in der Rennpause steht das **Grafikprofil** ganz oben unter **Einstellungen → Grafik**. Die Auswahl wirkt sofort. Beim Wechsel bleiben Fenstergröße, Fenstermodus und Bildratenlimit erhalten. Eine abweichende Kombination zeigt das Menü als **Individuell** an. Das Spiel speichert die einzelnen Regler und übernimmt vorhandene Einstellungen auch aus älteren Spielständen.

![Das Profil Leistung mit den Reglern für 3D-Auflösung, Grasdichte und Sichtweite](spielbilder/grafikprofile.jpg)

| Einstellung | Leistung | Ausgewogen | Hoch |
|---|---:|---:|---:|
| Interne 3D-Auflösung | 70 % | 90 % | 100 % |
| Kantenglättung | Aus | Standard | Standard |
| Grasdichte | 25 % | 50 % | 100 % |
| Gras sichtbar bis | 72 m | 126 m | 198 m |
| Grasschatten | Aus | Aus | An |
| Detaillierte Bäume bis | 36 m | 48 m | 72 m |
| Wald sichtbar bis | 250 m | 450 m | 850 m |
| Lichteffekte in Forward+ | Niedrig | Mittel | Hoch |
| Screen-Space-Schatten in Forward+ | Aus | Aus | An |
| Staubschatten | Aus | An | An |
| Bildzeit im Median | 4,84 ms | 7,85 ms | 14,65 ms |
| 90. Perzentil der Bildzeit | 5,11 ms | 8,11 ms | 15,54 ms |

Alle drei Profile zeigen 3D-Gras. Bei geringerer Dichte enthalten die gemeinsam genutzten Gitter beider Stufen weniger Halme. Die verbleibenden Halme behalten ihre Position und werden etwas breiter. Kürzere Sichtweiten verschieben die Übergänge und die Abschaltentfernung der zugehörigen Zellen gemeinsam. Der Wald blendet im letzten Fünftel der eingestellten Reichweite aus. Alle Baumkollisionen bleiben erhalten.

Bei mittleren Lichteffekten bleiben Umgebungsverdeckung und Bloom aktiv. Die hohe Stufe ergänzt Screen-Space-Reflexionen und im Freien volumetrischen Nebel. Die niedrige Stufe spart alle vier Effekte ein. Der gewöhnliche Tiefennebel bleibt erhalten.

Die Messfahrt auf der Schotterpiste beschleunigt und zieht in der Kurve die Handbremse. Godot 4.7.2 mit Forward+ und Metal auf einem Apple M5 Pro, Fenster 1280 × 720, VSync aus. Pro Profil wurden nach 70 Bildern Vorlauf 260 Bildzeiten erfasst. Die Werte hängen von Gerät und Szene ab. Für einen eigenen Vergleich die drei Läufe nacheinander starten.

```sh
godot --path godot --audio-driver Dummy --script ../tools/godot/benchmark_graphics.gd -- Leistung
godot --path godot --audio-driver Dummy --script ../tools/godot/benchmark_graphics.gd -- Ausgewogen
godot --path godot --audio-driver Dummy --script ../tools/godot/benchmark_graphics.gd -- Hoch
```

### Bildzeiten bei Niederschlag

Auf demselben Rechner und derselben Messfahrt mit **Hoch** bei 1280 × 720 ergaben sich folgende Werte. Die FPS sind die Anzahl der gezeichneten Bilder geteilt durch die gesamte Messzeit. Für 60 FPS darf ein Bild im Mittel 16,67 ms dauern.

| Wetter | Vor der Optimierung | Danach | 90. Perzentil danach |
| --- | ---: | ---: | ---: |
| Regen am Tag | 48,5 FPS | 74,6 FPS | 14,72 ms |
| Schnee am Tag | 38,0 FPS | 73,3 FPS | 14,67 ms |
| Regen bei Dämmerung | – | 65,1 FPS | 16,52 ms |
| Schnee bei Dämmerung | – | 64,1 FPS | 16,62 ms |

Bei Schnee in der Dämmerung brauchten 18 der 260 Bilder länger als 16,67 ms. Andere Kameras, Bildschirmgrößen und Strecken können abweichen. Für die Wiederholung dem Benchmark hinter `Hoch` die Option `--regen` oder `--schnee` und bei Bedarf `--daemmerung` mitgeben.

Die Sprühfahne verwendet pro Ausstoß zwei weich auslaufende Achtecke mit höherer Deckkraft anstelle von 14 großen überlappenden Flächen. Alle 46 Tropfen und Klumpen bleiben erhalten. Bei bedecktem Himmel reichen die beiden Sonnenkaskaden bis 70 m. In der Dämmerung deckt eine Schattenkarte der tief stehenden Sonne die nächsten 42 m ab. Beide Scheinwerfer behalten ihre eigenen Schattenkarten mit 85 m Reichweite. Unter der geschlossenen Schneedecke entfällt die aufwendige Mischung der Bodenmaterialien. An Steilhängen bleiben Fels und Boden sichtbar.

### Reifenstaub und Grafikoptionen

Unter **Einstellungen → Grafik** lässt sich das dichte 3D-Gras einschließlich seiner Schatten während der Fahrtpause abschalten. In Forward+ gibt es einen eigenen Schalter für die Screen-Space-Schatten. Die Einstellungen gelten sofort und werden beim nächsten Start geladen.

Jedes belastete Rad liefert die Geschwindigkeit, mit der sein Profil längs und quer über den Boden gleitet. Auf Schotter entsteht bereits beim Rollen etwas Staub. Durchdrehende oder seitlich rutschende Räder werfen mehr Material aus und ziehen Spuren. Grobes Material fällt rasch zurück, während Feinstaub dem Wind folgt. Auf Asphalt bildet sich erst bei anhaltendem Schlupf Reifenrauch. Beim Springen reißt die Spur ab.

Vier prozedurale Staubwirbel mit je acht Phasen sind als Dichte- und Normalenatlas vorberechnet. Die GPU übernimmt Bewegung, Bildüberblendung, Lichtstreuung und weiche Übergänge zu Boden und Karosserie. Menüfilm und Rennen verwenden dasselbe System mit maximal 640 Partikeln und 4.000 Spursegmenten. Der Atlas lässt sich mit `godot --headless --path godot --script ../tools/godot/bake_dust_volume.gd` erneut backen. `check_tire_plumes.gd` prüft unter anderem Frontantrieb, Allradantrieb, Handbremse und Entlasten eines Rads.

| Staub im Drift auf dem Waldrundkurs | Bankett bei abgeschaltetem 3D-Gras |
| --- | --- |
| [![Eine Gruppe-B-Rallye mit Staubfahne in der Schotterkurve](spielbilder/reifenstaub.jpg)](spielbilder/reifenstaub.jpg) | [![Blick über Wiese und Schotter auf der Höhe eines Leitpfostens](spielbilder/fahrbahnrand.jpg)](spielbilder/fahrbahnrand.jpg) |

Auf dem M5 Pro mit Metal und Forward+ bei 1280 × 720 ohne VSync dauerte ein Bild am festen Fotopunkt mit beiden Effekten im Median 9,58 ms und mit beiden abgeschaltet 5,92 ms (je 70 Bilder). Bei einer reproduzierten Fahrt mit Beschleunigung und Handbremse lagen die Medianwerte mit allen Effekten vor dem Umbau bei 10,48 ms und danach bei 10,44 ms. Das 90. Perzentil lag bei 10,83 bzw. 10,78 ms (je 260 Bilder).

### Menüfahrt, Staubfahne und Spurrelief

Die Filmkamera richtet ihren Ausleger an einem zwölf Meter langen Abschnitt der Kehre aus. Eine kritisch gedämpfte Feder führt ihn um den Wagen. Wagen und Ausleger werden im gleichen festen Simulationstakt fortgeschrieben und zwischen den Schritten gemeinsam interpoliert. Über 6.400 Bilder bei 60 Hz sank die maximale horizontale Schwenkgeschwindigkeit von 23,2 auf 9,9 Grad pro Sekunde, die maximale Winkelbeschleunigung von 473 auf 19,2 Grad pro Quadratsekunde. Die Messung schließt den Übergang zwischen zwei Filmrunden ein. Das engere Sichtfeld von 31 Grad rückt den Wagen in die Mitte über der horizontalen Navigation. Der Kontaktschatten richtet sich nach der Neigung der Fahrbahn. [Aktuelles Hauptmenü](spielbilder/hauptmenue.jpg) · [Frühere Kamerafahrt](spielbilder/driftkamera.webp)

Auf Mwangi Kirubis Foto von der Safari-Rallye sieht man nahe den Rädern einen bodennahen, dunkleren Auswurf. Dahinter geht er in eine hohe Wolke mit durchscheinenden Rändern über. Auf losem Untergrund entstehen im Spiel unter voller Last bis zu 21 feine oder grobe Partikel pro Sekunde und Rad. Die grobe Fraktion fällt innerhalb von 0,9 Sekunden zurück. Feinstaub bleibt 3,4 bis 5,4 Sekunden sichtbar, steigt im Nachlauf auf und driftet mit dem Wind. [Foto von Mwangi Kirubi bei WRCWings](https://www.wrcwings.tech/wp-content/uploads/2021/06/Hyundai-wake-by-Mwangi.jpg)

**Fahrzeugwahl im Menüfilm.** Beim Spielstart und bei der Rückkehr aus der Garage übernimmt der Menüfahrer das gewählte Modell, seine Lackierung und die aktuelle Fahrzeugabstimmung. Er fährt eine eigene Simulation. Bei einem Modellwechsel beginnt die Anfahrt mit leeren Spuren und Staubpuffern. Wer nur den Lack wechselt, sieht den Film an derselben Stelle weiterlaufen. [Alle vier Menüwagen](spielbilder/menue-fahrzeugwahl.jpg)

**Wolkenkörper und Selbstverschattung.** Die vier Radkontakte speisen gemeinsam bis zu 32 räumliche Staubwirbel. Ihre Basis folgt der Höhe und Neigung der Fahrfläche, auch wenn der Wind sie zur Seite trägt. Die Wirbel verbreitern sich am Boden, während ihre Kuppen wachsen und sich nach oben verjüngen. Zwei periodische Zellmuster in einer prozedural erzeugten 3D-Textur bestimmen die großen Rundungen und lösen die Ränder in kleinere Strukturen auf. Die Trennung von Großform und Kantendetail folgt einem Prinzip aus Guerrillas Wolkendarstellung. Für das Licht dient die tiefenabhängige Durchlässigkeit aus *Deep Shadow Maps* als Vorbild. Im Spiel wird sie direkt an Proben in der Fahne ausgewertet. [Schneider und Vos, SIGGRAPH 2015](https://www.guerrilla-games.com/read/the-real-time-volumetric-cloudscapes-of-horizon-zero-dawn) · [Lokovic und Veach, SIGGRAPH 2000](https://aperture.stanford.edu/papers/deepshadows/)

Die GPU integriert pro Wirbel bis zu zwölf Proben entlang des Blickstrahls, begrenzt durch Straße, Auto und andere undurchsichtige Geometrie. Von jeder besetzten Probe aus tastet sie die Dichte derselben Wolke in Sonnenrichtung ab. Bis zu drei Nachbarwirbel tragen über vereinfachte radiale Dichteprofile zur optischen Dicke bei. Die direkte Beleuchtung nimmt nach Beer-Lambert ab, diffuses Himmelslicht hellt den Kern auf. So kann eine Wolke die nächste auch dort abschatten, wo beide im Kamerabild nebeneinander liegen.

[![Derselbe Drift mit ungedämpftem Sonnenlicht links und räumlicher Abschattung rechts](spielbilder/staub-eigenverschattung.jpg)](spielbilder/staub-eigenverschattung.jpg)

**Staubschatten auf der Umgebung.** Für jeden sichtbaren, undurchsichtigen Oberflächenpunkt im Schattenbereich verfolgt die GPU einen Strahl zur Sonne. Pro getroffenem Wirbel tastet sie sechsmal dieselbe Dichte ab, die auch die sichtbare Fahne formt. Der Schatten fällt dadurch über Kuppen und auf erhöhte Objekte. Auch Wirbel außerhalb des Bildausschnitts tragen bei. Glas und andere transparente Flächen ohne Tiefeneintrag empfangen diesen Schatten nicht. Unter **Einstellungen → Grafik → Staubschatten** lässt sich der Durchgang in Menü und Rennen abschalten. Die Einstellung bleibt beim nächsten Start erhalten.

[![Dieselbe Fahne in der Abendsonne. Links ist der Staubschatten aus, rechts fällt er auf Schotter und Bankett.](spielbilder/staubschatten.jpg)](spielbilder/staubschatten.jpg)

**Kamerabewegung.** Überlappende Wirbel werden dauerhaft in der Reihenfolge ihrer Entstehung gezeichnet. Dadurch tauschen sie beim Zurückfahren der Kamera ihre Reihenfolge nicht. Beim Wechsel der drei für die Selbstverschattung berücksichtigten Nachbarn blendet deren Beitrag weich aus. `tools/godot/check_dust_world_shadow.gd` prüft die Breite am Boden und weiter oben am Hang sowie den Lichtverlust auf unterschiedlich hohen Empfängern.

Der Grafiktest `tools/godot/check_dust_wake.gd` misst den Helligkeitsverlauf über 201 Kamerabilder und vergleicht den Empfänger allein, mit ausgeschalteter Verschattung und mit einem zweiten Wirbel auf beiden Seiten des Empfängers. Die Dichtetextur wird offline mit `godot --path godot --windowed --script ../tools/godot/bake_dust_cells.gd` erzeugt.

**Was die Spur formt.** Gilardi, Watten und Newbury zeigen, wie seitlich verdrängtes Material die Silhouette eines Abdrucks aufbaut. Das Bodenmodell von Krenn und Hirzinger betrachtet unter anderem Verdichtung und das Aufstauen von Boden am Rad. Für das Spiel übernehmen wir diese sichtbaren Merkmale als schlupf- und radlastabhängiges Profil. Die Reifenspur ist eine grafische Annäherung. Der Untergrund für die Fahrphysik wird weiterhin vom Streckenmodell geliefert. [Gilardi et al., Eurographics 2016](https://doi.org/10.2312/egsh.20161011) · [Krenn und Hirzinger, ASTRA 2008](https://elib.dlr.de/60532/1/elib_Astra2008_KrennHirzinger.pdf)

**Umsetzung.** Jeder Radkontakt schreibt in einen begrenzten Ring aus 4.000 verbundenen Spurstücken. Die Endpunkte folgen der Geländequerneigung. Auf dem Rundkurs wird die Höhe am sichtbaren Dreieck abgetastet. Ein Godot-Vertexshader verschiebt die Stützpunkte des Querschnitts und hebt auf Schotter unregelmäßige Ränder an. Dazwischen scheinen Bodenkorn und ein längs der Spur fortlaufendes Stollenmuster durch. Auf Asphalt zeichnet derselbe Shader flachen Gummiabrieb. Blöcke von 125 Segmenten besitzen eigene Sichtgrenzen. Der Grafiktest `tools/godot/check_tire_relief.gd` misst aus waagerechter Perspektive, ob der geschobene Schotter über 22 mm aufragt. Auf Metal und OpenGL erreichte die starke Schotterspur diese Höhe, die Rollspur und der Gummiabrieb blieben darunter. [Godot 4.7, Spatial Shaders](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html)

| Bisherige Spur | Geometrisches Spurprofil |
| --- | --- |
| [![Flache, helle Streifen hinter den Rädern](spielbilder/spur-vorher.jpg)](spielbilder/spur-vorher.jpg) | [![Unregelmäßige Schotterränder und verdichtete Mitte am selben Haltepunkt](spielbilder/spurrelief.jpg)](spielbilder/spurrelief.jpg) |

Auf derselben 260 Bilder langen Testfahrt mit allen Effekten betrug die mediane Bildzeit vor diesem Schritt 10,44 ms und danach 10,52 ms. Das 90. Perzentil lag bei 10,77 bzw. 11,16 ms (M5 Pro, Forward+, 1280 × 720, VSync aus).

### Bewegliche Verkehrsschilder

Die Stützen eines Schilds teilen sich einen Kollisionszustand. Beim ersten Kontakt verwendet das Schadensmodell die endliche Masse der Tafel samt Pfosten. Bei einem normalen Anprall bis 7 m/s klappt sie um, darüber löst sie sich und bewegt sich mit Drehimpuls, Schwerkraft, Luftwiderstand und gedämpften Bodenstößen. Die 14 kg für einfache Schilder, 26 kg für die Richtungstafeln der Schotterpiste und 38 kg für große Ortstafeln sind Spielannahmen. Ein Treffer löst kein zweites Mal aus. Erst ein Rennneustart richtet alle Schilder wieder auf.

### Luftperspektive

Der [Tiefennebel von Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_environment.html#class-environment-property-fog-density) mischt mit wachsender Entfernung die Farbe des Himmels in die Landschaft. Dadurch verlieren entfernte Bäume und Hügel Kontrast. Das HUD bleibt klar. Diese Einstellung funktioniert auch im Profil Leistung. [Volumetrischer Nebel](https://docs.godotengine.org/en/4.7/tutorials/3d/volumetric_fog.html) bleibt für die Lichtstreuung in Forward+ auf der hohen Stufe zuständig.

| Am Tag bei trockenem Wetter | Beginn | Ende des Übergangs | Maximale Beimischung |
| --- | ---: | ---: | ---: |
| Menüfilm | 10 m | 460 m | 78 % |
| Rundkurs | 16 m | 660 m | 90 % |
| Offene Prüfungen | 16 m | 1.050 m | 90 % |

Die Parameter sind für die Spielkameras abgestimmt. In [twilight.gd](../godot/rendering/twilight.gd) rechnet `apply_haze` die Meter in Welteinheiten um. Die Intensitätskurve mit Exponent 0,48 lässt auch mittlere Entfernungen sichtbar zurücktreten. Der [Forward+-Shader](https://github.com/godotengine/godot/blob/4.7/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl#L1057-L1060) wendet diesen Exponenten nach dem weichen Übergang zwischen Anfang und Ende an. Bei Regen liegt das Ende auf der Strecke bei 510 m, bei Schnee bei 340 m. In der Dämmerung verkürzt sich die Übergangsdistanz auf 78 %. Die Garage behält ihre eigene Umgebung.

| Vorher | Mit Dunst |
| --- | --- |
| ![Feldweg mit kräftigen Farben bis zum Horizont](spielbilder/feldweg-vor-dunst.jpg) | ![Die Hügel hinter dem Getreidefeld treten zurück](spielbilder/eifel-feldweg.jpg) |
| ![Menüfilm mit scharfem Hintergrund](spielbilder/menue-vor-dunst.jpg) | ![Menüfilm mit gestaffelten Baumreihen](spielbilder/menue-dunst.jpg) |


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
