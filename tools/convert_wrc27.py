# Wandelt das WRC27-Modell aus dem Generator tools/wrc27/rally_car_wrc27.py in die Datendatei
# js/modelWrcData.js um. Der Generator bleibt unverändert; dieses Skript übernimmt nur, was das
# Spiel braucht:
#   - ein Rad als Vorlage (vorne rechts, mit Bremsscheibe und Sattel), Mitte im Ursprung
#   - das Lenkrad als eigenes Teil; Mitte und Achse kommen aus dem Drehpunkt des Generators
#     (lokale Z-Achse = Lenkachse), damit es sich beim Lenken um die eigene Nabe dreht
#   - Lackfelder für die Lackierungen (carpaint, livery1–3, flare)
#   - Fahrer und Beifahrer (wie im bisherigen Modell, auf die neuen Sitze gesetzt)
#   - Kennzeichenflächen vorne und hinten, Startnummernfelder an den Türen
# Platzhalter-Decals, die Kollisionshülle und verdeckte Teile entfallen.
#
# Aufruf (Blender 4.2 oder neuer, ohne Oberfläche):
#   Blender -b --factory-startup -P tools/convert_wrc27.py -- js/modelWrcData.js [vorschau.png]
#
# Koordinaten des Generators: Meter, z oben, Fahrzeugfront -y, Fahrerseite +x, Ursprung am Boden
# mittig zwischen den Achsen. Spiel: Meter, +x vorne, +y oben, +z rechts.
import bpy
import bmesh
import importlib.util
import math
import os
import sys
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import model_export as mx

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
DST = args[0] if args else None
PREVIEW = args[1] if len(args) > 1 else None

spec = importlib.util.spec_from_file_location('wrc27', os.path.join(HERE, 'wrc27', 'rally_car_wrc27.py'))
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
gen.CFG['wheel_segments'] = 48            # halbe Segmentzahl: rund genug bei Spielgröße

# Lackfelder: Höhen (m) der Schnitte durch Karosserie und Türen
STRIPE_LOW, STRIPE_HIGH = 0.44, 0.48      # unter STRIPE_LOW livery1, dazwischen livery2
ROOF = 1.40                               # darüber livery3 (Dach)
# Startnummernfeld an der Tür (Spielkoordinaten x0, y0, x1, y1), passend zum Türdecal des Generators
DECAL_RECT = (-0.09, 0.49, 0.41, 0.81)

# Materialien des Generators -> Materialnamen des Spiels (Farben in js/bodyWrc.js)
MATERIALS = {
    'M_Livery_Paint': 'carpaint', 'M_Trim_Black': 'black', 'M_Underbody': 'black', 'M_WheelWell': 'black',
    'M_Glass': 'windowglass', 'M_Tire': 'tire', 'M_Rim': 'rim', 'M_BrakeDisc': 'brakedisk',
    'M_Caliper': 'caliper', 'M_Steel': 'steel', 'M_RollCage': 'cage', 'M_Aluminium': 'alu',
    'M_Damper_Gold': 'damper', 'M_Spring': 'spring', 'M_Rubber': 'rubber', 'M_Seat_Fabric': 'seat',
    'M_Seat_Accent': 'seataccent', 'M_Harness': 'harness', 'M_Dash': 'interior', 'M_Composite': 'carbon',
    'M_Screen': 'screen', 'M_Buttons': 'button', 'M_Buttons_Red': 'red', 'M_Indicator': 'orangeglass',
    'M_Reverse': 'clearglass', 'M_GlossBlack': 'glossblack', 'M_HeadLens': 'clearglass',
    'M_TailLens': 'redglass', 'M_Headlight': 'headlight', 'M_Taillight': 'redglass', 'M_Grille': 'grille',
    'M_Red': 'red', 'M_Yellow': 'yellow', 'M_Engine': 'engine', 'M_MirrorGlass': 'mirror',
    'M_Exhaust': 'exhaust',
}
# Vorschaufarben der zusätzlichen Materialien (Blender, linear)
PREVIEW_COLORS = {
    'livery1': (0.006, 0.024, 0.15), 'livery2': (0.05, 0.32, 0.75), 'livery3': (0.006, 0.024, 0.15),
    'flare': (0.006, 0.024, 0.15), 'suit': (0.012, 0.05, 0.25), 'helmet': (0.88, 0.88, 0.88),
    'visor': (0.005, 0.005, 0.006), 'glove': (0.007, 0.007, 0.007), 'paper': (0.86, 0.85, 0.79),
}

