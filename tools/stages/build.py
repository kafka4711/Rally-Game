"""Baut eine offene Wertungsprüfung aus WGS84-Mittellinie und Höhenraster (Meter)."""
import argparse
import base64
import gzip
import json
from pathlib import Path

import numpy as np
import rasterio
from rasterio.warp import transform as transform_crs
from scipy.ndimage import gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree
from shapely import LineString, contains_xy, box
import triangle

ROOT = Path(__file__).resolve().parents[2]
SOURCES = Path(__file__).parent / "sources"
OUT = ROOT / "godot/stages"
STEP = 5.0


def packed(a, dtype):
    return base64.b64encode(gzip.compress(np.asarray(a, dtype=dtype).tobytes(), mtime=0)).decode("ascii")


def metric_frame(geo, margin):
    # Lokale Tangentialebene um die Strecke, WGS84-Krümmungsradien in Metern.
    origin = geo.mean(axis=0)
    lat = np.radians(origin[1])
    d = 1 - 0.00669437999 * np.sin(lat)**2
    scale = np.pi/180 * 6378137 * np.array([np.cos(lat)/np.sqrt(d), -0.99330562001/d**1.5])
    xy = (geo-origin)*scale
    offset = xy.min(axis=0)-margin
    xy -= offset
    extent = np.ceil(xy.max(axis=0)+margin)
    return origin, scale, offset, xy, extent


def horizon_grid(elevation, extent, border, outer_lo, outer_hi):
    """Geschlossener Fernring. Der innerste Rand folgt den vier Kanten des Fahrgeländes."""
    count = 112
    fractions = np.arange(count, dtype=float) / count
    rows = []
    for layer in range(31):
        t = (layer / 30)**1.25
        lo = t*outer_lo
        hi = extent + t*(outer_hi-extent)
        corners = np.array([lo,[hi[0],lo[1]],hi,[lo[0],hi[1]]])
        ring = np.concatenate([a+(b-a)*fractions[:,None]
                               for a,b in zip(corners,np.roll(corners,-1,axis=0))])
        h = elevation(ring)
        if layer == 0:
            h = np.concatenate([a+(b-a)*fractions for a,b in zip(border,np.roll(border,-1))])
        rows.append(np.column_stack([ring[:,0],h,ring[:,1]]))
    return {"columns":4*count,"xyz":packed(np.concatenate(rows),"<f4")}


