"""
WRC27 Rally1 – 3-Tuerer-Kleinwagen (fiktive Marke)  ·  Blender-Generator-Skript
Basis: Serien-Fuenfsitzer der i20-Klasse (kurze Haube, lange Kabine), kantige
Front mit Power-Dome-Haube, eingeformte Widebody-Kotfluegel, Splitter, Diffusor.
==============================================================================

Erzeugt ein komplett modelliertes Rally-Auto nach den Eckdaten des
WRC-Reglements ab 2027 (Rally1 / "WRC27"):
    Laenge 4100–4300 mm · Breite max. 1875 mm · Radstand min. 2600 mm
    Hoehe min. 1270 mm · Gewicht 1230 kg (fuer die Physik in der Engine)

Inhalt
  * Karosserie (Rohbau-Schale mit Blechstaerke, Charakterlinien per Crease),
    eingeformte Widebody-Kotfluegel mit Kiemen,
    Radhaeuser, Unterboden, Unterfahrschutz, Schweller, Splitter, Heckfluegel,
    Dachhutze, Schmutzfaenger, Scheinwerfer/Rueckleuchten, Spiegel, Wischer
  * TUEREN und MOTORHAUBE als eigene Objekte (Pivot = Scharnier)
  * Glas (Front, Heck, Seiten), Tuerscheiben als Kinder der Tueren
  * Innenraum: Ueberrollkaefig, 2 Schalensitze mit Gurten, Armaturenbrett,
    Schalterkonsole, Displays, sequenzieller Schalthebel, hydraulische
    Handbremse, Pedale, Beifahrer-Fussstuetze + Tripmaster, Feuerloescher,
    Ersatzrad, Tank, Motorraum
  * LENKRAD als eigenes Objekt (Pivot im Zentrum, lokale Z-Achse = Lenkachse)
  * 4 RAEDER (Reifen + Felge, Pivot = Radmitte, Drehachse lokal X)
  * Pro Ecke: Bremsscheibe (dreht mit, Kind des Rades), Bremssattel und
    Radtraeger (lenken mit, drehen nicht), McPherson-Federbein, Feder,
    Querlenker, Antriebswelle (sichtbares Fahrwerk)
  * Livery-Platzhalter: durchgehende Karosserie-UVs + eine Lackier-Textur
    fuer Karosserie/Tueren/Haube, dazu einzelne Decal-Flaechen
    (Startnummern, Frontscheiben-Banner, Dach, Haube, Kennzeichen,
    Sponsorflaechen, Crew-Namen) mit je eigener Platzhalter-Textur
  * Collision_Hull: konvexe Huelle fuer die Physik
  * Export als .glb fuer Godot (Y-up, Fahrzeugfront = Godot +Z, passend
    zu VehicleBody3D)

Benutzung
  A) Blender > Scripting > Skript oeffnen > "Run Script"
  B) Kommandozeile:
       blender -b -P rally_car_wrc27.py -- --export /pfad/rally_car.glb \
                                           --template /pfad/livery_template.png

Getestet mit Blender 5.3; geschrieben fuer Blender 4.2 LTS und neuer.
In Godot: rally_car_vehicle.gd an ein VehicleBody3D haengen, .glb als Kind.
Koordinaten: Meter, Blender Z-up, Fahrzeugfront zeigt nach -Y,
Fahrerseite (Linkslenker) = +X. Objekt-Ursprung "RallyCar" liegt am Boden,
mittig zwischen den Achsen.
"""

import bpy
import bmesh
import math
import sys
import os
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

# =============================================================================
# KONFIGURATION
# =============================================================================
CFG = {
    "collection": "RallyCar_WRC27",
    # Hauptmasse (Meter)
    "body_length": 4.10,        # Karosserie-Grundlaenge (Serien-Fuenfsitzer, i20-Klasse)
    "front_overhang": 0.80,     # Fahrzeugfront -> Vorderachse
    "wheelbase": 2.62,          # Reglement: min. 2.60
    "track_half": 0.81,         # halbe Spurweite (Radmitte)
    "wheel_radius": 0.335,      # Schotter-Reifen 15"
    "tire_width": 0.205,
    "arch_radius": 0.43,        # Radausschnitt (viel Platz fuer Federweg)
    "arch_x_inner": 0.58,       # Innenwand Radhaus
    "max_half_width": 0.9375,   # 1875 mm / 2 (Aussenkante Widebody-Kit)
    "body_half_width": 0.9235,  # eingeformte Widebody-Kotfluegel (+ Radlauflippe = 1875 mm)
    "body_half_width_front": 0.888,   # vorne: Serienkotfluegel unter dem Kit
    "flare_comp": -0.004,       # Ausgleich fuer die Glaettung durch Subdivision
    "crease": True,             # kantige Charakterlinien (Subdivision-Creases)
    # Detail
    "body_subdiv": 2,           # Unterteilung der Karosserie (2 = hoch)
    "ring_step": 0.07,          # Abstand der Karosserie-Querschnitte
    "wheel_segments": 96,
    "panel_thickness": 0.004,   # Blechstaerke
    "panel_gap": 0.0035,        # Spaltmass Tueren/Haube
    # Ausstattung
    "driver_side": +1,          # +1 = Linkslenker (Fahrer +X), -1 = Rechtslenker
    "paint_color": (0.03, 0.16, 0.62, 1.0),   # Grundfarbe der Livery-Textur
    "rim_color": (0.92, 0.92, 0.90, 1.0),
    "caliper_color": (0.85, 0.06, 0.04, 1.0),
    "livery_tex_size": (2048, 1024),
    "decal_tex_size": (1024, 512),
    # Export
    "export_path": None,        # z.B. "//rally_car_wrc27.glb" (relativ zur .blend)
    "template_path": None,      # PNG mit Livery-Vorlage (UV-Umrisse)
}

L = CFG["body_length"]
FA = CFG["front_overhang"]
RA = FA + CFG["wheelbase"]
WR = CFG["wheel_radius"]
TW = CFG["tire_width"]
TRK = CFG["track_half"]
DRV = CFG["driver_side"]
S_MID = (FA + RA) / 2.0


def Y(s):
    """Laengsposition s (0 = Fahrzeugfront, waechst nach hinten) -> Blender Y."""
    return s - S_MID


def P(x, s, z):
    return Vector((x, Y(s), z))


AXLES = {"F": FA, "R": RA}
FLAP_S, FLAP_Z, FLAP_LEN = 0.03, 0.345, 0.20
FRONT_PUSH = 0.032                               # untere Front so weit nach vorn (buendig)
REAR_STEP = 0.080                                # Heckstossfaenger steht so weit vor   # Front-Schuerze: Scharnier (s, z) + Laenge

CORNERS = {  # name: (seite x-Vorzeichen, achse)
    "FL": (+1, "F"), "FR": (-1, "F"), "RL": (+1, "R"), "RR": (-1, "R"),
}

# =============================================================================
# ALLGEMEINE HILFSFUNKTIONEN
# =============================================================================
_COLL = None
_MATS = {}
_TEMPLATE_EDGES = {}   # Teil -> UV-Kanten der Lackflaechen (fuer die Livery-Vorlage)


def get_collection():
    global _COLL
    name = CFG["collection"]
    old = bpy.data.collections.get(name)
    if old:
        for ob in list(old.all_objects):
            data = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            if data is not None and getattr(data, "users", 1) == 0:
                if isinstance(data, bpy.types.Mesh):
                    bpy.data.meshes.remove(data)
        for ch in list(old.children):
            bpy.data.collections.remove(ch)
        bpy.data.collections.remove(old)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    _COLL = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(_COLL)
    return _COLL


def _set_input(node, names, value):
    for n in names:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return True
    return False


def material(name, color=(0.5, 0.5, 0.5, 1), metallic=0.0, rough=0.5,
             emission=None, strength=1.0, alpha=1.0, image=None):
    """Principled-BSDF-Material (glTF-kompatibel), gecached."""
    if name in _MATS:
        return _MATS[name]
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    if hasattr(mat, "use_nodes") and not mat.use_nodes:
        try:
            mat.use_nodes = True
        except Exception:
            pass
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (300, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    _set_input(bsdf, ["Base Color"], color)
    _set_input(bsdf, ["Metallic"], metallic)
    _set_input(bsdf, ["Roughness"], rough)
    mat.diffuse_color = color
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.location = (-350, 100)
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emission is not None:
        _set_input(bsdf, ["Emission Color", "Emission"], emission)
        _set_input(bsdf, ["Emission Strength"], strength)
    if alpha < 1.0:
        _set_input(bsdf, ["Alpha"], alpha)
        for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass
        try:
            mat.use_backface_culling = False
        except Exception:
            pass
    _MATS[name] = mat
    return mat


def placeholder_image(name, size, kind="COLOR_GRID", color=(1, 1, 1, 1)):
    img = bpy.data.images.get(name)
    if img:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(name, size[0], size[1], alpha=True)
    img.generated_type = kind
    if kind == "BLANK":
        img.generated_color = color
    return img


def new_empty(name, loc=(0, 0, 0), parent=None, size=0.1):
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_type = "PLAIN_AXES"
    ob.empty_display_size = size
    _COLL.objects.link(ob)
    ob.location = loc
    if parent:
        set_parent(ob, parent)
    return ob


def set_parent(child, parent):
    """Parent setzen, Weltlage behalten, OHNE parent-inverse (saubere Godot-Nodes)."""
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = Matrix.Identity(4)
    child.matrix_basis = parent.matrix_world.inverted() @ mw


def finalize_shading(me, angle=40.0, smooth=True):
    if smooth:
        if hasattr(me, "shade_smooth"):
            me.shade_smooth()
        else:
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        if hasattr(me, "set_sharp_from_angle"):
            me.set_sharp_from_angle(angle=math.radians(angle))
        elif hasattr(me, "use_auto_smooth"):
            me.use_auto_smooth = True
            me.auto_smooth_angle = math.radians(angle)


def mk(name, bm, mats, parent=None, loc=None, recalc=True, smooth=True, angle=40.0):
    """bmesh -> Objekt. Geometrie in Weltkoordinaten, ausser loc ist gesetzt
    (dann ist die Geometrie lokal und das Objekt sitzt bei loc)."""
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    finalize_shading(me, angle, smooth)
    ob = bpy.data.objects.new(name, me)
    _COLL.objects.link(ob)
    if loc is not None:
        ob.location = loc
    if parent:
        set_parent(ob, parent)
    return ob


def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = old.name
    if old.users == 0:
        bpy.data.meshes.remove(old)


def set_origin(ob, world_point):
    """Objekt-Ursprung verschieben, Geometrie bleibt an Ort und Stelle."""
    bpy.context.view_layer.update()
    local = ob.matrix_world.inverted() @ world_point
    ob.data.transform(Matrix.Translation(-local))
    ob.matrix_world = ob.matrix_world @ Matrix.Translation(local)


# ---------------------------------------------------------------- Primitive --
def frame_from_dir(d, up_hint=Vector((0, 0, 1))):
    z = d.normalized()
    if abs(z.dot(up_hint)) > 0.99:
        up_hint = Vector((1, 0, 0))
    x = up_hint.cross(z).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def box(bm, c, size, rot=None, bevel=0.0, seg=2, mat=0):
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    R = (rot if rot is not None else Matrix.Identity(3)).to_4x4()
    M = Matrix.Translation(Vector(c)) @ R @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=M, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat
    if bevel > 0:
        edges = list({e for v in verts for e in v.link_edges})
        res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=seg,
                              profile=0.5, affect="EDGES", clamp_overlap=True)
        for f in res.get("faces", []):
            f.material_index = mat
    return verts


def cyl(bm, p0, p1, r, seg=16, r2=None, cap=True, mat=0):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    M = Matrix.Translation((p0 + p1) / 2) @ frame_from_dir(d).to_4x4()
    ret = bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=seg,
                                radius1=r, radius2=(r if r2 is None else r2),
                                depth=d.length, matrix=M)
    for f in {f for v in ret["verts"] for f in v.link_faces}:
        f.material_index = mat
    return ret["verts"]


def sphere(bm, c, r, seg=12, mat=0, scale=(1, 1, 1)):
    M = Matrix.Translation(Vector(c)) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(4, seg // 2),
                                    radius=r, matrix=M)
    for f in {f for v in ret["verts"] for f in v.link_faces}:
        f.material_index = mat
    return ret["verts"]


def loft(bm, rings, closed=True, cap0=True, cap1=True, mat=0):
    vs = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    m = len(vs[0])
    faces = []
    for i in range(len(vs) - 1):
        for j in range(m if closed else m - 1):
            j2 = (j + 1) % m
            f = bm.faces.new((vs[i][j], vs[i][j2], vs[i + 1][j2], vs[i + 1][j]))
            f.material_index = mat
            faces.append(f)
    if closed and cap0:
        f = bm.faces.new(vs[0][::-1]); f.material_index = mat; faces.append(f)
    if closed and cap1:
        f = bm.faces.new(vs[-1]); f.material_index = mat; faces.append(f)
    return vs, faces