# Dreiecke: Anteil, der nach der Reduktion bleibt (Richtwert: Modell unter 100 000 Dreiecken)
RATIOS = {
    'Body': 0.25, 'RearFlare_L': 0.3, 'RearFlare_R': 0.3, 'Fender_Vents': 0.15, 'RearVents': 0.15,
    'Hood': 0.3, 'Door_L': 0.35, 'Door_R': 0.35, 'AuxLights': 0.3, 'Seat_Driver': 0.4,
    'Seat_CoDriver': 0.4, 'Headlight_L': 0.3, 'Headlight_R': 0.3, 'AirCurtains': 0.3,
    'Taillight_L': 0.3, 'Taillight_R': 0.3, 'Glass_Windshield': 0.5, 'Glass_Quarter': 0.5,
    'Door_L_Glass': 0.5, 'Door_R_Glass': 0.5, 'RollCage': 0.6, 'FenderFlare_L': 0.6, 'FenderFlare_R': 0.6,
}
for corner in ('FL', 'FR', 'RL', 'RR'):
    RATIOS['Spring_' + corner] = 0.15

bpy.ops.wm.read_factory_settings(use_empty=True)
root, parts = gen.build()
bpy.context.view_layer.update()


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
    bpy.data.collections[gen.CFG['collection']].objects.link(o)
    o.parent = root
    return o


# ---------------------------------------------------------------- Fahrer und Beifahrer
# Grundkörper in Spielkoordinaten (wie tools/build_wrc.py); rot dreht um die Querachse.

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
    out = {k: bmesh.new() for k in ('suit', 'helmet', 'visor', 'glove', 'black', 'paper')}
    sw = steer_obj.matrix_world
    rim_side = (sw.to_3x3() @ Vector((1, 0, 0))).normalized()   # quer im Lenkrad
    sc = to_game([sw.translation])[0]
    for z, driver in ((-0.38, True), (0.38, False)):
        su = out['suit']
        add_box(su, (-0.22, 0.56, z), (0.36, 0.14, 0.34))                       # Becken
        add_box(su, (-0.32, 0.84, z), (0.22, 0.48, 0.38), rot=-0.25)            # Oberkörper
        for s in (1, -1):
            add_cyl(su, (-0.10, 0.58, z + 0.10 * s), (0.33, 0.62, z + 0.11 * s), 0.065)   # Oberschenkel
            add_cyl(su, (0.33, 0.62, z + 0.11 * s), (0.64, 0.44, z + 0.11 * s), 0.05)     # Unterschenkel
        add_sphere(out['helmet'], (-0.32, 1.17, z), 0.135, (1.08, 1.05, 0.95))
        add_box(out['visor'], (-0.205, 1.17, z), (0.04, 0.08, 0.20), rot=0.2)
        add_box(out['black'], (-0.40, 1.06, z), (0.14, 0.06, 0.30))             # Nackenstütze
        for s in (1, -1):
            shoulder = (-0.28, 1.02, z + 0.19 * s)
            if driver:
                g = to_game([sw.translation + rim_side * 0.165 * s])[0]
                # Kranzseite, die zur Schulter dieser Seite zeigt
                if (g[2] - sc[2]) * s < 0:
                    g = to_game([sw.translation - rim_side * 0.165 * s])[0]
                hand = tuple(g)
                elbow = (-0.06, 0.82, z + 0.25 * s)
            else:
                hand = (0.12, 0.80, z + 0.10 * s)
                elbow = (-0.05, 0.78, z + 0.20 * s)
            add_cyl(su, shoulder, elbow, 0.045, seg=8)
            add_cyl(su, elbow, hand, 0.04, seg=8)
            add_sphere(out['glove'], hand, 0.045)
        if not driver:
            add_box(out['paper'], (0.14, 0.83, z), (0.16, 0.012, 0.22), rot=0.5)
    return [link('Crew_' + k, bm, k) for k, bm in out.items()]


# ---------------------------------------------------------------- Kennzeichen aus den Decals

def plate_from(name, front):
    o = bpy.data.objects[name]
    pos, nrm, _, _ = mx.triangles(o)
    p = mx.plate(pos, nrm)
    p['normal'] = [1.0 if front else -1.0, 0.0, 0.0]
    p['depth'] = 0.0
    return p


PLATES = [plate_from('Decal_FrontFlap', True), plate_from('Decal_RearPlate', False)]

# ---------------------------------------------------------------- Teile auswählen

steer = bpy.data.objects['SteeringWheel']
crew = build_crew(steer)
interior = bpy.data.objects['Interior']
drop = ['Collision_Hull', 'SpareWheel'] + [o.name for o in root.children_recursive if o.name.startswith('Decal_')]
for c in ('FL', 'RL', 'RR'):
    drop += ['Wheel_' + c, 'BrakeDisc_' + c, 'Caliper_' + c]
for c in ('FL', 'FR', 'RL', 'RR'):
    drop.append('Upright_' + c)                    # säße im drehenden Rad und ist verdeckt
KEEP_PREVIEW = ['Wheel_FL', 'Wheel_RL', 'Wheel_RR']   # nur für die Vorschau


def part_of(o):
    if o.name in ('Wheel_FR', 'BrakeDisc_FR', 'Caliper_FR'):
        return 'wheel'
    if o == steer:
        return 'steer'
    if o.name == 'SteeringColumn' or o.name.startswith('Crew_'):
        return 'interior'
    p = o.parent
    while p is not None:
        if p == interior:
            return 'interior'
        p = p.parent
    return 'body'