def build(stage_id, dem_path):
    meta = json.loads((SOURCES / f"{stage_id}.json").read_text())
    geo = np.loadtxt(SOURCES / f"{stage_id}.csv", delimiter=",", skiprows=1)
    origin, scale, offset, xy, extent = metric_frame(geo,meta["margin_m"])
    # Kleine Ecken der kartierten Polylinie abrunden, Endpunkte erhalten.
    middle = np.empty((2*(len(xy)-1), 2))
    middle[::2] = 0.85*xy[:-1]+0.15*xy[1:]
    middle[1::2] = 0.15*xy[:-1]+0.85*xy[1:]
    line = LineString(np.vstack([xy[0], middle, xy[-1]]))
    dist = np.linspace(0, line.length, int(np.ceil(line.length/STEP))+1)
    route = np.array([line.interpolate(s).coords[0] for s in dist])
    timing_line = route
    # Jenseits der Zeitmessung bleiben je 30 Meter Fahrbahn für die Aufstellung und den Auslauf.
    approach = np.arange(5, 31, 5)[:, None]
    first = (route[1]-route[0])/np.linalg.norm(route[1]-route[0])
    last = (route[-1]-route[-2])/np.linalg.norm(route[-1]-route[-2])
    route = np.vstack([route[0]-approach[::-1]*first,route,route[-1]+approach*last])
    axis = LineString(route)
    with rasterio.open(dem_path) as dem:
        raster = dem.read(1, masked=True).astype(np.float32).filled(np.nan)
        def elevation(points):
            ll = origin+(points+offset)/scale
            x, y = transform_crs("EPSG:4326", dem.crs, ll[:,0], ll[:,1])
            col, row = (~dem.transform)*(np.asarray(x), np.asarray(y))
            if min(col.min(), row.min()) < 1 or col.max() >= dem.width-1 or row.max() >= dem.height-1:
                raise ValueError("Strecke oder Umgebung außerhalb des DEM")
            h = map_coordinates(raster, [row-0.5,col-0.5], order=1)
            if not np.all(np.isfinite(h)):
                raise ValueError("Ungültige Geländehöhe")
            return h
        timing_profile = gaussian_filter1d(elevation(timing_line), meta["profile_sigma_m"]/STEP, mode="nearest")
        profile = np.concatenate([timing_profile[0]-approach[::-1,0]*(timing_profile[1]-timing_profile[0])/STEP,
                                  timing_profile,timing_profile[-1]+approach[:,0]*(timing_profile[-1]-timing_profile[-2])/STEP])
        chainage = np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(route,axis=0),axis=1))])-30
        half = meta["road_width"]/2
        # Geschlossene Zwangskanten am Straßen- und Bankettrand. Keine überlappenden Meshes.
        road = axis.buffer(half, cap_style="flat", join_style="round", quad_segs=3)
        verge = axis.buffer(half+1.25, cap_style="square", join_style="round", quad_segs=3)
        rings = [box(0,0,*extent).exterior.coords]
        for poly in [road,verge]:
            simplified = poly.simplify(0.13).segmentize(9)
            rings.extend([simplified.exterior.coords]+[r.coords for r in simplified.interiors])
        pts, segs = [], []
        for ring in rings:
            start = len(pts)
            pts.extend(list(ring)[:-1])
            segs.extend((i, i+1 if i+1 < len(pts) else start) for i in range(start,len(pts)))
        pts.extend(route[1:-1:2])
        step = meta["grid_m"]
        gx,gz = np.meshgrid(np.arange(step,extent[0],step),np.arange(step,extent[1],step))
        grid = np.column_stack((gx.ravel(),gz.ravel()))
        tree = cKDTree(route)
        pts.extend(grid[tree.query(grid)[0] > half+4])
        # Gelände näher an der Straße feiner abtasten.
        tangents = np.gradient(route, axis=0)
        normals = tangents[:,::-1]*[-1,1]
        normals /= np.linalg.norm(normals,axis=1)[:,None]
        for width, stride in [(half+8,3),(half+23,5)]:
            for side in [-1,1]:
                row = (route+side*width*normals)[::stride]
                pts.extend(row[tree.query(row)[0] > half+3])
        mesh = triangle.triangulate({"vertices":np.array(pts),"segments":np.array(segs)}, "pQ")
        v, faces = mesh["vertices"],mesh["triangles"]
        ground = elevation(v)
        delta, nearest = tree.query(v)
        # Exakte Projektion auf die benachbarten Segmente verhindert Treppen im Fahrbahnprofil.
        road_h = profile[nearest].copy()
        road_uv = np.column_stack([np.zeros(len(v)),chainage[nearest]])
        for start in [np.clip(nearest-1,0,len(route)-2),np.minimum(nearest,len(route)-2)]:
            axis_dir = route[start+1]-route[start]
            t = np.clip(np.sum((v-route[start])*axis_dir,axis=1)/np.sum(axis_dir**2,axis=1),0,1)
            length = np.linalg.norm(v-(route[start]+t[:,None]*axis_dir),axis=1)
            use = length <= delta+1e-8
            lateral = (axis_dir[:,0]*(v[:,1]-route[start,1])-axis_dir[:,1]*(v[:,0]-route[start,0]))/np.linalg.norm(axis_dir,axis=1)
            road_uv[use,0] = lateral[use]
            road_uv[use,1] = (chainage[start]+t*(chainage[start+1]-chainage[start]))[use]
            delta[use] = length[use]
            road_h[use] = (profile[start]+t*(profile[start+1]-profile[start]))[use]
        weight = np.clip((delta-half-1.25)/10,0,1)
        h = road_h+(ground-road_h)*weight**2*(3-2*weight)
        centers = v[faces].mean(axis=1)
        groups = np.where(contains_xy(road,*centers.T),2,np.where(contains_xy(verge,*centers.T),1,0))
        data = {"xyz":packed(np.column_stack([v[:,0],h,v[:,1]]),"<f4"),
                "road_uv":packed(road_uv,"<f4"),
                "faces":[packed(faces[groups==i],"<i4") for i in range(3)],
                "line":packed(np.column_stack([timing_line[:,0],timing_profile,timing_line[:,1]]),"<f4")}
        # Fernsicht endet innerhalb der verfügbaren Höhenkachel. Fahrphysik und Streckenraster bleiben lokal.
        corners = np.array([[0,0],[extent[0],0],extent,[0,extent[1]]])
        raster_box = dem.bounds
        llx, lly = transform_crs(dem.crs,"EPSG:4326",
                                 [raster_box.left,raster_box.right],[raster_box.top,raster_box.bottom])
        limit = (np.column_stack([llx,lly])-origin)*scale-offset
        lo = np.minimum(0,np.maximum(-10000,limit.min(axis=0)+120))
        hi = np.maximum(extent,np.minimum(extent+10000,limit.max(axis=0)-120))
        horizon = horizon_grid(elevation,extent,elevation(corners),lo,hi)
        (OUT/f"{stage_id}_horizon.json").write_text(json.dumps(horizon,separators=(",",":"))+"\n")
    meta["landmarks"] = [[k,*np.round((np.array([lon,lat])-origin)*scale-offset,1)] for k,lon,lat in meta["landmarks"]]
    route, profile = timing_line, timing_profile
    pick = np.unique(np.linspace(0,len(route)-1,min(len(route),320)).astype(int))
    meta.update(id=stage_id,extent=extent.tolist(),length_m=round(line.length),start_m=round(float(profile[0])),
                finish_m=round(float(profile[-1])),preview=np.column_stack([route[pick,0],profile[pick],route[pick,1]]).round(1).tolist())
    for name,obj in [(f"{stage_id}.json",meta),(f"{stage_id}_mesh.json",data)]:
        (OUT/name).write_text(json.dumps(obj,ensure_ascii=False,separators=(",",":"))+"\n")
    print(stage_id,meta["length_m"],meta["start_m"],meta["finish_m"],len(v),len(faces))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("id")
    parser.add_argument("dem", type=Path)
    args = parser.parse_args()
    build(args.id,args.dem)
