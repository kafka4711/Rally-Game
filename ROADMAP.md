# Roadmap

Diese Datei gehört dem **Maintainer**. Hier steht, wohin sich Rallye 3D entwickeln soll.

**Stand [0.2.3.1](CHANGELOG.md) · 14. Dezember 2026** · [Release-Abgleich #117](https://github.com/turboturke/rallye-spiel/issues/117)

**Status:** `[ ]` offen · `[~]` in Arbeit (Issue verlinken) · `[x]` erledigt
**Priorität:** 🔴 hoch · 🟡 mittel · 🟢 niedrig

> Mitwirkende und Agenten: Arbeitet die Punkte von oben nach unten und nach Priorität ab. Ihr dürft den Status ändern und Vorschläge ganz unten eintragen. Ziele, Wünsche und Prioritäten legt nur der Maintainer fest (siehe [AGENTS.md](AGENTS.md)).

---

## 🎯 Vision des Maintainers

<!-- Beschreibe in wenigen Sätzen, was das Spiel einmal sein soll.
     Beispiel: „Ein kurzweiliges Rallye-Spiel für zwischendurch, das
     sofort startet und Lust auf ‚noch eine Runde‘ macht.“ -->

_Noch offen – hier trägt der Maintainer seine Vision ein._

---

## ✍️ Wünsche & Ziele des Maintainers

<!-- So trägst du einen Wunsch ein: Kopiere die Vorlage unten und fülle sie aus.
     Je genauer das „Fertig, wenn …“, desto besser können Agenten es umsetzen. -->

<!--
### [ ] 🟡 Titel des Wunsches
**Warum:** Was soll damit besser werden?
**Fertig, wenn:**
- …
- …
**Hinweise:** (optional) Ideen, Beispiele, was auf keinen Fall passieren soll
-->

### [ ] 🔴 Gas und Bremse am Controller gleichzeitig dosierbar (Trailbraking)
_Beide Trigger liefern bereits getrennte, stufenlose Signale. Offen sind die Abstimmung der Blockiergrenze bei Teilbremsung und der Fahrtest mit gleichzeitig betätigten Triggern._
> „Gas und Bremslevel bei Controller um Trailbraking zu ermöglichen und nicht zu blockieren.“

**Warum:** Mit den Triggern soll man bis in die Kurve hinein leicht weiterbremsen und dabei schon Gas geben können, ohne dass die Räder sofort blockieren.
**Fertig, wenn:**
- Teilbremsung mit dem linken Trigger die Räder nicht blockiert, solange der Reifen die Bremskraft übertragen kann. Erst ein voll durchgedrückter Trigger bringt die Räder an die Blockiergrenze.
- Gas und Bremse gleichzeitig wirken und beide stufenlos dosierbar sind, ohne dass eine Eingabe die andere aufhebt.
- Tastatur und Touch sich wie bisher verhalten.
**Hinweise:** Die Trigger landen in `godot/scripts/controls.gd` (`gas_pedal`, `brake_pedal`, Totzone `pedal_zone`), das Bremsmoment in `car.gd` (`brake_level`, `BRAKE_RAMP`, `brakeTorque`). Denkbar sind eine progressive Kennlinie für den Trigger oder eine einstellbare Bremskraft am Controller. Ein ABS wäre für Rallyeautos nicht passend.

### [x] 🟡 Rauch und Reifenspuren an allen angetriebenen Rädern
> „Rauch und Spuren nur bei Hinterreifen trotz Allrad, Frontantrieb.“

**Ausgangslage:** Ursprünglich erzeugten nur die Hinterräder Staub, Rauch und Spuren. Beim Allradler und beim Fronttriebler (Kompakt 16V) fehlten sie vorne, etwa wenn die Vorderräder beim Anfahren durchdrehen.
**Fertig, wenn:**
- Jedes Rad, das rutscht oder durchdreht, Staub bzw. Rauch und Spuren erzeugt: beim Fronttriebler vor allem die Vorderräder, beim Allradler alle vier.
- Die Menge zum Schlupf des einzelnen Rads passt (`wheel_slip`, Querrutschen, Handbremse nur hinten).
- Die Bildrate gleich bleibt (Spuren und Partikel weiter über MultiMesh).
_Umgesetzt in [effects.gd](godot/scripts/effects.gd). Alle vier Räder hinterlassen je nach Belag, Radlast und Schlupf Spuren. Im Regen entstehen Schlamm und Gischt, bei abgehobenen Rädern setzt der Auswurf aus._

### [ ] 🟢 Anti-Lag-Klang beim WRC 27
> „Anti-Lag Sound beim WRC 27.“

**Warum:** Moderne Rallyeautos knallen und knattern beim Gaswegnehmen durch das Anti-Lag-System. Das gehört zum Klang des WRC 27.
**Fertig, wenn:**
- Beim Lupfen und im Schub bei höherer Drehzahl unregelmäßige Fehlzündungen (Knallen, Knattern) zu hören sind, mit Gas wieder verstummen und je nach Kamera (Verfolger, Cockpit) passend gedämpft werden.
- Das nur für Autos mit Anti-Lag gilt (eigener Fahrzeugwert, zuerst WRC 27, eventuell auch WRC 2017); die anderen Autos klingen unverändert.
- Der Klangtest (`tools/godot/check_engine_audio.gd`) das Knallen prüft.
**Hinweise:** Motorklang aus `godot/scripts/engine_sound.gd` und den Klangbänken aus `tools/godot/bake_engine_audio.py` (Profil `wrc27` in `godot/audio/engines.json`). Die Knalle selbst prozedural erzeugen, keine fremden Aufnahmen.

### [ ] 🟢 Auspuff des WRC 27 mittig setzen
> „Auspuff beim WRC 27 in die Mitte setzen (scheint sich versetzt zu haben).“

**Warum:** Das Endrohr sitzt nicht in der Mitte des Hecks.
**Fertig, wenn:**
- Das Endrohr mittig im Heckstoßfänger sitzt und die Aussparung in der Schürze dazu passt.
- Das Modell mit `tools/convert_rally27.py` neu erzeugt und `godot/assets/wrc27.scn` neu gepackt ist.
**Hinweise:** Der Versatz steckt schon im Generator `tools/rally27/rally27.py`: Das runde Endrohr liegt dort etwa 0,38 m seitlich der Mitte (auch in den Vorschaubildern des Generators zu sehen). Neu bauen wie in der README unter „Fahrzeugmodelle“ beschrieben.

### [x] 🔴 Lenkung auf Schotter direkter machen
_Umgesetzt: mehr Einschlag über dem Kurvenwinkel, schnellere Lenkung, geringere Gierträgheit, hecklastigere Kraftverteilung (38/62) und mehr Antriebsreserve hinten in der Kurve. Die Reifen sind so abgestimmt, dass das Auto leicht untersteuert und auch bei Höchstgeschwindigkeit stabil bleibt._
> „Das Auto lässt sich zu schwer auf dem Untergrund lenken, dafür dass es sich um ein allradbetriebenes Fahrzeug handelt.“

**Warum:** Ein Allrad-Rallyeauto soll sich auf Schotter willig einlenken und mit Gas durch die Kurve ziehen lassen. Im Moment fühlt es sich träge an.
**Fertig, wenn:**
- Das Auto auf Schotter spürbar direkter einlenkt, auch mit Tastatur.
- Man mit Gas sichtbar durch Kurven ziehen kann (Allrad-Traktion) und nicht über die Vorderräder nach außen schiebt.
- Die Tuning-Ziele aus [AGENTS.md](AGENTS.md#fahrphysik) weiter erfüllt sind (0–100 km/h, Höchstgeschwindigkeit, kein Zittern).
**Hinweise:** Mögliche Stellschrauben in `godot/scripts/car.gd`: Lenkbegrenzung (`atan(...) + 0.16`), Lenkgeschwindigkeit (`steerRate`), Reifenwerte (`tireB`, `tireC`), Antriebsverteilung (`frontDriveShare`), Schwerpunkt (`cgToFront`) und der Mindestanteil für die Längskraft im Reibkreis. Vorher und nachher dieselbe Kurve fahren und vergleichen.

### [x] 🔴 3D-Gelände mit Erhebungen
_Umgesetzt auf dem Rundkurs: Hügel (bis ca. ±13 m), höhere Erhebungen abseits der Strecke, geglättetes Pistenprofil mit drei Kuppen, Hangabtriebskraft, Flugphase mit Landung, Auto, Kamera, Bäume, Tore und Pfosten folgen dem Gelände. Einstellbar über `TERRAIN`._
> „Die Map braucht 3D-Terrain mit Erhöhungen.“

**Warum:** Eine flache Ebene wirkt leblos. Hügel, Kuppen und Senken machen eine Rallye aus.
**Fertig, wenn:**
- Gelände und Strecke Höhenunterschiede haben (Hügel, Kuppen, Senken) und die Piste dem Gelände folgt.
- Das Auto der Höhe folgt, sich am Hang neigt und an Kuppen abhebt (kleine Sprünge).
- Bäume, Pfosten und Tore auf dem Gelände stehen statt darin zu schweben oder zu versinken.
- Die Minikarte und die Rundenwertung weiter funktionieren.
**Hinweise:** Die Physik rechnet bisher rein in der Ebene. Eine Höhenfunktion (z. B. Rauschen plus geglättete Höhe entlang der Strecke) mit Abfrage `heightAt(x, y)` wäre der Einstieg. Steigungen sollten auch das Beschleunigen beeinflussen (Hangabtriebskraft). Fällt die Architektur-Beschreibung in AGENTS.md damit weg, bitte dort aktualisieren.

### [x] 🔴 Asphaltabschnitte auf der Strecke
_Umgesetzt: zwei Abschnitte (6–20 % und 52–66 % der Runde) mit Randlinien und Mittellinie, μ = 1,0, dunkle Reifenspuren ohne Staub, auf der Minikarte grau markiert. Einstellbar über `TRACK_DEF.asphalt` in `js/track.js`._
> „Baue auch Asphaltteile auf die Map statt nur Schotter.“

**Warum:** Abwechslung im Untergrund (wie bei echten Mischbelag-Rallyes). Auf Asphalt wird außerdem die Werksbeschleunigung von 3,1 s auf 0–100 km/h erreichbar.
**Fertig, wenn:**
- Die Strecke mindestens zwei Asphaltabschnitte hat, die sich optisch klar vom Schotter unterscheiden (dunkler Belag, Mittellinie o. ä.).
- Asphalt einen eigenen Untergrund in `SURFACES` hat (μ ≈ 1,0, geringer Rollwiderstand) und das HUD „Asphalt“ anzeigt.
- Auf Asphalt dunkle Reifenspuren statt Staub entstehen.
- Der Übergang zwischen den Belägen sauber aussieht.

### [x] 🟡 Leitpfosten umfahrbar machen
_Umgesetzt in `godot/scripts/scenery.gd`: Pfosten fliegen beim Anfahren weg, kippen, bleiben liegen und stehen beim Neustart wieder. Der Kontaktimpuls hängt von Masse und Auftreffgeschwindigkeit ab._
> „Die Poller müssen beweglich sein, wenn wir reinfahren.“

**Warum:** Rot-weiße Leitpfosten sind nachgiebig. Ein harter Stopp wie an einem Baum fühlt sich falsch an.
**Fertig, wenn:**
- Leitpfosten beim Anfahren umkippen bzw. weggeschleudert werden (einfache Physik reicht) und liegen bleiben.
- Das Auto dabei nur wenig Tempo verliert und nicht abprallt.
- Die Pfosten beim Neustart des Rennens wieder stehen.
**Hinweise:** Gemeint sind die Leitpfosten am Pistenrand (`World.addMarkerPosts`). Bäume und die Pfosten der Start- und Checkpoint-Tore bleiben feste Hindernisse, solange nichts anderes festgelegt ist.

### [x] 🟡 Detaillierteres Automodell
> „Das Auto soll detaillierter sein, nutze eine etwas höhere Poly-Bauart.“

**Warum:** Das Auto ist im Spiel fast immer zu sehen. Das erste Modell bestand aus einfachen Quadern.
**Fertig, wenn:**
- Die Karosserie abgerundete Formen hat (z. B. eigene Geometrie über Profile/Extrusion statt Quader): schräge Front, ausgestellte Kotflügel, Radhäuser, abgeschrägte Scheiben.
- Details wie Felgen mit Speichen, Spiegel, Lufteinlässe und Scheinwerfer modelliert sind.
- Die Bildrate weiterhin flüssig ist (Richtwert: Auto unter ca. 20.000 Dreiecke).
- Die Cockpit-Ansicht weiter passt (Innenraum, freie Sicht).

### [x] 🟡 Optik nah am S1 E2
> „Das Auto soll dem S1 E2 quattro sehr ähnlich aussehen.“

**Warum:** Die Fahrphysik orientiert sich bereits am S1 E2. Das Aussehen soll dazu passen.
**Fertig, wenn:**
- Die typische Silhouette erkennbar ist: kurzes Heck, lange Front mit großer Frontschürze, großer Heckflügel, ausgestellte Kotflügel.
- Die Lackierung Weiß, Gelb und Grau beibehalten wird.
**Hinweise:** Weiterhin **keine Logos, Markennamen oder Sponsoren-Schriftzüge** (siehe AGENTS.md). Bevor das Spiel öffentlich wird, sollte der Maintainer klären, ob eine sehr originalgetreue Nachbildung eines echten Fahrzeugs rechtlich in Ordnung ist. Hersteller schützen teils auch die Form ihrer Autos. Am besten zusammen mit „Detaillierteres Automodell“ umsetzen.

### [x] 🔴 Realistische Fahrwerksphysik
_Umgesetzt: Vier eigene Fahrbahnkontakte, Federn, Dämpfer und Stabilisatoren bestimmen die Radlasten und die Bewegung des Aufbaus. Reifenkräfte, rotierende Räder, Kupplung und Sperrdifferentiale wirken im selben Simulationsschritt. Fahrzeugdaten in `godot/assets/vehicles.json`, Prüfmanöver in `tools/godot/check_physics.gd`._
> „Arbeite auch an einer realistischen Fahrwerkphysik der Autos.“

**Warum:** Die Autos sollen sich wie echte Autos mit Federung, Gewichtsverlagerung und Reifen am Limit anfühlen. Das ist auch die Grundlage für Autos mit unterschiedlichen Fahreigenschaften.
**Fertig, wenn:**
- Jedes Rad eine eigene Radlast hat, die von Wanken, Nicken und Achsgeometrie abhängt.
- Die Fahrwerksdaten (Federn, Stabis, Dämpfer, Schwerpunkt) pro Auto einstellbar sind.
- Die Tuning-Ziele aus [AGENTS.md](AGENTS.md#fahrphysik) weiter erfüllt sind.

### [x] 🔴 Zweites Auto: Kompakter Fronttriebler mit Rallyefahrwerk
_Umgesetzt: „Kompakt 16V“ nach dem Vorbild des Corsa B GSi 16V (80 kW/109 PS, 150 Nm, Frontantrieb mit offenem Differential, 5 Gänge, 975 kg + Käfig), Rallyefahrwerk (straffer, höher, Schotterreifen). Das gepackte Fahrzeugmodell liegt in `godot/assets/compact.scn`. Auswahl in der Garage, Rekorde je Auto, Strecke und Wetter. Im Spiel ca. 9,8 s auf 100 km/h (Asphalt) und 194 km/h Spitze._
> „Wir wollen ein 2. Auto, das dem Opel Corsa B GSi identisch aussieht und sich verhält. Also Frontantrieb, um die 110 PS. Er soll ein Rallyefahrwerk bekommen.“

**Warum:** Ein zweites, ganz anderes Auto (leicht, frontgetrieben, wenig Leistung) neben dem Gruppe-B-Allradler.
**Fertig, wenn:**
- Das Auto im Menü wählbar ist und die Wahl gespeichert bleibt.
- Fahrleistungen und Fahrverhalten zu den Seriendaten und einem Fronttriebler passen.
- Das Modell das Vorbild klar erkennen lässt, ohne Logos und Markennamen.
**Hinweise:** Wie beim Gruppe-B-Auto gilt: Vor einer Veröffentlichung klären, ob die originalgetreue Form eines echten Autos rechtlich in Ordnung ist. Im Spiel heißt das Auto deshalb neutral „Kompakt 16V“.

### [x] 🟡 Vollständiges Startmenü mit „Fahren“ und „Garage“
_Im [Hauptmenü](godot/scripts/game.gd) fährt das ausgewählte Auto die Schieferkehre in Zeitlupe. Wetter und Tageszeit folgen der Streckenauswahl. In der [Garage](godot/workshop/service_menu.gd) lassen sich Wagen, Lackierung und Abstimmung wählen und die Leistung auf dem Prüfstand messen. Die Desktop-Pakete bieten im Hauptmenü eine manuelle Update-Suche._
> „Ein vollständiges Startmenü mit der Auswahl Fahren und Garage. In der Garage ist mit den Pfeiltasten die Autoauswahl steuerbar.“

**Ausgangslage:** Früher wurde das Auto direkt im Startbildschirm gewechselt. Ein richtiges Menü ist übersichtlicher und lässt Platz für weitere Punkte.
**Fertig, wenn:**
- Das Startmenü die Punkte „Fahren“ und „Garage“ hat, auswählbar mit den Pfeiltasten und Enter.
- „Fahren“ das Rennen mit dem gewählten Auto startet.
- In der Garage das Auto mit ← → gewechselt wird (Name, Daten, Rekord, 3D-Ansicht des Autos) und man mit Esc bzw. Enter zurück ins Startmenü kommt.
- Die Wahl wie bisher gespeichert bleibt.
**Hinweise:** Die Fahrzeugauswahl liegt im Werkstattmenü unter `godot/workshop/service_menu.gd`. Neue Menülogik am besten in eine eigene Datei auslagern.

### [x] 🟡 Lenkhilfe abschaltbar (automatisches Gegenlenken)
_Umgesetzt: „Einstellungen“ im Haupt- und Pausemenü mit dem Schalter „Lenkhilfe“, gespeichert im lokalen Spielstand. An (Standard): unverändert, die Räder folgen per Nachlauf der Fahrtrichtung und lenken beim Driften von selbst gegen. Aus: nur der Fahrer lenkt; beim Gegenlenken reicht der Einschlag bis zum Driftwinkel plus `counterSteerMargin`. Mit Fahrsimulation geprüft._
> „Die Autos lenken gegen beim Driften. Zumindest der Audi. Korrigiere das, indem du in den Einstellungen eine Lenkhilfe einbaust. Wenn diese ausgeschaltet wird, kann man von alleine gegenlenken und korrigieren. Wenn sie an ist, bleibt alles so.“

**Warum:** Wer selbst driften und abfangen will, soll das automatische Gegenlenken abschalten können.
**Fertig, wenn:**
- Es eine Einstellung „Lenkhilfe“ gibt, die gespeichert bleibt.
- Mit Lenkhilfe alles wie bisher fährt.
- Ohne Lenkhilfe das Auto nicht von selbst gegenlenkt und sich Drifts per Tastatur abfangen lassen.

### [x] 🔴 Bremsen des Gruppe-B-Autos stärker
> „Die Bremsen des Quattros fühlen sich nicht stark genug an. Gleiche das mit Daten ab, die dir erreichbar sind.“

**Warum:** Das Auto verzögert schwächer, als man es von einem Rallyeauto erwartet.
**Fertig, wenn:**
- Die Bremswerte (`brakeTorque`, `brakeFront` in `godot/assets/vehicles.json`) mit erreichbaren Daten des Vorbilds (Bremsscheiben, Sättel) bzw. vergleichbarer Rallyeautos abgeglichen und die Quellen in der README vermerkt sind.
- Die Bremse auf Asphalt und Schotter die Räder blockieren kann, sodass die Haftung der Reifen die Verzögerung begrenzt und nicht die Bremse.
- Die Bremsverteilung so ist, dass beim Vollbremsen nicht zuerst die Hinterräder blockieren.
**Hinweise:** Erste Rechnung: Mit 3400 Nm und 60 % vorne schafft die Vorderachse nur ca. 6,6 kN Bremskraft, obwohl sie beim Bremsen auf Asphalt ca. 9 kN übertragen könnte. Die Hinterachse blockiert dagegen früh. Ergebnis: nur ca. 0,8 g auf Asphalt. Das Bremsmoment sollte also deutlich steigen. Danach auch den Kompakt 16V prüfen.
**Ergebnis:** Gruppe B 5500 Nm mit 74 % vorne, Kompakt 16V 4000 Nm mit 80 % vorne. Die Vorderräder blockieren auf Asphalt und Schotter zuerst, die Verzögerung begrenzt jetzt die Haftung (ca. 0,89 g auf Asphalt, 0,74 g auf Schotter). Beim Vollbremsen in der Kurve schwimmt das Heck nur noch bis ca. 17° statt sich zu drehen (vorher bis 98°). Zum Vorbild gab es keine belastbaren Bremsdaten, die Werte sind aus der Achslast abgeleitet (siehe README). Die aktuellen Bremswege und den Gierimpuls auf geteiltem Belag misst `tools/godot/check_physics.gd`. Nur mit automatischen Physiktests geprüft, nicht von Hand gefahren.

---

## 🗺️ Meilensteine

### v0.1 – Spielbarer Prototyp ✅
- [x] 3D-Strecke mit Schotter, Bankett und Wiese
- [x] Driftphysik und Handbremse
- [x] 1 bis 99 Runden, Checkpoints, Rundenzeiten, Rekorde und [Zielauswertung](README.md#vom-start-bis-ins-ziel)
- [x] Kameraperspektiven, Minikarte, Motorsound

### v0.2 – Mehr Spielspaß
- [x] 🔴 Cockpit-Ansicht (First Person), umschaltbar mit C
- [x] 🔴 Realistische Fahrphysik nach den Daten des S1 E2, Lackierung in Weiß, Gelb und Grau
- [x] 🟡 Manuelles Schalten als Option (z. B. Q/E), Ganganzeige ist schon vorhanden – _umgesetzt in Godot: Einstellung „Schaltung: Automatik/Manuell“, Q/E bzw. L1/R1, Drehzahlbegrenzer, kein Herunterschalten über die Höchstdrehzahl, im Stand bis in den Rückwärtsgang; im Renntest geprüft_
- [x] 🔴 Geisterauto der eigenen Bestrunde – _Die schnellste Fahrt wird je Strecke, Auto und Wetter gespeichert. Der [Geist](godot/scripts/ghost.gd) erscheint auch auf der Minikarte und lässt sich abschalten._
- [x] 🔴 Steuerung mit Gamepad – _umgesetzt in Godot (`godot/scripts/controls.gd`): Stick lenkt, R2/L2 als stufenlose Pedale, R1/L1 schalten, ✕ Handbremse, Kreuz für Kamera, Rückblick und Einstellungen, Menüs komplett bedienbar; mit simulierten Gamepad-Eingaben geprüft, mit echtem Gamepad noch anzuspielen_
- [x] 🟡 Steuerung per Touch auf Handy und Tablet – _umgesetzt in Godot (`godot/scripts/touch.gd`): stufenloses Lenken durch Ziehen in der linken Bildhälfte, Gas, Bremse und Handbremse rechts (Finger kann zwischen den Pedalen rutschen), Pause, Kamera, Checkpoint und Schalten als Knöpfe, Menüs per Antippen, Querformat; mit simulierten Berührungen geprüft, auf einem echten Gerät (Android- oder Web-Export) noch anzuspielen_
- [x] 🟡 Beifahrer-Ansagen der nächsten Kurve („Links 3, über Kuppe“) – _umgesetzt in Godot (`godot/scripts/pacenotes.gd`): Aufschrieb aus der Streckengeometrie (Kurven 1–6, Haarnadel, lang, Kuppen, Sprünge, Belagswechsel, Abstände), Ansage im Bild und per Sprachausgabe des Systems, Einstellung „Beifahrer“ (Stimme und Text, Nur Text, Aus); im Renntest geprüft, Stimme noch von Hand anzuhören_
- [x] 🟢 Einstellungsmenü (Rundenzahl, Lautstärke, Grafikqualität) – _Die [vier Reiter](godot/settings/preferences.gd) bieten Gameplay, Grafik, Sound und Eingabe. Drei Grafikprofile, einzelne Detailregler, Fenstergröße und Lautstärken sind einstellbar. Die Streckenauswahl bietet 1 bis 99 Runden._

### v0.3 – Mehr Inhalte
- [x] 🟡 Weitere Strecken und ein Menü zur Streckenwahl – _Die [Streckenauswahl](README.md#vier-strecken) zeigt Schotterpiste, Maryhill Loops, Pikes Peak · Klassik und Eifel · Mühlenbach mit Karte und Höhenprofil. Der [Streckenbau](docs/streckenbau.md) ist dokumentiert._
- [x] 🟡 Wetter und Tageszeit (Regen, Schnee, Abenddämmerung)
  - [x] [Dämmerung](https://github.com/turboturke/rallye-spiel/pull/77) mit Scheinwerfern, Lichtkegeln, dynamischen Schatten und Bremslicht an allen vier Autos.
  - [x] [Regen](https://github.com/turboturke/rallye-spiel/pull/81) bei Tag und Dämmerung auf allen vier Strecken und im Menüfilm. Die Pfützen verändern Haftung und Rollwiderstand je Rad. Auf Schotter fliegt Schlamm, auf Asphalt sprüht Wasser. [Spritzschmutz](https://github.com/turboturke/rallye-spiel/pull/86) sammelt sich an Karosserie und Felgen.
  - [x] [Schnee](README.md#fahren-im-schnee) auf allen vier Strecken und im Menüfilm. Schneefall, Schneewälle, Pulverschnee und Profilspuren begleiten die Fahrt. Haftung und Rollwiderstand hängen von der Schneetiefe ab. Eigene Zeiten und Geister für den Winter.
- [x] 🟢 Mehrere Autos mit unterschiedlichen Fahreigenschaften – _Gruppe B, Kompakt 16V, WRC 2017 und WRC 27 stehen in der Garage zur Wahl. Alle vier haben eigene Antriebs- und Fahrwerksdaten._
- [x] 🟢 Zuschauer und mehr Streckendeko – _Auf der Schotterpiste stehen 457 [animierte Zuschauer](https://github.com/turboturke/rallye-spiel/pull/79). Im Menüfilm verfolgen acht Gruppen den Drift, zwölf weitere Menschen stehen auf der Fahrbahn. Sie laufen zur Seite oder weichen mit einem Hechtsprung aus. Bei Regen tragen einige am Rand Schirme. Absperrbänder, Pavillons, Richtungstafeln und Strohballen markieren Zuschauerbereiche und Kurven._

### v1.0 – Fertiges Spiel
- [x] 🟡 Schadensmodell oder Zeitstrafen bei Kollisionen – _Zusammenstöße verformen die Karosserie und können Spur, Bremswirkung und Motorleistung verändern. Das [Schadensmodell](docs/aufprallvergleich.webp) lässt sich unter Gameplay ausschalten._
- [ ] 🟡 Meisterschaftsmodus über mehrere Etappen
- [ ] 🟢 Bestenliste – _Lokale Bestzeiten und Geister sind vorhanden. Eine Rangliste gibt es noch nicht._
- [~] 🟢 Barrierefreiheit: frei belegbare Tasten, farbenblind-freundliches HUD – _Unter [Eingabe](godot/settings/preferences.gd) lassen sich Gas, Bremse, Lenkung und Handbremse neu belegen. Weitere Tasten und das farbenblind-freundliche HUD bleiben offen._

---

## 🐞 Bekannte Probleme

<!-- Bekannte Fehler, die noch nicht behoben sind. Mit Issue-Link, falls vorhanden. -->

- [ ] 🟢 In der engsten Haarnadelkurve (ca. Streckenpunkt 436–441) faltet sich das Bankett an der Innenseite über sich selbst. Das ist kaum sichtbar, aber die Geometrie ist dort nicht sauber.
- [x] 🟢 Kennzeichen des Kompakt 16V: Die Schrift „K XU 400“ steht nicht mittig auf dem Schild. _Behoben: Schrift und Plaketten werden jetzt gemessen und mittig gesetzt (`modelPlateTexture` in `js/modelBody.js`)._
- [ ] 🟡 Bitte das Spiel von Hand komplett nach der Checkliste in [AGENTS.md](AGENTS.md#testen) testen, inklusive Bildrate.

---

## 💡 Vorschläge von Mitwirkenden

<!-- Agenten und Mitwirkende tragen hier Ideen ein (mit Kurzbegründung).
     Der Maintainer entscheidet, ob ein Vorschlag nach oben in die Wünsche
     oder Meilensteine wandert oder gestrichen wird. -->

- **Drittes Auto: World Rally Car (2017–2021).** Allradler mit 380 PS und viel Federweg für Sprünge, eigenes prozedurales Modell (Generator `tools/wrc27/rally_car_wrc27.py`, aufbereitet von `tools/convert_wrc27.py`) mit Fahrer und Beifahrer und zwei in der Garage wählbaren Lackierungen. Seit 0.2.0 im Spiel. Grund: Ein aktuelles Rallyeauto neben den beiden Klassikern; fertige Modelle auf Sketchfab erwiesen sich durchweg als Kopien aus Spielen.
- **Viertes Auto: WRC 27 (Rally1 nach dem Reglement ab 2027).** Allradler mit 33-mm-Luftmengenbegrenzer (ca. 307 PS), 1230 kg, 5 Gängen und 300 mm Federweg. Modell aus dem Blender-Generator `tools/rally27/rally27.py`, aufbereitet von `tools/convert_rally27.py`, mit Fahrer und Beifahrer. In der Garage wählbar: einfarbig oder mit Tarnfolie. Eigener Motorklang. Seit 0.2.0 im Spiel. Grund: Die neue Rally1-Generation neben dem WRC 2017; Werte, die noch nicht veröffentlicht sind, folgen dem Reglement und sind in der README als Schätzung markiert.
