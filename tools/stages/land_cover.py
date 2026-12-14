"""Erzeugt aus dem NAIP-Ausschnitt einer Prüfung eine Farbkarte für das Gelände."""
import argparse
import json
from pathlib import Path
from urllib.parse import urlencode

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter

from build import metric_frame

STAGES = Path(__file__).resolve().parents[2] / "godot/stages"


def build(stage, photo):
    meta = json.loads((STAGES / (stage+".json")).read_text())
    geo = np.loadtxt(Path(__file__).parent / "sources" / (stage+".csv"), delimiter=",", skiprows=1)
    origin, scale, offset, points, extent = metric_frame(geo,meta["margin_m"])
    nw, se = origin+offset/scale, origin+(offset+extent)/scale
    size = np.rint(extent/extent.max()*2304).astype(int)
    if photo is None:
        query = dict(bbox=",".join(f"{n:.9f}" for n in (nw[0],se[1],se[0],nw[1])),
                     bboxSR=4326, imageSR=4326, adjustAspectRatio="false",
                     size=f"{size[0]},{size[1]}", format="jpg", f="image")
        print("https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage?"+urlencode(query))
        return
    with Image.open(photo) as original:
        if original.size != tuple(size):
            raise ValueError("Bildabmessungen stimmen nicht mit dem angeforderten Ausschnitt überein")
        rgb = np.asarray(original.convert("RGB"), dtype=float)
    # Aktuelle Straßenfarbe durch umgebende Hangfarben ersetzen, auch in engen Kehren.
    mask = Image.new("L", tuple(size))
    px = points/extent*size
    ImageDraw.Draw(mask).line(list(map(tuple, px)), fill=255, width=max(3,round(24*size[0]/extent[0])))
    nearest = distance_transform_edt(np.asarray(mask)>0, return_distances=False, return_indices=True)
    colors = gaussian_filter(rgb[tuple(nearest)], (1.1,1.1,0))
    reduced = Image.fromarray(np.uint8(colors)).resize(tuple(size//2), Image.Resampling.LANCZOS)
    reduced.save(STAGES / (stage+"_land.jpg"), quality=90)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage")
    parser.add_argument("photo", nargs="?")
    args = parser.parse_args()
    build(args.stage,args.photo)
