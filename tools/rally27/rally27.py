"""
WRC 27 – Rally1-Wagen nach dem Reglement ab 2027, Schotter-/Bergrennen-Setup, ohne Logos.
Im Spiel umgewandelt von tools/convert_rally27.py.
Erzeugt das Modell per Python in Blender (4.2+) und exportiert eine .glb fuer Godot.

Ausfuehren:
  - Blender > Scripting > Datei oeffnen > Run Script   (ACHTUNG: leert die Szene!)
  - oder:  blender -b -P rally27.py

Massstab 1:1 (1 Blender-Einheit = 1 m).
Koordinaten: Ursprung = Boden, Mitte zwischen den Achsen.
  Blender:  Front zeigt nach -Y, Fahrerseite (Linkslenker) = +X, oben = +Z
  Godot (nach glTF-Import): Front zeigt nach +Z  -> passt direkt zu VehicleBody3D

Getrennte Objekte (Ursprung jeweils am Drehpunkt):
  body, hood (Scharnier hinten), door_L / door_R (Scharnier vorne),
  wheel_FL/FR/RL/RR (Radmitte, Drehachse X), caliper_* (statisch),
  steering_wheel (Drehachse = lokale Z in Blender = lokale Y in Godot), steering_column
"""
import bpy, bmesh, math, os
from mathutils.bvhtree import BVHTree
from mathutils import Vector, Matrix

# ------------------------------------------------------------------ Parameter
WHEELBASE   = 2.630          # Radstand des Vorbilds
TRACK       = 1.660          # Spurweite (Rally1 ~1665)
TIRE_OD     = 0.650          # Schotterreifen Aussendurchmesser
TIRE_W      = 0.205          # Schotterreifen Breite
RIM_D       = 15 * 0.0254    # 15"-Schotterfelge
RIDE_RAISE  = 0.0            # Hoehen sind bereits im Schotter-Setup vermessen
OVERHANG_K  = 1.0
ARCH_F      = (0.40, 0.48)   # Radausschnitt vorne: halbe Breite, Hoehe ueber Radmitte (gross wegen Federweg)
ARCH_R      = (0.42, 0.46)   # hinten
ARCH_ZC     = 0.34           # Mittelpunkt der Radausschnitte
BODY_COLOR  = (0.80, 0.81, 0.83, 1.0)   # neutral, ohne Logos/Beklebung
EXPORT_PATH = os.environ.get("RALLY27_EXPORT", "")
LIVERY      = os.environ.get("RALLY27_LIVERY", "none")   # "none" = einfarbig, "camo" = Test-Tarnfolie wie auf den Fotos   # leer = neben .blend bzw. im Home-Ordner

HWB = WHEELBASE / 2
R = RIDE_RAISE

def sc(s):
    """Ueberhaenge (vor Vorderachse / hinter Hinterachse) skalieren."""
    if s < 0: return s * OVERHANG_K
    if s > WHEELBASE: return WHEELBASE + (s - WHEELBASE) * OVERHANG_K
    return s

def W(s, x, z):  # Fahrzeugkoordinaten -> Blender  (s = Meter hinter Vorderachse)
    return (x, s - HWB, z)

# ------------------------------------------------------------------ Profile
class Pchip:
    def __init__(self, pts):
        pts = [(sc(a), b) for a, b in pts]
        self.x = [p[0] for p in pts]; self.y = [p[1] for p in pts]
        n = len(pts)
        h = [self.x[i+1]-self.x[i] for i in range(n-1)]
        d = [(self.y[i+1]-self.y[i])/h[i] for i in range(n-1)]
        m = [0.0]*n; m[0] = d[0]; m[-1] = d[-1]
        for i in range(1, n-1):
            if d[i-1]*d[i] <= 0: m[i] = 0.0
            else:
                w1 = 2*h[i]+h[i-1]; w2 = h[i]+2*h[i-1]
                m[i] = (w1+w2)/(w1/d[i-1]+w2/d[i])
        self.h, self.m = h, m
    def __call__(self, s):
        x, y, m = self.x, self.y, self.m
        if s <= x[0]: return y[0]
        if s >= x[-1]: return y[-1]
        i = max(k for k in range(len(x)-1) if x[k] <= s)
        h = x[i+1]-x[i]; t = (s-x[i])/h
        h00 = 2*t**3-3*t**2+1; h10 = t**3-2*t**2+t; h01 = -2*t**3+3*t**2; h11 = t**3-t**2
        return h00*y[i]+h10*h*m[i]+h01*y[i+1]+h11*h*m[i+1]

# Werte aus der Seitenansicht vermessen (Asphalt-Hoehen, RIDE_RAISE kommt dazu)
# Vermessen am Seitenfoto des 2027er Testwagens (Perspektive korrigiert, Dachhoehe ~1,48 m)
ZT = Pchip([(-0.673,0.58),(-0.64,0.66),(-0.59,0.705),(-0.507,0.76),(-0.25,0.84),(-0.10,0.88),(0.27,0.96),
            (0.425,1.00),(0.86,1.24),(1.207,1.42),(1.50,1.47),(1.81,1.48),(2.10,1.47),(2.40,1.43),
            (2.63,1.32),(2.99,1.25),(3.18,1.21),(3.28,1.12),(3.34,1.00),(3.37,0.90)])
ZB = Pchip([(-0.673,0.25),(-0.60,0.21),(0.0,0.20),(2.95,0.21),(3.10,0.30),(3.25,0.45),(3.37,0.55)])
# Grundkarosserie schmal (Serienwagen ~1,75 m), das Bodykit sitzt aussen drauf
WD = Pchip([(-0.673,0.64),(-0.64,0.72),(-0.58,0.77),(-0.48,0.805),(-0.38,0.815),(3.20,0.815),
            (3.30,0.79),(3.37,0.75)])
ZBELT = Pchip([(-0.673,0.55),(-0.60,0.69),(-0.507,0.79),(-0.25,0.87),(0.0,0.92),(0.25,0.96),(0.42,0.99),
               (0.65,0.97),(1.28,0.975),(1.60,1.03),(2.00,1.09),(2.40,1.10),(2.90,1.10),(3.18,1.08),
               (3.30,0.98),(3.37,0.88)])
WR = Pchip([(-0.673,0.45),(-0.50,0.55),(0.0,0.60),(0.30,0.62),(0.45,0.66),(0.75,0.65),(1.0,0.66),
            (1.80,0.66),(2.30,0.65),(2.50,0.63),(2.75,0.65),(2.90,0.67),(3.37,0.67)])
CROWN = Pchip([(-0.673,0.012),(0.40,0.015),(0.47,0.05),(1.21,0.045),(2.40,0.04),(2.74,0.03),(3.37,0.03)])

S_FRONT, S_REAR = -0.673, 3.37
HOOD_F, HOOD_R = -0.45, 0.40
DOOR_F, DOOR_R = 0.48, 1.56
WS = (0.47, 1.17); RG = (2.42, 2.74); QG = (9.0, 9.1); DG = (9.0, 9.1)   # QG leer: hinteres Seitenfenster wird als Dreieck aufprojiziert

HALF = 20                 # Punkte 0..20 je Haelfte
RING = 2 * HALF           # 40 Punkte pro Querschnitt

def section(s):
    zb, zt, w = ZB(s), ZT(s), WD(s)
    wr = min(WR(s), w - 0.06)
    H = zt - zb
    z3 = zb + min(0.09, 0.30*H)
    zsh = min(ZBELT(s), zt - 0.025)
    zsh = max(min(ZBELT(s), zt + 0.015), z3 + 0.02)      # Kotfluegel nur leicht ueber der Haube      # Kotfluegel duerfen hoeher als die Haube sein
    z11 = zsh + 0.015
    zre = max(min(zt - CROWN(s), zt - 0.004), zb + 0.5*H)
    p = [(0.0, zb), (w-0.12, zb), (w-0.035, zb+min(0.025, 0.1*H)), (w, z3)]
    for k in range(1, 7):                                   # Flanke 4..9
        z = z3 + (zsh - z3) * k / 7.0
        p.append((w - 0.006*math.sin(math.pi*k/7.0)*0 , z))
    p.append((w-0.012, zsh))                                # 10 Schulter
    p.append((w-0.045, z11))                                # 11
    a, b = Vector((w-0.045, z11)), Vector((wr, zre))
    for k in (1, 2, 3):                                     # 12..14 Glas/Seitenflaeche
        t = k/4.0
        q = a.lerp(b, t)
        p.append((q.x + 0.006*math.sin(math.pi*t), q.y))   # Seitenscheiben fast gerade
    p.append((wr, zre))                                     # 15 Dachkante
    for k in (1, 2, 3, 4):                                  # 16..19 Dach/Haube
        u = k/5.0
        p.append((wr*(1-u), zre + (zt-zre)*math.sin(u*math.pi/2)))
    p.append((0.0, zt))                                     # 20
    return p

def stations():
    req = [S_FRONT, -0.60, HOOD_F, 0.0, HOOD_R, WS[0], DOOR_F, WS[1], 1.21, DOOR_R,
           2.40, RG[0], RG[1], WHEELBASE, 3.18, 3.30, S_REAR]
    cand = []; s = S_FRONT
    while s < S_REAR:
        cand.append(s); s += 0.02 if (s < -0.50 or s > 3.15) else 0.035
    out = sorted(set(req))
    for c in cand:
        if min(abs(c-r) for r in out) > 0.012: out.append(c)
    return sorted(out)

def archs():
    return ((0.0,) + ARCH_F, (WHEELBASE,) + ARCH_R)

def ell(s0, a, b, zc, t):
    return (s0 + a*math.cos(t), zc + b*math.sin(t))

