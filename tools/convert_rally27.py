# Wandelt den WRC 27 aus dem Generator tools/rally27/rally27.py in die Datendatei
# js/modelWrc27Data.js um. Der Generator baut das Auto; dieses Skript übernimmt, was das Spiel braucht:
#   - ein Rad als Vorlage (vorne rechts, mit Bremsscheibe und Sattel), Mitte im Ursprung
#   - das Lenkrad als eigenes Teil; Mitte und Achse kommen aus dem Drehpunkt des Generators
#     (lokale Z-Achse = Lenkachse), damit es sich beim Lenken um die eigene Nabe dreht
#   - die Tarnfolie als Textur (Box-Projektion des Generators, 1 UV-Einheit = 4 m)
#   - Fahrer und Beifahrer auf den Schalensitzen
#   - Kennzeichen vorne (Kennzeichenfeld im Stoßfänger) und hinten (Heckklappe), Startnummern an den Türen
# Die übrigen drei Räder und Bremssättel dienen nur der Vorschau.
#
# Aufruf (Blender 4.2 oder neuer, ohne Oberfläche):
#   Blender -b --factory-startup -P tools/convert_rally27.py -- js/modelWrc27Data.js [vorschau.png]
#
# Koordinaten des Generators: Meter, z oben, Fahrzeugfront -y, Fahrerseite +x, Ursprung am Boden
# mittig zwischen den Achsen. Spiel: Meter, +x vorne, +y oben, +z rechts.
import base64
import importlib.util
import math
import os
import sys
import tempfile
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import model_export as mx

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
DST = args[0] if args else None
PREVIEW = args[1] if len(args) > 1 else None

spec = importlib.util.spec_from_file_location('rally27', os.path.join(HERE, 'rally27', 'rally27.py'))
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
# Der Generator schreibt am Ende eine .glb; die landet im Temp-Ordner und wird nicht gebraucht.
gen.EXPORT_PATH = os.path.join(tempfile.gettempdir(), 'rally27_convert.glb')

CAMO_SIZE = 1024                          # Folie: 1024 px auf 4 m reichen für die großen Dreiecke
REAR_PLATE_Y = 0.80                       # Höhe des hinteren Kennzeichens auf der Heckklappe (m)
PLATE_SIZE = (0.52, 0.11)                 # Euro-Kennzeichen (m)
# Startnummernfeld an der Tür (Spielkoordinaten x0, y0, x1, y1): unter dem Fenster
DECAL_RECT = (0.02, 0.50, 0.56, 0.82)

# Materialien des Generators -> Materialnamen des Spiels (Farben in js/bodyWrc27.js)
MATERIALS = {'paint': 'carpaint'}
PREVIEW_COLORS = {
    'suit': (0.30, 0.012, 0.012), 'helmet': (0.88, 0.88, 0.88), 'visor': (0.005, 0.005, 0.006),
    'glove': (0.007, 0.007, 0.007), 'paper': (0.86, 0.85, 0.79),
}

bpy.ops.wm.read_factory_settings(use_empty=True)
gen.main()
bpy.context.view_layer.update()
root = bpy.data.objects['Rally27']


def G(x, y, z):
    """Spiel -> Generator."""
    return Vector((-z, -x, y))


def to_game(p):
    """Generator -> Spiel, p: (N, 3)."""
    q = np.asarray(p, dtype=np.float64).reshape(-1, 3)
    return np.stack([-q[:, 1], q[:, 2], -q[:, 0]], axis=1)


mx.to_game = to_game


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.diffuse_color = (*PREVIEW_COLORS.get(name, (0.5, 0.5, 0.5)), 1.0)
    return m


def link(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material(mat))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = root
    return o


# ---------------------------------------------------------------- Fahrer und Beifahrer
# Grundkörper in Spielkoordinaten; rot dreht um die Querachse. Sitze des Generators bei z = ±0,37,
# Sitzfläche ab x ≈ 0,2 nach hinten, Lehne bei x ≈ -0,25, Pedale bei x ≈ 0,7.

def add_box(bm, c, s, rot=0.0):
    r = bmesh.ops.create_cube(bm, size=1.0)
    ca, sa = math.cos(rot), math.sin(rot)
    for v in r['verts']:
        p = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
        p = Vector((p.x * ca - p.y * sa, p.x * sa + p.y * ca, p.z))
        v.co = G(c[0] + p.x, c[1] + p.y, c[2] + p.z)


def add_cyl(bm, p0, p1, r, seg=10):
    a, b = G(*p0), G(*p1)
    d = b - a
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=d.length)
    rot = d.normalized().to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ rot, verts=res['verts'])


