"""Fiktive Eifelprüfung. Alle Stationen, Querabstände und Höhen in Metern."""
import json
import random

import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import CubicHermiteSpline, CubicSpline, RBFInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
import triangle

from build import OUT, STEP, packed, horizon_grid

OUTBOUND = 2400
VILLAGE = (830, 1150)
HALF = 2.65
# Anfang und Ende des Bogens sowie neue Fahrtrichtung in Grad nach Osten.
BENDS = [(70,155,-35),(230,330,38),(375,435,71),(485,565,-8),
         (640,720,-66),(755,825,-12),(920,965,39),(1025,1075,-30),
         (1170,1260,-95),(1310,1390,-21),(1435,1510,53),
         (1550,1600,12),(1630,1700,-63),(1740,1820,29),
         (1850,1905,78),(1940,2020,-8),(2080,2150,-57),
         (2190,2280,14),(2300,2355,45)]
PROFILE = [(-30,481),(0,482),(165,489),(300,485),(460,487),(590,481),
           (730,473),(845,468),(950,467),(1060,468),(1160,468),
           (1300,475),(1430,484),(1550,487),(1650,483),(1800,490),
           (1940,495),(2080,503),(2200,500),(2340,504),(2430,507)]


def build():
    s = np.arange(0, OUTBOUND+1, STEP)
    angle = np.full(len(s), 7.)
    for start, end, heading in BENDS:
        t = np.clip((s-start)/(end-start), 0, 1)
        angle += (heading-angle[-1])*(.5-.5*np.cos(t*np.pi))
    a = np.radians(angle)
    tangent = np.column_stack((np.cos(a), np.sin(a)))
    delta = tangent[1:]+tangent[:-1]
    axis = np.vstack([[0, 0], np.cumsum(delta*STEP/np.linalg.norm(delta, axis=1)[:, None], axis=0)])
    # Südschleife über den Höhenrücken und den Bachgrund. Der Anschluss
    # übernimmt an beiden Enden die Tangente des ursprünglichen Feldwegs.
    guides = np.vstack([axis[-1], [1870,-55],[1860,45],[1770,135],[1640,145],
                        [1530,95],[1420,142],[1350,228],[1200,255],[1090,192],
                        [960,185],[845,280],[720,310],[605,270],[475,322],
                        [382,280],[295,201],[165,235],[60,203],[-65,205],
                        [-145,146],[-173,58],[-116,3],[-55,-6.75],axis[0]])
    knots = np.r_[0,np.cumsum(np.linalg.norm(np.diff(guides,axis=0),axis=1))]
    back = CubicSpline(knots,guides,bc_type=((1,tangent[-1]),(1,tangent[0])))
    fine = np.linspace(0,knots[-1],12001)
    arc = np.r_[0,np.cumsum(np.linalg.norm(np.diff(back(fine),axis=0),axis=1))]
    count = round(arc[-1]/STEP)
    samples = np.interp(np.linspace(0,arc[-1],count+1)[1:-1],arc,fine)
    axis = np.vstack([axis,back(samples)])
    tangents = back(samples,1)
    tangent = np.vstack([tangent,tangents/np.linalg.norm(tangents,axis=1)[:,None]])
    s = np.arange(len(axis))*STEP
    length = len(axis)*STEP
    axis += 540-axis.min(axis=0)
    extent = np.ceil(axis.max(axis=0)+540)
    # Gleiche Höhe, Steigung und Krümmung am Rundenschluss.
    heights = PROFILE[1:] + [(2550,511),(2730,498),(2900,493),(3130,504),
                             (3460,495),(3660,482),(3910,489),(4140,481),
                             (4360,469),(4580,476),(length-105,478),(length,482)]
    elevation = CubicSpline(*zip(*heights),bc_type="periodic")
    profile = elevation(s)
    # Das Dorf liegt in einer flachen Mulde. Dahinter steigen bewaldete Rücken auf.
    baseline = RBFInterpolator(axis[::16], profile[::16], smoothing=6000, degree=0,
                               kernel="linear")
    def hills(p):
        x, z = p.T
        return (504 + 26*np.sin(x*.006+z*.004) + 37*np.cos(z*.009-x*.004)
                + 12*np.cos(x*.016+z*.011) + 7*np.sin(z*.029-x*.013))

    normal = tangent[:, ::-1]*[-1, 1]
    # Nur die Dorfkurven feiner abtasten. Die ursprünglichen Stationen und
    # Tangenten bleiben auch an den Übergängen zur Geraden erhalten.
    bends = [np.arange(start, end, .5) for start, end, _ in BENDS
             if VILLAGE[0] <= start and end <= VILLAGE[1]]
    road_s = np.unique(np.concatenate([s, *bends]))
    path = CubicHermiteSpline(np.r_[s,length], np.vstack([axis,axis[0]]), np.vstack([tangent,tangent[0]]))
    road_normal = path(road_s, 1)[:, ::-1]*[-1, 1]
    road_normal /= np.linalg.norm(road_normal, axis=1)[:, None]
    # Querschnitt von der Fahrbahn über die Rinne und den Schrägbord zum Gehweg.
    edge = np.array([HALF,HALF+.10,HALF+.24,HALF+1.25])
    widths = np.r_[-edge[::-1],0.,edge]
    strip = (path(road_s)[:, None]+road_normal[:, None]*widths[:, None]).reshape(-1, 2)
    rows = np.arange(len(strip)).reshape(-1, len(widths))
    corners = np.array([[0,0],[extent[0],0],extent,[0,extent[1]]])
    # Zwangskanten halten Straße, Bankett und Außenfläche lückenlos zusammen.
    strands = [np.arange(len(strip), len(strip)+4), *np.vstack([rows,rows[0]]).T, *rows]
    segments = [np.column_stack((r[:-1], r[1:])) for r in strands]
    segments.append([[len(strip)+3,len(strip)]])
    tree = cKDTree(axis)
    points = [strip, corners]
    for width, stride in [(6,1),(10,2),(17,3),(29,4)]:
        for sign in (-1,1):
            p = (axis+normal*sign*width)[::stride]
            points.append(p[tree.query(p)[0] > width-.5])
    grid = np.mgrid[15:extent[0]:21,15:extent[1]:21].reshape(2,-1).T
    points.append(grid[tree.query(grid)[0]>32])
    mesh = triangle.triangulate(dict(vertices=np.vstack(points),segments=np.vstack(segments)), "pQ")
    v, faces = mesh["vertices"], mesh["triangles"]
    d, idx = tree.query(v)
    offset = v-axis[idx]
    along = np.sum(offset*tangent[idx],axis=1)
    across = np.sign(np.sum(offset*normal[idx],axis=1))*d
    uv = np.column_stack((across,s[idx]+along))
    uv[:len(strip)] = np.column_stack((np.tile(widths,len(road_s)),np.repeat(road_s,len(widths))))
    road = elevation(uv[:,1])
    def blend(lo,hi):
        t = np.clip((d-lo)/(hi-lo),0,1)
        return t*t*(3-2*t)
    x,z = v.T
    soft = baseline(v)+.55*np.sin(.07*x+.1*z)+2.4*np.sin(.03*x-.06*z)
    soft += (hills(v)-soft)*blend(36,460)
    # Flache Hofplätze verhindern, dass Außenwände am Hang im Erdreich verschwinden.
    yards = np.clip(np.minimum(uv[:,1]-775,1200-uv[:,1])/40,0,1)
    h = road+(soft-road)*(blend(4,60)*(1-yards)+blend(20,88)*yards)
    # Bord und Pflaster sind Teil des Fahrgitters. An den Einfahrten senkt sich
    # der Bord auf zwei Zentimeter, an beiden Ortsgrenzen läuft er ganz aus.
    for sign, entrances in [(-1,[845,875,895,965,995,1015,1070,1095,1120]),
                            (1,[865,885,910,965,990,1010,1030,1080,1105,1135])]:
        level = np.where(np.isin(s,entrances),.02,.12)
        level[(s<=VILLAGE[0]) | (s>=VILLAGE[1])] = 0.
        h[rows[:,widths*sign>=HALF+.24]] += np.interp(road_s,s,level)[:,None]
    # Bei allen Flächen bleiben die Randpunkte gemeinsam indiziert.
    inside = np.all(faces<len(strip),axis=1)
    sections = np.zeros(len(faces),int)
    sections[inside] = 1
    lane = inside & np.all(np.abs(uv[faces,0])<=HALF+.001,axis=1)
    station = uv[faces,1].mean(axis=1)
    sections[lane] = 2
    assert lane.sum()==4*len(road_s) and sum(sections==1)==3*lane.sum()
    # Eigenes Bankett für den Ort, damit dort kein loses Geröll auf dem Pflaster liegt.
    village = (station>=VILLAGE[0]) & (station<VILLAGE[1])
    sections[lane & village] = 3
    sections[(sections==1) & village] = 4
    line = np.column_stack((axis[:,0],profile,axis[:,1]))
    data = dict(xyz=packed(np.column_stack([x,h,z]),"<f4"),road_uv=packed(uv,"<f4"),
                faces=[packed(faces[sections==i],"<i4") for i in range(5)],line=packed(line,"<f4"))
    meta = dict(id="eifel",title="Eifel · Mühlenbach",kind="Rundkurs",circuit=True,record_id="eifel_ring",region="Deutschland · Rundkurs",
                description="Über die Feldkuppe hinunter nach Mühlenbach. Zwei enge Kurven auf Asphalt, dann durch den Wald und über die Südschleife zurück zum Start.",
                photo_credit="Mühlenbach · Spielansicht",surface="mixed",biome="eifel",road_width=HALF*2,seed=2409,landmarks=[],
                asphalt_segments=[int(k/STEP) for k in VILLAGE],extent=extent.tolist(),length_m=length,
                start_m=round(line[0,1]),finish_m=round(line[0,1]),preview=np.vstack([line[::2],line[0]]).round(1).tolist())
    horizon = horizon_grid(hills,extent,hills(corners),np.full(2,-5500),extent+5500)
    for suffix,obj in [("",meta),("_mesh",data),("_horizon",horizon)]:
        (OUT/f"eifel{suffix}.json").write_text(json.dumps(obj,ensure_ascii=False,separators=(",",":"))+"\n")


