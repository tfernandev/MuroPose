"""Props del mapa de MuroPose: palmera, isla y boya (low-poly, para mobile).

Uso:
  blender --background --python build_props.py -- <salida.glb>

Cada prop es un objeto raíz (Palmera, Isla, Boya) con su origen en la base,
así Godot puede instanciarlos y ubicarlos sobre el agua (Y=0 del prop = nivel del agua).
Colores en espacio lineal.
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "props.glb"
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgba, rough=0.7):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    return m


TRUNK = mat("Tronco", (0.18, 0.08, 0.03, 1), 0.9)
LEAF = mat("Hoja", (0.03, 0.28, 0.04, 1), 0.6)
SAND = mat("Arena", (0.75, 0.55, 0.3, 1), 0.95)
ROCK = mat("Roca", (0.12, 0.12, 0.13, 1), 0.85)
GRASS = mat("Pasto", (0.08, 0.35, 0.05, 1), 0.9)
RED = mat("BoyaRoja", (0.8, 0.03, 0.02, 1), 0.4)
WHITE = mat("BoyaBlanca", (0.85, 0.85, 0.85, 1), 0.4)
COCO = mat("Coco", (0.08, 0.05, 0.02, 1), 0.7)


def root(name, loc=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    bpy.context.scene.collection.objects.link(e)
    return e


def link(obj, parent, material):
    obj.data.materials.append(material)
    w = obj.matrix_world.copy()
    obj.parent = parent
    obj.matrix_world = w
    return obj


def flat(obj):
    for p in obj.data.polygons:
        p.use_smooth = False


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


# ---------------------------------------------------------------- palmera
def palm(name, height=4.2, lean=0.35):
    r = root(name)
    # Tronco: un solo tubo curvo suavizado (anillos de 16 lados), que se afina
    # hacia arriba y tiene ondulaciones suaves como los anillos de una palmera.
    rings, sides = 36, 16
    curve = lambda t: Vector((lean * height * t * t, 0, height * t))
    bm = bmesh.new()
    loops = []
    for i in range(rings + 1):
        t = i / rings
        c = curve(t)
        tangent = (curve(min(t + 0.01, 1)) - curve(max(t - 0.01, 0))).normalized()
        side = tangent.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(tangent).normalized()
        rad = 0.17 * (1 - 0.45 * t) * (1 + 0.06 * math.cos(t * 26 * math.pi))
        if t < 0.06:  # base más ancha
            rad *= 1 + (0.06 - t) * 4
        loops.append([bm.verts.new(c + (side * math.cos(a) + up * math.sin(a)) * rad)
                      for a in (k / sides * math.tau for k in range(sides))])
    for i in range(rings):
        for k in range(sides):
            a, b = loops[i], loops[i + 1]
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(list(reversed(loops[0])))
    me = bpy.data.meshes.new(f"{name}_Tronco")
    bm.to_mesh(me)
    bm.free()
    trunk = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(trunk)
    smooth(trunk)
    link(trunk, r, TRUNK)
    prev = curve(1.0)
    top = prev
    # hojas: planos subdivididos y doblados hacia abajo
    for k in range(7):
        ang = k / 7 * math.tau + random.uniform(-0.2, 0.2)
        bm = bmesh.new()
        L, W, n = 1.9, 0.42, 8
        verts = []
        for j in range(n + 1):
            u = j / n
            w = W * math.sin(math.pi * min(1.0, u * 1.15)) * (1 - 0.3 * u)
            droop = -0.9 * u * u
            row = [bm.verts.new((u * L, s * w, droop + 0.25 * u)) for s in (-1, 0, 1)]
            # nervadura central levantada: forma de V
            row[1].co.z += 0.06
            verts.append(row)
        for j in range(n):
            a, b = verts[j], verts[j + 1]
            bm.faces.new((a[0], b[0], b[1], a[1]))
            bm.faces.new((a[1], b[1], b[2], a[2]))
        me = bpy.data.meshes.new(f"{name}_Hoja{k}")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(o)
        o.matrix_world = Matrix.Translation(top) @ Matrix.Rotation(ang, 4, "Z") @ \
            Matrix.Rotation(random.uniform(-0.25, 0.1), 4, "Y")
        smooth(o)
        link(o, r, LEAF)
    for k in range(3):
        a = k / 3 * math.tau
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.11,
                                             location=top + Vector((0.14 * math.cos(a), 0.14 * math.sin(a), -0.15)))
        c = bpy.context.object
        c.name = f"{name}_Coco{k}"
        smooth(c)
        link(c, r, COCO)
    return r


# ---------------------------------------------------------------- isla
def island(name, radius=3.2):
    r = root(name)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=1, location=(0, 0, -0.55))
    s = bpy.context.object
    s.scale = (radius, radius * 0.85, 0.9)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for v in s.data.vertices:  # orilla irregular
        v.co.x *= 1 + random.uniform(-0.08, 0.08)
        v.co.y *= 1 + random.uniform(-0.08, 0.08)
    s.name = f"{name}_Arena"
    smooth(s)
    link(s, r, SAND)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=(0.3, 0.2, -0.25))
    g = bpy.context.object
    g.scale = (radius * 0.6, radius * 0.5, 0.75)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    g.name = f"{name}_Pasto"
    smooth(g)
    link(g, r, GRASS)
    for k in range(4):
        a = random.uniform(0, math.tau)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.3, 0.6),
                                              location=(radius * 0.85 * math.cos(a), radius * 0.75 * math.sin(a), 0.05))
        c = bpy.context.object
        c.scale = (1, 0.8, 0.6)
        c.name = f"{name}_Roca{k}"
        flat(c)
        link(c, r, ROCK)
    p1 = palm(f"{name}_Palmera1", 4.0, 0.4)
    p1.parent = r
    p1.location = (0.4, 0.3, 0.2)
    p2 = palm(f"{name}_Palmera2", 3.1, -0.3)
    p2.parent = r
    p2.location = (-0.8, -0.5, 0.15)
    p2.rotation_euler.z = 2.2
    return r


# ---------------------------------------------------------------- boya
def buoy(name):
    r = root(name)
    for i, m in enumerate((RED, WHITE, RED)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.32 - 0.05 * i, depth=0.22,
                                            location=(0, 0, 0.11 + 0.22 * i))
        c = bpy.context.object
        c.name = f"{name}_Banda{i}"
        link(c, r, m)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.34, location=(0, 0, 0))
    b = bpy.context.object
    b.scale = (1, 1, 0.5)
    b.name = f"{name}_Base"
    smooth(b)
    link(b, r, RED)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.025, depth=0.5, location=(0, 0, 0.9))
    m = bpy.context.object
    m.name = f"{name}_Mastil"
    link(m, r, WHITE)
    return r


island("Isla")
p = palm("Palmera")
p.location = (6, 0, 0)
b = buoy("Boya")
b.location = (9, 0, 0)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True,
                          export_animations=False)
print("EXPORTED", OUT)