# ------------------------------------------------------------------ Materialien
MATS = {}
def make_mat(name, color, rough=0.5, metal=0.0, alpha=1.0, emit=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        if not m.use_nodes: m.use_nodes = True
    except Exception: pass
    bsdf = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs: bsdf.inputs[key].default_value = emit; break
        if "Emission Strength" in bsdf.inputs: bsdf.inputs["Emission Strength"].default_value = 1.0
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        for attr, val in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
            if hasattr(m, attr):
                try: setattr(m, attr, val)
                except Exception: pass
    m.use_backface_culling = False      # -> glTF doubleSided
    m.diffuse_color = color
    MATS[name] = m
    return m

ORDER = ["paint", "glass", "headlight", "grille", "black", "carbon", "tire", "rim",
         "brake", "caliper", "suede", "metal", "taillight", "marker", "vent", "led", "auxlight", "glossblack", "lens", "cage", "seat", "harness", "screen", "net", "button", "red", "trim_in"]
def setup_materials():
    make_mat("paint", BODY_COLOR, 0.25)
    make_mat("glass", (0.55, 0.62, 0.68, 1), 0.03, alpha=0.18)
    make_mat("headlight", (0.05, 0.055, 0.065, 1), 0.08, 0.8, emit=(0.05, 0.05, 0.06, 1))
    make_mat("led", (0.95, 0.97, 1.0, 1), 0.2, emit=(0.9, 0.92, 1.0, 1))
    make_mat("glossblack", (0.006, 0.006, 0.007, 1), 0.06)
    make_mat("lens", (0.03, 0.01, 0.01, 1), 0.04, 0.3)
    make_mat("cage", (0.86, 0.87, 0.86, 1), 0.35, 0.2)          # Ueberrollkaefig weiss
    make_mat("seat", (0.03, 0.03, 0.035, 1), 0.9)
    make_mat("harness", (0.70, 0.03, 0.03, 1), 0.8)
    make_mat("screen", (0.02, 0.05, 0.08, 1), 0.2, emit=(0.15, 0.55, 0.9, 1))
    make_mat("net", (0.02, 0.02, 0.02, 1), 0.9)
    make_mat("button", (0.75, 0.75, 0.75, 1), 0.4)
    make_mat("red", (0.80, 0.03, 0.02, 1), 0.4)
    make_mat("trim_in", (0.02, 0.02, 0.022, 1), 0.85)    # Innenseite der Karosserie
    make_mat("auxlight", (0.92, 0.94, 1.0, 1), 0.1, emit=(1.0, 0.98, 0.92, 1))   # Zusatzscheinwerfer (im Spiel Emission schalten)
    make_mat("grille", (0.015, 0.015, 0.015, 1), 0.7)
    make_mat("black", (0.02, 0.02, 0.02, 1), 0.8)
    make_mat("carbon", (0.03, 0.03, 0.035, 1), 0.35)
    make_mat("tire", (0.025, 0.025, 0.025, 1), 0.9)
    make_mat("rim", (0.12, 0.125, 0.13, 1), 0.55, 0.4)
    make_mat("brake", (0.35, 0.35, 0.36, 1), 0.5, 0.9)
    make_mat("caliper", (0.75, 0.55, 0.12, 1), 0.4, 0.3)
    make_mat("suede", (0.03, 0.03, 0.03, 1), 0.95)
    make_mat("metal", (0.4, 0.4, 0.42, 1), 0.3, 1.0)
    make_mat("taillight", (0.55, 0.02, 0.02, 1), 0.15, emit=(0.25, 0.0, 0.0, 1))
    make_mat("marker", (1.0, 0.35, 0.0, 1), 0.6)
    make_mat("vent", (0.01, 0.01, 0.01, 1), 0.9)
M = {n: i for i, n in enumerate(ORDER)}

# ------------------------------------------------------------------ Mesh-Builder
class MB:
    def __init__(self): self.v, self.f, self.m = [], [], []
    def add(self, verts, faces, mid):
        o = len(self.v); self.v += [tuple(v) for v in verts]
        for fc in faces: self.f.append([o+i for i in fc]); self.m.append(mid)
    def prism_sz(self, poly, x0, x1, mid, raise_z=True):
        n = len(poly); dz = R if raise_z else 0.0
        verts = [W(s_, x, z_+dz) for x in (x0, x1) for (s_, z_) in poly]
        faces = [[i, (i+1) % n, n+(i+1) % n, n+i] for i in range(n)]
        faces += [list(range(n))[::-1], [n+i for i in range(n)]]
        self.add(verts, faces, mid)
    def box(self, s0, s1, x0, x1, z0, z1, mid, raise_z=True):
        self.prism_sz([(s0, z0), (s1, z0), (s1, z1), (s0, z1)], x0, x1, mid, raise_z)
    def hexa(self, v8, mid):
        self.add(v8, [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]], mid)
    def lathe(self, prof, seg, mid, closed=False):
        """Profil [(r, a)] um lokale X-Achse drehen (a = axial)."""
        n = len(prof); verts = []
        for k in range(seg):
            t = 2*math.pi*k/seg
            for r, a in prof: verts.append((a, r*math.cos(t), r*math.sin(t)))
        faces = []
        last = n if closed else n-1
        for k in range(seg):
            k2 = (k+1) % seg
            for i in range(last):
                i2 = (i+1) % n
                faces.append([k*n+i, k*n+i2, k2*n+i2, k2*n+i])
        self.add(verts, faces, mid)
    def merge(self, me):
        o = len(self.v)
        self.v += [tuple(v.co) for v in me.vertices]
        for p in me.polygons:
            self.f.append([o+i for i in p.vertices]); self.m.append(p.material_index)
    def build(self, name, coll, recalc=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for n in ORDER: me.materials.append(MATS[n])
        me.polygons.foreach_set("material_index", self.m)
        me.update()
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        if recalc: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
        return ob

def newell(pts):
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a, b = Vector(pts[i]), Vector(pts[(i+1) % len(pts)])
        n.x += (a.y-b.y)*(a.z+b.z); n.y += (a.z-b.z)*(a.x+b.x); n.z += (a.x-b.x)*(a.y+b.y)
    return n

def set_origin(ob, p):
    p = Vector(p)
    ob.data.transform(Matrix.Translation(-p)); ob.location = p

def finish_shading(ob, angle=38):
    me = ob.data; bm = bmesh.new(); bm.from_mesh(me)
    thr = math.radians(angle)
    for f in bm.faces: f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) != 2: e.smooth = False
        else: e.smooth = e.calc_face_angle(0) < thr
    bm.to_mesh(me); bm.free()