def wheat():
    """Durchbrochene Halme mit je zwei Blättern, Ähren und Grannen für die Nahreihen."""
    rng = random.Random(417)
    im = Image.new("RGBA",(1536,768))
    draw = ImageDraw.Draw(im)
    for _ in range(430):
        x = rng.randrange(im.width)
        y = rng.randrange(70,305)
        lean = rng.randrange(-65,75)
        light = rng.uniform(.68,1.08)
        def straw(k):
            return tuple(min(255,round(p*light*k)) for p in (230,181,86))
        draw.line([(x,768),(x+lean*.42,y+180),(x+lean,y)],straw(.83),rng.randrange(2,5))
        for sign in [-1,1]:
            b = y+rng.randrange(200,360)
            draw.polygon([(x,b),(x+sign*50,b-90),(x+sign*102,b-127),
                          (x+sign*45,b-72),(x,b+12)],straw(.7))
        for i in range(9):
            sign = (-1)**i
            a,b = x+lean+i*lean*.09,y-i*5
            draw.ellipse((a+sign*4-5,b-12,a+sign*4+5,b+3),straw(1.17-.16*(i%2)))
            draw.line([(a,b),(a+sign*14+lean*.25,b-31)],straw(1.13),1)
    im.resize((768,384),Image.Resampling.LANCZOS).save(OUT/"eifel/aehren.png")


def weathering():
    """Kachelbare Masken für Verfärbungen, senkrechte Ablaufspuren und Spritzer."""
    rng = np.random.default_rng(814)
    shape = (512, 512)

    def noise(radius):
        field = gaussian_filter(rng.standard_normal(shape),radius,mode="wrap")
        return (field-field.mean())/field.std()

    stains = .5 + .13*noise(35) + .105*noise(9) + .08*noise(2) + .06*noise(.5)
    runs = .8*noise((43,1.5)) + .5*noise((16,.6)) + .32*noise((6,.5))
    runs = np.maximum(0,runs-.55)*(.28+.38*stains)
    drops = np.maximum(0,noise(1.7)-1.65)*.78 + np.maximum(0,noise(.55)-1.38)*.7
    rgb = np.stack((stains,runs,drops),axis=2)
    Image.fromarray((np.clip(rgb,0,1)*255).round().astype("uint8")).save(OUT/"eifel/patina.png")


if __name__ == "__main__":
    build()
    wheat()
    weathering()