def sweep(bm, pts, radius=0.02, seg=12, profile=None, lateral=None,
          closed_path=False, cap=True, mat=0):
    """Profil entlang Polylinie ziehen (Rohre, Federn, Gurte...)."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    if profile is None:
        profile = [(radius * math.cos(2 * math.pi * i / seg),
                    radius * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
    tans = []
    for i in range(n):
        if closed_path:
            t = pts[(i + 1) % n] - pts[i - 1]
        else:
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        tans.append(t.normalized())
    rings = []
    N = None
    for i in range(n):
        T = tans[i]
        if lateral is not None:
            N = (Vector(lateral) - T * Vector(lateral).dot(T)).normalized()
        elif N is None:
            a = Vector((1, 0, 0)) if abs(T.x) < 0.9 else Vector((0, 1, 0))
            N = (a - T * a.dot(T)).normalized()
        else:
            N = (N - T * N.dot(T)).normalized()
        B = T.cross(N)
        rings.append([pts[i] + N * a + B * b for a, b in profile])
    if closed_path:
        rings.append(rings[0])
        vs = [[bm.verts.new(p) for p in r] for r in rings[:-1]]
        vs.append(vs[0])
        m = len(profile)
        for i in range(n):
            for j in range(m):
                j2 = (j + 1) % m
                f = bm.faces.new((vs[i][j], vs[i][j2], vs[i + 1][j2], vs[i + 1][j]))
                f.material_index = mat
        return
    loft(bm, rings, closed=True, cap0=cap, cap1=cap, mat=mat)


def revolve(bm, prof, seg, closed_profile=False, mat=0, arc=(0.0, 2 * math.pi)):
    """Profil [(radius, x)] um die X-Achse drehen."""
    full = abs(arc[1] - arc[0] - 2 * math.pi) < 1e-6
    steps = seg if full else seg + 1
    rings = []
    for k in range(steps):
        a = arc[0] + (arc[1] - arc[0]) * k / seg
        ca, sa = math.cos(a), math.sin(a)
        rings.append([bm.verts.new((x, r * ca, r * sa)) for r, x in prof])
    if full:
        rings.append(rings[0])
    m = len(prof)
    for k in range(len(rings) - 1):
        for i in range(m if closed_profile else m - 1):
            i2 = (i + 1) % m
            f = bm.faces.new((rings[k][i], rings[k][i2], rings[k + 1][i2], rings[k + 1][i]))
            f.material_index = mat
    return rings


def round_poly(pts, rad=0.08, n=6):
    """Ecken einer Polylinie verrunden (Rohrbiegungen)."""
    pts = [Vector(p) for p in pts]
    if len(pts) < 3:
        return pts
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        d1, d2 = (a - b), (c - b)
        r = min(rad, d1.length * 0.45, d2.length * 0.45)
        p1 = b + d1.normalized() * r
        p2 = b + d2.normalized() * r
        for k in range(n + 1):
            t = k / n
            out.append((1 - t) ** 2 * p1 + 2 * (1 - t) * t * b + t ** 2 * p2)
    out.append(pts[-1])
    return out


def smooth_path(pts, n=6):
    """Catmull-Rom-Interpolation."""
    pts = [Vector(p) for p in pts]
    out = []
    for i in range(len(pts) - 1):
        p0 = pts[max(i - 1, 0)]; p1 = pts[i]; p2 = pts[i + 1]; p3 = pts[min(i + 2, len(pts) - 1)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1])
    return out


def mirror_bm_x(bm):
    bmesh.ops.scale(bm, vec=(-1, 1, 1), verts=bm.verts[:])
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])


# =============================================================================
# MATERIALIEN
# =============================================================================
def build_materials():
    tw, th = CFG["livery_tex_size"]
    liv = placeholder_image("T_Livery_Body", (tw, th), "BLANK", CFG["paint_color"])
    M = {}
    M["Paint"] = material("M_Livery_Paint", CFG["paint_color"], 0.35, 0.28, image=liv)
    M["Trim"] = material("M_Trim_Black", (0.015, 0.015, 0.016, 1), 0.0, 0.55)
    M["Under"] = material("M_Underbody", (0.05, 0.05, 0.05, 1), 0.0, 0.85)
    M["WheelWell"] = material("M_WheelWell", (0.02, 0.02, 0.02, 1), 0.0, 0.9)
    M["Glass"] = material("M_Glass", (0.06, 0.08, 0.10, 1), 0.0, 0.04, alpha=0.32)
    M["Tire"] = material("M_Tire", (0.018, 0.018, 0.018, 1), 0.0, 0.92)
    M["Rim"] = material("M_Rim", CFG["rim_color"], 0.55, 0.35)
    M["Disc"] = material("M_BrakeDisc", (0.45, 0.45, 0.46, 1), 0.9, 0.38)
    M["Caliper"] = material("M_Caliper", CFG["caliper_color"], 0.2, 0.35)
    M["Steel"] = material("M_Steel", (0.55, 0.56, 0.58, 1), 0.9, 0.3)
    M["Cage"] = material("M_RollCage", (0.72, 0.73, 0.75, 1), 0.7, 0.35)
    M["Alu"] = material("M_Aluminium", (0.78, 0.79, 0.80, 1), 0.95, 0.32)
    M["Damper"] = material("M_Damper_Gold", (0.85, 0.62, 0.12, 1), 0.9, 0.3)
    M["Spring"] = material("M_Spring", (0.08, 0.08, 0.09, 1), 0.8, 0.35)
    M["Rubber"] = material("M_Rubber", (0.03, 0.03, 0.03, 1), 0.0, 0.8)
    M["Seat"] = material("M_Seat_Fabric", (0.03, 0.03, 0.035, 1), 0.0, 0.95)
    M["SeatAccent"] = material("M_Seat_Accent", (0.6, 0.05, 0.05, 1), 0.0, 0.9)
    M["Harness"] = material("M_Harness", (0.75, 0.02, 0.02, 1), 0.0, 0.8)
    M["Dash"] = material("M_Dash", (0.04, 0.04, 0.045, 1), 0.1, 0.6)
    M["Carbon"] = material("M_Composite", (0.012, 0.012, 0.013, 1), 0.2, 0.35)
    M["Screen"] = material("M_Screen", (0.02, 0.05, 0.08, 1), 0.0, 0.2,
                           emission=(0.15, 0.55, 0.9, 1), strength=1.5)
    M["Button"] = material("M_Buttons", (0.75, 0.75, 0.75, 1), 0.2, 0.4)
    M["ButtonRed"] = material("M_Buttons_Red", (0.8, 0.03, 0.03, 1), 0.1, 0.4)
    M["Indicator"] = material("M_Indicator", (1.0, 0.42, 0.02, 1), 0.0, 0.08,
                              emission=(1.0, 0.40, 0.0, 1), strength=0.8)
    M["Reverse"] = material("M_Reverse", (0.92, 0.92, 0.90, 1), 0.0, 0.06,
                            emission=(1.0, 1.0, 0.95, 1), strength=0.3)
    M["GlossBlack"] = material("M_GlossBlack", (0.008, 0.008, 0.009, 1), 0.1, 0.08)
    M["HeadLens"] = material("M_HeadLens", (0.92, 0.96, 1.0, 1), 0.0, 0.02, alpha=0.16)
    M["TailLens"] = material("M_TailLens", (0.55, 0.02, 0.02, 1), 0.0, 0.06, alpha=0.6)
    M["Head"] = material("M_Headlight", (0.9, 0.92, 0.95, 1), 0.0, 0.05,
                         emission=(1.0, 0.97, 0.9, 1), strength=3.0)
    M["Tail"] = material("M_Taillight", (0.5, 0.0, 0.0, 1), 0.0, 0.1,
                         emission=(1.0, 0.02, 0.02, 1), strength=2.0)
    M["Grille"] = material("M_Grille", (0.01, 0.01, 0.01, 1), 0.0, 0.7)
    M["Red"] = material("M_Red", (0.8, 0.03, 0.02, 1), 0.1, 0.4)
    M["Yellow"] = material("M_Yellow", (0.95, 0.75, 0.02, 1), 0.0, 0.5)
    M["Engine"] = material("M_Engine", (0.12, 0.12, 0.13, 1), 0.7, 0.45)
    M["Mirror"] = material("M_MirrorGlass", (0.8, 0.82, 0.85, 1), 1.0, 0.02)
    M["Exhaust"] = material("M_Exhaust", (0.35, 0.3, 0.32, 1), 0.9, 0.35)
    return M


# =============================================================================
# KAROSSERIE
# =============================================================================
#   s      zl     zb     zt     wl     wm     wb     wt
#   zl/zb/zt = Unterkante / Guertellinie / Oberkante (Dach bzw. Haube)
#   wl/wm/wb/wt = halbe Breite unten / maximal / Guertel / oben
BODY_KEYS = [
    (0.00, 0.380, 0.775, 0.830, 0.660, 0.730, 0.630, 0.450),
    (0.04, 0.345, 0.820, 0.882, 0.720, 0.780, 0.735, 0.560),
    (0.15, 0.320, 0.852, 0.928, 0.750, 0.825, 0.800, 0.660),
    (0.45, 0.305, 0.872, 0.955, 0.775, 0.870, 0.835, 0.700),
    (0.80, 0.290, 0.900, 0.990, 0.780, 0.872, 0.840, 0.715),
    (1.06, 0.280, 0.925, 1.025, 0.785, 0.875, 0.845, 0.720),
    (1.35, 0.275, 0.950, 1.180, 0.785, 0.875, 0.845, 0.690),
    (1.62, 0.275, 0.975, 1.345, 0.785, 0.875, 0.845, 0.655),
    (1.88, 0.275, 1.000, 1.465, 0.785, 0.875, 0.845, 0.632),
    (2.40, 0.275, 1.025, 1.495, 0.785, 0.875, 0.842, 0.625),
    (3.00, 0.285, 1.055, 1.490, 0.785, 0.872, 0.838, 0.615),
    (3.45, 0.300, 1.080, 1.465, 0.775, 0.865, 0.830, 0.595),
    (3.64, 0.310, 1.090, 1.440, 0.770, 0.860, 0.820, 0.580),
    (3.86, 0.330, 1.060, 1.250, 0.755, 0.850, 0.800, 0.565),
    (4.02, 0.360, 1.000, 1.080, 0.730, 0.830, 0.775, 0.560),
    (4.10, 0.400, 0.920, 0.980, 0.660, 0.770, 0.720, 0.530),
]

# Bereichsgrenzen entlang s
HOOD0, HOOD1 = 0.0, 1.00
WS0, WS1 = 1.04, 1.86           # Frontscheibe
D0, D1 = 1.25, 2.62             # Tuer
DG0, DG1 = 1.38, 2.57           # Tuerscheibe
QG0, QG1 = 2.69, 3.32           # hintere Seitenscheibe
RW0, RW1 = 3.68, 3.93           # Heckscheibe

# Bereichs-Codes (Material-Index der temporaeren Karosserie)
(R_PAINT, R_TRIM, R_UNDER, R_GL_FRONT, R_GL_REAR, R_GL_QUARTER,
 R_DL_PAINT, R_DL_TRIM, R_DL_GLASS, R_DR_PAINT, R_DR_TRIM, R_DR_GLASS,
 R_HOOD) = range(13)
REGION_NAMES = ["PAINT", "TRIM", "UNDER", "GL_FRONT", "GL_REAR", "GL_QUARTER",
                "DL_PAINT", "DL_TRIM", "DL_GLASS", "DR_PAINT", "DR_TRIM", "DR_GLASS",
                "HOOD"]


def pchip(xs, ys):
    """Monotone kubische Interpolation (kein Ueberschwingen)."""
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] <= 0:
            m[i] = 0.0
        else:
            w1 = 2 * h[i] + h[i - 1]
            w2 = h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(x):
        if x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        i = max(k for k in range(n - 1) if xs[k] <= x)
        t = (x - xs[i]) / h[i]
        h00 = 2 * t ** 3 - 3 * t ** 2 + 1
        h10 = t ** 3 - 2 * t ** 2 + t
        h01 = -2 * t ** 3 + 3 * t ** 2
        h11 = t ** 3 - t ** 2
        return h00 * ys[i] + h10 * h[i] * m[i] + h01 * ys[i + 1] + h11 * h[i] * m[i + 1]
    return f


_CH = None


def body_section(s):
    global _CH
    if _CH is None:
        xs = [k[0] for k in BODY_KEYS]
        _CH = [pchip(xs, [k[c] for k in BODY_KEYS]) for c in range(1, 8)]
    zl, zb, zt, wl, wm, wb, wt = (f(s) for f in _CH)
    # WRC-Kotfluegelverbreiterungen um beide Achsen
    # Box-Flare: flaches Plateau ueber dem Rad, kurzer kraeftiger Uebergang
    def bump(t):
        t = abs(t)
        if t <= 0.55:
            return 1.0
        if t >= 1.0:
            return 0.0
        x = (t - 0.55) / 0.45
        return 1.0 - x * x * (3 - 2 * x)
    flare = 0.0
    front_k = 0.0
    for a in (FA, RA):
        base = _CH[4](a)
        target = CFG["body_half_width_front"]          # Serienkotfluegel unter den Kits (vorne + hinten)
        amp = target + CFG["flare_comp"] - base
        f = amp * bump((s - a) / 0.64)
        if f > flare:
            flare = f
            front_k = bump((s - a) / 0.70) if a == FA else 0.0
    wm += flare
    wl += 0.85 * flare
    wb += (0.40 + 0.45 * front_k) * flare        # vorne kraeftige Kotfluegel-Schulter
    zb += 0.048 * front_k                        # Lidkante: Bogen ueber dem Vorderrad
    # Hohlkehle unten an der Seite zwischen den Raedern
    def plateau(x, a0, a1, w):
        if x < a0 - w or x > a1 + w:
            return 0.0
        if a0 <= x <= a1:
            return 1.0
        t = (a0 - x) / w if x < a0 else (x - a1) / w
        return 1.0 - t * t * (3 - 2 * t)
    scallop = 0.030 * plateau(s, FA + 0.62, RA - 0.62, 0.22)
    wl -= scallop
    return zl, zb, zt, wl, wm, wb, wt


def half_profile(s):
    zl, zb, zt, wl, wm, wb, wt = body_section(s)
    h = zb - zl
    # Haube mit Mittelgrat (Power-Dome)
    hf = 0.0
    if 0.06 < s < 1.06:
        hf = min(1.0, (s - 0.06) / 0.12, (1.06 - s) / 0.10)
    p8 = (wb - 0.035, zb + 0.02)
    p10 = (wt + 0.02, zt - 0.035)
    return [
        (0.0, zl),
        (0.45 * wl, zl),
        (0.85 * wl, zl),
        (wl, zl + 0.03),
        (wl + (wm - wl) * 0.70, zl + 0.15 * h),
        (wm, zl + 0.40 * h),
        (wm + (wb - wm) * 0.6, zl + 0.75 * h),
        (wb, zb),
        p8,
        ((p8[0] + p10[0]) / 2 + 0.008, (p8[1] + p10[1]) / 2),
        p10,
        (wt - 0.03, zt - 0.004),
        (0.6 * wt, zt + 0.002 * hf),
        (0.25 * wt, zt + 0.003 + 0.016 * hf),
        (0.0, zt + 0.004 + 0.020 * hf),
    ]


def classify(sm, strip, side):
    L_ = side > 0
    if strip <= 2:
        return R_UNDER
    if 11 <= strip <= 13:
        if WS0 <= sm <= WS1:
            return R_GL_FRONT
        if RW0 <= sm <= RW1:
            return R_GL_REAR
    if strip in (8, 9):
        if DG0 <= sm <= DG1:
            return R_DL_GLASS if L_ else R_DR_GLASS
        if QG0 <= sm <= QG1:
            return R_GL_QUARTER
        if D0 <= sm <= D1:
            return R_DL_TRIM if L_ else R_DR_TRIM
        if WS0 <= sm < D0 or D1 < sm < QG0:
            return R_TRIM
    if 4 <= strip <= 7 and D0 <= sm <= D1:
        return R_DL_PAINT if L_ else R_DR_PAINT
    if 8 <= strip <= 13 and HOOD0 <= sm <= HOOD1:
        return R_HOOD
    return R_PAINT


def ring_samples():
    n = int(L / CFG["ring_step"])
    ss = [L * i / n for i in range(n + 1)]
    ss += [HOOD0, HOOD1, WS0, WS1, D0, D1, DG0, DG1, QG0, QG1, RW0, RW1]
    ss = sorted(ss)
    out = []
    for s in ss:
        if not out or s - out[-1] > 0.012:
            out.append(s)
        else:
            # Bereichsgrenzen haben Vorrang vor dem Raster
            if s in (HOOD0, HOOD1, WS0, WS1, D0, D1, DG0, DG1, QG0, QG1, RW0, RW1):
                out[-1] = s
    return out


def build_body(M):
    ss = ring_samples()
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    rings, ring_u = [], []
    for s in ss:
        hp = half_profile(s)
        zlow = hp[0][1]
        full = hp + [(-x, z) for x, z in reversed(hp[1:-1])]
        # Pfeilfoermige Nase: Mitte der Front steht vor, Ecken weichen zurueck
        f = max(0.0, 1.0 - s / 0.22) ** 2
        xm = max(abs(x) for x, z in full)
        rings.append([P(x, s - 0.040 * f * (1 - (x / xm) ** 2) * (1.0 if z > zlow + 0.06 else 0.6), z)
                      for x, z in full])
    nring = len(rings[0])              # 28
    # Umfangs-UV (Bogenlaenge) je Ring
    for r in rings:
        acc = [0.0]
        for j in range(nring):
            acc.append(acc[-1] + (r[(j + 1) % nring] - r[j]).length)
        ring_u.append([a / acc[-1] for a in acc])
    # Abschluss-Ringe vorne/hinten (Stossfaenger-Rundung)
    def inset(ring, s_new, k):
        c = sum(ring, Vector()) / len(ring)
        c.y = Y(s_new)
        return [Vector((c.x + (p.x - c.x) * k, Y(s_new), c.z + (p.z - c.z) * k)) for p in ring]
    front = inset(rings[0], -0.012, 0.76)
    rear = inset(rings[-1], L + 0.014, 0.66)
    all_rings = [front] + rings + [rear]
    all_s = [-0.012] + ss + [L + 0.014]
    # Heckstossfaenger: unterhalb ~0.72 m nach hinten herausgezogen (Stufe ueber dem Kennzeichen)
    for ring, sv in zip(all_rings, all_s):
        f = min(1.0, max(0.0, (sv - 3.86) / 0.22))
        f = f * f * (3 - 2 * f)
        if f <= 0:
            continue
        for q in ring:
            g = min(1.0, max(0.0, (0.76 - q.z) / 0.12))
            q.y += REAR_STEP * f * g * g * (3 - 2 * g)
    for ring, sv in zip(all_rings, all_s):
        f = min(1.0, max(0.0, 1.0 - sv / 0.16))
        if f <= 0:
            continue
        for q in ring:
            g = min(1.0, max(0.0, (0.80 - q.z) / 0.10))
            q.y -= FRONT_PUSH * f * g * g * (3 - 2 * g)
    all_u = [ring_u[0]] + ring_u + [ring_u[-1]]
    V = [[bm.verts.new(p) for p in r] for r in all_rings]
    for i in range(len(V) - 1):
        sm = 0.5 * (all_s[i] + all_s[i + 1])
        cap_band = (i == 0 or i == len(V) - 2)
        for e in range(nring):
            e2 = (e + 1) % nring
            f = bm.faces.new((V[i][e], V[i][e2], V[i + 1][e2], V[i + 1][e]))
            if cap_band:
                f.material_index = R_PAINT
            else:
                strip, side = (e, 1) if e < 14 else (27 - e, -1)
                f.material_index = classify(sm, strip, side)
            uv_e2 = all_u[i][e + 1]
            uvs = ((all_s[i] / L, all_u[i][e]), (all_s[i] / L, uv_e2),
                   (all_s[i + 1] / L, all_u[i + 1][e + 1]), (all_s[i + 1] / L, all_u[i + 1][e]))
            for loop, uv in zip(f.loops, uvs):
                loop[uvl].uv = uv
    for ring, s, rev in ((V[0], -0.012, True), (V[-1], L + 0.014, False)):
        f = bm.faces.new(ring[::-1] if rev else ring)
        f.material_index = R_PAINT
        for loop in f.loops:
            loop[uvl].uv = (min(max(s / L, 0), 1), 0.5 + loop.vert.co.x * 0.2)
    if CFG["crease"]:
        # kantige Linien: Schweller, Seitenkante, Schulter, Dachrahmen, Frontkante
        try:
            cl = bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
        except Exception:
            cl = bm.edges.layers.crease.verify()     # Blender < 4.0
        lines = {3: 0.75, 5: 0.55, 7: 0.9, 10: 0.6}
        for k, val in list(lines.items()):
            lines[28 - k] = val
        for i in range(1, len(V) - 2):
            ln = dict(lines)
            if HOOD0 - 0.1 < all_s[i] < HOOD1:          # Haubenkanten des Power-Domes
                ln[12] = ln[16] = 0.65
            if FA - 0.55 < all_s[i] < FA + 0.62:          # Muskel-Kotfluegel: Buckel unten abgesetzt
                ln[6] = ln[22] = 0.85
            if all_s[i] > 3.90:                          # scharfe Stufe am Heckstossfaenger
                ln[5] = ln[23] = 0.95
                ln[6] = ln[22] = 0.7
            for k, val in ln.items():
                e = bm.edges.get((V[i][k], V[i + 1][k]))
                if e:
                    e[cl] = val
        for ring, val in ((V[1], 0.85), (V[-2], 0.6)):           # Front-/Heckkante
            for j in range(nring):
                e = bm.edges.get((ring[j], ring[(j + 1) % nring]))
                if e:
                    e[cl] = val
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    tmp_mats = [material("TMP_REGION_" + n, (0.5, 0.5, 0.5, 1)) for n in REGION_NAMES]
    shell = mk("Body_TMP", bm, tmp_mats, recalc=False, smooth=True, angle=180)

    # Radhaus-Schneider
    cbm = bmesh.new()
    for name, (side, ax) in CORNERS.items():
        a = AXLES[ax]
        x0 = side * CFG["arch_x_inner"]
        x1 = side * 1.4
        cyl(cbm, P(x0, a, WR + 0.045), P(x1, a, WR + 0.045), CFG["arch_radius"], seg=72)
    cutter = mk("ArchCutter_TMP", cbm, [M["WheelWell"]])
    cutter.hide_render = True
    cutter.hide_viewport = True

    sub = shell.modifiers.new("Subdiv", "SUBSURF")
    sub.levels = CFG["body_subdiv"]
    sub.render_levels = CFG["body_subdiv"]
    boo = shell.modifiers.new("Arches", "BOOLEAN")
    boo.operation = "DIFFERENCE"
    boo.object = cutter
    try:
        boo.solver = "EXACT"
    except Exception:
        pass
    try:
        boo.material_mode = "TRANSFER"
    except Exception:
        pass
    apply_modifiers(shell)
    bpy.data.objects.remove(cutter, do_unlink=True)
    return shell


def split_body(shell, M, root):
    """Karosserie anhand der Bereichs-Codes in Einzelteile zerlegen."""
    me = shell.data
    names = [m.name if m else "" for m in me.materials]
    code_of = {}
    for idx, n in enumerate(names):
        if n.startswith("TMP_REGION_"):
            code_of[idx] = REGION_NAMES.index(n[len("TMP_REGION_"):])
        else:
            code_of[idx] = "WHEELWELL"
    groups = {
        "Body": {R_PAINT: "Paint", R_TRIM: "Trim", R_UNDER: "Under", "WHEELWELL": "WheelWell"},
        "Glass_Windshield": {R_GL_FRONT: "Glass"},
        "Glass_Rear": {R_GL_REAR: "Glass"},
        "Glass_Quarter": {R_GL_QUARTER: "Glass"},
        "Door_L": {R_DL_PAINT: "Paint", R_DL_TRIM: "Trim"},
        "Door_L_Glass": {R_DL_GLASS: "Glass"},
        "Door_R": {R_DR_PAINT: "Paint", R_DR_TRIM: "Trim"},
        "Door_R_Glass": {R_DR_GLASS: "Glass"},
        "Hood": {R_HOOD: "Paint"},
    }
    parts = {}
    for gname, cmap in groups.items():
        bm = bmesh.new()
        bm.from_mesh(me)
        mats = []
        local = {}
        for c, mk_name in cmap.items():
            if mk_name not in mats:
                mats.append(mk_name)
            local[c] = mats.index(mk_name)
        kill = []
        for f in bm.faces:
            c = code_of.get(f.material_index)
            if c in cmap:
                f.material_index = local[c]
            else:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        parts[gname] = mk(gname, bm, [M[m] for m in mats], recalc=False, angle=50)
    bpy.data.objects.remove(shell, do_unlink=True)

    # UV-Umrisse der Lackflaechen fuer die Livery-Vorlage merken
    _TEMPLATE_EDGES.clear()
    for nm in ("Body", "Door_L", "Door_R", "Hood"):
        me_ = parts[nm].data
        pi = [i for i, m in enumerate(me_.materials) if m and m.name.startswith("M_Livery")]
        bm = bmesh.new()
        bm.from_mesh(me_)
        uvl = bm.loops.layers.uv.active
        segs = []
        for e in bm.edges:
            pf = [f for f in e.link_faces if f.material_index in pi]
            if len(pf) != 1:
                continue
            for lp in pf[0].loops:
                if lp.edge == e:
                    segs.append((tuple(lp[uvl].uv), tuple(lp.link_loop_next[uvl].uv)))
                    break
        _TEMPLATE_EDGES[nm] = segs
        bm.free()

    # Spaltmasse: Tueren/Haube minimal schrumpfen
    gap = CFG["panel_gap"]
    for nm, axes in (("Door_L", (0, 1, 1)), ("Door_R", (0, 1, 1)), ("Hood", (1, 1, 0))):
        ob = parts[nm]
        vs = [v.co for v in ob.data.vertices]
        mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
        mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
        c = (mn + mx) / 2
        ext = mx - mn
        sc = [1 - (2 * gap / ext[i]) if axes[i] else 1.0 for i in range(3)]
        T = Matrix.Translation(c) @ Matrix.Diagonal((sc[0], sc[1], sc[2], 1)) @ Matrix.Translation(-c)
        ob.data.transform(T)
        if nm.startswith("Door"):
            parts[nm + "_Glass"].data.transform(T)

    # Blechstaerke
    for nm in ("Body", "Door_L", "Door_R", "Hood"):
        ob = parts[nm]
        so = ob.modifiers.new("Thickness", "SOLIDIFY")
        so.thickness = CFG["panel_thickness"]
        so.offset = -1.0
        so.use_even_offset = True
        apply_modifiers(ob)
        finalize_shading(ob.data, 50)

    # Pivots: Tueren am vorderen Scharnier, Haube hinten
    for nm, side in (("Door_L", 1), ("Door_R", -1)):
        ob = parts[nm]
        vs = [v.co for v in ob.data.vertices]
        ymin = min(v.y for v in vs)
        xs = max(abs(v.x) for v in vs if v.y < ymin + 0.03)
        zs = [v.z for v in vs]
        set_origin(ob, Vector((side * (xs - 0.01), ymin + 0.005, (min(zs) + max(zs)) / 2)))
        set_parent(parts[nm + "_Glass"], ob)
    hood = parts["Hood"]
    vs = [v.co for v in hood.data.vertices]
    ymax = max(v.y for v in vs)
    zh = max(v.z for v in vs if v.y > ymax - 0.03)
    set_origin(hood, Vector((0, ymax - 0.01, zh - 0.01)))
    for ob in parts.values():
        if ob.parent is None:
            set_parent(ob, root)
    return parts


# =============================================================================
# RAYCAST-HILFEN (Teile auf die Karosserie aufsetzen)
# =============================================================================
def world_bvh(objs):
    bpy.context.view_layer.update()
    verts, polys = [], []
    for ob in objs:
        mw = ob.matrix_world
        off = len(verts)
        verts += [mw @ v.co for v in ob.data.vertices]
        polys += [[off + i for i in p.vertices] for p in ob.data.polygons]
    return BVHTree.FromPolygons(verts, polys)


def surface_point(bvh, origin, direction, dist=5.0):
    d = Vector(direction).normalized()
    hit = bvh.ray_cast(Vector(origin) - d * 2.0, d, dist)
    return hit[0], hit[1]


def conform_patch(bm, bvh, center, uax, vax, su, sv, ray, nu=16, nv=8,
                  mask=None, offset=0.002, mat=0, uvl=None):
    """Gitterflaeche auf die Karosserie projizieren (Decals, Leuchten, Gitter)."""
    center, uax, vax, ray = Vector(center), Vector(uax).normalized(), Vector(vax).normalized(), Vector(ray).normalized()
    grid = {}
    for i in range(nu + 1):
        for j in range(nv + 1):
            u, v = i / nu, j / nv
            p = center + uax * (u - 0.5) * su + vax * (v - 0.5) * sv
            loc, nor = surface_point(bvh, p, ray)
            if loc is None:
                continue
            if nor.dot(ray) > 0:
                nor = -nor
            grid[i, j] = (bm.verts.new(loc + nor * offset), u, v)
    flip = uax.cross(vax).dot(ray) > 0
    for i in range(nu):
        for j in range(nv):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if not all(k in grid for k in q):
                continue
            if mask and not mask((i + 0.5) / nu, (j + 0.5) / nv):
                continue
            if flip:
                q = q[::-1]
            f = bm.faces.new([grid[k][0] for k in q])
            f.material_index = mat
            if uvl is not None:
                for loop, k in zip(f.loops, q):
                    loop[uvl].uv = (grid[k][1], grid[k][2])


def densify_outline(outline, su, sv, n_min=72):
    """Geschlossene Kontur gleichmaessig (in Metern) neu abtasten."""
    pts = [(u * su, v * sv) for u, v in outline]
    m = len(pts)
    seg = [math.hypot(pts[(i + 1) % m][0] - pts[i][0], pts[(i + 1) % m][1] - pts[i][1]) for i in range(m)]
    total = sum(seg)
    n = max(n_min, m)
    if total <= 0:
        return outline
    out, i, acc = [], 0, 0.0
    for k in range(n):
        d = total * k / n
        while acc + seg[i] < d and i < m - 1:
            acc += seg[i]
            i += 1
        t = (d - acc) / seg[i] if seg[i] > 0 else 0.0
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % m]
        out.append(((x0 + (x1 - x0) * t) / su, (y0 + (y1 - y0) * t) / sv))
    return out


def raised_shape(bm, bvh, center, uax, vax, su, sv, ray, outline, base_off=0.002, top_off=0.012,
                 dome=0.0, rings=6, mat_top=0, mat_side=1):
    """Kontur als echtes 3D-Teil auf die Karosserie setzen (Linse/Leiste mit Seitenwand)."""
    center, uax, vax, ray = Vector(center), Vector(uax).normalized(), Vector(vax).normalized(), Vector(ray).normalized()
    outline = densify_outline(outline, su, sv)
    cu = sum(u for u, v in outline) / len(outline)
    cv = sum(v for u, v in outline) / len(outline)

    def hit(u, v):
        q = center + uax * (u - 0.5) * su + vax * (v - 0.5) * sv
        loc, nor = surface_point(bvh, q, ray)
        if loc is None:
            return None
        if nor.dot(ray) > 0:
            nor = -nor
        return loc, nor
    layers = []
    for k in range(rings + 1):
        f = k / rings
        if k == 0:
            pts = [(cu, cv)]
        else:
            pts = [(cu + (u - cu) * f, cv + (v - cv) * f) for u, v in outline]
        lay = []
        for u, v in pts:
            h = hit(u, v)
            if h is None:
                lay.append(None)
                continue
            loc, nor = h
            lay.append((bm.verts.new(loc + nor * (top_off + dome * (1 - f * f))), loc, nor))
        layers.append(lay)
    flip = uax.cross(vax).dot(ray) > 0
    n = len(outline)

    def face(vs, mat):
        if any(v is None for v in vs) or len(set(vs)) < 3:
            return
        bm.faces.new(vs[::-1] if flip else vs).material_index = mat
    c = layers[0][0]
    for j in range(n):
        a_, b_ = layers[1][j], layers[1][(j + 1) % n]
        if c and a_ and b_:
            face([c[0], a_[0], b_[0]], mat_top)
    for k in range(1, rings):
        A, B = layers[k], layers[k + 1]
        for j in range(n):
            j2 = (j + 1) % n
            if A[j] and B[j] and B[j2] and A[j2]:
                face([A[j][0], B[j][0], B[j2][0], A[j2][0]], mat_top)
    outer = layers[-1]
    base = [bm.verts.new(o[1] + o[2] * base_off) if o else None for o in outer]
    for j in range(n):
        j2 = (j + 1) % n
        if outer[j] and outer[j2] and base[j] and base[j2]:
            face([base[j], base[j2], outer[j2][0], outer[j][0]], mat_side)


def conform_shape(bm, bvh, center, uax, vax, su, sv, ray, outline, rings=5,
                  offset=0.002, mat=0):
    """Beliebige Kontur (UV 0..1) radial vernetzen und auf die Karosserie
    projizieren -> glatte Raender fuer Leuchten, Gitter, Schlitze."""
    center, uax, vax, ray = Vector(center), Vector(uax).normalized(), Vector(vax).normalized(), Vector(ray).normalized()
    outline = densify_outline(outline, su, sv)
    rings = max(rings, 6)
    cu = sum(u for u, v in outline) / len(outline)
    cv = sum(v for u, v in outline) / len(outline)

    def proj(u, v):
        p = center + uax * (u - 0.5) * su + vax * (v - 0.5) * sv
        loc, nor = surface_point(bvh, p, ray)
        if loc is None:
            return None
        if nor.dot(ray) > 0:
            nor = -nor
        return bm.verts.new(loc + nor * offset)
    layers = [[proj(cu, cv)]]
    for k in range(1, rings + 1):
        f = k / rings
        layers.append([proj(cu + (u - cu) * f, cv + (v - cv) * f) for u, v in outline])
    flip = uax.cross(vax).dot(ray) > 0
    n = len(outline)

    def face(vs):
        if any(v is None for v in vs):
            return
        vs = vs[::-1] if flip else vs
        if len(set(vs)) < 3:
            return
        bm.faces.new(vs).material_index = mat
    c = layers[0][0]
    for j in range(n):
        face([c, layers[1][j], layers[1][(j + 1) % n]])
    for k in range(1, rings):
        a, b = layers[k], layers[k + 1]
        for j in range(n):
            j2 = (j + 1) % n
            face([a[j], b[j], b[j2], a[j2]])


def chaikin(poly, it=2, closed=True):
    pts = list(poly)
    for _ in range(it):
        out = []
        m = len(pts)
        for i in range(m if closed else m - 1):
            (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % m]
            out += [(0.75 * x0 + 0.25 * x1, 0.75 * y0 + 0.25 * y1),
                    (0.25 * x0 + 0.75 * x1, 0.25 * y0 + 0.75 * y1)]
        pts = out
    return pts


def outline_rrect(r=0.2, n=6, aspect=1.0):
    """Abgerundetes Rechteck als Kontur in UV 0..1 (r relativ zur Hoehe)."""
    ru, rv = min(r / aspect, 0.5), min(r, 0.5)
    pts = []
    for cx, cy, a0 in ((1 - ru, 1 - rv, 0), (ru, 1 - rv, 90), (ru, rv, 180), (1 - ru, rv, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + ru * math.cos(a), cy + rv * math.sin(a)))
    return pts


def outline_circle(n=32):
    return [(0.5 + 0.5 * math.cos(2 * math.pi * k / n), 0.5 + 0.5 * math.sin(2 * math.pi * k / n))
            for k in range(n)]


def rrect(rx=0.15, ry=0.3):
    """Maske: abgerundetes Rechteck (rx, ry = Eckradius relativ)."""
    def m(u, v):
        du = max(abs(u - 0.5) - (0.5 - rx), 0) / rx
        dv = max(abs(v - 0.5) - (0.5 - ry), 0) / ry
        return du * du + dv * dv <= 1.0
    return m


def poly_mask(poly):
    def m(u, v):
        inside = False
        n = len(poly)
        for i in range(n):
            x1, y1 = poly[i]
            x2, y2 = poly[(i + 1) % n]
            if (y1 > v) != (y2 > v):
                if u < x1 + (v - y1) * (x2 - x1) / (y2 - y1):
                    inside = not inside
        return inside
    return m


# =============================================================================
# RAEDER, BREMSEN, FAHRWERK
# =============================================================================
def wheel_bmesh(M_idx_tire=0, M_idx_rim=1):
    """Rad (Reifen + Felge) fuer die linke Seite, Aussenseite = +X lokal."""
    bm = bmesh.new()
    seg = CFG["wheel_segments"]
    hw = TW / 2
    tread = WR - 0.012
    # Reifen
    tire = [(0.196, 0.080), (0.205, hw - 0.004), (0.235, hw + 0.002), (0.270, hw + 0.002),
            (0.300, hw - 0.004), (0.316, hw - 0.012), (tread - 0.002, hw - 0.022),
            (tread, hw - 0.040), (tread, 0.0), (tread, -hw + 0.040), (tread - 0.002, -hw + 0.022),
            (0.316, -hw + 0.012), (0.300, -hw + 0.004), (0.270, -hw - 0.002), (0.235, -hw - 0.002),
            (0.205, -hw + 0.004), (0.196, -0.080)]
    revolve(bm, tire, seg, closed_profile=True, mat=M_idx_tire)
    # Schotter-Profilbloecke
    nblk = 44
    for row, (xc, off) in enumerate(((-0.058, 0.0), (0.0, 0.5), (0.058, 0.0))):
        for k in range(nblk):
            a = 2 * math.pi * (k + off) / nblk
            c = Vector((xc, (tread + 0.006) * math.cos(a), (tread + 0.006) * math.sin(a)))
            rot = Matrix.Rotation(a, 3, "X")
            w = 0.040 if row != 1 else 0.034
            box(bm, c, (w, 0.012, 0.030), rot=rot, mat=M_idx_tire)
    # Felge (15", gegossen)
    rim = [(0.204, hw - 0.004), (0.199, hw - 0.012), (0.192, hw - 0.020), (0.180, 0.040),
           (0.176, 0.0), (0.176, -0.050), (0.188, -hw + 0.020), (0.197, -hw + 0.012),
           (0.202, -hw + 0.004)]
    revolve(bm, rim, seg, closed_profile=False, mat=M_idx_rim)
    # Speichenkranz am Felgenhorn
    ring = [(0.182, 0.068), (0.166, 0.064), (0.166, 0.046), (0.182, 0.044)]
    revolve(bm, ring, 96, closed_profile=True, mat=M_idx_rim)
    # Nabenscheibe (leicht vertieft) + glatte Nabenkappe
    revolve(bm, [(0.020, 0.064), (0.068, 0.066), (0.078, 0.060), (0.078, 0.040), (0.020, 0.040)],
            48, closed_profile=True, mat=M_idx_rim)
    revolve(bm, [(0.004, 0.073), (0.024, 0.071), (0.030, 0.066), (0.030, 0.060), (0.004, 0.060)],
            32, closed_profile=True, mat=M_idx_rim)
    for k in range(5):                         # Radbolzen
        a = 2 * math.pi * k / 5 + math.pi / 2
        c = Vector((0.066, 0.048 * math.cos(a), 0.048 * math.sin(a)))
        cyl(bm, c, c + Vector((0.010, 0, 0)), 0.009, seg=6, mat=M_idx_rim)
    # 15 schlanke Speichen, nach aussen breiter, leicht konkav
    nsp = 15
    for k in range(nsp):
        a = 2 * math.pi * k / nsp
        radial = Vector((0, math.cos(a), math.sin(a)))
        tang = Vector((0, -math.sin(a), math.cos(a)))
        rings = []
        for r, x, w, d in ((0.070, 0.064, 0.011, 0.017), (0.105, 0.059, 0.012, 0.015),
                           (0.140, 0.056, 0.015, 0.013), (0.172, 0.056, 0.022, 0.014)):
            c = Vector((x, 0, 0)) + radial * r
            ax = Vector((1, 0, 0))
            rings.append([c + tang * (-w / 2) + ax * (d / 2), c + tang * (w / 2) + ax * (d / 2),
                          c + tang * (w / 2 * 0.8) + ax * (-d / 2), c + tang * (-w / 2 * 0.8) + ax * (-d / 2)])
        loft(bm, rings, closed=True, mat=M_idx_rim)
    return bm


def disc_bmesh(side):
    bm = bmesh.new()
    t = 0.028
    xo = -0.045                                    # nach innen versetzt
    prof = [(0.080, xo - t / 2), (0.145, xo - t / 2), (0.145, xo + t / 2), (0.080, xo + t / 2)]
    revolve(bm, prof, 64, closed_profile=True)
    # Kuehlkanaele / Nuten als flache Rillen angedeutet
    revolve(bm, [(0.060, xo + t / 2), (0.086, xo + t / 2), (0.086, 0.012), (0.060, 0.012)],
            32, closed_profile=True)
    if side < 0:
        mirror_bm_x(bm)
    return bm


def caliper_bmesh(side, front):
    """Vierkolben-Sattel, sitzt hinten-oben an der Scheibe."""
    bm = bmesh.new()
    xo = -0.045
    ang_c = math.radians(35 if front else 145)   # vorne: hinter der Achse
    span = math.radians(28)
    rings = []
    n = 10
    for k in range(n + 1):
        a = ang_c - span + 2 * span * k / n
        ca, sa = math.cos(a), math.sin(a)
        prof = [(0.112, xo - 0.040), (0.172, xo - 0.040), (0.176, xo - 0.020),
                (0.176, xo + 0.026), (0.172, xo + 0.034), (0.112, xo + 0.034),
                (0.112, xo + 0.020), (0.150, xo + 0.020), (0.150, xo - 0.024), (0.112, xo - 0.024)]
        # Hinweis: s-Achse (Laenge) = Blender -Y vorne -> Winkel in Y/Z-Ebene
        rings.append([(x, -r * ca, r * sa) for r, x in prof])
    loft(bm, rings, closed=True)
    if side < 0:
        mirror_bm_x(bm)
    return bm


def build_corner(name, side, ax, M, root, wheel_left_mesh, wheel_right_mesh):
    a = AXLES[ax]
    c = P(side * TRK, a, WR)
    corner = new_empty("Corner_" + name, c, root, 0.25)
    # Rad
    wm = wheel_left_mesh if side > 0 else wheel_right_mesh
    wheel = bpy.data.objects.new("Wheel_" + name, wm)
    _COLL.objects.link(wheel)
    wheel.location = c
    set_parent(wheel, corner)
    # Bremsscheibe (dreht mit dem Rad)
    disc = mk("BrakeDisc_" + name, disc_bmesh(side), [M["Disc"]], loc=c, angle=30)
    set_parent(disc, wheel)
    # Bremssattel (lenkt mit, dreht nicht)
    cal = mk("Caliper_" + name, caliper_bmesh(side, ax == "F"), [M["Caliper"]], loc=c, angle=35)
    set_parent(cal, corner)
    # Radtraeger
    bm = bmesh.new()
    s_ = side
    box(bm, (-s_ * 0.105, 0, 0.0), (0.05, 0.09, 0.30), bevel=0.012, seg=2)
    cyl(bm, (-s_ * 0.075, 0, 0), (-s_ * 0.13, 0, 0), 0.06, seg=20)
    box(bm, (-s_ * 0.105, 0.10 if ax == "F" else -0.10, -0.02), (0.03, 0.14, 0.03), bevel=0.008)
    up = mk("Upright_" + name, bm, [M["Alu"]], loc=c, angle=35)
    set_parent(up, corner)

    # -------- Fahrwerk (statisch) --------
    grp = new_empty("Suspension_" + name, c, root, 0.15)
    x_k = side * (TRK - 0.13)
    knuck_top = P(x_k, a, WR + 0.13)
    top_mount = P(side * 0.60, a + (0.04 if ax == "F" else -0.04), 0.88)
    axis = (top_mount - knuck_top)
    d = axis.normalized()
    bm = bmesh.new()
    mid = knuck_top + axis * 0.55
    cyl(bm, knuck_top, mid, 0.030, seg=20)                        # Daempferkoerper
    cyl(bm, knuck_top + axis * 0.15, knuck_top + axis * 0.18, 0.042, seg=20)  # Federteller unten
    cyl(bm, mid - axis * 0.12, mid - axis * 0.08, 0.036, seg=20)  # Ausgleichsbehaelter-Ring
    ob = mk("Strut_" + name, bm, [M["Damper"]], angle=35)
    set_parent(ob, grp)
    bm = bmesh.new()
    cyl(bm, mid, top_mount, 0.012, seg=12)                        # Kolbenstange
    cyl(bm, top_mount - d * 0.02, top_mount + d * 0.015, 0.055, seg=24)  # Domlager
    ob = mk("StrutRod_" + name, bm, [M["Steel"]], angle=35)
    set_parent(ob, grp)
    # Feder
    f0 = knuck_top + axis * 0.18
    f1 = top_mount - d * 0.03
    fr = frame_from_dir(f1 - f0)
    turns, nper = 6.5, 28
    pts = []
    for k in range(int(turns * nper) + 1):
        t = k / (turns * nper)
        ang = 2 * math.pi * turns * t
        pts.append(f0 + (f1 - f0) * t + fr @ Vector((0.062 * math.cos(ang), 0.062 * math.sin(ang), 0)))
    bm = bmesh.new()
    sweep(bm, pts, radius=0.0085, seg=8)
    ob = mk("Spring_" + name, bm, [M["Spring"]], angle=60)
    set_parent(ob, grp)
    # Querlenker (Dreiecklenker)
    kb = P(side * (TRK - 0.10), a, WR - 0.12)
    in1 = P(side * 0.30, a - 0.20, 0.27)
    in2 = P(side * 0.30, a + 0.18, 0.27)
    bm = bmesh.new()
    sweep(bm, [kb, in1], radius=0.017, seg=10)
    sweep(bm, [kb, in2], radius=0.017, seg=10)
    sphere(bm, kb, 0.026, seg=12)
    for p in (in1, in2):
        cyl(bm, p - Vector((0, 0.03, 0)), p + Vector((0, 0.03, 0)), 0.03, seg=14)
    ob = mk("ControlArm_" + name, bm, [M["Steel"]], angle=35)
    set_parent(ob, grp)
    # Antriebswelle (Allrad)
    bm = bmesh.new()
    hub = P(side * (TRK - 0.13), a, WR)
    inner = P(side * 0.22, a, WR - 0.01)
    cyl(bm, hub, inner, 0.018, seg=14)
    for p, q in ((hub, hub + (inner - hub).normalized() * 0.10),
                 (inner, inner + (hub - inner).normalized() * 0.10)):
        cyl(bm, p, q, 0.045, r2=0.022, seg=16)                   # Manschetten
    ob = mk("Driveshaft_" + name, bm, [M["Rubber"]], angle=35)
    set_parent(ob, grp)
    if ax == "F":
        bm = bmesh.new()                                          # Spurstange
        tr = P(side * (TRK - 0.12), a + 0.12, WR - 0.02)
        sweep(bm, [tr, P(side * 0.25, a + 0.13, WR - 0.03)], radius=0.011, seg=10)
        sphere(bm, tr, 0.02)
        ob = mk("TieRod_" + name, bm, [M["Steel"]], angle=35)
        set_parent(ob, grp)
    return corner


# =============================================================================
# ANBAUTEILE AUSSEN
# =============================================================================
def build_fender_flares(M, root, bvh):
    """Verbreiterung am Vorderkotfluegel: ein gleich breites, kantig profiliertes Band,
    das dem Radlauf rundherum folgt. Vorne beginnt es als Canard-Klinge an der
    Stossfaengerecke, hinten endet es mit einer harten Stufe vor der Tuer."""
    XT = CFG["max_half_width"] - 0.013            # Aussenflaeche (Platz fuer Kiemen bis 1875 mm)
    S1 = D0 - 0.012                               # Ende vor der Tuer
    R = CFG["arch_radius"]
    W = 0.13                                      # radiale Breite des Bandes (konstant)
    cz = WR + 0.045
    objs = {}
    for side in (1, -1):
        bm = bmesh.new()
        last = [0.86, 0.86]

        def body_x(sk, zk, k):
            loc, _ = surface_point(bvh, P(side * 1.4, sk, zk), (-side, 0, 0))
            if loc is not None:
                last[k] = abs(loc.x)
            return last[k]
        # --- Band entlang des Radlaufs (hinten unten -> oben -> vorne)
        n = 84
        th0, th1 = math.radians(-14), math.radians(184)
        rings = []
        for k in range(n + 1):
            th = th0 + (th1 - th0) * k / n
            c, sn = math.cos(th), math.sin(th)

            def pt(r, x):
                sk = min(FA + c * r, S1)                       # harte Stufe vor der Tuer
                return P(side * x, sk, cz + sn * r)
            xn = body_x(min(FA + c * (R + 0.015), S1), cz + sn * (R + 0.015), 1) - 0.016
            prof = []
            for q in range(8):                                 # weich auslaufender Uebergang
                t = q / 7
                r = R + W * (1.08 - 0.80 * t)
                xbq = body_x(min(FA + c * r, S1), cz + sn * r, 0) - 0.003
                e = t * t * (3 - 2 * t)
                prof.append((xbq + (XT - xbq) * e, r))
            prof += [(XT, R - 0.004), (min(xn, XT - 0.03), R - 0.004)]
            rings.append([pt(r, x) for x, r in prof])
        loft(bm, rings, closed=True, mat=0)
        # --- Canard-foermiger Start: Klinge von der Stossfaengerecke nach hinten in das Band
        sA, sB = 0.115, FA - R - 0.45 * W
        crings = []
        m = 16
        for k in range(m + 1):
            t = k / m
            sk = sA + (sB - sA) * t
            zc = 0.430 - 0.006 * t
            hz = 0.012 + 0.080 * t ** 1.3              # vertikale Ausdehnung an der Karosserie
            tq = 0.005 + 0.065 * t ** 1.5              # Dicke der Aussenkante
            xb = body_x(sk, zc, 0) - 0.010
            xo = min(xb + 0.050 + (XT - xb - 0.050) * (t * t * (3 - 2 * t)), XT)
            ring = []
            for q in range(9):                          # runder, weich auslaufender Querschnitt
                a = math.pi * q / 8
                zz = zc - math.cos(a) * (hz if a < math.pi / 2 else hz * 1.4)
                bulge = math.sin(a) ** 0.6
                tip = math.exp(-((a - math.pi / 2) / 0.45) ** 2)
                xx = xb + (xo - xb) * (0.35 * bulge + 0.65 * tip)
                zz = zz if tip < 0.5 else zc + (zz - zc) * (1 - tip) + (tq / 2) * math.copysign(1, a - math.pi / 2) * tip
                ring.append(P(side * xx, sk, zz))
            crings.append(ring)
        loft(bm, crings, closed=True, mat=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ob = mk("FenderFlare_" + ("L" if side > 0 else "R"), bm, [M["Paint"]], recalc=False, angle=34)
        set_parent(ob, root)
        objs[side] = ob
    # ================= HECK: Verbreiterung (Anlauf aus dem Schweller, Radlauf, Kasten bis zum Heck)
    BOX_TOP, BOX_BOT = 0.625, 0.415

    def smax(a_, b_, k=0.045):                      # weiches Maximum -> runde Anschluesse
        return k * math.log(math.exp(a_ / k) + math.exp(b_ / k))

    def zt_f(sk):
        d = sk - RA
        circ = cz + math.sqrt(max(0.0, (R + W) ** 2 - d * d)) if abs(d) < R + W else -1.0
        ramp = 0.355 + max(0.0, sk - 2.42) * 0.48 if sk < RA else -1.0      # Anlauf aus dem Schweller
        box = BOX_TOP if sk > RA + 0.10 else -1.0
        z_ = max(circ, ramp, box)
        others = sorted([circ, ramp, box])[-2]
        return smax(z_, others) if others > 0 else z_

    def zb_f(sk):                                   # Unterkante: Schweller, hinter dem Rad Kasten
        if sk < RA + R - 0.03:
            return 0.29
        t = min(1.0, (sk - (RA + R - 0.03)) / 0.06)
        return 0.29 + (BOX_BOT - 0.29) * (t * t * (3 - 2 * t))
    SA, SE = 2.42, L + REAR_STEP + 0.005           # Start am Schweller / Ende am Heck
    NU, NV = 240, 22
    for side in (1, -1):
        bm = bmesh.new()
        outer, inner = {}, {}
        for i in range(NU + 1):
            sk = SA + (SE - SA) * i / NU
            zt_, zb_ = zt_f(sk), zb_f(sk)
            h = max(zt_ - zb_, 1e-4)
            run = sk - SA
            slope = (zt_f(sk + 0.004) - zt_f(sk - 0.004)) / 0.008
            cosq = 1.0 / math.sqrt(1.0 + slope * slope)          # Abstand senkrecht zur Kante
            for j in range(NV + 1):
                v = j / NV
                zk = zb_ + v * h
                loc, _ = surface_point(bvh, P(side * 1.4, sk, zk), (-side, 0, 0))
                xb = abs(loc.x) if loc is not None else 0.80
                dt = (1 - v) * h * cosq
                e = min(1.0, dt / 0.075)
                e = e * e * (3 - 2 * e)                            # weicher Uebergang zur Karosserie
                w = max(0.0, min(1.0, run / 0.35, e, v * h / 0.012 + (0 if sk > RA + R else 1)))
                xo = max(xb + 0.003, xb + (XT - xb) * w)
                outer[i, j] = bm.verts.new(P(side * xo, sk, zk))
                inner[i, j] = bm.verts.new(P(side * (xb - 0.012), sk, zk))

        def quad(a_, b_, c_, d_):
            try:
                bm.faces.new((a_, b_, c_, d_)).material_index = 0
            except ValueError:
                pass
        for i in range(NU):
            for j in range(NV):
                k = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                quad(*[outer[q] for q in k])
                quad(*[inner[q] for q in k[::-1]])
        for i in range(NU):
            quad(outer[i, 0], outer[i + 1, 0], inner[i + 1, 0], inner[i, 0])
            quad(outer[i + 1, NV], outer[i, NV], inner[i, NV], inner[i + 1, NV])
        for j in range(NV):
            quad(outer[0, j + 1], outer[0, j], inner[0, j], inner[0, j + 1])
            quad(outer[NU, j], outer[NU, j + 1], inner[NU, j + 1], inner[NU, j])
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ob = mk("RearFlare_" + ("L" if side > 0 else "R"), bm, [M["Paint"]], recalc=False, angle=34)
        cbm = bmesh.new()
        cyl(cbm, P(side * 0.55, RA, cz), P(side * 1.3, RA, cz), R, seg=64)
        cut = mk("RearFlareCut_TMP", cbm, [M["WheelWell"]])
        bo = ob.modifiers.new("Arch", "BOOLEAN")
        bo.operation = "DIFFERENCE"
        bo.object = cut
        try:
            bo.solver = "EXACT"
        except Exception:
            pass
        try:
            bo.material_mode = "TRANSFER"
        except Exception:
            pass
        apply_modifiers(ob)
        bpy.data.objects.remove(cut, do_unlink=True)
        finalize_shading(ob.data, 34)
        set_parent(ob, root)
        objs[("R", side)] = ob
    flares = list(objs.values())
    bvh_all = world_bvh([o for o in flares] + [o for o in bpy.data.collections[CFG["collection"]].objects
                                                if o.name in ("Body", "Door_L", "Door_R")])


    # --- offene Entlueftungsfelder mit Gitter in den Heckecken + Auslass hinter dem Rad
    bm = bmesh.new()
    VW, VH, VZ = 0.27, 0.165, 0.475
    for side in (1, -1):
        ray = Vector((-side * 0.35, -1, 0)).normalized()
        cen = P(side * 0.565, L, VZ)
        U = (side, 0, 0)
        box_o = outline_rrect(0.18, 5, VW / VH)
        conform_shape(bm, bvh_all, cen, U, (0, 0, 1), VW, VH, ray, box_o, rings=7, offset=0.0025, mat=0)
        conform_shape(bm, bvh_all, cen, U, (0, 0, 1), VW, VH, ray,
                      [(0.5 + (u - 0.5) * 0.92, 0.5 + (v - 0.5) * 0.88) for u, v in box_o],
                      rings=7, offset=0.0032, mat=1)
        prof_bar = [(-0.0025, -0.004), (0.0025, -0.004), (0.0025, 0.004), (-0.0025, 0.004)]
        for kz in range(1, 6):                                   # waagerechte Stege
            zz = VZ - VH / 2 + VH * kz / 6
            bar = []
            for ku in range(13):
                q = cen + Vector(U) * ((0.06 + 0.88 * ku / 12) - 0.5) * VW + Vector((0, 0, zz - VZ))
                loc, nor = surface_point(bvh_all, q, ray)
                if loc is not None:
                    bar.append(loc + (nor if nor.dot(ray) < 0 else -nor) * 0.007)
            if len(bar) > 3:
                sweep(bm, bar, profile=prof_bar, lateral=(0, 0, 1), mat=2)
        for ku in range(1, 5):                                   # senkrechte Stege
            uu = ku / 5
            bar = []
            for kz in range(7):
                q = cen + Vector(U) * (uu - 0.5) * VW + Vector((0, 0, (0.06 + 0.88 * kz / 6 - 0.5) * VH))
                loc, nor = surface_point(bvh_all, q, ray)
                if loc is not None:
                    bar.append(loc + (nor if nor.dot(ray) < 0 else -nor) * 0.007)
            if len(bar) > 3:
                sweep(bm, bar, profile=prof_bar, lateral=(1, 0, 0), mat=2)
        frame = []
        for u, v in box_o:
            q = cen + Vector(U) * (u - 0.5) * (VW + 0.012) + Vector((0, 0, (v - 0.5) * (VH + 0.012)))
            loc, nor = surface_point(bvh_all, q, ray)
            if loc is not None:
                frame.append(loc + (nor if nor.dot(ray) < 0 else -nor) * 0.004)
        if len(frame) > 4:
            sweep(bm, frame, radius=0.006, seg=6, closed_path=True, mat=2)
        # kleiner Auslass in der Kastenflanke
        c2 = P(side * 1.3, 4.05, 0.52)
        slot = outline_rrect(0.4, 4, 0.14 / 0.08)
        conform_shape(bm, bvh_all, c2, (0, 1, 0), (0, 0, 1), 0.14, 0.08, (-side, 0, 0), slot, rings=6,
                      offset=0.0025, mat=0)
        conform_shape(bm, bvh_all, c2, (0, 1, 0), (0, 0, 1), 0.14, 0.08, (-side, 0, 0),
                      [(0.5 + (u - 0.5) * 0.86, 0.5 + (v - 0.5) * 0.7) for u, v in slot], rings=6,
                      offset=0.0032, mat=1)
    mk("RearVents", bm, [M["Grille"], M["WheelWell"], M["Trim"]], parent=root, recalc=False, angle=40)
    return flares



def build_exterior(M, root, parts, bvh, bvh_glass):
    hood = parts["Hood"]
    flares = build_fender_flares(M, root, bvh)
    parts["FenderFlares"] = flares
    bvh = world_bvh([parts[n] for n in ("Body", "Door_L", "Door_R", "Hood")] + flares)
    doorL, doorR = parts["Door_L"], parts["Door_R"]

    # ---------- Scheinwerfer "Schwinge" + LED-Lichtband (Design C) ----------
    # Das Band laeuft flach durch die Front-Mitte und steigt nach aussen in die
    # Scheinwerfer an, die dort breiter werden (Fluegelform) und um die Ecke ziehen.
    BAND_Z, BAND_H, BAND_X = 0.738, 0.016, 0.37
    bm = bmesh.new()
    band = outline_rrect(0.5, 4, (2 * BAND_X + 0.04) / BAND_H)
    conform_shape(bm, bvh, P(0, 0, BAND_Z), (1, 0, 0), (0, 0, 1), 2 * BAND_X + 0.04, BAND_H + 0.016,
                  (0, 1, 0), outline_rrect(0.5, 4, (2 * BAND_X + 0.04) / (BAND_H + 0.016)), rings=6,
                  offset=0.003, mat=1)                                                  # dunkle Fuge
    raised_shape(bm, bvh, P(0, 0, BAND_Z), (1, 0, 0), (0, 0, 1), 2 * BAND_X + 0.02, BAND_H, (0, 1, 0),
                 band, base_off=0.003, top_off=0.010, rings=3, mat_top=3, mat_side=1)   # LED-Band
    mk("LightBand", bm, [M["HeadLens"], M["Trim"], M["Alu"], M["Head"]], parent=root, recalc=False, angle=50)

    for side in (1, -1):
        bm = bmesh.new()
        # Fluegelkontur (u: innen->aussen, v: unten->oben), innen so hoch wie das Band
        wing = [(0.0, 0.30), (0.0, 0.47), (0.50, 0.62), (0.80, 0.82), (1.0, 1.0), (1.0, 0.32),
                (0.78, 0.10), (0.50, 0.04), (0.22, 0.14)]
        led = [(0.0, 0.33), (0.0, 0.45), (0.50, 0.59), (0.80, 0.79), (0.98, 0.95), (0.95, 0.80),
               (0.78, 0.66), (0.50, 0.50)]
        wing = chaikin(wing, 1)
        SU, SV = 0.44, 0.10
        cen = P(side * (BAND_X + SU / 2 - 0.01), 0.0, 0.75)
        U, Vz = (side, 0, 0), (0, 0, 1)
        hray = Vector((-side * 0.35, 1, 0)).normalized()
        frame = [(0.5 + (u - 0.5) * 1.04, 0.5 + (v - 0.5) * 1.18) for u, v in wing]
        conform_shape(bm, bvh, cen, U, Vz, SU, SV, hray, frame, rings=8, offset=0.003, mat=1)   # Gehaeuse
        conform_shape(bm, bvh, cen, U, Vz, SU, SV, hray, wing, rings=8, offset=0.0045, mat=2)   # Reflektor
        raised_shape(bm, bvh, cen, U, Vz, SU, SV, hray, led, base_off=0.0045, top_off=0.012,
                     rings=3, mat_top=3, mat_side=1)                                         # LED-Schwinge
        for uu, vv, r in ((0.72, 0.34, 0.024), (0.46, 0.26, 0.019)):                         # Projektoren
            q = cen + Vector(U) * (uu - 0.5) * SU + Vector(Vz) * (vv - 0.5) * SV
            loc, nor = surface_point(bvh, q, hray)
            if loc is None:
                continue
            if nor.dot(hray) > 0:
                nor = -nor
            cyl(bm, loc + nor * 0.004, loc + nor * 0.014, r, seg=24, mat=2)
            cyl(bm, loc + nor * 0.014, loc + nor * 0.0155, r * 0.72, seg=24, mat=3)
        raised_shape(bm, bvh, cen, U, Vz, SU, SV, hray, wing, base_off=0.003, top_off=0.020,
                     dome=0.004, rings=8, mat_top=0, mat_side=0)                            # Klarglas
        mk("Headlight_" + ("L" if side > 0 else "R"), bm, [M["HeadLens"], M["Trim"], M["Alu"], M["Head"]],
           parent=root, recalc=False, angle=50)

        # ---------- Rueckleuchten: breite Rechteckleuchten mit Rippen + Farbsegmenten ----------
        bm = bmesh.new()
        TL_X0, TL_X1, TL_Z, TL_H = 0.40, 0.77, 0.93, 0.10
        SU, SV = TL_X1 - TL_X0, TL_H
        cen = P(side * (TL_X0 + TL_X1) / 2, L, TL_Z)
        U = (-side, 0, 0)                               # u = 0 aussen, u = 1 innen (beide Seiten)
        ray = (0, -1, 0)
        frame = outline_rrect(0.12, 4, (SU + 0.02) / (SV + 0.02))
        conform_shape(bm, bvh, cen, U, (0, 0, 1), SU + 0.02, SV + 0.02, ray, frame, rings=6,
                      offset=0.003, mat=1)                                               # Rahmen
        segs = ((0.00, 0.27, 3), (0.27, 0.41, 4), (0.41, 1.00, 2))  # Blinker / Rueckfahr / Rot
        for u0, u1, mat_ in segs:
            seg = [(u0 + 0.004, 0.06), (u1 - 0.004, 0.06), (u1 - 0.004, 0.94), (u0 + 0.004, 0.94)]
            raised_shape(bm, bvh, cen, U, (0, 0, 1), SU, SV, ray, seg, base_off=0.003, top_off=0.012,
                         rings=3, mat_top=mat_, mat_side=mat_)
        for kv in range(1, 6):                                                              # Rippen
            v0 = kv / 6
            rib = []
            for ku in range(25):
                q = cen + Vector(U) * ((0.01 + 0.98 * ku / 24) - 0.5) * SU + Vector((0, 0, (v0 - 0.5) * SV))
                loc, nor = surface_point(bvh, q, Vector(ray))
                if loc is not None:
                    nn = -nor if nor.dot(Vector(ray)) > 0 else nor
                    nn = Vector((nn.x, nn.y, 0)).normalized()       # Hoehe exakt halten (gerade Rippen)
                    rib.append(Vector((loc.x, loc.y, q.z)) + nn * 0.021)
            if len(rib) > 3:
                sweep(bm, rib, profile=[(-0.0022, -0.002), (0.0022, -0.002), (0.0022, 0.002),
                                        (-0.0022, 0.002)], lateral=(0, 0, 1), mat=1)
        raised_shape(bm, bvh, cen, U, (0, 0, 1), SU, SV, ray,
                     [(0.0, 0.03), (1.0, 0.03), (1.0, 0.97), (0.0, 0.97)], base_off=0.003, top_off=0.018,
                     rings=4, mat_top=0, mat_side=0)                                     # Klarglas
        mk("Taillight_" + ("L" if side > 0 else "R"), bm,
           [M["HeadLens"], M["Trim"], M["Tail"], M["Indicator"], M["Reverse"]],
           parent=root, recalc=False, angle=40)
    # ---------- durchgehender schwarzer Balken zwischen den Rueckleuchten ----------
    bm = bmesh.new()
    BW = 2 * 0.40 + 0.02
    raised_shape(bm, bvh, P(0, L, 0.93), (1, 0, 0), (0, 0, 1), BW, 0.082, (0, -1, 0),
                 [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)], base_off=0.003, top_off=0.012,
                 rings=4, mat_top=0, mat_side=0)
    mk("TaillightBar", bm, [M["GlossBlack"]], parent=root, recalc=False, angle=40)

    # ---------- Front: trapezfoermiger Grill (oben kurz, grosse Radien) ----------
    # Stossfaenger vorne ~0.38-0.76 m -> Grill nimmt die untere Haelfte ein
    GR_C, GR_H, GR_WB, GR_WT = 0.488, 0.19, 1.16, 0.62
    GR_R = (0.045, 0.045, 0.095, 0.095)     # Radien: unten re/li klein, oben gross (abfallend)

    def trapezoid_outline(wb_, wt_, h_, r_, n=8):
        """Trapez in Metern, Ecken verrundet (r_ = Radius oder 4 Radien) -> Kontur in UV 0..1."""
        radii = r_ if isinstance(r_, (tuple, list)) else (r_,) * 4
        poly = [Vector((-wb_ / 2, -h_ / 2, 0)), Vector((wb_ / 2, -h_ / 2, 0)),
                Vector((wt_ / 2, h_ / 2, 0)), Vector((-wt_ / 2, h_ / 2, 0))]
        out = []
        m = len(poly)
        for i in range(m):
            a_, b_, c_ = poly[i - 1], poly[i], poly[(i + 1) % m]
            r_ = radii[i]
            d1, d2 = (a_ - b_).normalized(), (c_ - b_).normalized()
            ang = math.acos(max(-1.0, min(1.0, d1.dot(d2))))
            dist = r_ / math.tan(ang / 2)
            p1, p2 = b_ + d1 * dist, b_ + d2 * dist
            bis = (d1 + d2).normalized()
            cen = b_ + bis * (r_ / math.sin(ang / 2))
            a0 = math.atan2(p1.y - cen.y, p1.x - cen.x)
            a1 = math.atan2(p2.y - cen.y, p2.x - cen.x)
            da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
            for k in range(n + 1):
                t = a0 + da * k / n
                out.append(Vector((cen.x + r_ * math.cos(t), cen.y + r_ * math.sin(t), 0)))
        return [(q.x / wb_ + 0.5, q.y / h_ + 0.5) for q in out]
    trap = trapezoid_outline(GR_WB, GR_WT, GR_H, GR_R)
    bm = bmesh.new()
    conform_shape(bm, bvh, P(0, 0, GR_C), (1, 0, 0), (0, 0, 1), GR_WB, GR_H, (0, 1, 0),
                  trap, rings=10, offset=0.004)
    mk("Grille", bm, [M["Grille"]], parent=root, recalc=False, angle=60)

    bm = bmesh.new()   # senkrechte Streben, folgen der Grill-Kontur
    trap_m = [((u - 0.5) * GR_WB, (v - 0.5) * GR_H + GR_C) for u, v in trap]

    def edge_z(x, top=True):
        hits = []
        n_ = len(trap_m)
        for i in range(n_):
            (x1, z1), (x2, z2) = trap_m[i], trap_m[(i + 1) % n_]
            if (x1 - x) * (x2 - x) <= 0 and abs(x2 - x1) > 1e-9:
                hits.append(z1 + (x - x1) * (z2 - z1) / (x2 - x1))
        if not hits:
            return None
        return max(hits) if top else min(hits)
    for k in range(-6, 7):
        x = k * 0.085
        zt0, zb0 = edge_z(x, True), edge_z(x, False)
        if zt0 is None or zt0 - zb0 < 0.07:
            continue
        zt0 -= 0.022
        zb0 += 0.022
        p_top, _ = surface_point(bvh, P(x, 0, zt0), (0, 1, 0))
        p_bot, _ = surface_point(bvh, P(x, 0, zb0), (0, 1, 0))
        if p_top and p_bot:
            sweep(bm, [p_top + Vector((0, -0.006, 0)), p_bot + Vector((0, -0.006, 0))],
                  profile=[(-0.004, -0.011), (0.004, -0.011), (0.004, 0.011), (-0.004, 0.011)],
                  lateral=(1, 0, 0))
    mk("Grille_Bars", bm, [M["Trim"]], parent=root, angle=40)

    # ---------- Front-Details ----------
    def surf_outline(center, uax, vax, su, sv, ray, outline, off):
        center, uax, vax, ray = Vector(center), Vector(uax), Vector(vax), Vector(ray).normalized()
        out = []
        for u, v in outline:
            q = center + uax * (u - 0.5) * su + vax * (v - 0.5) * sv
            loc, nor = surface_point(bvh, q, ray)
            if loc is not None:
                if nor.dot(ray) > 0:
                    nor = -nor
                out.append(loc + nor * off)
        return out
    bm = bmesh.new()   # Glanzschwarzer Rahmen um den Grill
    big = trapezoid_outline(GR_WB + 0.03, GR_WT + 0.03, GR_H + 0.03, tuple(r + 0.015 for r in GR_R))
    pts = surf_outline(P(0, 0, GR_C), (1, 0, 0), (0, 0, 1), GR_WB + 0.03, GR_H + 0.03, (0, 1, 0), big, 0.004)
    if len(pts) > 3:
        sweep(bm, pts, radius=0.009, seg=8, closed_path=True, mat=0)
    mk("Front_Trim", bm, [M["Trim"]], parent=root, angle=40)

    # ---------- Zusatzscheinwerfer: flache Einsaetze im Stossfaenger ----------
    bm = bmesh.new()
    AW, AH = 0.175, 0.062
    for side in (1, -1):
        ray = Vector((-side * 0.30, 1, 0)).normalized()
        cen = P(side * 0.555, 0.0, 0.610)
        U = (side, 0, 0)
        pocket = chaikin([(0.0, 0.0), (1.0, 0.18), (1.0, 1.0), (0.04, 1.0)], 2)   # leicht keilfoermig
        conform_shape(bm, bvh, cen, U, (0, 0, 1), AW, AH, ray, pocket, rings=6, offset=0.0025, mat=0)
        inner = [(0.5 + (u - 0.5) * 0.86, 0.5 + (v - 0.5) * 0.70) for u, v in pocket]
        conform_shape(bm, bvh, cen, U, (0, 0, 1), AW, AH, ray, inner, rings=6, offset=0.0035, mat=1)
        for k in range(4):                                                          # LED-Linsen
            uu = 0.22 + k * 0.19
            q = cen + Vector(U) * (uu - 0.5) * AW
            loc, nor = surface_point(bvh, q, ray)
            if loc is None:
                continue
            if nor.dot(ray) > 0:
                nor = -nor
            cyl(bm, loc + nor * 0.0035, loc + nor * 0.009, 0.011, seg=16, mat=1)
            cyl(bm, loc + nor * 0.009, loc + nor * 0.010, 0.008, seg=16, mat=2)
        raised_shape(bm, bvh, cen, U, (0, 0, 1), AW * 0.98, AH * 0.95, ray, pocket, base_off=0.0025,
                     top_off=0.012, rings=6, mat_top=3, mat_side=0)                 # buendiges Klarglas
    mk("AuxLights", bm, [M["Grille"], M["Alu"], M["Head"], M["HeadLens"]], parent=root, recalc=False, angle=50)

    bm = bmesh.new()
    # Emblem (fiktiv) mittig an der Front ueber dem Grill
    conform_shape(bm, bvh, P(0, 0, 0.705), (1, 0, 0), (0, 0, 1), 0.085, 0.05, (0, 1, 0),
                  chaikin([(0.0, 0.5), (0.25, 1.0), (0.75, 1.0), (1.0, 0.5), (0.75, 0.0), (0.25, 0.0)], 1),
                  rings=2, offset=0.004, mat=0)
    mk("Front_Lights_Details", bm, [M["Alu"], M["Head"]], parent=root, recalc=False, angle=60)

    # ---------- Luftvorhang: Kanaele in den Stossfaengerecken ----------
    bm = bmesh.new()
    for side in (1, -1):
        ray = Vector((-side * 0.55, 0.85, 0)).normalized()
        cen = P(side * 0.735, 0.08, 0.505)
        U = Vector((side * 0.85, 0.55, 0)).normalized()
        duct = chaikin([(0.10, 0.0), (0.90, 0.0), (1.0, 1.0), (0.0, 1.0)], 2)
        conform_shape(bm, bvh, cen, U, (0, 0, 1), 0.075, 0.24, ray, duct, rings=6, offset=0.0025, mat=0)
        inner = [(0.5 + (u - 0.5) * 0.7, 0.5 + (v - 0.5) * 0.86) for u, v in duct]
        conform_shape(bm, bvh, cen, U, (0, 0, 1), 0.075, 0.24, ray, inner, rings=6, offset=0.0032, mat=1)
        for k in range(3):                                         # Leitbleche im Kanal
            zk = 0.43 + k * 0.07
            loc, nor = surface_point(bvh, cen + Vector((0, 0, zk - 0.505)), ray)
            if loc is not None:
                if nor.dot(ray) > 0:
                    nor = -nor
                box(bm, loc + nor * 0.008, (0.060, 0.012, 0.004),
                    rot=frame_from_dir(nor, Vector((0, 0, 1))) @ Matrix.Rotation(math.radians(90), 3, "X"), mat=2)
        pts = []                                                   # Rahmen
        for u, v in chaikin(duct, 1):
            q = cen + U * (u - 0.5) * 0.085 + Vector((0, 0, (v - 0.5) * 0.255))
            loc, nor = surface_point(bvh, q, ray)
            if loc is not None:
                pts.append(loc + (nor if nor.dot(ray) < 0 else -nor) * 0.004)
        if len(pts) > 4:
            sweep(bm, pts, radius=0.006, seg=6, closed_path=True, mat=2)
    mk("AirCurtains", bm, [M["Grille"], M["WheelWell"], M["Trim"]], parent=root, recalc=False, angle=40)

    # ---------- Entlueftungskiemen hinter dem Vorderrad (3D, mit Lamellen) ----------
    bm = bmesh.new()
    for side in (1, -1):
        for g in range(3):
            c = P(side * 1.2, FA + 0.17 + g * 0.075, 0.80 - g * 0.022)
            slot = chaikin([(0.0, 0.0), (0.40, 0.0), (1.0, 1.0), (0.60, 1.0)], 2)
            conform_shape(bm, bvh, c, (0, 1, 0), (0, 0, 1), 0.085, 0.17, (-side, 0, 0), slot,
                          rings=6, offset=0.0025, mat=0)
            conform_shape(bm, bvh, c, (0, 1, 0), (0, 0, 1), 0.085, 0.17, (-side, 0, 0),
                          [(0.5 + (u - 0.5) * 0.6, 0.5 + (v - 0.5) * 0.85) for u, v in slot],
                          rings=6, offset=0.0032, mat=1)
            lam = chaikin([(0.0, 0.0), (0.18, 0.0), (0.78, 1.0), (0.60, 1.0)], 1)       # Lamelle
            raised_shape(bm, bvh, c, (0, 1, 0), (0, 0, 1), 0.085, 0.17, (-side, 0, 0), lam,
                         base_off=0.0025, top_off=0.010, rings=3, mat_top=2, mat_side=2)
    mk("Fender_Vents", bm, [M["Grille"], M["WheelWell"], M["Paint"]], parent=root, recalc=False, angle=40)



    # ---------- Haube: Entlueftungen mit Lamellen ----------
    bm = bmesh.new()
    for side in (1, -1):
        cen = P(side * 0.25, 0.80, 1.1)
        vent = [(0.0, 0.0), (1.0, 0.0), (0.88, 1.0), (0.12, 1.0)]
        conform_shape(bm, bvh, cen, (1, 0, 0), (0, 1, 0), 0.28, 0.22, (0, 0, -1), vent,
                      rings=3, offset=0.0015, mat=0)
        for k in range(6):
            sk = 0.71 + k * 0.036
            w = 0.26 - k * 0.006
            p, nrm = surface_point(bvh, P(side * 0.25, sk, 1.2), (0, 0, -1))
            if p:
                rot = Matrix.Rotation(math.radians(-28), 3, "X")
                box(bm, p + Vector((0, 0, 0.010)), (w, 0.030, 0.003), rot=rot, mat=1)
    vents = mk("Hood_Vents", bm, [M["Grille"], M["Carbon"]], recalc=False, angle=40)
    set_parent(vents, hood)
    bm = bmesh.new()   # Haubenhalter-Pins (Rally-Look)
    for side in (1, -1):
        p, _ = surface_point(bvh, P(side * 0.55, 0.22, 1.2), (0, 0, -1))
        if p:
            cyl(bm, p - Vector((0, 0, 0.004)), p + Vector((0, 0, 0.012)), 0.018, seg=16, mat=0)
            box(bm, p + Vector((0, 0.03, 0.012)), (0.012, 0.06, 0.004), mat=1)
    pins = mk("Hood_Pins", bm, [M["Alu"], M["Red"]], angle=40)
    set_parent(pins, hood)

    # ---------- Spiegel (an den Tueren) ----------
    for side, door in ((1, doorL), (-1, doorR)):
        base, nor = surface_point(bvh, P(side * 0.9, 1.36, 0.975), (-side, 0, 0))
        if base is None:
            base = P(side * 0.85, 1.36, 0.975)
        bm = bmesh.new()
        hc = base + Vector((side * 0.13, 0.0, 0.035))
        box(bm, hc, (0.19, 0.075, 0.10), bevel=0.018, seg=2, mat=0)
        box(bm, hc + Vector((0, 0.038, 0)), (0.17, 0.004, 0.083), bevel=0.01, mat=1)
        box(bm, base + Vector((side * 0.06, -0.01, 0.01)), (0.12, 0.05, 0.022), bevel=0.006, mat=0)
        mir = mk("Mirror_" + ("L" if side > 0 else "R"), bm, [M["Carbon"], M["Mirror"]], angle=40)
        set_parent(mir, door)

    # ---------- Tuergriffe + Tuerverkleidung ----------
    for side, door, tag in ((1, doorL, "L"), (-1, doorR, "R")):
        bm = bmesh.new()
        conform_shape(bm, bvh, P(side * 0.9, 2.46, 0.93), (0, side, 0), (0, 0, 1), 0.12, 0.025,
                      (-side, 0, 0), outline_rrect(0.5, 4, 0.12 / 0.025), rings=2, offset=0.004)
        hnd = mk("DoorHandle_" + tag, bm, [M["Trim"]], recalc=False, angle=60)
        set_parent(hnd, door)
        bm = bmesh.new()
        box(bm, P(side * 0.795, 1.93, 0.66), (0.012, 1.28, 0.52), bevel=0.01, mat=0)
        box(bm, P(side * 0.78, 2.23, 0.80), (0.03, 0.30, 0.04), bevel=0.008, mat=0)   # Ablage
        sweep(bm, [P(side * 0.785, 1.78, 0.90), P(side * 0.77, 1.93, 0.86), P(side * 0.785, 2.08, 0.90)],
              profile=[(-0.015, -0.002), (0.015, -0.002), (0.015, 0.002), (-0.015, 0.002)],
              lateral=(0, 0, 1), mat=1)                                               # Zugschlaufe
        card = mk("DoorCard_" + tag, bm, [M["Carbon"], M["Harness"]], angle=40)
        set_parent(card, door)

    # ---------- Scheibenwischer (normaler Doppelwischer, parallel) ----------
    bm = bmesh.new()
    for xp in (-0.52 * DRV, -0.02 * DRV):
        piv, _ = surface_point(bvh_glass, P(xp, 1.06, 1.3), (0, 0.45, -1))
        if piv is None:
            continue
        blade = []
        for k in range(11):
            x = xp + DRV * (0.05 + 0.50 * k / 10)
            q, nrm = surface_point(bvh_glass, P(x, 1.105 + 0.012 * k / 10, 1.3), (0, 0.45, -1))
            if q is not None:
                blade.append(q + Vector((0, 0, 0.011)))
        if len(blade) < 4:
            continue
        sweep(bm, blade, profile=[(-0.005, -0.006), (0.005, -0.006), (0.004, 0.006), (-0.004, 0.006)],
              lateral=(0, 0, 1), mat=0)                                      # Wischblatt
        sweep(bm, [b + Vector((0, 0, 0.008)) for b in blade[1:-1]],
              profile=[(-0.007, -0.002), (0.007, -0.002), (0.006, 0.004), (-0.006, 0.004)],
              lateral=(0, 0, 1), mat=0)                                      # Blattfeder
        mid = blade[len(blade) // 2] + Vector((0, 0, 0.016))
        p0 = piv + Vector((0, 0, 0.018))
        sweep(bm, [p0, p0.lerp(mid, 0.5) + Vector((0, 0, 0.012)), mid],
              profile=[(-0.008, -0.003), (0.008, -0.003), (0.008, 0.003), (-0.008, 0.003)],
              lateral=(0, 0, 1), mat=0)                                      # Wischerarm
        cyl(bm, piv - Vector((0, 0, 0.01)), piv + Vector((0, 0, 0.022)), 0.017, seg=16, mat=0)
    mk("Wiper", bm, [M["Trim"]], parent=root, angle=40)



    # ---------- Front-Schuerze (Kunststoff-Flaps rund um die Front, beweglich) ----------
    # Drei Segmente (rechts, Mitte, links). Jedes ist ein eigenes Objekt mit Pivot in der
    # Mitte seiner Scharnierkante, lokal X = Scharnierachse, lokal -Z = nach unten.
    # Positive Drehung um lokal X klappt die Unterkante nach hinten/innen unter das Auto
    # -> weicht beim Aufsetzen aus (Logik in rally_car_vehicle.gd).
    hz = FLAP_Z
    cen0 = P(0, 0.50, hz)
    perim = []                                   # Umriss der Stossfaenger-Unterkante
    for k in range(41):
        th = math.radians(-84 + 168 * k / 40)    # rechts hinten -> vorne -> links hinten
        d = Vector((math.sin(th), -math.cos(th), 0))
        loc, nor = surface_point(bvh, cen0 + d * 1.6, -d)
        if loc is None:
            continue
        q = Vector((loc.x, loc.y, hz)) - d * 0.018         # leicht unter die Kante
        perim.append((th, q))
    segs = {"R": (-84, -30), "C": (-30, 30), "L": (30, 84)}
    img = placeholder_image("TEX_FrontFlap", CFG["decal_tex_size"], "COLOR_GRID")
    dmat = material("M_Decal_FrontFlap", (1, 1, 1, 1), 0.1, 0.35, image=img)
    mount = bmesh.new()
    for tag, (t0, t1) in segs.items():
        pts = [q for th, q in perim if math.radians(t0) - 1e-6 <= th <= math.radians(t1) + 1e-6]
        if len(pts) < 2:
            continue
        a_, b_ = pts[0], pts[-1]
        X = (b_ - a_).normalized()
        Z = Vector((0, 0, 1))
        Yv = Z.cross(X)
        org = (a_ + b_) / 2
        R = Matrix((X, Yv, Z)).transposed()
        Rinv = R.inverted()
        bm = bmesh.new()
        rows = 4
        grid = []
        npt = len(pts)
        for j in range(rows + 1):
            v = j / rows
            row = []
            for i, q in enumerate(pts):
                lq = Rinv @ (q - org)
                # Seitenteile laufen zum Radhaus hin kuerzer aus
                if tag == "C":
                    length = FLAP_LEN
                else:
                    outer = (i / (npt - 1)) if tag == "L" else 1 - (i / (npt - 1))
                    length = FLAP_LEN * (1.0 - 0.45 * outer ** 1.5)
                row.append(bm.verts.new((lq.x, lq.y + 0.012 * v, -length * v)))
            grid.append(row)
        for j in range(rows):
            for i in range(npt - 1):
                bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
        flap = mk("FrontFlap_" + tag, bm, [M["Rubber"]], recalc=True, angle=40)
        flap.matrix_world = Matrix.Translation(org) @ R.to_4x4()
        sol = flap.modifiers.new("Thickness", "SOLIDIFY")
        sol.thickness = 0.008
        sol.offset = 0.0
        apply_modifiers(flap)
        finalize_shading(flap.data, 40)
        set_parent(flap, root)
        if tag == "C":                          # Kennzeichen-/Sponsorflaeche (schwingt mit)
            dbm = bmesh.new()
            uvl = dbm.loops.layers.uv.new("UVMap")
            w_, h_, zc = 0.46, 0.09, -0.085
            y0 = (Rinv @ (pts[npt // 2] - org)).y
            vs = [dbm.verts.new((x, y0 - 0.0055 + 0.012 * (-z / FLAP_LEN), z)) for x, z in
                  ((-w_ / 2, zc - h_ / 2), (w_ / 2, zc - h_ / 2), (w_ / 2, zc + h_ / 2), (-w_ / 2, zc + h_ / 2))]
            f = dbm.faces.new(vs)
            for loop, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                loop[uvl].uv = uv
            dec = mk("Decal_FrontFlap", dbm, [dmat], recalc=False, angle=60)
            dec.matrix_world = Matrix.Translation(org) @ R.to_4x4()
            set_parent(dec, flap)
    # Klemmleiste entlang des ganzen Umrisses (fest am Auto) + Schrauben
    rail = [q + Vector((0, 0, 0.012)) for th, q in perim]
    sweep(mount, rail, profile=[(-0.006, -0.017), (0.006, -0.017), (0.006, 0.017), (-0.006, 0.017)],
          lateral=(0, 0, 1), mat=0)
    for k in range(2, len(perim) - 1, 3):
        th, q = perim[k]
        d = Vector((math.sin(th), -math.cos(th), 0))
        cyl(mount, q + Vector((0, 0, 0.012)) + d * 0.005, q + Vector((0, 0, 0.012)) + d * 0.012,
            0.007, seg=6, mat=1)
    mk("FrontFlap_Mount", mount, [M["Trim"], M["Steel"]], parent=root, angle=35)

    # ---------- Unterfahrschutz ----------
    bm = bmesh.new()
    rings = []
    for s, z in ((0.10, 0.36), (0.20, 0.31), (0.36, 0.262), (1.95, 0.248), (2.10, 0.262)):
        hw = 0.55 if s > 0.2 else 0.50
        rings.append([P(-hw, s, z), P(hw, s, z), P(hw, s, z - 0.007), P(-hw, s, z - 0.007)])
    loft(bm, rings, closed=True)
    for k in range(6):
        box(bm, P(-0.40 + k * 0.16, 1.15, 0.240), (0.03, 1.5, 0.01), bevel=0.004)
    mk("SkidPlate", bm, [M["Alu"]], parent=root, angle=35)

    # ---------- Seitenschweller (Kit, kantig) ----------
    bm = bmesh.new()
    xo = CFG["max_half_width"] - 0.022
    for side in (1, -1):
        rings = []
        for k in range(9):
            s = 1.24 + (2.98 - 1.24) * k / 8
            p0, _ = surface_point(bvh, P(side * 1.2, s, 0.33), (-side, 0, 0))
            xb = (abs(p0.x) if p0 else 0.85) - 0.01
            prof = [(xb, 0.385), (xo - 0.01, 0.335), (xo, 0.30), (xo - 0.03, 0.262), (xb, 0.262)]
            rings.append([P(side * x, s, z) for x, z in prof])
        loft(bm, rings, closed=True)
    mk("SideSkirts", bm, [M["Carbon"]], parent=root, angle=30)

    # ---------- Heckdiffusor ----------
    bm = bmesh.new()
    rings = []
    for s, z in ((3.86, 0.30), (4.02, 0.32), (4.17, 0.37)):
        rings.append([P(-0.70, s, z), P(0.70, s, z), P(0.70, s, z - 0.008), P(-0.70, s, z - 0.008)])
    loft(bm, rings, closed=True)
    for x in (-0.62, -0.44, -0.24, 0.24, 0.44, 0.62):   # Mitte frei fuer das Endrohr
        fin = [(3.88, 0.30), (4.17, 0.37), (4.17, 0.24), (4.00, 0.24)]
        t_ = [bm.verts.new(P(x + 0.005, s, z)) for s, z in fin]
        b_ = [bm.verts.new(P(x - 0.005, s, z)) for s, z in fin]
        bm.faces.new(t_); bm.faces.new(b_[::-1])
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((t_[i], b_[i], b_[j], t_[j]))
    mk("RearDiffuser", bm, [M["Carbon"]], parent=root, angle=35)

    # ---------- Schmutzfaenger ----------
    bm = bmesh.new()
    for name, (side, ax) in CORNERS.items():
        s = AXLES[ax] + 0.47
        box(bm, P(side * (TRK - 0.03), s, 0.17), (0.28, 0.006, 0.24), bevel=0.003, mat=0)
        box(bm, P(side * (TRK - 0.03), s - 0.004, 0.28), (0.28, 0.012, 0.03), mat=1)
    mk("Mudflaps", bm, [M["Rubber"], M["Red"]], parent=root, angle=40)

    # ---------- Heckspoiler (Rally1-Stil) ----------
    # Form wie gehabt (flach ansteigende Arme, am Fahrzeugende Knick nach oben),
    # aber tiefer: Ansatz an den Aussenkanten der Heckklappe auf halber Scheibenhoehe.
    bm = bmesh.new()
    sc = 1.15                                     # breiter/kraeftiger, proportional
    arm_x, arm_w = 0.665, 0.050 * sc
    DZ = -0.14                                    # gegenueber der Dach-Variante abgesenkt
    # Oberkante der Arme: (s, z) – gleiche Kurve wie zuvor, nur abgesenkt + nach vorn verlaengert
    curve = [(3.62, 1.484), (3.76, 1.488), (3.94, 1.503), (4.075, 1.515), (4.125, 1.575), (4.165, 1.655)]
    curve = [(sk, zk + DZ) for sk, zk in curve]
    for side in (1, -1):
        xc = side * arm_x

        def surf(sk):
            loc, _ = surface_point(bvh, P(xc, sk, 2.0), (0, 0, -1))
            return loc.z if loc else 1.2
        # Fuss: erste Stelle, an der die Kurve frei ueber der Heckklappe liegt
        foot = None
        for k in range(60):
            sk = 3.60 + k * 0.005
            zk = curve[0][1] + (curve[1][1] - curve[0][1]) * (sk - curve[0][0]) / (curve[1][0] - curve[0][0])
            if surf(sk) + 0.058 * sc - 0.012 <= zk:
                foot = (sk, zk)
                break
        pts_sz = [foot] + [c for c in curve if c[0] > foot[0] + 0.03]
        pts = [P(xc, sk, zk) for sk, zk in pts_sz]
        path = round_poly(pts, rad=0.04, n=5)
        n = len(path)
        rings = []
        X = Vector((1, 0, 0))
        for i, q in enumerate(path):
            T = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            N = X.cross(T).normalized()
            t = i / (n - 1)
            h = (0.058 + 0.018 * math.sin(math.pi * min(1.0, t * 1.2))) * sc
            if t < 0.10:                          # Fuss geht in die Heckklappe ueber
                h += (0.10 - t) / 0.10 * 0.03
            if t > 0.86:
                h *= 1.0 - (t - 0.86) / 0.14 * 0.45
            rings.append([q + X * (-arm_w / 2) + N * (-h), q + X * (arm_w / 2) + N * (-h),
                          q + X * (arm_w / 2 - 0.006) + N * 0.0, q + X * (-arm_w / 2 + 0.006) + N * 0.0])
        loft(bm, rings, closed=True, mat=0)
    # Verbindung: Fluegelblatt zwischen den Armen im Knick
    foil = []
    for k in range(13):
        t = k / 12
        th = 0.12 * (0.2969 * math.sqrt(t + 1e-6) - 0.126 * t - 0.3516 * t ** 2 + 0.2843 * t ** 3 - 0.1036 * t ** 4)
        cam = -0.04 * (1 - (2 * t - 1) ** 2)
        foil.append((t, cam, th))
    upper = [(t, cam + th) for t, cam, th in foil]
    lower = [(t, cam - th) for t, cam, th in foil][::-1][1:-1]
    prof = upper + lower
    chord, aoa = 0.165 * sc, math.radians(-30)
    le_s, le_z = 4.005, 1.497 + DZ
    rings = []
    for k in range(9):
        x = -arm_x + 2 * arm_x * k / 8
        ring = []
        for t, z in prof:
            dss, dz = t * chord, z * chord
            ps = dss * math.cos(aoa) - dz * math.sin(aoa)
            pz = dss * math.sin(aoa) + dz * math.cos(aoa)
            ring.append(P(x, le_s + ps, le_z - pz))
        rings.append(ring)
    loft(bm, rings, closed=True, mat=0)
    te = P(0, le_s + chord * math.cos(aoa), le_z - chord * math.sin(aoa))
    box(bm, te + Vector((0, 0.004, 0.008)), (2 * arm_x, 0.004, 0.018),
        rot=Matrix.Rotation(math.radians(-20), 3, "X"), mat=0)        # Gurney-Kante
    mk("RearWing", bm, [M["Carbon"]], parent=root, angle=30)

    # ---------- Dachhutze ----------
    bm = bmesh.new()
    rings = []
    for s, h, w in ((2.00, 0.004, 0.10), (2.06, 0.048, 0.115), (2.25, 0.052, 0.12),
                    (2.45, 0.030, 0.10), (2.62, 0.004, 0.06)):
        p, _ = surface_point(bvh, P(0, s, 2.0), (0, 0, -1))
        z = (p.z if p else 1.5) - 0.004
        rings.append([P(-w, s, z), P(w, s, z), P(w * 0.85, s, z + h), P(-w * 0.85, s, z + h)])
    loft(bm, rings, closed=True, mat=0)
    r1 = rings[1]
    box(bm, P(0, 2.055, (r1[0].z + r1[2].z) / 2), (0.20, 0.008, 0.034), mat=1)
    mk("RoofScoop", bm, [M["Carbon"], M["Grille"]], parent=root, angle=30)

    # ---------- Auspuff, Abschleppschlaufen, Tankdeckel, Antenne ----------
    bm = bmesh.new()                  # zentrales Endrohr
    p, _ = surface_point(bvh, P(0, L, 0.44), (0, -1, 0))
    ys = p.y if p else Y(L)
    ez = 0.435
    cyl(bm, Vector((0, ys - 0.60, ez - 0.02)), Vector((0, ys - 0.12, ez)), 0.040, seg=24, mat=0)
    revolve_pts = [(0.040, -0.14), (0.062, -0.09), (0.062, 0.012), (0.056, 0.020), (0.050, 0.012),
                   (0.050, -0.06)]
    rbm = bmesh.new()
    revolve(rbm, revolve_pts, 32, closed_profile=True)
    bmesh.ops.rotate(rbm, verts=rbm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "Z"))
    bmesh.ops.translate(rbm, verts=rbm.verts[:], vec=Vector((0, ys, ez)))
    tmp = bpy.data.meshes.new("tmp_tip")
    rbm.to_mesh(tmp)
    rbm.free()
    bm.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    cyl(bm, Vector((0, ys - 0.004, ez)), Vector((0, ys, ez)), 0.051, seg=24, mat=1)   # dunkles Inneres
    box(bm, Vector((0, ys - 0.20, ez + 0.075)), (0.20, 0.30, 0.004), mat=0)                    # Hitzeschild
    mk("Exhaust", bm, [M["Exhaust"], M["Grille"]], parent=root, angle=35)
    bm = bmesh.new()
    for s, z, dirn in ((0.0, 0.39, -1), (L, 0.47, 1)):
        p, _ = surface_point(bvh, P(0.24, s, z), (0, -dirn, 0))
        sy = p.y if p else Y(s)
        loop = [Vector((0.24, sy + dirn * (0.010 + 0.014 * math.sin(a)), z + 0.03 * math.cos(a)))
                for a in [2 * math.pi * k / 16 for k in range(16)]]
        sweep(bm, loop, radius=0.008, seg=8, closed_path=True)
    mk("TowStraps", bm, [M["Red"]], parent=root, angle=60)
    bm = bmesh.new()
    conform_shape(bm, bvh, P(-0.9 * DRV, 3.10, 1.00), (0, 1, 0), (0, 0, 1), 0.09, 0.09, (DRV, 0, 0),
                  outline_circle(24), rings=3, offset=0.003)
    mk("FuelCap", bm, [M["Alu"]], parent=root, recalc=False, angle=60)
    bm = bmesh.new()
    p, _ = surface_point(bvh, P(0, 3.00, 2.0), (0, 0, -1))
    if p:
        sphere(bm, p, 0.03, seg=12, scale=(0.6, 2.2, 0.8))
    mk("GPS_Antenna", bm, [M["Trim"]], parent=root, angle=40)


# =============================================================================
# LIVERY-DECALS (Platzhalter)
# =============================================================================
def build_decals(M, root, parts, bvh, bvh_glass):
    ds = CFG["decal_tex_size"]
    specs = [
        # name, ziel-parent, bvh, mitte, u-achse, v-achse, breite, hoehe, strahl, nu, nv
        ("Decal_DoorNumber_L", "Door_L", bvh, P(0.95, 1.95, 0.65), (0, 1, 0), (0, 0, 1), 0.50, 0.32, (-1, 0, 0), 26, 16),
        ("Decal_DoorNumber_R", "Door_R", bvh, P(-0.95, 1.95, 0.65), (0, -1, 0), (0, 0, 1), 0.50, 0.32, (1, 0, 0), 26, 16),
        ("Decal_DoorSponsor_L", "Door_L", bvh, P(0.95, 1.95, 0.435), (0, 1, 0), (0, 0, 1), 0.92, 0.065, (-1, 0, 0), 30, 3),
        ("Decal_DoorSponsor_R", "Door_R", bvh, P(-0.95, 1.95, 0.435), (0, -1, 0), (0, 0, 1), 0.92, 0.065, (1, 0, 0), 30, 3),
        ("Decal_Hood", "Hood", bvh, P(0, 0.42, 1.0), (1, 0, 0), (0, 1, 0), 0.56, 0.24, (0, 0, -1), 22, 10),
        ("Decal_Roof", None, bvh, P(0, 2.70, 1.6), (-1, 0, 0), (0, -1, 0), 0.46, 0.36, (0, 0, -1), 16, 12),
        ("Decal_RearPlate", None, bvh, P(0, L, 0.56), (-1, 0, 0), (0, 0, 1), 0.42, 0.10, (0, -1, 0), 16, 4),
        ("Decal_Windshield_Banner", None, bvh_glass, P(0, 1.79, 1.43), (1, 0, 0), (0, 0.885, 0.465), 1.10, 0.10,
         (0, 0.465, -0.885), 30, 3),
        ("Decal_CrewNames_L", None, bvh_glass, P(0.9, 3.00, 1.17), (0, 1, 0), (0, 0, 1), 0.36, 0.07, (-1, 0, 0), 12, 3),
        ("Decal_CrewNames_R", None, bvh_glass, P(-0.9, 3.00, 1.17), (0, -1, 0), (0, 0, 1), 0.36, 0.07, (1, 0, 0), 12, 3),
    ]
    out = []
    for name, par, tree, c, u, v, w, h, ray, nu, nv in specs:
        img = placeholder_image("TEX_" + name[6:], ds, "COLOR_GRID")
        mat = material("M_" + name, (1, 1, 1, 1), 0.1, 0.35, image=img)
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        conform_patch(bm, tree, c, u, v, w, h, ray, nu=nu, nv=nv, offset=0.0035, uvl=uvl)
        ob = mk(name, bm, [mat], recalc=False, angle=60)
        set_parent(ob, parts[par] if par else root)
        out.append(ob)
    return out


# =============================================================================
# INNENRAUM
# =============================================================================
CAB = -0.32   # Innenraum relativ zur Karosserie (Kabine sitzt weit vorne)


def PC(x, s, z):
    return P(x, s + CAB, z)


def seat_bmesh(x0):
    path = smooth_path([PC(x0, 2.40, 0.47), PC(x0, 2.56, 0.415), PC(x0, 2.72, 0.385),
                        PC(x0, 2.84, 0.43), PC(x0, 2.90, 0.62), PC(x0, 2.95, 0.88),
                        PC(x0, 2.975, 1.06), PC(x0, 2.99, 1.19)], n=4)
    n = len(path)
    rings = []
    for i in range(n):
        t = i / (n - 1)
        Tg = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        X = Vector((1, 0, 0))
        N = X.cross(Tg).normalized()
        w = 0.235 if t < 0.85 else 0.235 + (t - 0.85) * 0.25
        hb = 0.10 + 0.05 * t + (0.08 if t > 0.82 else 0.0) * min(1, (t - 0.82) / 0.1 if t > 0.82 else 0)
        th = 0.055
        prof = [(-w + 0.03, -0.02), (w - 0.03, -0.02), (w, 0.01), (w, hb), (w - 0.035, hb + 0.01),
                (w - 0.07, th + 0.03), (w - 0.11, th), (-(w - 0.11), th), (-(w - 0.07), th + 0.03),
                (-(w - 0.035), hb + 0.01), (-w, hb), (-w, 0.01)]
        rings.append([path[i] + X * a + N * b for a, b in prof])
    bm = bmesh.new()
    loft(bm, rings, closed=True, mat=0)
    # Polster-Einsatz
    pr = []
    for i in range(2, n - 3):
        Tg = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        N = Vector((1, 0, 0)).cross(Tg).normalized()
        pr.append([path[i] + Vector((a, 0, 0)) + N * b for a, b in
                   ((-0.10, 0.056), (0.10, 0.056), (0.10, 0.064), (-0.10, 0.064))])
    loft(bm, pr, closed=True, mat=1)
    # Konsole / Sitzschienen
    for dx in (-0.16, 0.16):
        box(bm, PC(x0 + dx, 2.62, 0.335), (0.04, 0.50, 0.05), bevel=0.005, mat=2)
    return bm, path


def harness_bmesh(x0, path):
    bm = bmesh.new()
    n = len(path)
    prof = [(-0.025, -0.0015), (0.025, -0.0015), (0.025, 0.0015), (-0.025, 0.0015)]

    def on_seat(i, dx, lift):
        i = max(1, min(n - 2, i))
        Tg = (path[i + 1] - path[i - 1]).normalized()
        N = Vector((1, 0, 0)).cross(Tg).normalized()
        return path[i] + Vector((dx, 0, 0)) + N * lift
    top_i = int(n * 0.86)
    lap_i = int(n * 0.28)
    for dx in (-0.075, 0.075):   # Schultergurte ueber die Lehne bis zum Gurtbuegel
        pts = [PC(x0 + dx * 1.2, 3.10, 0.98)] + [on_seat(i, dx, 0.075) for i in range(top_i, lap_i, -1)]
        sweep(bm, pts, profile=prof, lateral=(1, 0, 0))
    for dx in (-0.19, 0.19):    # Beckengurte
        pts = [on_seat(lap_i - 2, dx, 0.07), on_seat(lap_i, dx * 0.45, 0.085), on_seat(lap_i, 0, 0.09)]
        sweep(bm, pts, profile=prof, lateral=(0, 0, 1))
    pts = [on_seat(1, 0, 0.06), on_seat(lap_i, 0, 0.09)]   # Schrittgurt
    sweep(bm, pts, profile=prof, lateral=(1, 0, 0))
    box(bm, on_seat(lap_i, 0, 0.095), (0.07, 0.07, 0.015), mat=1)  # Schloss
    return bm


def build_steering(M, root):
    center = PC(0.38 * DRV, 2.30, 0.875)
    d = Vector((0, 0.94, 0.34)).normalized()                     # Lenkachse (zum Fahrer)
    Zl = d
    Yl = Vector((0, -0.34, 0.94)).normalized()
    Xl = Yl.cross(Zl)
    R = Matrix((Xl, Yl, Zl)).transposed()
    # Lenksaeule (statisch)
    bm = bmesh.new()
    cyl(bm, center - d * 0.04, center - d * 0.46, 0.028, seg=16)
    cyl(bm, center - d * 0.04, center - d * 0.10, 0.045, seg=16)  # Schnellverschluss
    col = mk("SteeringColumn", bm, [M["Steel"]], parent=root, angle=40)
    # Lenkrad – lokal aufgebaut, Achse = lokal Z
    bm = bmesh.new()
    Rr = 0.172
    rim = [Vector((Rr * math.cos(a), Rr * math.sin(a), 0.0)) for a in
           [2 * math.pi * k / 72 for k in range(72)]]
    sweep(bm, rim, radius=0.016, seg=14, closed_path=True, mat=0)
    top = [Vector((Rr * math.cos(a), Rr * math.sin(a), 0.0)) for a in
           [math.radians(90 + k) for k in range(-6, 7, 2)]]
    sweep(bm, top, profile=[(0.0172 * math.cos(t), 0.0172 * math.sin(t)) for t in
                            [2 * math.pi * k / 14 for k in range(14)]], cap=True, mat=3)
    for ang in (0, 180, 270):          # 3 Speichen, gekroepft (Deep Dish)
        a = math.radians(ang)
        p0 = Vector((0.045 * math.cos(a), 0.045 * math.sin(a), -0.065))
        p1 = Vector((0.160 * math.cos(a), 0.160 * math.sin(a), -0.004))
        sweep(bm, [p0, (p0 + p1) / 2 + Vector((0, 0, 0.012)), p1],
              profile=[(-0.020, -0.004), (0.020, -0.004), (0.020, 0.004), (-0.020, 0.004)],
              lateral=(-math.sin(a), math.cos(a), 0), mat=1)
    cyl(bm, (0, 0, -0.085), (0, 0, -0.055), 0.052, seg=24, mat=1)   # Nabe
    box(bm, (0, -0.005, -0.052), (0.11, 0.075, 0.010), bevel=0.008, mat=1)  # Tastenfeld
    for k, (bx, by) in enumerate(((-0.035, 0.012), (0.0, 0.012), (0.035, 0.012),
                                  (-0.035, -0.022), (0.0, -0.022), (0.035, -0.022))):
        cyl(bm, (bx, by, -0.048), (bx, by, -0.041), 0.009, seg=12, mat=2 if k != 4 else 4)
    sw_bm = bm
    mats = [M["Rubber"], M["Alu"], M["Button"], M["Yellow"], M["ButtonRed"]]
    sw = mk("SteeringWheel", sw_bm, mats, angle=35)
    sw.matrix_world = Matrix.Translation(center) @ R.to_4x4()
    set_parent(sw, root)
    return sw


def build_interior(M, root):
    grp = new_empty("Interior", (0, 0, 0), root, 0.2)

    # Boden, Tunnel, Spritzwand, Kofferraumboden
    bm = bmesh.new()
    box(bm, PC(0, 2.33, 0.305), (1.56, 1.54, 0.008))
    box(bm, PC(0, 2.30, 0.42), (0.26, 1.50, 0.23), bevel=0.05, seg=3)
    fw = [(-0.78, 0.31), (0.78, 0.31), (0.78, 0.95), (0.64, 1.10), (-0.64, 1.10), (-0.78, 0.95)]
    yf = PC(0, 1.555, 0).y
    f_a = [bm.verts.new((x, yf - 0.005, z)) for x, z in fw]
    f_b = [bm.verts.new((x, yf + 0.005, z)) for x, z in fw]
    bm.faces.new(f_a); bm.faces.new(f_b[::-1])
    for i in range(len(fw)):
        j = (i + 1) % len(fw)
        bm.faces.new((f_a[i], f_b[i], f_b[j], f_a[j]))
    box(bm, P(0, 1.13, 1.005), (1.30, 0.20, 0.008))                               # Wasserkasten
    for f in bm.faces:                                                            # Spritzwand dunkel
        if f.calc_center_median().y < yf + 0.02 and f.calc_center_median().z > 0.5 and abs(f.calc_center_median().x) < 0.8:
            f.material_index = 1
    box(bm, PC(0, 3.10, 0.36), (1.16, 0.010, 0.11))
    box(bm, PC(0, 3.52, 0.418), (1.16, 0.84, 0.008))
    floor = mk("Interior_Floor", bm, [M["Paint"], M["Under"]], angle=40)
    set_parent(floor, grp)

    # Armaturenbrett (Profil quer extrudiert)
    prof = [(1.56, 0.70), (1.56, 0.955), (1.72, 0.985), (1.92, 0.975), (2.02, 0.935),
            (2.045, 0.87), (2.00, 0.80), (1.88, 0.72)]
    rings = []
    for k in range(9):
        x = -0.78 + 1.56 * k / 8
        bow = 0.015 * (1 - (x / 0.78) ** 2)
        rings.append([PC(x, s - bow, z) for s, z in prof])
    bm = bmesh.new()
    loft(bm, rings, closed=True, mat=0)
    # Instrumenten-Display vor dem Fahrer
    box(bm, PC(0.38 * DRV, 2.02, 0.975), (0.24, 0.04, 0.10),
        rot=Matrix.Rotation(math.radians(-25), 3, "X"), bevel=0.008, mat=1)
    box(bm, PC(0.38 * DRV, 2.042, 0.982), (0.20, 0.004, 0.075),
        rot=Matrix.Rotation(math.radians(-25), 3, "X"), mat=2)
    # Mittelkonsole / Schalterpanel
    pr = Matrix.Rotation(math.radians(38), 3, "X")
    box(bm, PC(0, 2.06, 0.67), (0.25, 0.05, 0.30), rot=pr, bevel=0.01, mat=1)
    for r_ in range(3):
        for c_ in range(5):
            off = pr @ Vector(((c_ - 2) * 0.045, 0.028, 0.08 - r_ * 0.065))
            pc = PC(0, 2.06, 0.67) + off
            nrm = pr @ Vector((0, 1, 0))
            cyl(bm, pc, pc + nrm * 0.012, 0.011, seg=12, mat=3 if (r_, c_) != (2, 4) else 4)
    box(bm, PC(0, 2.06, 0.67) + pr @ Vector((0, 0.027, 0.125)), (0.16, 0.003, 0.03), rot=pr, mat=2)
    # Tripmaster Beifahrer
    box(bm, PC(-0.40 * DRV, 2.00, 1.005), (0.17, 0.08, 0.06),
        rot=Matrix.Rotation(math.radians(-30), 3, "X"), bevel=0.006, mat=1)
    box(bm, PC(-0.40 * DRV, 2.035, 1.012), (0.14, 0.004, 0.04),
        rot=Matrix.Rotation(math.radians(-30), 3, "X"), mat=2)
    dash = mk("Dashboard", bm, [M["Dash"], M["Carbon"], M["Screen"], M["Button"], M["ButtonRed"]], angle=35)
    set_parent(dash, grp)

    # Sitze + Gurte
    for side, tag in ((DRV, "Driver"), (-DRV, "CoDriver")):
        x0 = 0.38 * side
        bm, path = seat_bmesh(x0)
        ob = mk("Seat_" + tag, bm, [M["Seat"], M["SeatAccent"], M["Steel"]], angle=50)
        sub = ob.modifiers.new("Smooth", "SUBSURF")
        sub.levels = 1
        apply_modifiers(ob)
        finalize_shading(ob.data, 50)
        set_parent(ob, grp)
        ob = mk("Harness_" + tag, harness_bmesh(x0, path), [M["Harness"], M["Alu"]], angle=30)
        set_parent(ob, grp)

    # Pedale
    bm = bmesh.new()
    box(bm, PC(0.38 * DRV, 1.60, 0.80), (0.30, 0.08, 0.10), bevel=0.01)
    for k, dx in enumerate((-0.10, 0.0, 0.085)):
        x = 0.38 * DRV + dx * DRV
        top = PC(x, 1.62, 0.78)
        pad = PC(x, 1.80, 0.43 if k != 2 else 0.40)
        sweep(bm, [top, (top + pad) / 2 + Vector((0, -0.03, 0)), pad], radius=0.009, seg=8)
        box(bm, pad + Vector((0, 0.01, 0)), (0.06 if k != 2 else 0.075, 0.012, 0.085),
            rot=Matrix.Rotation(math.radians(30), 3, "X"), bevel=0.004)
    box(bm, PC(-0.38 * DRV, 1.80, 0.40), (0.34, 0.012, 0.26),
        rot=Matrix.Rotation(math.radians(40), 3, "X"), bevel=0.006)            # Fussstuetze
    ped = mk("Pedals", bm, [M["Alu"]], angle=35)
    set_parent(ped, grp)

    # Sequenzieller Schalthebel + hydraulische Handbremse
    bm = bmesh.new()
    b0, b1 = PC(0.055 * DRV, 2.22, 0.535), PC(0.095 * DRV, 2.31, 0.92)
    box(bm, b0, (0.07, 0.12, 0.04), bevel=0.008, mat=1)
    cyl(bm, b0, b1, 0.012, seg=12, mat=0)
    sphere(bm, b1, 0.026, seg=14, scale=(1, 1, 1.5), mat=2)
    gear = mk("GearLever", bm, [M["Alu"], M["Carbon"], M["Rubber"]], angle=35)
    set_parent(gear, grp)
    bm = bmesh.new()
    h0, h1 = PC(0.070 * DRV, 2.50, 0.535), PC(0.105 * DRV, 2.41, 0.88)
    box(bm, h0, (0.05, 0.10, 0.05), bevel=0.008, mat=1)
    cyl(bm, h0, h1, 0.013, seg=12, mat=0)
    cyl(bm, h1 - (h1 - h0).normalized() * 0.13, h1 + (h1 - h0).normalized() * 0.01, 0.019, seg=14, mat=2)
    hb = mk("Handbrake", bm, [M["Alu"], M["Carbon"], M["Rubber"]], angle=35)
    set_parent(hb, grp)

    # Ueberrollkaefig
    bm = bmesh.new()
    tubes = []
    hoop_s = 3.06
    mh = [(0.55, hoop_s, 0.31), (0.55, hoop_s, 0.58), (0.705, hoop_s, 0.99), (0.585, hoop_s, 1.405)]
    tubes.append(mh + [(-x, s, z) for x, s, z in reversed(mh)])
    fh = [(0.72, 1.60, 0.31), (0.72, 1.62, 0.95), (0.585, 2.22, 1.395)]
    tubes.append(fh + [(-x, s, z) for x, s, z in reversed(fh)])
    for sd in (1, -1):
        tubes.append([(sd * 0.585, 2.22, 1.395), (sd * 0.585, hoop_s, 1.405)])          # Dachrahmen
        tubes.append([(sd * 0.735, 1.64, 0.42), (sd * 0.70, hoop_s - 0.01, 0.96)])        # Tuerkreuz
        tubes.append([(sd * 0.735, 1.64, 0.92), (sd * 0.57, hoop_s - 0.01, 0.45)])
        tubes.append([(sd * 0.59, hoop_s + 0.01, 1.38), (sd * 0.50, 3.80, 0.86)])         # Heckstreben
    tubes.append([(0.585, 2.24, 1.395), (-0.585, hoop_s - 0.02, 1.405)])                  # Dachkreuz
    tubes.append([(-0.585, 2.24, 1.395), (0.585, hoop_s - 0.02, 1.405)])
    tubes.append([(0.56, hoop_s, 0.34), (-0.62, hoop_s, 1.30)])                         # Diagonale
    tubes.append([(0.69, hoop_s + 0.02, 0.97), (-0.69, hoop_s + 0.02, 0.97)])            # Gurtbuegel
    tubes.append([(0.72, 1.70, 0.86), (-0.72, 1.70, 0.86)])                             # Domstrebe
    for t in tubes:
        pts = round_poly([PC(*q) for q in t], rad=0.09, n=6)
        sweep(bm, pts, radius=0.021, seg=12)
    for q in ((0.55, hoop_s, 0.31), (-0.55, hoop_s, 0.31), (0.72, 1.60, 0.31), (-0.72, 1.60, 0.31)):
        box(bm, PC(q[0], q[1], 0.312), (0.09, 0.09, 0.006))
    cage = mk("RollCage", bm, [M["Cage"]], angle=45)
    set_parent(cage, grp)

    # Feuerloescher, Elektronik, Tank, Ersatzrad-Gurt
    bm = bmesh.new()
    cyl(bm, PC(-0.24 * DRV, 2.18, 0.37), PC(-0.56 * DRV, 2.18, 0.37), 0.055, seg=20, mat=0)
    sphere(bm, PC(-0.56 * DRV, 2.18, 0.37), 0.055, seg=16, mat=0)
    cyl(bm, PC(-0.22 * DRV, 2.18, 0.37), PC(-0.24 * DRV, 2.18, 0.37), 0.03, seg=12, mat=1)
    ext = mk("FireExtinguisher", bm, [M["Red"], M["Alu"]], angle=40)
    set_parent(ext, grp)
    bm = bmesh.new()
    box(bm, PC(0, 3.47, 0.36), (0.80, 0.62, 0.10), bevel=0.02)                          # Sicherheitstank
    box(bm, PC(-0.38 * DRV, 3.16, 0.52), (0.30, 0.10, 0.18), bevel=0.01)                # Elektronik
    box(bm, PC(0.38 * DRV, 3.16, 0.50), (0.22, 0.10, 0.14), bevel=0.01)                 # Batterie
    box(bm, PC(0, 3.50, 0.66), (0.05, 0.80, 0.004))                                      # Spanngurt
    tank = mk("FuelCell_Electronics", bm, [M["Carbon"]], angle=40)
    set_parent(tank, grp)

    # Motorraum (kurze Haube -> kompakt, quer eingebaut)
    bm = bmesh.new()
    box(bm, P(0, 0.60, 0.56), (0.52, 0.32, 0.30), bevel=0.02, mat=0)
    box(bm, P(0, 0.58, 0.745), (0.40, 0.26, 0.07), bevel=0.02, mat=1)
    cyl(bm, P(0.30, 0.44, 0.62), P(0.30, 0.28, 0.62), 0.065, seg=20, mat=2)               # Turbo
    cyl(bm, P(0.30, 0.28, 0.62), P(0.20, 0.20, 0.72), 0.042, seg=16, mat=2)
    cyl(bm, P(0.30, 0.52, 0.62), P(0.30, 0.48, 0.62), 0.034, seg=16, mat=3)               # Restriktor
    box(bm, P(0, 0.14, 0.57), (0.90, 0.05, 0.30), bevel=0.01, mat=4)                     # Kuehler
    box(bm, P(0, 0.085, 0.50), (0.80, 0.035, 0.16), bevel=0.01, mat=1)                   # Ladeluftkuehler
    box(bm, P(0, 0.90, 0.48), (0.30, 0.28, 0.22), bevel=0.02, mat=0)                     # Getriebe
    box(bm, P(0.44, 0.92, 0.80), (0.18, 0.14, 0.14), bevel=0.02, mat=1)                  # Luftfilter
    eng = mk("EngineBay", bm, [M["Engine"], M["Red"], M["Exhaust"], M["Alu"], M["Grille"]], angle=35)
    set_parent(eng, grp)
    return grp


# =============================================================================
# KOLLISION, LIVERY-VORLAGE, PRUEFUNG, EXPORT
# =============================================================================
def build_collision(root, parts):
    bm = bmesh.new()
    for ob in parts.get("FenderFlares", []):
        for v in ob.data.vertices:
            bm.verts.new(ob.matrix_world @ v.co)
    for nm in ("Body", "Door_L", "Door_R", "Hood"):
        ob = parts[nm]
        mw = ob.matrix_world
        for i, v in enumerate(ob.data.vertices):
            if i % 7 == 0:
                bm.verts.new(mw @ v.co)
    bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    ob = mk("Collision_Hull", bm, [], parent=root, smooth=False)
    ob.display_type = "WIRE"
    ob.hide_render = True
    return ob


def write_livery_template(path, parts):
    """PNG: Umrisse aller Lack-Teile im UV-Raum der Karosserie (zum Lackieren)."""
    import numpy as np
    W, H = CFG["livery_tex_size"]
    img = np.ones((H, W, 4), dtype=np.float32)
    img[:, :, :3] = 0.93
    for k in range(1, 20):                     # 5%-Raster
        img[:, int(W * k / 20) - 1, :3] = 0.80
    for k in range(1, 10):
        img[int(H * k / 10) - 1, :, :3] = 0.80
    colors = {"Body": (0.1, 0.1, 0.1), "Door_L": (0.85, 0.1, 0.1), "Door_R": (0.1, 0.3, 0.85),
              "Hood": (0.1, 0.6, 0.1)}
    for nm, col in colors.items():
        for (u0, v0), (u1, v1) in _TEMPLATE_EDGES.get(nm, []):
            n = int(max(abs(u1 - u0) * W, abs(v1 - v0) * H)) + 2
            for t in range(n + 1):
                f = t / n
                x = int((u0 + (u1 - u0) * f) * (W - 1))
                y = int((v0 + (v1 - v0) * f) * (H - 1))
                if 0 <= x < W and 0 <= y < H:
                    img[max(0, y - 1):y + 2, max(0, x - 1):x + 2, :3] = col
    im = bpy.data.images.new("Livery_Template", W, H, alpha=True)
    im.pixels.foreach_set(img.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    print("Livery-Vorlage gespeichert:", path)


def regulation_check(root):
    bpy.context.view_layer.update()
    mn = Vector((1e9, 1e9, 1e9)); mx = -mn
    mn_b = Vector((1e9, 1e9, 1e9)); mx_b = -mn_b
    for ob in root.children_recursive:
        if ob.type != "MESH" or ob.name == "Collision_Hull":
            continue
        mw = ob.matrix_world
        for v in ob.data.vertices:
            w = mw @ v.co
            for i in range(3):
                mn[i] = min(mn[i], w[i]); mx[i] = max(mx[i], w[i])
            if not ob.name.startswith("Mirror"):
                for i in range(3):
                    mn_b[i] = min(mn_b[i], w[i]); mx_b[i] = max(mx_b[i], w[i])
    length = mx_b.y - mn_b.y
    width = mx_b.x - mn_b.x
    height = mx.z
    rows = [
        ("Laenge", length * 1000, 4100 <= length * 1000 <= 4300, "4100-4300"),
        ("Breite (ohne Spiegel)", width * 1000, width * 1000 <= 1875.5, "max 1875"),
        ("Radstand", CFG["wheelbase"] * 1000, CFG["wheelbase"] * 1000 >= 2600, "min 2600"),
        ("Hoehe", height * 1000, height * 1000 >= 1270, "min 1270"),
    ]
    print("\n==== WRC27 Rally1 Reglement-Check ====")
    for n, val, ok, rule in rows:
        print(f"  {n:24s} {val:7.0f} mm   [{rule}]  {'OK' if ok else 'NICHT OK'}")
    tris = 0
    for ob in root.children_recursive:
        if ob.type == "MESH" and ob.name != "Collision_Hull":
            tris += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print(f"  Dreiecke gesamt: {tris:,}".replace(",", "."))
    print("======================================\n")
    root["wrc27_length_mm"] = round(length * 1000)
    root["wrc27_width_mm"] = round(width * 1000)
    root["wrc27_height_mm"] = round(height * 1000)
    root["mass_kg"] = 1230
    return rows


def export_glb(path):
    path = bpy.path.abspath(path)
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    for ob in _COLL.all_objects:
        ob.select_set(True)
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
              export_yup=True, export_extras=True)
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        kw.pop("export_extras", None)
        bpy.ops.export_scene.gltf(**kw)
    print("Exportiert:", path)


# =============================================================================
# HAUPTPROGRAMM
# =============================================================================
def build():
    get_collection()
    _MATS.clear()
    M = build_materials()
    root = new_empty("RallyCar", (0, 0, 0), None, 0.5)
    root.empty_display_type = "ARROWS"

    print("Karosserie ...")
    shell = build_body(M)
    parts = split_body(shell, M, root)
    for t in [m for m in bpy.data.materials if m.name.startswith("TMP_REGION_")]:
        bpy.data.materials.remove(t)

    bvh = world_bvh([parts[n] for n in ("Body", "Door_L", "Door_R", "Hood")])
    bvh_glass = world_bvh([parts[n] for n in ("Body", "Door_L", "Door_R", "Hood", "Glass_Windshield",
                                              "Glass_Quarter", "Glass_Rear", "Door_L_Glass", "Door_R_Glass")])
    print("Anbauteile ...")
    build_exterior(M, root, parts, bvh, bvh_glass)
    build_decals(M, root, parts, bvh, bvh_glass)

    print("Raeder + Fahrwerk ...")
    wbm = wheel_bmesh()
    wl = bpy.data.meshes.new("WheelMesh_L")
    bmesh.ops.recalc_face_normals(wbm, faces=wbm.faces[:])
    wbm.to_mesh(wl)
    mirror_bm_x(wbm)
    wr = bpy.data.meshes.new("WheelMesh_R")
    wbm.to_mesh(wr)
    wbm.free()
    for me in (wl, wr):
        me.materials.append(M["Tire"])
        me.materials.append(M["Rim"])
        finalize_shading(me, 35)
    for name, (side, ax) in CORNERS.items():
        build_corner(name, side, ax, M, root, wl, wr)

    print("Innenraum ...")
    interior = build_interior(M, root)
    build_steering(M, root)
    spare = bpy.data.objects.new("SpareWheel", wl)
    _COLL.objects.link(spare)
    spare.matrix_world = (Matrix.Translation(PC(0, 3.50, 0.42 + TW / 2 + 0.002))
                          @ Matrix.Rotation(math.radians(-90), 4, "Y"))
    set_parent(spare, interior)

    build_collision(root, parts)
    regulation_check(root)
    return root, parts


def _cli():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = {}
    for i, a in enumerate(argv):
        if a in ("--export", "--template") and i + 1 < len(argv):
            opts[a[2:]] = argv[i + 1]
    return opts


if __name__ == "__main__":
    opts = _cli()
    root, parts = build()
    tpl = opts.get("template") or CFG["template_path"]
    if tpl:
        write_livery_template(bpy.path.abspath(tpl), parts)
    exp = opts.get("export") or CFG["export_path"]
    if exp:
        export_glb(exp)