# ------------------------------------------------------------------ Karosserie
def build_shell(coll):
    S = stations()
    verts = []
    for s in S:
        half = section(s)
        ring = [(y, z) for (y, z) in half] + [(-y, z) for (y, z) in half[HALF-1:0:-1]]
        for (x, z) in ring: verts.append(W(s, x, z + R))
    vid = lambda i, j: i*RING + (j % RING)
    parts = {"body": [], "hood": [], "door_L": [], "door_R": []}
    hidx = lambda j: j if j <= HALF else RING - j
    for i in range(len(S)-1):
        sm = 0.5*(S[i]+S[i+1])
        for j in range(RING):
            fc = [vid(i, j), vid(i+1, j), vid(i+1, j+1), vid(i, j+1)]
            hm = 0.5*(hidx(j) + hidx((j+1) % RING))
            side = "L" if j < HALF else "R"
            c = sum((Vector(verts[k]) for k in fc), Vector()) / 4
            cz, ax = c.z - R, abs(c.x)
            if HOOD_F - 1e-6 <= sm <= HOOD_R + 1e-6 and hm > 15:
                mat = "paint"
                parts["hood"].append((fc, mat)); continue
            if DOOR_F - 1e-6 <= sm <= DOOR_R + 1e-6 and 4 < hm < 15:
                mat = "glass" if (12 < hm < 15 and DG[0] <= sm <= DG[1]) else "paint"
                parts["door_" + side].append((fc, mat)); continue
            mat = "paint"
            if hm < 3: mat = "black"
            elif hm >= 16 and WS[0] <= sm <= WS[1]: mat = "glass"
            elif hm >= 16 and RG[0] <= sm <= RG[1]: mat = "glass"
            elif 12 < hm < 15 and QG[0] <= sm <= QG[1]: mat = "glass"
            parts["body"].append((fc, mat))
    # Orientierung pruefen (linke Flanke muss nach +X zeigen)
    flip = newell([verts[k] for k in [vid(len(S)//3, 6), vid(len(S)//3+1, 6), vid(len(S)//3+1, 7), vid(len(S)//3, 7)]]).x < 0
    def fix(fc): return fc[::-1] if flip else fc
    objs = {}
    for name, flist in parts.items():
        mb = MB()
        used = sorted({k for fc, _ in flist for k in fc}); remap = {k: n for n, k in enumerate(used)}
        mb.v = [verts[k] for k in used]
        for fc, mat in flist:
            mb.f.append([remap[k] for k in fix(fc)]); mb.m.append(M[mat])
        if name == "body":   # Endkappen vorne/hinten
            for i, want in ((0, -1), (len(S)-1, 1)):
                loop = [vid(i, j) for j in range(RING)]
                if newell([verts[k] for k in loop]).y * want < 0: loop = loop[::-1]
                mb.f.append([remap[k] for k in loop]); mb.m.append(M["paint"])
        objs[name] = mb.build(name, coll, recalc=False)
    return objs

def arch_boolean(body, coll):
    cut_coll = bpy.data.collections.new("_cutters"); bpy.context.scene.collection.children.link(cut_coll)
    zc = ARCH_ZC
    for s0, a, b in archs():
        for sg in (1, -1):
            mb = MB()
            poly = [ell(s0, a, b, zc, 2*math.pi*k/56) for k in range(56)]
            x0, x1 = sorted((sg*0.58, sg*1.4))
            mb.prism_sz(poly, x0, x1, M["black"], raise_z=False)
            mb.build("_cut", cut_coll)
    mod = body.modifiers.new("arches", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'; mod.operand_type = 'COLLECTION'; mod.collection = cut_coll
    mod.solver = 'EXACT'
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg))
    old = body.data; body.modifiers.clear(); body.data = me; bpy.data.meshes.remove(old)
    for o in list(cut_coll.objects): bpy.data.objects.remove(o)
    bpy.data.collections.remove(cut_coll)
    return zc

def cyl_y(mb, cx, cz, r, y0, y1, mid, seg=24, cap_mid=None):
    """Zylinder entlang der Fahrzeuglaengsachse (Blender-Y)."""
    v = []
    for y in (y0, y1):
        for k in range(seg):
            t = 2*math.pi*k/seg; v.append((cx + r*math.cos(t), y, cz + r*math.sin(t)))
    f = [[k, (k+1) % seg, seg+(k+1) % seg, seg+k] for k in range(seg)]
    o = len(mb.v); mb.add(v, f, mid)
    mb.f.append([o+k for k in range(seg)][::-1]); mb.m.append(cap_mid if cap_mid is not None else mid)
    mb.f.append([o+seg+k for k in range(seg)]); mb.m.append(mid)

def airfoil(le_s, le_z, chord, thick, aoa_deg, n=8):
    up, lo = [], []
    for k in range(n+1):
        t = k/n
        yt = 5*thick*(0.2969*math.sqrt(t)-0.126*t-0.3516*t*t+0.2843*t**3-0.1036*t**4)
        camber = -0.04*chord*math.sin(math.pi*t)          # nach unten gewoelbt = Abtrieb
        up.append((t*chord, camber*1 + yt*chord)); lo.append((t*chord, camber - yt*chord))
    pts = up + lo[::-1][1:-1]
    a = math.radians(aoa_deg)   # Hinterkante hoeher -> Abtrieb
    return [(le_s + x*math.cos(a) - y*math.sin(a), le_z + x*math.sin(a) + y*math.cos(a)) for x, y in pts]

TOP_BVH = None
def loft_mb(mb, rings, mid):
    m = len(rings[0]); o = len(mb.v)
    for r in rings: mb.v += [tuple(p) for p in r]
    for i in range(len(rings)-1):
        for j in range(m):
            j2 = (j+1) % m
            mb.f.append([o+i*m+j, o+i*m+j2, o+(i+1)*m+j2, o+(i+1)*m+j]); mb.m.append(mid)
    mb.f.append([o+j for j in range(m)][::-1]); mb.m.append(mid)
    mb.f.append([o+(len(rings)-1)*m+j for j in range(m)]); mb.m.append(mid)

def round_poly(pts, rad=0.08, n=6):
    pts = [Vector(p) for p in pts]
    if len(pts) < 3: return pts
    out = [pts[0]]
    for i in range(1, len(pts)-1):
        a, b, c = pts[i-1], pts[i], pts[i+1]
        d1, d2 = a - b, c - b; r = min(rad, d1.length*0.45, d2.length*0.45)
        p1, p2 = b + d1.normalized()*r, b + d2.normalized()*r
        for k in range(n+1):
            t = k/n; out.append((1-t)**2*p1 + 2*(1-t)*t*b + t**2*p2)
    out.append(pts[-1]); return out

def build_static_parts(zc):
    mb = MB()
    for s0, a, b in archs():
        for sg in (1, -1):
            # Radhausschale
            arc = [ell(s0, a-0.004, b-0.004, zc, math.radians(t)) for t in range(-20, 201, 10)]
            xi, xo = sg*0.58, sg*(WD(s0)-0.004)
            verts = [W(s_, x, z_) for x in (xi, xo) for (s_, z_) in arc]
            n = len(arc)
            mb.add(verts, [[i, i+1, n+i+1, n+i] for i in range(n-1)] + [list(range(n))], M["black"])
            # Bodykit nach Vorlage: vorne Band entlang des Radlaufs, hinten grosser Kasten
            zb_ = 0.22; t_in = math.asin(max(-1.0, (zb_ - zc)/b))
            inner = [ell(s0, a, b, zc, t_in + (math.pi - 2*t_in)*k/24) for k in range(25)]   # hinten unten -> vorne unten
            if s0 == 0.0:
                # nach den nachgezogenen Linien: flaches Band oben, kraeftige Finne hinter dem Rad
                outer = [(-0.43, 0.45), (-0.43, 0.60), (-0.35, 0.75), (-0.24, 0.80), (-0.12, 0.835), (0.0, 0.86),
                         (0.12, 0.88), (0.20, 0.898), (0.32, 0.912), (0.47, 0.915), (0.48, 0.78), (0.48, 0.47)]
                inner_f = [(0.40, 0.47), (0.40, 0.49), (0.37, 0.546), (0.325, 0.656), (0.288, 0.732), (0.242, 0.786),
                           (0.162, 0.819), (0.083, 0.828), (0.0, 0.826), (-0.12, 0.805), (-0.22, 0.785),
                           (-0.31, 0.73), (-0.37, 0.63), (-0.40, 0.45)]
                poly = outer + inner_f
            else:
                outer = [(1.72, zb_), (1.78, 0.32), (2.12, 0.80), (2.35, 0.865), (2.63, 0.875), (2.95, 0.865),
                         (3.18, 0.84), (3.30, 0.72), (3.33, 0.50), (3.20, 0.30)]
                poly = outer + inner
            n = len(poly); no = len(outer)
            x_in, x_out = sg*0.80, sg*0.9375
            vin = [W(s_, x_in, z_) for (s_, z_) in poly]
            vout = [W(s_, x_out - (sg*0.03 if k < no else 0.0), z_) for k, (s_, z_) in enumerate(poly)]
            o = len(mb.v); mb.v += [tuple(v) for v in vin + vout]
            for i in range(n):                                   # Seitenflaechen: zum Radlauf hin schwarz
                mb.f.append([o+i, o+(i+1) % n, o+n+(i+1) % n, o+n+i])
                mb.m.append(M["black"] if i >= no else M["paint"])
            mb.f.append([o+k for k in range(n)][::-1]); mb.m.append(M["black"])
            mb.f.append([o+n+k for k in range(n)]); mb.m.append(M["paint"])
    for sg in (1, -1):
        # Seitenschweller
        x0, x1 = sorted((sg*0.80, sg*0.925))
        mb.prism_sz([(0.47, 0.17), (1.76, 0.17), (1.76, 0.30), (1.72, 0.33), (0.51, 0.33), (0.47, 0.30)], x0, x1, M["carbon"])
        # Schmutzfaenger
        x0, x1 = sorted((sg*0.62, sg*0.91))
        mb.box(ARCH_F[0]+0.03, ARCH_F[0]+0.038, x0, x1, 0.05, 0.50, M["black"])
        mb.box(WHEELBASE+ARCH_R[0]+0.02, WHEELBASE+ARCH_R[0]+0.028, x0, x1, 0.05, 0.46, M["black"])
    # Auspuff im Heckstossfaenger (kein Diffusor)
    cyl_y(mb, -0.38, 0.625, 0.045, 3.27-HWB, 3.392-HWB, M["metal"], cap_mid=M["metal"])
    cyl_y(mb, -0.38, 0.625, 0.036, 3.30-HWB, 3.396-HWB, M["black"])
    # Dachspoiler, Dachhutze, Antenne
    mb.prism_sz([(1.16, 1.412), (1.46, 1.452), (1.46, 1.50), (1.24, 1.445)], -0.24, 0.24, M["carbon"])
    mb.prism_sz([(1.458, 1.456), (1.466, 1.456), (1.466, 1.496), (1.458, 1.496)], -0.22, 0.22, M["vent"])
    mb.box(2.20, 2.208, -0.004, 0.004, 1.46, 1.74, M["black"])
    # Heckfluegel nach Skizze: an jeder Seite eine Stuetze, die zugleich Endplatte ist.
    # Breiter Fuss auf der Heckklappe, nach hinten geneigt, in der Mitte tailliert (hohle Hinterkante),
    # oben laeuft sie auf die volle Profiltiefe aus. Oben das Blatt mit hochgezogener Abrisskante.
    WX = 0.66
    def surf(sk, x):
        q = TOP_BVH.ray_cast(Vector((x, sk - HWB, 3.0)), Vector((0, 0, -1)), 10)[0] if TOP_BVH else None
        return q.z if q is not None else ZT(sk) - 0.05
    under = [(3.02, 1.497), (3.10, 1.487), (3.20, 1.480), (3.30, 1.485), (3.355, 1.500)]   # Blatt-Unterseite
    for sg in (1, -1):
        x0, x1 = sorted((sg*WX, sg*(WX + 0.016)))
        foot_f, foot_r = 2.68, 2.93
        zf, zr = surf(foot_f, sg*WX) - 0.01, surf(foot_r, sg*WX) - 0.01
        front = [(foot_f, zf), (2.76, zf + 0.07), (2.86, zf + 0.15), (2.96, 1.465), (3.00, 1.488)]
        rear = [(3.30, 1.470), (3.20, 1.458), (3.10, 1.438), (3.02, 1.405), (2.97, 1.36), (2.945, zr + 0.05), (foot_r, zr)]
        mb.prism_sz(front + under + rear, x0, x1, M["carbon"], raise_z=False)
        # breiter Fuss (Montageplatte) auf der Heckklappe
        mb.prism_sz([(foot_f - 0.03, zf - 0.005), (foot_r + 0.03, zr - 0.005), (foot_r + 0.03, zr + 0.012),
                     (foot_f - 0.03, zf + 0.012)], *sorted((sg*(WX - 0.02), sg*(WX + 0.036))), M["carbon"], raise_z=False)
    # Blatt: gewoelbtes Profil mit hochgezogener Abrisskante (Gurney-Lippe)
    blade = [(3.012, 1.504), (3.05, 1.522), (3.12, 1.522), (3.22, 1.515), (3.31, 1.518), (3.36, 1.534),
             (3.385, 1.560), (3.398, 1.566), (3.392, 1.548), (3.372, 1.522), (3.33, 1.498), (3.22, 1.480),
             (3.10, 1.487), (3.03, 1.494)]
    mb.prism_sz(blade, -WX, WX, M["carbon"], raise_z=False)
    return mb

def build_door_extras(side):
    """Spiegel am jeweiligen Tuerobjekt."""
    mb = MB(); sg = 1 if side == "L" else -1
    x0, x1 = sorted((sg*0.80, sg*0.95))
    mb.prism_sz([(0.56, 0.98), (0.66, 0.985), (0.665, 1.08), (0.59, 1.09), (0.55, 1.04)], x0, x1, M["paint"])
    x0, x1 = sorted((sg*0.82, sg*0.942))
    mb.box(0.665, 0.669, x0, x1, 0.995, 1.07, M["metal"])
    return mb

def append_mb(ob, mb, recalc=True):
    tmp = mb.build("_tmp", bpy.context.scene.collection, recalc=recalc)   # Normalen der Anbauteile
    full = MB(); full.merge(ob.data); full.merge(tmp.data)
    tme = tmp.data; bpy.data.objects.remove(tmp); bpy.data.meshes.remove(tme)
    me = bpy.data.meshes.new(ob.name)
    me.from_pydata(full.v, [], full.f)
    for n in ORDER: me.materials.append(MATS[n])
    me.polygons.foreach_set("material_index", full.m); me.update()
    old = ob.data; ob.data = me; bpy.data.meshes.remove(old)


# ------------------------------------------------------------------ Aufprojizierte Details
def bvh_of(ob):
    bpy.context.view_layer.update()
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.transform(ob.matrix_world)
    t = BVHTree.FromBMesh(bm); bm.free(); return t

def patch(mb, bvh, ray, nu, nv, mid, offset=0.004, hfun=None):
    """Flaeche auf die Karosserie projizieren -> saubere Konturen fuer Lichter, Grills, Lufteinlaesse."""
    g = [[None]*(nv+1) for _ in range(nu+1)]
    for i in range(nu+1):
        for j in range(nv+1):
            o, d = ray(i/nu, j/nv); d = Vector(d).normalized()
            loc, nrm, idx, dist = bvh.ray_cast(Vector(o), d, 20.0)
            if loc is not None: g[i][j] = (loc, d)
    # glatte Normalen aus dem Gitter selbst (keine Risse an Kanten der Karosserie)
    raw = [[g[i][j][0] if g[i][j] else None for j in range(nv+1)] for i in range(nu+1)]
    for i in range(nu+1):
        for j in range(nv+1):
            if raw[i][j] is None: continue
            pu = [raw[k][j] for k in (i-1, i+1) if 0 <= k <= nu and raw[k][j] is not None]
            pv = [raw[i][k] for k in (j-1, j+1) if 0 <= k <= nv and raw[i][k] is not None]
            d = g[i][j][1]
            n = None
            if len(pu) >= 1 and len(pv) >= 1:
                tu = (pu[-1] - pu[0]) if len(pu) == 2 else (pu[0] - raw[i][j])
                tv = (pv[-1] - pv[0]) if len(pv) == 2 else (pv[0] - raw[i][j])
                n = tu.cross(tv)
            if n is None or n.length < 1e-9: n = -d
            n.normalize()
            if n.dot(d) > 0: n = -n
            g[i][j] = raw[i][j] + n*(offset + (hfun(i/nu, j/nv) if hfun else 0.0))
    o0 = len(mb.v); index = {}
    for i in range(nu+1):
        for j in range(nv+1):
            if g[i][j] is not None: index[(i, j)] = len(mb.v); mb.v.append(tuple(g[i][j]))
    for i in range(nu):
        for j in range(nv):
            q = [(i, j), (i+1, j), (i+1, j+1), (i, j+1)]
            if all(k in index for k in q):
                fc = [index[k] for k in q]
                o, d = ray((i+.5)/nu, (j+.5)/nv)
                if newell([mb.v[k] for k in fc]).dot(Vector(d)) > 0: fc = fc[::-1]
                mb.f.append(fc); mb.m.append(mid)

def front_ray(x0, x1, lo, hi):
    def f(u, v):
        x = x0 + (x1-x0)*u; z = lo(x) + (hi(x)-lo(x))*v
        return (x, -4.0, z + R), (0, 1, 0)
    return f

def lin(xs, ys, x):
    if x <= xs[0]: return ys[0]
    for i in range(len(xs)-1):
        if x <= xs[i+1]:
            t = (x - xs[i])/(xs[i+1]-xs[i]); return ys[i] + (ys[i+1]-ys[i])*t
    return ys[-1]

def door_glass(door, sg):
    """Tuerscheibe nach Linien, aufprojiziert auf die Tuer (bewegt sich mit)."""
    bvh = bvh_of(door); mb = MB()
    DS_ = [0.63, 0.70, 0.78, 0.86, 0.93, 1.01, 1.09, 1.16, 1.24, 1.32, 1.40, 1.47, 1.53]
    DH = [1.07, 1.16, 1.205, 1.24, 1.28, 1.313, 1.345, 1.369, 1.385, 1.392, 1.395, 1.395, 1.395]
    def ray(u, v):
        s_ = DS_[0] + (DS_[-1]-DS_[0])*u; lo = 1.00 + 0.03*u
        hi = min(lin(DS_, DH, s_), ZT(s_) - CROWN(s_) - 0.012)   # nicht ueber die Dachkante
        return (sg*3.0, s_-HWB, lo + (hi-lo)*v), (-sg, 0, 0)
    patch(mb, bvh, ray, 22, 6, M["glass"])
    return mb

def wrap_patch(mb, bvh, px, ps, sg, front, th0, th1, lo, hi, nu, nv, mid, offset=0.006):
    """Flaeche, die um eine Fahrzeugecke herumlaeuft: Strahlen von aussen auf eine senkrechte Achse
    (px, ps) im Inneren gerichtet, Winkel th0..th1 (0 = nach vorn/hinten, 90 = zur Seite)."""
    fy = -1.0 if front else 1.0
    def ray(u, v):
        th = math.radians(th0 + (th1 - th0)*u)
        d_out = Vector((sg*math.sin(th), fy*math.cos(th), 0.0))
        z = lo(u) + (hi(u) - lo(u))*v
        o = Vector((px, ps - HWB, z)) + d_out*3.0
        return tuple(o), tuple(-d_out)
    patch(mb, bvh, ray, nu, nv, mid, offset=offset)

def taillights(mb, bvh):
    """Heckleuchten: durchgehendes glanzschwarzes Band ueber die Heckklappe, darunter eine
    duenne rote Linie (mittig gerade, aussen nach unten gezogen) und an den Ecken grosse rote
    C-foermige Leuchten mit dunklem Innenteil, die um die Ecke auf die Seite laufen."""
    Z_TOP, X_IN, X_OUT = 1.125, 0.52, 0.745
    def red_z(ax):
        if ax <= 0.30: return 0.985
        t = min(1.0, (ax - 0.30)/(X_IN - 0.30)); t = t*t*(3 - 2*t)
        return 0.985 - 0.045*t
    def rear(x0, x1, lo, hi):
        def f(u, v):
            x = x0 + (x1-x0)*u; z = lo(abs(x)) + (hi(abs(x)) - lo(abs(x)))*v
            return (x, 6.0, z), (0, -1, 0)
        return f
    # schwarzes Band zwischen den Leuchten
    patch(mb, bvh, rear(-X_IN, X_IN, lambda a: red_z(a) + 0.016, lambda a: Z_TOP), 30, 4, M["glossblack"], offset=0.005)
    # rote Linie
    patch(mb, bvh, rear(-X_IN - 0.01, X_IN + 0.01, red_z, lambda a: red_z(a) + 0.018), 30, 1, M["taillight"], offset=0.009)
    for sg in (1, -1):
        # Eckleuchte: roter C-Rahmen, laeuft durchgehend um die Ecke
        # Seitenteil laeuft als Pfeil nach vorne aus: oben scharf schraeg bis zur Mitte,
        # unten erst gerundet, dann als gerade Unterkante zur Spitze
        U_C, Z_TIP = 0.50, 1.035
        def tl_hi(u):
            if u <= U_C: return Z_TOP
            return Z_TOP - (Z_TOP - Z_TIP)*(u - U_C)/(1 - U_C)
        def tl_lo(u):
            if u <= U_C: return 0.935
            t = (u - U_C)/(1 - U_C); return 0.935 + (Z_TIP - 0.935)*t**1.8
        wrap_patch(mb, bvh, sg*0.45, 3.02, sg, False, 6, 112, tl_lo, tl_hi, 72, 16, M["taillight"], offset=0.008)
        # dunkler Innenteil (nach innen offen)
        wrap_patch(mb, bvh, sg*0.45, 3.02, sg, False, 6, 42, lambda u: 0.965, lambda u: Z_TOP - 0.025,
                   12, 6, M["lens"], offset=0.011)

def body_patches(body):
    bvh = bvh_of(body); mb = MB()
    for sg in (1, -1):
        X = lambda a: sg*a
        # Scheinwerfer: innen spitz zulaufend, aussen hoch, laeuft durchgehend um die Ecke
        hl_hi = lambda u: 0.630 + 0.108*min(1.0, u/0.75)
        hl_lo = lambda u: 0.630 + 0.025*min(1.0, u/0.75) + 0.02*max(0.0, (u - 0.75)/0.25)
        wrap_patch(mb, bvh, sg*0.40, -0.40, sg, True, -31, 74, hl_lo, hl_hi, 30, 6, M["headlight"], offset=0.006)
        wrap_patch(mb, bvh, sg*0.40, -0.40, sg, True, -18, 66, lambda u: hl_hi(0.12 + 0.76*u) - 0.012,
                   lambda u: hl_hi(0.12 + 0.76*u) - 0.002, 26, 1, M["led"], offset=0.010)
        # hinteres Seitenfenster: vorne senkrecht, gerade Ober- und Unterkante, Spitze hinten rund
        S0, S1 = 1.63, 2.34
        hi_l = lambda x: 1.388 - 0.070*(x - S0)/(S1 - S0)
        lo_l = lambda x: 1.055 + 0.165*(x - S0)/(S1 - S0)
        r_tip = 0.5*(hi_l(S1) - lo_l(S1)) + 0.02
        s_c = S1 - r_tip
        def qwin(u, v, sg=sg):
            s_ = S0 + (S1 - S0)*(1 - (1 - u)**1.6)
            mid = 0.5*(hi_l(s_) + lo_l(s_)); half = 0.5*(hi_l(s_) - lo_l(s_))
            if s_ > s_c:
                half = min(half, r_tip*math.sqrt(max(0.0, 1.0 - ((s_ - s_c)/r_tip)**2)))
            return (sg*3.0, s_-HWB, mid - half + 2*half*v), (-sg, 0, 0)
        patch(mb, bvh, qwin, 28, 6, M["glass"], offset=0.004)
        # kleine Einlaesse zwischen Grill und Zusatzscheinwerfer
        patch(mb, bvh, front_ray(X(0.34), X(0.39), lambda x: 0.30, lambda x: 0.48), 3, 6, M["grille"])
        # Wabengitter am hinteren Seitenfenster
        def side_ray(u, v, sg=sg):
            s_ = 1.97 + 0.20*u; return (sg*3.0, s_-HWB, 0.90 + 0.15*v), (-sg, 0, 0)
        patch(mb, bvh, side_ray, 6, 5, M["vent"])
    # grosser Mittelgrill (Gitter)
    patch(mb, bvh, front_ray(-0.31, 0.31, lambda x: 0.26, lambda x: 0.52), 16, 8, M["grille"])
    # Rueckleuchten + dunkler unterer Heckbereich
    taillights(mb, bvh)
    patch(mb, bvh, lambda u, v: ((-0.74 + 1.48*u, 6.0, 0.56 + 0.12*v), (0, -1, 0)), 16, 3, M["black"])
    # runde Zusatzscheinwerfer in der Stossstange
    for sg in (1, -1):
        hit = bvh.ray_cast(Vector((sg*0.50, -4.0, 0.40)), Vector((0, 1, 0)), 20)[0]
        if hit is not None:
            cyl_y(mb, sg*0.50, 0.40, 0.092, hit.y - 0.03, hit.y + 0.04, M["black"], seg=28, cap_mid=M["headlight"])
            cyl_y(mb, sg*0.50, 0.40, 0.066, hit.y - 0.034, hit.y - 0.02, M["led"], seg=20)
    return mb

def hood_patches(hood):
    bvh = bvh_of(hood); mb = MB()
    def center(u, v):
        return (-0.28 + 0.56*u, (-0.32 + 0.24*v) - HWB, 4.0), (0, 0, -1)
    patch(mb, bvh, center, 10, 5, M["vent"], offset=0.003)
    # zwei Erhoehungen (Power-Bulges) links/rechts, vorne flach auslaufend, hinten am hoechsten
    for sg in (1, -1):
        def ray(u, v, sg=sg):
            return (sg*(0.27 + 0.30*u), (-0.20 + 0.58*v) - HWB, 4.0), (0, 0, -1)
        def h(u, v):
            across = math.sin(math.pi*u)**0.9
            along = math.sin(math.pi*min(1.0, v**0.55*0.98))**0.6 if v < 0.97 else 0.0
            return 0.050*across*along
        patch(mb, bvh, ray, 16, 18, M["paint"], offset=0.002, hfun=h)
    return mb

def ring_rrect(cx, cz, w, h, r, n=5):
    pts = []
    for (ox, oz, a0) in ((w/2-r, h/2-r, 0), (-w/2+r, h/2-r, 90), (-w/2+r, -h/2+r, 180), (w/2-r, -h/2+r, 270)):
        for k in range(n+1):
            a = math.radians(a0 + 90*k/n); pts.append((cx + ox + r*math.cos(a), cz + oz + r*math.sin(a)))
    return pts

def prism_y(mb, ring, y0, y1, mid, cap_front=None):
    n = len(ring); v = [(x, y, z) for y in (y0, y1) for (x, z) in ring]
    f = [[k, (k+1) % n, n+(k+1) % n, n+k] for k in range(n)]
    o = len(mb.v); mb.add(v, f, mid)
    mb.f.append([o+k for k in range(n)][::-1]); mb.m.append(cap_front if cap_front is not None else mid)
    mb.f.append([o+n+k for k in range(n)]); mb.m.append(mid)

def build_light_pod(coll, hood):
    """Rally-Lichtleiste (5 Zusatzscheinwerfer) auf der Haubenvorderkante als eigenes Objekt.
    Im Spiel per visible ein-/ausblenden; Material 'auxlight' fuer das Leuchten."""
    bvh = bvh_of(hood); mb = MB()
    hit = bvh.ray_cast(Vector((0.0, -0.36 - HWB, 4.0)), Vector((0, 0, -1)), 10)[0]
    zh = hit.z if hit is not None else ZT(-0.36)
    yb = -0.40 - HWB                     # Lage der Leiste (Blender-Y)
    zc = zh + 0.115                      # Mitte der Leuchten
    # Traeger quer + zwei Fuesse auf der Haube
    prism_y(mb, ring_rrect(0.0, zh + 0.035, 1.02, 0.025, 0.008, 2), yb - 0.02, yb + 0.02, M["black"])
    for x in (-0.30, 0.30):
        prism_y(mb, ring_rrect(x, zh + 0.012, 0.06, 0.03, 0.005, 2), yb - 0.05, yb + 0.05, M["black"])
    # 5 Leuchten mit abgerundet-quadratischem Gehaeuse
    for k in range(5):
        x = -0.40 + 0.20*k
        prism_y(mb, ring_rrect(x, zc, 0.175, 0.155, 0.045), yb - 0.10, yb - 0.02, M["black"], cap_front=M["black"])
        prism_y(mb, ring_rrect(x, zc, 0.145, 0.125, 0.035), yb - 0.104, yb - 0.098, M["auxlight"])
        prism_y(mb, ring_rrect(x, zc - 0.085, 0.03, 0.03, 0.008, 2), yb - 0.06, yb - 0.03, M["black"])   # Halter
    # zwei Stuetzstreben schraeg nach unten zur Stossstange
    for sg in (1, -1):
        top = Vector((sg*0.42, yb - 0.04, zh + 0.03))
        hit = TOP_BVH.ray_cast(Vector((sg*0.40, -4.0, 0.52)), Vector((0, 1, 0)), 10)[0] if TOP_BVH else None
        bot = hit + Vector((0, -0.005, 0)) if hit is not None else Vector((sg*0.40, -0.66 - HWB, 0.52))
        d = (bot - top); L = d.length; d.normalize()
        a = d.orthogonal().normalized()*0.008; b = d.cross(a).normalized()*0.008
        ring0 = [top + a*math.cos(t) * 1 + b*math.sin(t) for t in [2*math.pi*k/8 for k in range(8)]]
        ring1 = [p + d*L for p in ring0]
        loft_mb(mb, [ring0, ring1], M["metal"])
    ob = mb.build("light_pod", coll)
    set_origin(ob, (0.0, yb, zh + 0.035))
    finish_shading(ob, 40)
    return ob

def build_front_flap(coll, body):
    """Einteiliger Kunststoff-Flap, der unter der Frontschuerze von Radhaus zu Radhaus um die
    Stossstange laeuft (statt Lippe). Eigenes Objekt, Drehpunkt an der Oberkante (lokal X =
    Scharnierachse) -> kann im Spiel beim Aufsetzen nach hinten wegklappen."""
    bvh = bvh_of(body); mb = MB()
    z_top, z_bot = 0.235, 0.105
    cen = Vector((0.0, -0.05 - HWB, z_top))
    pts = []
    for k in range(49):
        th = math.radians(-78 + 156*k/48)              # rechts -> vorne -> links
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        hit = bvh.ray_cast(cen + d*2.5, -d, 3.0)[0]
        if hit is not None:
            pts.append((Vector((hit.x, hit.y, z_top)), d))
    rows = []
    for j in range(5):
        t = j/4; z = z_top + (z_bot - z_top)*t
        rows.append([p - d*0.004 + Vector((0, 0, z - z_top)) - d*0.010*t for p, d in pts])
    n = len(pts); o = 0
    for r in rows: mb.v += [tuple(q) for q in r]
    for j in range(4):
        for i in range(n-1):
            mb.f.append([j*n+i, j*n+i+1, (j+1)*n+i+1, (j+1)*n+i]); mb.m.append(M["black"])
    ob = mb.build("front_flap", coll, recalc=True)
    sol = ob.modifiers.new("thickness", 'SOLIDIFY'); sol.thickness = 0.008; sol.offset = 0.0
    set_origin(ob, (0.0, min(p.y for p, d in pts), z_top))
    finish_shading(ob, 40)
    return ob

def tube(mb, pts, r, mid, seg=10, rad=0.08):
    """Rohr entlang einer Polylinie (Ecken verrundet)."""
    path = round_poly([Vector(p) for p in pts], rad, 5)
    n = len(path); rings = []; N = None
    for i in range(n):
        T = (path[min(i+1, n-1)] - path[max(i-1, 0)]).normalized()
        if N is None:
            a = Vector((1, 0, 0)) if abs(T.x) < 0.9 else Vector((0, 1, 0)); N = (a - T*a.dot(T)).normalized()
        else:
            N = (N - T*N.dot(T)).normalized()
        B = T.cross(N)
        rings.append([path[i] + N*(r*math.cos(2*math.pi*k/seg)) + B*(r*math.sin(2*math.pi*k/seg)) for k in range(seg)])
    loft_mb(mb, rings, mid)

def Wv(s_, x, z): return Vector(W(s_, x, z))

def seat_mb(mb, x0):
    """Schalensitz, weit hinten montiert: Profil entlang Sitzflaeche + Lehne gezogen."""
    ctrl = [Wv(1.10, x0, 0.42), Wv(1.22, x0, 0.37), Wv(1.36, x0, 0.33), Wv(1.46, x0, 0.36),
            Wv(1.51, x0, 0.55), Wv(1.56, x0, 0.80), Wv(1.60, x0, 1.02), Wv(1.62, x0, 1.17)]
    path = []
    for i in range(len(ctrl)-1):                                     # Catmull-Rom
        p0, p1, p2, p3 = ctrl[max(i-1, 0)], ctrl[i], ctrl[i+1], ctrl[min(i+2, len(ctrl)-1)]
        for k in range(4):
            t = k/4
            path.append(0.5*((2*p1) + (-p0+p2)*t + (2*p0-5*p1+4*p2-p3)*t*t + (-p0+3*p1-3*p2+p3)*t**3))
    path.append(ctrl[-1])
    n = len(path); X = Vector((1, 0, 0)); rings = []; frames = []
    for i in range(n):
        T = (path[min(i+1, n-1)] - path[max(i-1, 0)]).normalized(); Nn = X.cross(T).normalized()
        t = i/(n-1)
        w = 0.235 if t < 0.82 else 0.235 - 0.05*(t-0.82)/0.18
        hb = 0.11 + 0.05*t + (0.06 if t > 0.82 else 0.0)              # Seitenwangen, oben Kopfstuetzen-Ohren
        prof = [(-w+0.03, -0.025), (w-0.03, -0.025), (w, 0.01), (w, hb), (w-0.035, hb+0.01), (w-0.075, 0.07),
                (w-0.11, 0.05), (-(w-0.11), 0.05), (-(w-0.075), 0.07), (-(w-0.035), hb+0.01), (-w, hb), (-w, 0.01)]
        rings.append([path[i] + X*a + Nn*b for a, b in prof]); frames.append((path[i], Nn))
    loft_mb(mb, rings, M["seat"])
    for dx in (-0.16, 0.16):                                           # Sitzschienen
        mb.box(1.12, 1.50, x0+dx-0.02, x0+dx+0.02, 0.24, 0.30, M["metal"], raise_z=False)
    return frames

def harness_mb(mb, x0, frames):
    n = len(frames)
    def strip(pts, w):
        rings = []
        for i, q in enumerate(pts):
            T = (pts[min(i+1, len(pts)-1)] - pts[max(i-1, 0)]).normalized()
            side = Vector((1, 0, 0)); Nn = T.cross(side).normalized()
            rings.append([q - side*w + Nn*0.002, q + side*w + Nn*0.002, q + side*w - Nn*0.002, q - side*w - Nn*0.002])
        loft_mb(mb, rings, M["harness"])
    top, lap = int(n*0.88), int(n*0.30)
    for dx in (-0.075, 0.075):                                         # Schultergurte ueber die Lehne
        pts = [Wv(2.12, x0+dx*1.2, 0.94)] + [frames[i][0] + Vector((dx, 0, 0)) + frames[i][1]*0.075 for i in range(top, lap, -1)]
        strip(pts, 0.024)
    for dx in (-0.18, 0.18):                                           # Beckengurte
        a = frames[lap-2][0] + Vector((dx, 0, 0)) + frames[lap-2][1]*0.07
        b = frames[lap][0] + frames[lap][1]*0.09
        strip([a, a.lerp(b, 0.5) + Vector((0, 0, 0.01)), b], 0.024)
    c = frames[lap][0] + frames[lap][1]*0.095
    mb.hexa([c + Vector(v) for v in ((-0.035, -0.035, -0.008), (0.035, -0.035, -0.008), (0.035, 0.035, -0.008), (-0.035, 0.035, -0.008),
                                     (-0.035, -0.035, 0.008), (0.035, -0.035, 0.008), (0.035, 0.035, 0.008), (-0.035, 0.035, 0.008))], M["metal"])

def build_interior(coll):
    objs = []
    # --- Schalensitze + Gurte
    for nm, x0 in (("seat_driver", 0.37), ("seat_codriver", -0.37)):
        mb = MB(); fr = seat_mb(mb, x0); ob = mb.build(nm, coll); finish_shading(ob, 45); objs.append(ob)
        mb = MB(); harness_mb(mb, x0, fr); ob = mb.build(nm.replace("seat", "harness"), coll); finish_shading(ob, 40); objs.append(ob)
    # --- Ueberrollkaefig (weiss)
    mb = MB(); r = 0.021; HS = 2.08
    def sym(pts): return [Wv(s_, x, z) for s_, x, z in pts]
    tube(mb, sym([(HS, 0.70, 0.24), (HS, 0.72, 0.95), (HS, 0.60, 1.37), (HS, -0.60, 1.37), (HS, -0.72, 0.95), (HS, -0.70, 0.24)]), r, M["cage"])
    tube(mb, sym([(0.52, 0.72, 0.24), (0.56, 0.73, 0.95), (1.22, 0.58, 1.36), (1.22, -0.58, 1.36), (0.56, -0.73, 0.95), (0.52, -0.72, 0.24)]), r, M["cage"])
    for sg in (1, -1):
        tube(mb, sym([(1.24, sg*0.58, 1.36), (HS - 0.02, sg*0.60, 1.37)]), r, M["cage"])          # Dachrahmen
        tube(mb, sym([(0.58, sg*0.74, 0.36), (HS - 0.03, sg*0.72, 0.90)]), r, M["cage"])          # Tuerkreuz
        tube(mb, sym([(0.62, sg*0.74, 0.88), (HS - 0.03, sg*0.72, 0.36)]), r, M["cage"])
        tube(mb, sym([(HS + 0.02, sg*0.59, 1.35), (3.05, sg*0.50, 0.50)]), r, M["cage"])          # Heckstreben
        mb.box(HS - 0.05, HS + 0.05, sg*0.70 - 0.05, sg*0.70 + 0.05, 0.24, 0.246, M["cage"], raise_z=False)
        mb.box(0.47, 0.57, sg*0.72 - 0.05, sg*0.72 + 0.05, 0.24, 0.246, M["cage"], raise_z=False)
    tube(mb, sym([(1.24, 0.58, 1.36), (HS - 0.02, -0.60, 1.37)]), r, M["cage"])                    # Dachkreuz
    tube(mb, sym([(1.24, -0.58, 1.36), (HS - 0.02, 0.60, 1.37)]), r, M["cage"])
    tube(mb, sym([(HS, 0.70, 0.27), (HS, -0.62, 1.33)]), r, M["cage"])                             # Diagonale
    tube(mb, sym([(HS + 0.02, 0.715, 0.92), (HS + 0.02, -0.715, 0.92)]), r, M["cage"])           # Gurtbuegel
    tube(mb, sym([(0.62, 0.73, 0.80), (0.62, -0.73, 0.80)]), r, M["cage"])                         # Armaturen-Strebe
    tube(mb, sym([(3.05, 0.50, 0.50), (3.05, -0.50, 0.50)]), r, M["cage"])                         # Querrohr Kofferraum
    ob = mb.build("roll_cage", coll); finish_shading(ob, 50); objs.append(ob)
    # --- Armaturentafel + kleiner Bildschirm vor dem Fahrer
    mb = MB()
    mb.prism_sz([(0.46, 0.82), (0.46, 0.97), (0.58, 0.99), (0.69, 0.965), (0.72, 0.91), (0.62, 0.84)], -0.72, 0.72, M["carbon"], raise_z=False)   # schlanke Armaturentafel
    # kleines Display, steht mit Fuss auf der Armaturentafel vor dem Fahrer (ueber dem Lenkrad sichtbar)
    mb.prism_sz([(0.60, 0.985), (0.70, 0.962), (0.70, 0.985), (0.62, 1.000)], 0.31, 0.43, M["black"], raise_z=False)   # Fussplatte
    mb.prism_sz([(0.655, 0.985), (0.685, 0.985), (0.705, 1.035), (0.675, 1.035)], 0.355, 0.385, M["black"], raise_z=False)   # Halter
    mb.prism_sz([(0.665, 1.025), (0.69, 1.025), (0.72, 1.125), (0.695, 1.125)], 0.29, 0.45, M["black"], raise_z=False)      # Gehaeuse
    mb.prism_sz([(0.692, 1.032), (0.696, 1.032), (0.724, 1.118), (0.720, 1.118)], 0.30, 0.44, M["screen"], raise_z=False)   # Bildschirm
    mb.prism_sz([(0.70, 0.90), (0.76, 0.90), (0.78, 0.96), (0.72, 0.96)], -0.52, -0.24, M["black"], raise_z=False)   # Tripmaster Beifahrer
    ob = mb.build("dashboard", coll); finish_shading(ob, 40); objs.append(ob)
    # --- Schalthebel und Handbremse rechts vom Fahrer, nebeneinander
    for nm, x, top, knob in (("shifter", 0.20, (1.30, 0.88), M["carbon"]), ("handbrake", 0.10, (1.34, 0.84), M["red"])):
        mb = MB()
        mb.box(1.16, 1.30, x - 0.035, x + 0.035, 0.42, 0.47, M["metal"], raise_z=False)
        base = Wv(1.23, x, 0.47); tip = Wv(top[0], x, top[1])
        tube(mb, [base, tip], 0.012, M["metal"], seg=8, rad=0.0)
        d = (tip - base).normalized()
        tube(mb, [tip - d*0.12, tip + d*0.02], 0.022, knob, seg=10, rad=0.0)
        ob = mb.build(nm, coll); set_origin(ob, tuple(base)); finish_shading(ob, 40); objs.append(ob)
    # --- Pedale
    mb = MB()
    for k, dx in enumerate((-0.09, 0.0, 0.08)):
        x = 0.37 + dx
        mb.prism_sz([(0.60, 0.30), (0.63, 0.30), (0.58, 0.40), (0.55, 0.40)], x - (0.035 if k != 2 else 0.04), x + (0.035 if k != 2 else 0.04), M["metal"], raise_z=False)
        tube(mb, [Wv(0.56, x, 0.38), Wv(0.48, x, 0.62)], 0.008, M["metal"], seg=6, rad=0.0)
    mb.prism_sz([(0.58, 0.26), (0.62, 0.26), (0.54, 0.46), (0.50, 0.46)], -0.55, -0.20, M["metal"], raise_z=False)   # Fussstuetze Beifahrer
    ob = mb.build("pedals", coll); finish_shading(ob, 40); objs.append(ob)
    # --- Ersatzrad liegend im Kofferraum + Netz
    sp = build_wheel("spare_wheel", coll)
    sp.location = W(2.74, 0.0, 0.42 + TIRE_W/2 + 0.002); sp.rotation_euler = (0.0, -math.pi/2, 0.0)
    finish_shading(sp, 50); objs.append(sp)
    mb = MB(); zt_, zf = 0.42 + TIRE_W + 0.008, 0.43
    s0, s1, xw = 2.38, 3.10, 0.42
    def zn(s_, x):                                                     # Netz liegt auf dem Reifen, faellt zum Rand ab
        rr = math.hypot((s_ - 2.74)/0.36, x/0.36)
        if rr <= 0.92: return zt_
        t = min(1.0, (rr - 0.92)/0.5); return zt_ + (zf - zt_)*(t*t*(3 - 2*t))
    for k in range(7):
        x = -xw + 2*xw*k/6
        tube(mb, [Wv(s0 + (s1 - s0)*j/16, x, zn(s0 + (s1 - s0)*j/16, x)) for j in range(17)], 0.004, M["net"], seg=5, rad=0.0)
        s_ = s0 + (s1 - s0)*k/6
        tube(mb, [Wv(s_, -xw + 2*xw*j/16, zn(s_, -xw + 2*xw*j/16)) for j in range(17)], 0.004, M["net"], seg=5, rad=0.0)
    for s_, x in ((s0, -xw), (s0, xw), (s1, -xw), (s1, xw)):           # Spanngurte zu den Kaefigstreben
        tube(mb, [Wv(s_, x, zf), Wv(3.0 if s_ > 2.7 else 2.30, x*1.15, 0.62 if s_ > 2.7 else 0.40)], 0.006, M["harness"], seg=6, rad=0.0)
    ob = mb.build("cargo_net", coll); finish_shading(ob, 60); objs.append(ob)
    return objs

def placeholders():
    """Schwarze Platzhalter, damit man bei offener Haube/Tuer nicht ins Leere schaut (Interieur folgt)."""
    mb = MB()
    mb.box(-0.55, 0.40, -0.56, 0.56, 0.40, 0.43, M["black"])        # Motorraumboden
    mb.box(0.41, 0.44, -0.62, 0.62, 0.40, 0.95, M["black"])         # Spritzwand
    mb.box(0.44, 2.45, -0.80, 0.80, 0.22, 0.24, M["black"])         # Kabinenboden
    mb.box(2.35, 3.12, -0.56, 0.56, 0.40, 0.42, M["black"])         # Kofferraumboden
    mb.box(2.33, 2.35, -0.56, 0.56, 0.24, 0.42, M["black"])         # Stufe Kabine/Kofferraum
    mb.box(0.44, 1.95, -0.13, 0.13, 0.24, 0.42, M["black"])         # Mitteltunnel
    return mb

# ------------------------------------------------------------------ Raeder
def build_wheel(name, coll):
    Rr, Wd, rr = TIRE_OD/2, TIRE_W, RIM_D/2
    mb = MB()
    # Karkasse (Lauffläche etwas tiefer, Profilbloecke darauf)
    tr = Rr - 0.011
    mb.lathe([(rr+0.012, -Wd*0.43), (rr+0.05, -Wd*0.50), (Rr-0.05, -Wd*0.50), (tr-0.004, -Wd*0.46),
              (tr, -Wd*0.40), (tr, Wd*0.40), (tr-0.004, Wd*0.46), (Rr-0.05, Wd*0.50), (rr+0.05, Wd*0.50),
              (rr+0.012, Wd*0.43)], 64, M["tire"])
    # Schotterprofil
    nb = 36
    for k in range(nb):
        for row, (a0, a1) in enumerate(((-Wd*0.46, -Wd*0.17), (-Wd*0.13, Wd*0.13), (Wd*0.17, Wd*0.46))):
            off = (0.5 if row == 1 else 0.0)
            t0 = 2*math.pi*(k+off)/nb; t1 = t0 + 2*math.pi/nb*0.55
            v = []
            for r in (tr-0.003, Rr):
                for (a, t) in ((a0, t0), (a1, t0), (a1, t1), (a0, t1)):
                    v.append((a, r*math.cos(t), r*math.sin(t)))
            mb.hexa(v, M["tire"])
    # Felge (aussen = +X): Scheibenrad mit 12 Loechern wie am Testwagen
    mb.lathe([(rr+0.014, -0.094), (rr-0.004, -0.090), (rr-0.012, -0.065), (rr-0.012, 0.062),
              (rr-0.004, 0.082), (rr+0.016, 0.088), (rr+0.016, 0.096), (rr-0.018, 0.096),
              (rr-0.030, 0.072), (0.120, 0.060), (0.070, 0.064), (0.040, 0.074), (0.0, 0.074)], 48, M["rim"])
    for k in range(12):
        t = 2*math.pi*k/12; cy, cz = 0.142*math.cos(t), 0.142*math.sin(t)
        hole = []
        for j in range(12):
            u = 2*math.pi*j/12; hole.append((0.0675, cy + 0.024*math.cos(u), cz + 0.026*math.sin(u)))
        mb.add(hole, [list(range(12))], M["black"])
    for k in range(5):
        t = 2*math.pi*k/5; cy, cz = 0.055*math.cos(t), 0.055*math.sin(t)
        nut = MB(); nut.lathe([(0.0, 0.088), (0.011, 0.088), (0.011, 0.070), (0.0, 0.070)], 6, M["metal"])
        mb.add([(a, y+cy, z+cz) for a, y, z in nut.v], [list(f) for f in nut.f], M["metal"])
    # Bremsscheibe 300 mm (Schotter)
    mb.lathe([(0.095, -0.030), (0.150, -0.030), (0.150, -0.002), (0.095, -0.002)], 48, M["brake"], closed=True)
    return mb.build(name, coll)

def build_caliper(name, coll, center, rear_sign):
    mb = MB(); cx, cy, cz = center
    a0, a1 = -0.050, 0.020
    t0, t1 = math.radians(35), math.radians(80)
    v = []
    for a in (a0, a1):
        for (r, t) in ((0.118, t0), (0.168, t0), (0.168, t1), (0.118, t1)):
            v.append((a, r*math.cos(t)*rear_sign, r*math.sin(t)))
    mb.hexa(v, M["caliper"])
    ob = mb.build(name, coll)
    return ob

# ------------------------------------------------------------------ Lenkrad
def build_steering(coll):
    mb = MB()
    Rm, rm = 0.165, 0.017
    seg, ss = 48, 10
    verts, faces = [], []
    for k in range(seg):
        t = 2*math.pi*k/seg
        for j in range(ss):
            p = 2*math.pi*j/ss
            r = Rm + rm*math.cos(p)
            verts.append((r*math.cos(t), r*math.sin(t), rm*math.sin(p)))
    for k in range(seg):
        for j in range(ss):
            faces.append([k*ss+j, ((k+1) % seg)*ss+j, ((k+1) % seg)*ss+(j+1) % ss, k*ss+(j+1) % ss])
    mb.add(verts, faces, M["suede"])
    # Markierung oben (12 Uhr)
    v = []
    for t in (math.radians(86), math.radians(94)):
        for (r, z) in ((Rm-rm*1.05, 0), (Rm, rm*1.05), (Rm+rm*1.05, 0), (Rm, -rm*1.05)):
            v.append((r*math.cos(t), r*math.sin(t), z))
    mb.hexa(v, M["marker"])
    # Speichen (3 Uhr, 9 Uhr, 6 Uhr), nach vorne geschuesselt
    for ang in (0, 180, 270):
        t = math.radians(ang); c, s_ = math.cos(t), math.sin(t)
        nx, ny = -s_, c
        v = []
        for zoff in (0.0, 0.006):
            for (r, w2, z) in ((0.040, 0.022, -0.050), (Rm-0.01, 0.016, -0.004),
                               (Rm-0.01, -0.016, -0.004), (0.040, -0.022, -0.050)):
                v.append((r*c + nx*w2, r*s_ + ny*w2, z + zoff))
        mb.hexa(v, M["metal"])
    # Nabe / Schnellverschluss
    hub = MB()
    hub.lathe([(0.0, -0.040), (0.048, -0.040), (0.048, -0.060), (0.032, -0.072), (0.030, -0.120), (0.0, -0.120)], 32, M["black"])
    # lathe dreht um X -> Achse auf Z umlegen: (a, y, z) -> (y, z, a)
    mb.add([(y, z, a) for (a, y, z) in hub.v], [list(f) for f in hub.f], M["black"])
    # Tastenfeld (Button-Plate) mit den meisten Schaltern
    def bx(x0, x1, y0, y1, z0, z1, mid):
        mb.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                 (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mid)
    bx(-0.085, 0.085, -0.055, 0.050, -0.046, -0.026, M["carbon"])
    cols = [M["button"], M["red"], M["button"], M["marker"]]
    for r_ in range(3):
        for c_ in range(4):
            x = -0.06 + c_*0.04; y = 0.028 - r_*0.032
            bx(x - 0.011, x + 0.011, y - 0.009, y + 0.009, -0.026, -0.018, cols[(r_ + c_) % 4] if r_ != 1 else M["button"])
    for x in (-0.068, 0.068):                                        # Drehschalter
        bx(x - 0.008, x + 0.008, -0.047, -0.031, -0.026, -0.012, M["metal"])
    bx(-0.03, 0.03, 0.048, 0.054, -0.06, -0.02, M["black"])           # Schaltwippen-Halter
    for x in (-0.115, 0.115):                                        # Schaltwippen
        bx(x - 0.03, x + 0.03, -0.01, 0.07, -0.07, -0.062, M["carbon"])
    ob = mb.build("steering_wheel", coll)
    col = MB()
    col.lathe([(0.0, 0.120), (0.022, 0.120), (0.022, 0.440), (0.0, 0.440)], 20, M["black"])   # Saeule bis unter die Armaturentafel
    col.v = [(y, z, -a) for (a, y, z) in col.v]
    cob = col.build("steering_column", coll)
    # Ausrichtung: lokale +Z zeigt zum Fahrer (nach hinten-oben), Saeulenwinkel 20 Grad
    ang = math.radians(20)
    Z = Vector((0, math.cos(ang), math.sin(ang)))
    Y = Vector((0, -math.sin(ang), math.cos(ang)))
    X = Y.cross(Z)
    pos = Vector(W(0.98, 0.37, 0.88 + R))
    mat = Matrix((X, Y, Z)).transposed().to_4x4(); mat.translation = pos
    ob.matrix_world = mat; cob.matrix_world = mat
    return ob, cob

# ------------------------------------------------------------------ Lackierung (optional)
CAMO_COLORS = [((0.80, 0.07, 0.10), 0.30), ((0.10, 0.11, 0.15), 0.25), ((0.95, 0.95, 0.95), 0.20),
               ((0.60, 0.70, 0.79), 0.17), ((0.42, 0.46, 0.52), 0.08)]

def make_camo_image(size=2048, cells=24, seed=7):
    """Geometrische Tarnfolie wie an den Testwagen: unregelmaessige Dreiecke in Rot, Dunkelblau,
    Weiss, Hellblau und Grau. Die Textur deckt 4 x 4 m ab (siehe livery_uvs)."""
    import numpy as np, random
    rnd = random.Random(seed)
    n = cells + 1; step = size / cells
    P = [[((i + (rnd.uniform(-0.38, 0.38) if 0 < i < cells else 0))*step,
           (j + (rnd.uniform(-0.38, 0.38) if 0 < j < cells else 0))*step) for j in range(n)] for i in range(n)]
    cols = [c for c, w in CAMO_COLORS]; wts = [w for c, w in CAMO_COLORS]
    img = np.zeros((size, size, 4), dtype=np.float32); img[..., 3] = 1.0
    def tri(a, b, c, col):
        xs = [a[0], b[0], c[0]]; ys = [a[1], b[1], c[1]]
        x0, x1 = max(int(min(xs)), 0), min(int(max(xs)) + 2, size)
        y0, y1 = max(int(min(ys)), 0), min(int(max(ys)) + 2, size)
        if x1 <= x0 or y1 <= y0: return
        X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        d = (b[1]-c[1])*(a[0]-c[0]) + (c[0]-b[0])*(a[1]-c[1])
        if abs(d) < 1e-9: return
        l1 = ((b[1]-c[1])*(X-c[0]) + (c[0]-b[0])*(Y-c[1]))/d
        l2 = ((c[1]-a[1])*(X-c[0]) + (a[0]-c[0])*(Y-c[1]))/d
        m = (l1 >= -1e-3) & (l2 >= -1e-3) & (1 - l1 - l2 >= -1e-3)
        sub = img[y0:y1, x0:x1, :3]; sub[m] = col
    for i in range(cells):
        for j in range(cells):
            a, b, c, d = P[i][j], P[i+1][j], P[i+1][j+1], P[i][j+1]
            pair = ((a, b, c), (a, c, d)) if rnd.random() < 0.5 else ((a, b, d), (b, c, d))
            for t in pair:
                tri(*t, rnd.choices(cols, wts)[0])
    im = bpy.data.images.new("T_Camo", size, size, alpha=False)
    im.pixels.foreach_set(img.ravel())
    im.pack()
    return im

def livery_uvs(ob, scale=4.0):
    """Box-Projektion in Weltkoordinaten (1 UV-Einheit = 4 m) -> Folie laeuft ueber Tueren/Haube weiter."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    mw = ob.matrix_world; nm = mw.to_3x3().inverted().transposed()
    for poly in me.polygons:
        n = (nm @ poly.normal); ax = max(range(3), key=lambda k: abs(n[k]))
        for li in poly.loop_indices:
            co = mw @ me.vertices[me.loops[li].vertex_index].co
            a, b = {0: (co.y, co.z), 1: (co.x, co.z), 2: (co.x, co.y)}[ax]
            uv.data[li].uv = (a/scale + 0.5, b/scale + 0.5)

def apply_livery(objs):
    bpy.context.view_layer.update()
    for ob in objs: livery_uvs(ob)
    if LIVERY != "camo": return
    m = MATS["paint"]; nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = make_camo_image()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.45            # Folie: etwas matter als Lack

def carve_window(ob, inside, min_nx=0.45):
    """Lack unter einer aufgesetzten Scheibe entfernen (Loch), Randflaechen schwarz (Fensterrahmen)."""
    bpy.context.view_layer.update()
    mw = ob.matrix_world; me = ob.data; bm = bmesh.new(); bm.from_mesh(me)
    pid = M["paint"]; kill = []
    for f in bm.faces:
        if f.material_index != pid: continue
        n = mw.to_3x3() @ f.normal
        if abs(n.x) < min_nx*n.length: continue
        cnt = 0
        for v in f.verts:
            w = mw @ v.co
            if inside(w.y + HWB, w.z, w.x): cnt += 1
        if cnt == len(f.verts): kill.append(f)
        elif cnt > 0: f.material_index = M["black"]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(me); bm.free()

def add_inner_liner(ob, depth=0.004):
    """Innenseite der Lackflaechen als eigene, nach innen zeigende schwarze Haut."""
    me = ob.data; bm = bmesh.new(); bm.from_mesh(me)
    pid = M["paint"]
    src = [f for f in bm.faces if f.material_index == pid]
    if not src: bm.free(); return
    bm.normal_update()
    vmap = {}
    for f in src:
        for v in f.verts:
            if v not in vmap: vmap[v] = None
    for v in list(vmap):
        ns = [f.normal for f in v.link_faces if f.material_index == pid]
        n = sum(ns, Vector()); n = n.normalized() if n.length > 0 else v.normal
        vmap[v] = bm.verts.new(v.co - n*depth)
    for f in src:
        try:
            nf = bm.faces.new([vmap[v] for v in reversed(f.verts)]); nf.material_index = M["trim_in"]; nf.smooth = True
        except ValueError:
            pass
    bm.to_mesh(me); bm.free()

def window_tests():
    def door_win(s_, z, x):
        if not (0.625 <= s_ <= 1.535): return False
        u = (s_ - 0.63)/(1.53 - 0.63)
        DS_ = [0.63, 0.70, 0.78, 0.86, 0.93, 1.01, 1.09, 1.16, 1.24, 1.32, 1.40, 1.47, 1.53]
        DH = [1.07, 1.16, 1.205, 1.24, 1.28, 1.313, 1.345, 1.369, 1.385, 1.392, 1.395, 1.395, 1.395]
        hi = min(lin(DS_, DH, s_), ZT(s_) - CROWN(s_) - 0.012)
        return 1.00 + 0.03*max(0.0, min(1.0, u)) - 0.004 <= z <= hi + 0.004
    S0, S1 = 1.63, 2.34
    hi_l = lambda x: 1.388 - 0.070*(x - S0)/(S1 - S0)
    lo_l = lambda x: 1.055 + 0.165*(x - S0)/(S1 - S0)
    r_tip = 0.5*(hi_l(S1) - lo_l(S1)) + 0.02; s_c = S1 - r_tip
    def quarter_win(s_, z, x):
        if not (S0 - 0.004 <= s_ <= S1): return False
        mid = 0.5*(hi_l(s_) + lo_l(s_)); half = 0.5*(hi_l(s_) - lo_l(s_))
        if s_ > s_c: half = min(half, r_tip*math.sqrt(max(0.0, 1.0 - ((s_ - s_c)/r_tip)**2)))
        return abs(z - mid) <= half + 0.004
    return door_win, quarter_win

# ------------------------------------------------------------------ Hauptprogramm
def main():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for me in list(bpy.data.meshes): bpy.data.meshes.remove(me)
    coll = bpy.context.scene.collection
    setup_materials()
    root = bpy.data.objects.new("Rally27", None); coll.objects.link(root)

    parts = build_shell(coll)
    body = parts["body"]
    zc = arch_boolean(body, coll)
    global TOP_BVH
    TOP_BVH = bvh_of(body)
    bp, hp = body_patches(body), hood_patches(parts["hood"])
    append_mb(body, build_static_parts(zc))
    append_mb(body, placeholders())
    append_mb(body, bp, recalc=False)
    append_mb(parts["hood"], hp, recalc=False)
    for side, sg in (("L", 1), ("R", -1)):
        dg = door_glass(parts["door_" + side], sg)
        append_mb(parts["door_" + side], build_door_extras(side))
        append_mb(parts["door_" + side], dg, recalc=False)

    # Scheiben: Lack darunter ausschneiden, Innenseiten schwarz
    door_win, quarter_win = window_tests()
    carve_window(parts["door_L"], door_win); carve_window(parts["door_R"], door_win)
    carve_window(body, quarter_win)
    for ob in parts.values(): add_inner_liner(ob)
    MATS["paint"].use_backface_culling = True
    MATS["trim_in"].use_backface_culling = True
    # Drehpunkte
    hood = parts["hood"]
    set_origin(hood, W(HOOD_R, 0.0, ZT(HOOD_R) - 0.02 + R))
    for side, sg in (("L", 1), ("R", -1)):
        set_origin(parts["door_" + side], W(DOOR_F, sg*(WD(DOOR_F) - 0.02), 0.70 + R))
    for ob in parts.values(): finish_shading(ob)
    build_light_pod(coll, hood)
    build_front_flap(coll, body)

    for nm, s0, sg in (("FL", 0.0, 1), ("FR", 0.0, -1), ("RL", WHEELBASE, 1), ("RR", WHEELBASE, -1)):
        wob = build_wheel("wheel_" + nm, coll)
        wob.location = W(s0, sg*TRACK/2, TIRE_OD/2)
        if sg < 0: wob.rotation_euler = (0, 0, math.pi)
        finish_shading(wob, 50)
        c = build_caliper("caliper_" + nm, coll, (0, 0, 0), 1)
        c.data.transform(Matrix.Scale(-1, 4, Vector((1, 0, 0))) if sg < 0 else Matrix.Identity(4))
        c.location = W(s0, sg*TRACK/2, TIRE_OD/2)
        bm = bmesh.new(); bm.from_mesh(c.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(c.data); bm.free()
        finish_shading(c)
    build_interior(coll)
    sw, sc_ = build_steering(coll)
    finish_shading(sw, 50); finish_shading(sc_, 50)

    apply_livery([o for o in coll.objects if o.type == 'MESH' and o.name in ('body', 'hood', 'door_L', 'door_R')])
    for ob in list(coll.objects):
        if ob is not root and ob.parent is None:
            ob.parent = root          # root liegt im Ursprung -> Transform bleibt gleich

    path = EXPORT_PATH
    if not path:
        base = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else os.path.expanduser("~")
        path = os.path.join(base, "rally27%s.glb" % ("_camo" if LIVERY == "camo" else ""))
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=True, export_yup=True)
    print("Exportiert:", path)

if __name__ == "__main__":
    main()