def add_sphere(bm, c, r, scale=(1, 1, 1), seg=14):
    res = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2 + 2, radius=1.0)
    for v in res['verts']:
        v.co = G(c[0] + v.co.x * r * scale[0], c[1] + v.co.y * r * scale[1], c[2] + v.co.z * r * scale[2])


def build_crew(steer_obj):
    """Fahrer links (z < 0) mit den Händen am Lenkradkranz, Beifahrer rechts mit dem Aufschrieb."""
    out = {k: bmesh.new() for k in ('suit', 'helmet', 'visor', 'glove', 'paper')}
    sw = steer_obj.matrix_world
    rim_side = (sw.to_3x3() @ Vector((1, 0, 0))).normalized()   # quer im Lenkrad
    sc = to_game([sw.translation])[0]
    for z, driver in ((-0.37, True), (0.37, False)):
        su = out['suit']
        add_box(su, (-0.08, 0.47, z), (0.30, 0.13, 0.32))                       # Becken
        add_box(su, (-0.19, 0.74, z), (0.20, 0.46, 0.36), rot=-0.2)             # Oberkörper
        for s in (1, -1):
            add_cyl(su, (-0.02, 0.48, z + 0.10 * s), (0.37, 0.56, z + 0.11 * s), 0.065)   # Oberschenkel
            add_cyl(su, (0.37, 0.56, z + 0.11 * s), (0.68, 0.36, z + 0.11 * s), 0.05)     # Unterschenkel
        add_sphere(out['helmet'], (-0.21, 1.11, z), 0.135, (1.08, 1.05, 0.95))
        add_box(out['visor'], (-0.095, 1.11, z), (0.04, 0.08, 0.20), rot=0.2)
        for s in (1, -1):
            shoulder = (-0.20, 0.95, z + 0.19 * s)
            if driver:
                g = to_game([sw.translation + rim_side * 0.165 * s])[0]
                # Kranzseite, die zur Schulter dieser Seite zeigt
                if (g[2] - sc[2]) * s < 0:
                    g = to_game([sw.translation - rim_side * 0.165 * s])[0]
                hand = tuple(g)
                elbow = (0.03, 0.78, z + 0.25 * s)
            else:
                hand = (0.16, 0.72, z + 0.10 * s)
                elbow = (0.0, 0.70, z + 0.20 * s)
            add_cyl(su, shoulder, elbow, 0.045, seg=8)
            add_cyl(su, elbow, hand, 0.04, seg=8)
            add_sphere(out['glove'], hand, 0.045)
        if not driver:
            add_box(out['paper'], (0.18, 0.76, z), (0.16, 0.012, 0.22), rot=0.5)
    return [link('Crew_' + k, bm, k) for k, bm in out.items()]


# ---------------------------------------------------------------- Kennzeichen

body = bpy.data.objects['body']
dg = bpy.context.evaluated_depsgraph_get()
BODY_BVH = BVHTree.FromObject(body, dg)


def plate_at(y, front):
    """Kennzeichen mittig an der Front oder am Heck in Höhe y: Strahl von außen auf die Karosserie."""
    sign = 1.0 if front else -1.0
    hit, _, _, _ = BODY_BVH.ray_cast(G(sign * 3.0, y, 0.0), G(-sign, 0.0, 0.0))
    assert hit is not None, 'Kein Treffer für das Kennzeichen'
    c = to_game([hit])[0]
    return {'center': c.round(4).tolist(), 'normal': [sign, 0.0, 0.0],
            'width': PLATE_SIZE[0], 'height': PLATE_SIZE[1], 'depth': 0.0}


# Vorne: Mitte des Kennzeichenfelds (Material grille) im Stoßfänger
front_field = [f for f in body.data.polygons
               if body.data.materials[f.material_index].name == 'grille' and f.normal.y < -0.7
               and abs(f.center.x) < 0.4]
front_y = sum((body.matrix_world @ f.center).z for f in front_field) / len(front_field)
PLATES = [plate_at(front_y, True), plate_at(REAR_PLATE_Y, False)]

# ---------------------------------------------------------------- Teile auswählen

steer = bpy.data.objects['steering_wheel']
crew = build_crew(steer)
INTERIOR = {'seat_driver', 'seat_codriver', 'harness_driver', 'harness_codriver', 'roll_cage', 'dashboard',
            'pedals', 'shifter', 'handbrake', 'steering_column', 'cargo_net', 'spare_wheel'}
PREVIEW_ONLY = ['wheel_FL', 'wheel_RL', 'wheel_RR', 'caliper_FL', 'caliper_RL', 'caliper_RR']


def part_of(o):
    if o.name in ('wheel_FR', 'caliper_FR'):
        return 'wheel'
    if o == steer:
        return 'steer'
    if o.name in INTERIOR or o.name.startswith('Crew_'):
        return 'interior'
    return 'body'


