"""Verbindet TIGER/Line 2024 aus El Paso und Teller bis zum Gipfel."""
import csv
import sys
import shapefile
from pathlib import Path

# Vom Gipfel talabwärts. LINEARID ist stabiler als die Reihenfolge im Shapefile.
IDS = "1102640833227 1102640833226 11025724909869 11025724909959 11025724909616".split()
roads = {}
for archive in sys.argv[1:]:
    with shapefile.Reader(archive) as reader:
        for record in reader.iterShapeRecords(fields=["LINEARID"]):
            if record.record[0] in IDS:
                roads[record.record[0]] = list(map(tuple, record.shape.points))
line = []
for road_id in IDS:
    part = roads[road_id]
    if line and part[-1] == line[-1]:
        part.reverse()
    if line and part[0] != line[-1]:
        raise ValueError(f"Lücke vor {road_id}")
    line.extend(part[1:] if line else part)
# Start am westlichen Rand des Fahrerlagerplatzes, im NAIP-Orthofoto lokalisiert.
cut = min(range(len(line)), key=lambda i: ((line[i][0]+105.0361)*0.78)**2+(line[i][1]-38.9221)**2)
sources = Path(__file__).parent / "sources"
line = list(reversed(line[:cut+1]))
# An dieser Kehre verläuft TIGER durch den Hang. Anschluss an zwei eindeutige Fixpunkte.
with (sources / "pikes_kehre.csv").open() as fix:
    correction = [(float(r["lon"]), float(r["lat"])) for r in csv.DictReader(fix)]
entry = line.index((-105.066525, 38.866335))
exit_index = line.index((-105.068158, 38.864602))
line[entry+1:exit_index] = correction
with (sources/"pikes_peak.csv").open("w") as out:
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow(["lon", "lat"])
    writer.writerows(line)
