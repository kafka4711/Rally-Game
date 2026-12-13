# WRC 2017 und WRC 27

Auf jeder Tafel stehen oben die Seitenansicht und die Front, unten die Draufsicht und das Heck. Beide Stände sind in Godot 4.7.2 mit derselben orthografischen Kamera, Beleuchtung und den verformbaren Materialien des Spielerwagens aufgenommen. Ein Klick öffnet die Tafel in voller Auflösung.

## WRC 2017

| Vorher | Nachher |
|---|---|
| [![WRC 2017 vor dem Umbau](spielbilder/wrc/wrc-vorher.jpg)](spielbilder/wrc/wrc-vorher.jpg) | [![WRC 2017 in Blau-Weiß](spielbilder/wrc/wrc.jpg)](spielbilder/wrc/wrc.jpg) |

Die Scheinwerfer hoben sich im weißen Lack kaum ab. Die neuen dunklen Gehäuse fassen jeweils zwei Projektoren und einen schmalen Lichtleiter ein. Das Kennzeichen sitzt jetzt im Kühlergrill. Die Radhausschalen lassen noch einen Teil der Federung erkennen. An der Heckklappe folgen die Fugen der Karosserie. [Schwarz-Gelb aus vier Richtungen](spielbilder/wrc/wrc-alternativ.jpg)

| Front in der Garage | Heck in der Garage |
|---|---|
| ![WRC 2017 auf der Bühne von vorn](spielbilder/wrc/wrc-front.jpg) | ![WRC 2017 auf der Bühne von hinten](spielbilder/wrc/wrc-heck.jpg) |

## WRC 27

| Vorher | Nachher |
|---|---|
| [![WRC 27 vor dem Umbau](spielbilder/wrc/wrc27-vorher.jpg)](spielbilder/wrc/wrc27-vorher.jpg) | [![WRC 27 in Hellgrau](spielbilder/wrc/wrc27.jpg)](spielbilder/wrc/wrc27.jpg) |

Die fünf Zusatzscheinwerfer auf der Haube haben je vier Reflektoren. An der Flanke gliedern ein Türgriff, Fugen und Lamellen die großen Lackflächen. Bei der Kontrolle aus schrägen Winkeln fielen die Stufen am hinteren Seitenscheibenausschnitt und eine Lücke neben dem Diffusor auf. Die hintere Seitenscheibe bekam eine dunkel getönte, blickdichte Blende. Die Heckschürze schließt seitlich am Radhaus an. [Tarnfolie aus vier Richtungen](spielbilder/wrc/wrc27-alternativ.jpg)

| Front in der Garage | Heck in der Garage |
|---|---|
| ![WRC 27 auf der Bühne von vorn](spielbilder/wrc/wrc27-front.jpg) | ![WRC 27 auf der Bühne von hinten](spielbilder/wrc/wrc27-heck.jpg) |

## Geometrie und Materialien

Der [Generator](../tools/godot/refine_wrc.gd) tastet die Lack- und Glasflächen der importierten Modelle mit Strahlen ab. Die zusätzlichen Karosserieteile liegen unter `Body` und verformen sich bei einem Aufprall mit der Karosserie. Die vier Radnaben teilen sich ein Gitter pro Modell. Schrauben und Felgenteile verwenden Vertexfarben. Die neuen Gitter und die Wabentextur sind in den beiden Szenen gespeichert. Im Spiel ist kein zusätzlicher Generatorschritt nötig.

Der [Karosserieshader](../godot/damage/finish.gdshaderinc) übernimmt Klarlack, metallische Reflexionen und die Eigenleuchtstärke der Lichtleiter. Am Rand der Startnummernfelder begrenzt er die Textur auf ihre ursprüngliche Fläche. So erscheinen die Rahmen nur einmal. Die Lackfarben, die Folie, die Startnummern und die Kennzeichenmotive stammen aus den bisherigen Daten. Radstand, Radpositionen, Lenkachsen und Fahrphysik bleiben unverändert.

| Szene einschließlich vier Rädern | Dreiecke vorher | Dreiecke nachher |
|---|---:|---:|
| WRC 2017 | 122.294 | 135.128 |
| WRC 27 | 63.079 | 79.469 |

## Aufnahmen wiederholen

Der erste Befehl erzeugt für jede Lackierung eine Tafel in einem frei wählbaren Ausgabeordner. Der zweite prüft unter anderem die Schadensdarstellung, Radaufhängung der Detailgitter und Startnummernfelder.

```sh
godot --path godot --script ../tools/godot/capture_wrc.gd -- "$PWD/wrc-ansichten"
godot --headless --path godot --script ../tools/godot/check_damage.gd
```

## Szenen neu erzeugen

Dieser Schritt überschreibt die zwei WRC-Szenen im Arbeitsverzeichnis. Als Eingang dienen die unveränderten Importe aus dem Stand vor der Überarbeitung. Die Befehle verwenden ein separates Verzeichnis, damit keine Anbauteile doppelt entstehen.

```sh
quelle="$(mktemp -d)"
git show 77136ecce8ff6b4177c9dd0ef579d9d0d1e6e83f:godot/assets/wrc.scn > "$quelle/wrc.scn"
git show 77136ecce8ff6b4177c9dd0ef579d9d0d1e6e83f:godot/assets/wrc27.scn > "$quelle/wrc27.scn"
godot --headless --path godot --script ../tools/godot/refine_wrc.gd -- "$quelle"
```