# ---------------------------------------------------------------- Tarnfolie

def camo_data_url():
    img = gen.make_camo_image(size=CAMO_SIZE)
    path = os.path.join(tempfile.gettempdir(), 'rally27_camo.png')
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    with open(path, 'rb') as f:
        return 'data:image/png;base64,' + base64.b64encode(f.read()).decode()


# ---------------------------------------------------------------- Vorschau

def render_preview(path):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.color_type = 'MATERIAL'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.show_shadows = True
    scene.display.shading.show_cavity = True
    scene.render.resolution_x, scene.render.resolution_y = 1200, 800
    scene.world = bpy.data.worlds.new('w')
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    scene.collection.objects.link(cam)
    scene.camera = cam
    sw_rest = steer.matrix_basis.copy()
    glass = [o for o in root.children_recursive if o.type == 'MESH'
             and any(m and m.name == 'glass' for m in o.data.materials)]
    views = {  # Spielkoordinaten: Kamera, Ziel, Brennweite
        'a': ((5.5, 2.0, 4.5), (0, 0.7, 0), 50), 'b': ((-5.5, 2.3, -4.0), (0, 0.7, 0), 50),
        'c': ((7.0, 0.8, 0.01), (0, 0.7, 0), 50), 'd': ((0.01, 1.2, 6.5), (0, 0.7, 0), 50),
        'e': ((-7.0, 1.0, 0.01), (0, 0.7, 0), 50), 'f': ((0.2, 1.2, -2.4), (-0.05, 0.8, -0.1), 35),
        'g': ((-0.04, 1.11, -0.37), (9, 0.95, -0.37), 18),
        'h': ((-0.04, 1.11, -0.37), (9, 0.95, -0.37), 18),   # Lenkrad um 90° gedreht
    }
    base, ext = os.path.splitext(path)
    for k, (pos, target, lens) in views.items():
        steer.matrix_basis = sw_rest @ Matrix.Rotation(math.radians(90 if k == 'h' else 0), 4, 'Z')
        for o in glass:
            o.hide_render = k == 'f'
        cam.location = G(*pos)
        cam.data.lens = lens
        cam.rotation_euler = (G(*target) - G(*pos)).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = base + '_' + k + ext
        bpy.ops.render.render(write_still=True)
    steer.matrix_basis = sw_rest
    for o in glass:
        o.hide_render = False


if PREVIEW:
    render_preview(PREVIEW)

for name in PREVIEW_ONLY:
    bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)

# ---------------------------------------------------------------- Datei schreiben

if DST:
    bpy.context.view_layer.update()
    packer = mx.Packer()
    wheel = bpy.data.objects['wheel_FR']
    wheel_center = to_game([wheel.matrix_world.translation])[0]
    for o in [o for o in root.children_recursive if o.type == 'MESH']:
        pos, nrm, uv, mats = mx.triangles(o)
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)
        mats = np.array([MATERIALS.get(m, m) for m in mats])
        part = part_of(o)
        for mat in np.unique(mats):
            sel = mats == mat
            # Texturkoordinaten nur für die Folie auf dem Lack
            packer.add(part, str(mat), pos[sel], nrm[sel], uv[sel] if mat == 'carpaint' else None)
        if o.name in ('door_L', 'door_R'):
            sel = mx.decal_mask(pos, nrm, DECAL_RECT) & (mats == 'carpaint')
            side = 'L' if o.name == 'door_L' else 'R'
            if sel.any():
                packer.add('decal' + side, 'decal', pos[sel] + nrm[sel] * 0.003, nrm[sel])
    # Lenkrad: Drehpunkt und Lenkachse aus dem Generator, Achse zeigt nach vorne
    sw = steer.matrix_world
    steer_center = to_game([sw.translation])[0]
    steer_axis = -to_game([sw.to_3x3() @ Vector((0, 0, 1))])[0]
    steer_axis /= np.linalg.norm(steer_axis)
    steer_rot = mx.rot_to_x(steer_axis)

    def transform(part, p, n):
        if part == 'wheel':
            return p - wheel_center, n
        if part == 'steer':
            return (p - steer_center) @ steer_rot.T, n @ steer_rot.T
        return p, n

    packer.write(DST, 'WRC27_MODEL_DATA', {
        'plates': PLATES,
        'wheelCenter': wheel_center.round(4).tolist(),
        'wheelRadius': gen.TIRE_OD / 2,
        'steering': {'center': steer_center.round(4).tolist(), 'axis': steer_axis.round(4).tolist()},
        'decalRect': DECAL_RECT,
        'livery': camo_data_url(),
    }, 'tools/convert_rally27.py aus tools/rally27/rally27.py', transform)
