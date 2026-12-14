# Changelog

## 0.2.3.1 · 14. Dezember 2026

### Hauptmenü

Eray meinte, das Spiel sehe wie ein Mobile Game aus. Das lag möglicherweise am bisherigen Hauptmenü. Von Janne kam die Idee, die Menüpunkte am unteren Bildschirmrand nebeneinander anzuordnen.

- Die [neue Menüleiste](README.md#hauptmenü) lässt die Bildmitte für den Drift frei. Die Kamera zeigt den Wagen näher. Strecke, Wetter und Fahrzeugdaten bleiben sichtbar.
- Pfeiltasten, A und D, Steuerkreuz und linker Stick bewegen die Auswahl nach links oder rechts. Die Steuerungshilfe lässt sich per Klick, mit F1 oder Y / △ einblenden.
- Eine Tür mit einem Pfeil nach draußen kennzeichnet **Beenden**.

### Fehlerbehebung

- **Eifel · Mühlenbach** konnte direkt beim Rennstart abstürzen. An der Start- und Ziellinie konnte die Streckenposition auf einen ungültigen Index aufrunden. Beifahrer und Belagsabfrage erhalten dort jetzt den ersten Punkt der neuen Runde.

### Update

- Ab dieser Ausgabe erkennt die Update-Suche drei- und vierteilige Versionsnummern. Wer noch 0.2.3 oder eine ältere Version spielt, lädt [0.2.3.1](https://github.com/turboturke/rallye-spiel/releases/tag/v0.2.3.1) einmal manuell herunter.

## 0.2.3 · 14. Dezember 2026

### Auf dem Rundkurs durch die Eifel

- **Eifel · Mühlenbach** führt auf 5,20 km über Feldwege, durch ein Dorf und ein Stück Mischwald. Hinter der Kapelle geht es von Asphalt zurück auf Schotter und über die Südschleife zum Start.
- Abgerundete Bordsteine, verwitterte Schilder und leichte Schmutzspuren an den Gebäuden prägen die Ortsdurchfahrt. Getroffene Schilder knicken um oder fliegen je nach Tempo durch die Luft.
- Start und Ziel tragen neue Banner auf Aluminiumtraversen. Wetter und Tageszeit bestimmen den Dunst auf allen vier Strecken und im Menüfilm.

### Rennstart, Instrumente und Zieleinlauf

- **Enter** wählt die Strecke aus. Stelle Wetter, Tageszeit und auf Rundkursen **1 bis 99 Runden** ein. Mit **Rennen starten** geht es los.
- In den Verfolgeransichten und auf der Motorhaube zeigen analoge Instrumente Tempo und Drehzahl. Die Schaltleuchten passen zum jeweiligen Motor.
- Nach der letzten Runde oder am Ziel einer Bergprüfung hält der Wagen an. Die Auswertung zeigt Checkpoint-, Runden- und Gesamtzeiten, Durchschnitts- und Höchsttempo sowie den Abstand zur bisherigen Bestzeit für Auto, Strecke, Wetter und Distanz.

### Schnee, Regen und Fahrverhalten

- Im Schnee beeinflusst die Schneetiefe Haftung und Rollwiderstand. Die Reifen ziehen Profilspuren und wirbeln Pulver auf. Für den Winter gibt es eigene Rekorde und Geister.
- Auf nassem Schotter fliegt mehr Matsch, auf Asphalt sprüht mehr Wasser. Karosserie und Felgen verschmutzen während der Fahrt.
- Bei einem Baumtreffer fällt Schnee aus der getroffenen Krone und die Schneeschicht wird dünner. Bei Regen lösen sich Tropfen aus den Zweigen.

### Leistung und Fehlerbehebungen

- Sprühnebel und Schatten bei Regen und Schnee benötigen weniger Rechenzeit. Eigene Radmaterialien für Spritzschmutz entstehen erst bei Regen.
- Speicherwarnungen nach dem Garagenbesuch und beim Beenden des Menüfilmtests sind behoben.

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