for name in drop:
    if name in KEEP_PREVIEW:
        continue
    o = bpy.data.objects.get(name)
    if o:
        bpy.data.objects.remove(o, do_unlink=True)

meshes = [o for o in root.children_recursive if o.type == 'MESH']
shared = {'WheelMesh_L', 'WheelMesh_R'}
for o in meshes:
    if o.data.users > 1 and o.data.name not in shared:
        o.data = o.data.copy()

# ---------------------------------------------------------------- Dreiecke reduzieren

bpy.ops.object.select_all(action='DESELECT')
mx.reduce([o for o in meshes if o.name in RATIOS], lambda o: RATIOS[o.name])

# ---------------------------------------------------------------- Lackfelder

def bands(o, flare=False):
    me = o.data
    paint = [i for i, m in enumerate(me.materials) if m and m.name == 'M_Livery_Paint']
    if not paint:
        return
    names = ['livery1', 'livery2', 'livery3', 'flare']
    for n in names:
        if n not in [m.name for m in me.materials]:
            me.materials.append(material(n))
    idx = {m.name: i for i, m in enumerate(me.materials)}
    bm = bmesh.new()
    bm.from_mesh(me)
    mw = o.matrix_world
    inv = mw.inverted()
    if not flare:
        for zc in (STRIPE_LOW, STRIPE_HIGH, ROOF):
            co = inv @ Vector((0, 0, zc))
            no = (inv.to_3x3() @ Vector((0, 0, 1))).normalized()
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
    for f in bm.faces:
        if f.material_index not in paint:
            continue
        z = (mw @ f.calc_center_median()).z
        if flare:
            f.material_index = idx['flare']
        elif z < STRIPE_LOW:
            f.material_index = idx['livery1']
        elif z < STRIPE_HIGH:
            f.material_index = idx['livery2']
        elif z > ROOF:
            f.material_index = idx['livery3']
    bm.to_mesh(me)
    bm.free()


for name in ('Body', 'Door_L', 'Door_R'):
    bands(bpy.data.objects[name])
for name in ('FenderFlare_L', 'FenderFlare_R', 'RearFlare_L', 'RearFlare_R'):
    bands(bpy.data.objects[name], flare=True)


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
    glass = [o for o in root.children_recursive if 'Glass' in o.name and o.type == 'MESH']
    views = {  # Spielkoordinaten: Kamera, Ziel, Brennweite
        'a': ((5.5, 2.0, 4.5), (0, 0.7, 0), 50), 'b': ((-5.5, 2.3, -4.0), (0, 0.7, 0), 50),
        'c': ((7.0, 0.8, 0.01), (0, 0.7, 0), 50), 'd': ((0.01, 1.2, 6.5), (0, 0.7, 0), 50),
        'e': ((-7.0, 1.0, 0.01), (0, 0.7, 0), 50), 'f': ((0.3, 1.25, -2.4), (-0.15, 0.85, 0.0), 35),
        'g': ((-0.17, 1.18, -0.38), (9, 0.95, -0.38), 18),
        'h': ((-0.17, 1.18, -0.38), (9, 0.95, -0.38), 18),   # Lenkrad um 90° gedreht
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

for name in KEEP_PREVIEW:
    bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)

# ---------------------------------------------------------------- Datei schreiben

if DST:
    bpy.context.view_layer.update()
    packer = mx.Packer()
    wheel = bpy.data.objects['Wheel_FR']
    wheel_center = to_game([wheel.matrix_world.translation])[0]
    total = 0
    for o in [o for o in root.children_recursive if o.type == 'MESH']:
        if o.hide_render:
            continue
        pos, nrm, _, mats = mx.triangles(o)
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)
        mats = np.array([MATERIALS.get(m, m) for m in mats])
        part = part_of(o)
        total += len(pos)
        for mat in np.unique(mats):
            sel = mats == mat
            packer.add(part, str(mat), pos[sel], nrm[sel])
        if o.name in ('Body', 'Door_L', 'Door_R'):
            sel = mx.decal_mask(pos, nrm, DECAL_RECT) & np.isin(mats, ['carpaint', 'livery1', 'livery2'])
            for side, mask in (('R', pos[:, 0, 2] > 0), ('L', pos[:, 0, 2] <= 0)):
                m = sel & mask
                if m.any():
                    packer.add('decal' + side, 'decal', pos[m] + nrm[m] * 0.003, nrm[m])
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

    packer.write(DST, 'WRC_MODEL_DATA', {
        'plates': PLATES,
        'wheelCenter': wheel_center.round(4).tolist(),
        'wheelRadius': gen.WR,
        'steering': {'center': steer_center.round(4).tolist(), 'axis': steer_axis.round(4).tolist()},
        'decalRect': DECAL_RECT,
    }, 'tools/convert_wrc27.py aus tools/wrc27/rally_car_wrc27.py', transform)
