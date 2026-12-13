# Changelog

## 0.2.2 · 14. Dezember 2026

### Regen und Dämmerung

- In der **Streckenauswahl** kannst du **Wetter** und **Tageszeit** unabhängig voneinander wählen. Die Kombination gilt auf der Schotterpiste, in Maryhill, am Pikes Peak und im Menüfilm. Sie bleibt nach dem Neustart gespeichert.
- Bei Dämmerung schalten alle vier Wagen ihre Scheinwerfer ein. Die Lichtkegel folgen dem Fahrzeug und werfen Schatten. Beim Bremsen leuchten die Rücklichter heller.
- Im Regen spiegelt die Fahrbahn den Himmel. Mit hohen Lichteffekten in Forward+ spiegeln sich auch sichtbare Fahrzeuge und Zuschauer in den Pfützen.

### Fahren auf nassem Untergrund

- Jedes Rad reagiert einzeln auf Wasserfilm und Pfützen. Bei höherem Tempo sinkt die Haftung stärker. Trifft nur eine Seite auf Wasser, spürst du den unterschiedlichen Widerstand.
- Auf Schotter schleudern die Räder Schlamm hoch, auf Asphalt sprüht Wasser. Der Fahrer im Hauptmenü bremst bei Nässe vor der Kehre früher.
- Regenfahrten erhalten eigene Bestzeiten und Geister. Bisherige Trockenrekorde bleiben erhalten.

### Publikum an der Strecke

- Auf der Schotterpiste verfolgen 457 animierte Zuschauer das Rennen. Wer in deiner Fahrlinie steht, läuft zur Seite oder rettet sich bei knapper Annäherung mit einem Hechtsprung.
- Auch im Menüfilm weichen die Zuschauer dem Wagen aus. Bei Regen spannen einige am Streckenrand ihre Schirme auf.

[Spielbilder und Messwerte](https://github.com/turboturke/rallye-spiel/blob/v0.2.2/README.md#fahren-im-regen) · [Alle Änderungen seit 0.2.1](https://github.com/turboturke/rallye-spiel/compare/v0.2.1...v0.2.2)

## 0.2.1 · 13. Dezember 2026

### Grafik für unterschiedliche Rechner

- Unter **Einstellungen → Grafik** stehen die Profile **Leistung**, **Ausgewogen** und **Hoch** zur Wahl. Auf schwächeren Rechnern reduziert **Leistung** unter anderem die interne 3D-Auflösung, die Grasdichte und die Sichtweite des Waldes. Fenstergröße und Bildratenlimit bleiben beim Profilwechsel erhalten.
- Du kannst Grasdichte, Grasschatten, die Sichtweite von Gras und Wald sowie Lichteffekte auch einzeln anpassen. Die Positionen der Bäume und ihre Kollisionen bleiben dabei gleich.

### Wald und Wiesen

- Das Gras geht in der Ferne weich in die Bodenfläche über. So fällt die bisher sichtbare Kante vor dem Auto weg.
- Neue Zweige und Baumkronen geben dem Wald mehr Tiefe. Für entfernte Bäume wählt das Spiel je nach Blickrichtung aus acht Ansichten pro Baumart.

### WRC 2017 und WRC 27

- Beide Wagen haben detailliertere Scheinwerfer, Rückleuchten, Kühlergrills, Felgen und Radkästen. Beim WRC 2017 sitzt das vordere Kennzeichen im Grill. Der WRC 27 hat fünf Zusatzscheinwerfer mit je vier Reflektoren und eine neue Heckschürze.
- Klarlack, Metall und Scheiben reflektieren das Licht unterschiedlich. Die Rahmen der Startnummern erscheinen nur noch einmal. Farben, Folien und Fahrphysik bleiben erhalten. Die neuen Karosserieteile verformen sich bei einem Unfall mit dem Wagen.

[WRC-Modelle im Bildvergleich](https://github.com/turboturke/rallye-spiel/blob/v0.2.1/docs/wrc-modelle.md) · [Alle Änderungen seit 0.2.0](https://github.com/turboturke/rallye-spiel/compare/v0.2.0...v0.2.1)

## 0.2.0 · 13. Dezember 2026

### Fahrzeuge und Fahrhilfen

- In der Garage stehen jetzt vier Fahrzeuge zur Wahl. Neu seit 0.1.0 sind der WRC mit zwei Lackierungen und der WRC 27. Im Menüfilm fährt der ausgewählte Wagen mit deiner Lackierung und Abstimmung. Die Kamera folgt dem Drift weicher.
- Der Beifahrer kündigt Kurven, Kuppen und Sprünge auf dem Rundkurs und den Bergprüfungen an. Du kannst zwischen Stimme und Text, nur Text und ausgeschalteten Ansagen wählen.
- Automatisches Auskuppeln beim Bremsen und Fahrzeugschäden lassen sich einzeln einstellen. Für Geräte mit Touchscreen gibt es eine Touch-Steuerung.

### Strecke und Reifeneffekte

- Schotter geht am Fahrbahnrand in das Bankett über. Dichtere GPU-Grashalme und Geröll mit eigener Geometrie werfen Schatten. Zusätzliche Screen-Space-Kontaktschatten in Forward+ und der dichte Grasbewuchs lassen sich im Grafikmenü einzeln schalten.
- Jedes Rad erzeugt Spuren passend zu Belag, Radlast und Schlupf. Auf Schotter schiebt es kleine Ränder aus Material auf. Auf Asphalt entstehen bei anhaltendem Rutschen Gummiabrieb und Reifenrauch.
- Die Staubfahne bleibt an Hängen am Boden, ist unten besonders dicht und verjüngt sich nach oben. Wirbel beschatten sich gegenseitig und werfen weiche Schatten auf Strecke und Fahrzeuge. Beim Zurückfahren der Kamera bleiben überlappende Wirbel stabil. Unter **Einstellungen → Grafik → Staubschatten** kannst du den Schattenwurf auf die Umgebung abschalten.

[Änderungen von 0.1.0 bis 0.2.0 auf GitHub](https://github.com/turboturke/rallye-spiel/compare/v0.1.0...v0.2.0)
