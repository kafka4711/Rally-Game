# Fahrzeugabstimmung in der Rallye-Werkstatt

## Vom Servicepark ins Spiel

Peugeot Sport liefert für den 208 Rally4 unterschiedliche Asphalt- und Schotterkits. Dazu gehören Federn, Stabilisatoren für beide Achsen und Räder. Das Werkstatthandbuch führt für die hinteren Stabilisatoren Steifigkeiten in Nm/rad auf. Im Spiel werden deshalb die Radfederrate in N/mm und die zusätzliche Wanksteifigkeit des Stabilisators in kNm/rad getrennt eingestellt. Die Ausgangswerte stammen aus den jeweiligen Spielfahrzeugen. [Peugeot Sport, technische Spezifikation](https://www.media.stellantis.com/em-en/peugeot-sport/press/100th-delivery-the-peugeot-208-rally4-an-ongoing-international-success) · [208 Rally4 User Guide, Abschnitt 8.2](https://www.manualslib.com/manual/2872833/Peugeot-208-Rally-4-2021.html)

| Baugruppe | Übliche Vorbereitung und Zweck | Umsetzung in der Werkstatt |
|---|---|---|
| Federung | Federn, Stabilisatoren und Fahrzeughöhe auf Belag, Bodenfreiheit und Lastwechsel abstimmen | Radfederrate und Wankstabilisator je Achse |
| Dämpfer | Zug- und Druckstufe auf Aufbau- und Radbewegung abstimmen | Ein Dämpfungsmaß für die vier Radaufhängungen. Jeder Dämpfer reagiert auf die lokale Ein- und Ausfedergeschwindigkeit |
| Achsgeometrie | Spur und Sturz beeinflussen Einlenken, Seitenführung und Reifenbelastung | Spur je Achse in Grad je Rad, positive Werte bedeuten Vorspur |
| Bremsen | Bremsbalance an Haftung und dynamische Achslasten anpassen | Vorderachsanteil in Prozent, restliches Moment an der Hinterachse |
| Kraftübertragung | Übersetzung je nach Beschleunigungsbedarf und längster Geraden wählen. Differenziale bestimmen, wie viel Drehzahlausgleich möglich ist | Achsübersetzung und Sperrwirkung an den angetriebenen Achsen, beim Allradler zusätzlich zwischen den Achsen |
| Reifen | Druck, Mischung und Temperaturfenster auf Untergrund und erwartete Belastung abstimmen | Der vorhandene Reifen berechnet kombinierten Schlupf und lastabhängige Haftung. Reifentemperatur, Druck, Verschleiß und Sturzschub sind außerhalb dieses Modells |

Welche Einstellungen bei einem echten Auto verfügbar sind, hängt von Hardware und Reglement ab. Beim virtuellen Kompaktwagen lässt sich die serienmäßig offene Vorderachse innerhalb des Spielmodells sperren. [Peugeot Rally Cup, Technisches Reglement](https://www.peugeotrallycupiberia.com/wp-content/uploads/2020/08/Regulamento-Tecnico-Peugeot-Rally-Cup-Iberica-2020-EN.pdf) · [iRacing, FIA Cross Car Manual](https://s100.iracing.com/wp-content/uploads/2026/01/FIA-Cross-Car-V1.pdf)

## Bedienung und Vergleich

iRacing empfiehlt, zuerst mit der Grundabstimmung zu fahren und jeweils nur einen Parameter zu verändern. Gran Turismo 7 organisiert Änderungen auf fahrzeugspezifischen Einstellungsseiten, die separat angewendet werden können. In Rallye 3D zeigt die Auswahl deshalb den Werkswert und die Wirkung des Parameters an. Änderungen bleiben bis **Übernehmen** ein Entwurf. **Werkswerte laden** lässt sich ebenso verwerfen. Jeder Wagen behält seine eigene Abstimmung über Spielstarts hinweg. [iRacing, Setup-Leitfaden](https://support.iracing.com/support/solutions/articles/31000168572-iracing-setup-a-beginner-s-guide-on-how-to-get-started) · [Gran Turismo 7, Fahrzeugeinstellungen](https://www.gran-turismo.com/de/gt7/manual/carsettings/02)

Für einen Vergleich zuerst mit der Werksübersetzung messen, dann die Achsübersetzung um zwei Schritte erhöhen, übernehmen und noch einmal messen. Die blassen Kurven zeigen den vorigen abgeschlossenen Lauf desselben Autos während dieser Spielsitzung. Der kürzere Antrieb erhöht das Rollenmoment und verkürzt den Hochlauf. Um Stabilisatoren oder Bremsbalance zu vergleichen, dieselbe Kurve oder Bremszone mit möglichst gleicher Eingangsgeschwindigkeit fahren.

## Physikalische Grundlagen

Hulme et al. untersuchen, wie Spieler Fahrzeugdynamik durch interaktive Fahrversuche lernen. Eines ihrer Beispiele variiert die Verteilung der Wanksteifigkeit zur Untersuchung des Eigenlenkverhaltens. Unser Vierradmodell berechnet die elastische Wanksteifigkeit jeder Achse aus Radfederrate, Spurweite und Stabilisator. Steifere Vorderfedern erhöhen bei gleichem Wankwinkel die Radlastdifferenz vorne. Die Lastempfindlichkeit der Reifen verbindet das mit der verfügbaren Seitenkraft. Die Vorspur dreht das lokale Koordinatensystem jedes Rades und geht damit in Längs- und Querschlupf ein. [Hulme et al., *Experiential Learning in Vehicle Dynamics Education via Motion Simulation and Interactive Gaming* (2009)](https://doi.org/10.1155/2009/952524)

Tremlett et al. vergleichen offene, gesperrte und geregelte Differenziale in Kurvenmanövern. Im Spiel arbeitet eine passive, drehzahlsensitive Sperre. Ihr Ausgleichsmoment wird durch den gewählten Anteil am anliegenden Antriebsmoment begrenzt. Die Einstellung ist ein dimensionsloser Modellparameter. Die Optimierung und die geregelten Differenziale der Publikation gehen über das Spielmodell hinaus. [Tremlett et al., *Optimal control of motorsport differentials* (2015)](https://doi.org/10.1080/00423114.2015.1093150)

## Was der Prüfstand misst

![Gruppe-B-Auto auf der Werkstattbühne mit abgeschlossenen Leistungskurven](rollenpruefstand.jpg)

Ein Volllastlauf beginnt 500 1/min über Leerlauf im vierten Gang bei aufgebautem Ladedruck und endet am Drehzahlbegrenzer. Eine eigene Instanz des Rennantriebs liefert das Moment einschließlich Getriebeverlusten. Die gekoppelten Rollen laufen mit der Umfangsgeschwindigkeit der Reifen. Das auf die Räder bezogene Trägheitsmoment beträgt

`J_eff = Σ J_Rad+Antrieb + J_Rollen · (r_Reifen / r_Rolle)²`.

Das Radmoment beschleunigt diese Trägheit in Schritten von 1/240 s. An den Rollen ergeben sich `M = J_Rollen · α_Rolle` und `P = M · ω_Rolle`. Das Diagramm zeigt kW und Nm an den Rollen über der Motordrehzahl. Die beiden Spitzen können bei unterschiedlichen Drehzahlen liegen. Das feste Lastmodell verwendet 0,15 m Rollenradius und 29 kg·m² gemeinsame Rollen- und Schwungmassenträgheit. Es setzt schlupffreien Kontakt voraus und enthält keine Schleppleistungsmessung oder atmosphärische Korrektur zur Rückrechnung auf Motorleistung.

Auch bei realen Rollenprüfständen beeinflussen die eingestellte Last und die Drehzahlrampe den gemessenen Verlauf. Reproduzierbare Startbedingungen machen die Läufe innerhalb des Spiels vergleichbar. [*Influence of the Working Parameters of the Chassis Dynamometer on the Assessment of Tuning of Dual-Fuel Systems* (2022)](https://doi.org/10.3390/en15134869)
