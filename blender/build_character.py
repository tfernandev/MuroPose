"""Muñeco articulado para MuroPose: esqueleto + piezas rígidas colgadas de cada hueso.

Uso:
  blender --background --python build_character.py -- <salida.glb> [<salida.blend>]

Convenciones (Blender): Z arriba, el muñeco mira a -Y, pies en Z=0.
Pose de reposo: brazos y piernas rectos hacia abajo (Godot asume esta pose).
"""
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_GLB = argv[0] if argv else "muneco.glb"
OUT_BLEND = argv[1] if len(argv) > 1 else None

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgba, rough=0.55, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m.diffuse_color = rgba
    return m


# Colores en espacio lineal (glTF/Godot los muestran en sRGB, más claros)
SKIN = mat("Madera", (0.78, 0.26, 0.05, 1))
JOINT = mat("Articulacion", (0.015, 0.015, 0.02, 1), 0.35, 0.3)
FACE = mat("Visor", (0.01, 0.35, 0.8, 1), 0.25)

# ---------- esqueleto ----------
BONES = [
    # nombre, cabeza, cola, padre
    ("Hips", (0, 0, 0.91), (0, 0, 1.10), None),
    ("Spine", (0, 0, 1.10), (0, 0, 1.55), "Hips"),
    ("Head", (0, 0, 1.56), (0, 0, 1.82), "Spine"),
]
for s, sx in (("L", 1), ("R", -1)):
    x, hx = 0.25 * sx, 0.1 * sx
    BONES += [
        (f"UpperArm.{s}", (x, 0, 1.51), (x, 0, 1.195), "Spine"),
        (f"Forearm.{s}", (x, 0, 1.195), (x, 0, 0.915), f"UpperArm.{s}"),
        (f"Thigh.{s}", (hx, 0, 0.885), (hx, 0, 0.45), "Hips"),
        (f"Shin.{s}", (hx, 0, 0.45), (hx, 0, 0.075), f"Thigh.{s}"),
        (f"Foot.{s}", (hx, 0, 0.075), (hx, -0.17, 0.03), f"Shin.{s}"),
    ]

arm_data = bpy.data.armatures.new("Esqueleto")
rig = bpy.data.objects.new("Muneco", arm_data)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones
for name, head, tail, parent in BONES:
    b = eb.new(name)
    b.head, b.tail = head, tail
    # roll estable: eje X del hueso hacia +X del personaje
    b.align_roll(Vector((0, -1, 0)) if abs(Vector(tail).z - Vector(head).z) > 0.05 else Vector((0, 0, 1)))
    if parent:
        b.parent = eb[parent]
bpy.ops.object.mode_set(mode="OBJECT")


# ---------- piezas ----------
def attach(obj, bone):
    world = obj.matrix_world.copy()
    obj.parent = rig
    obj.parent_type = "BONE"
    obj.parent_bone = bone
    bpy.context.view_layer.update()
    obj.matrix_world = world


def finish(o, name, material, bone, smooth=True):
    o.name = name
    o.data.name = name
    o.data.materials.append(material)
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    attach(o, bone)
    return o


def box(name, center, size, bone, bevel=0.035):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = o.modifiers.new("Bevel", "BEVEL")
    m.width, m.segments = bevel, 3
    finish(o, name, SKIN, bone, smooth=False)
    o.data.shade_smooth_by_angle(angle=math.radians(40)) if hasattr(o.data, "shade_smooth_by_angle") else None
    return o


def capsule(name, top, bottom, r, bone, material=SKIN):
    top, bottom = Vector(top), Vector(bottom)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=(top - bottom).length,
                                        location=(top + bottom) / 2)
    o = bpy.context.object
    return finish(o, name, material, bone)


def ball(name, center, r, bone, material=JOINT, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=center, segments=24, ring_count=12)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, name, material, bone)


box("Pelvis", (0, 0, 1.0), (0.32, 0.2, 0.18), "Hips")
box("Torso", (0, 0, 1.33), (0.38, 0.22, 0.42), "Spine")
ball("Cabeza", (0, 0, 1.70), 0.12, "Head", SKIN)
ball("Visor", (0, -0.085, 1.72), 0.06, "Head", FACE, scale=(1.5, 0.6, 0.7))
ball("Cuello", (0, 0, 1.56), 0.05, "Head")
ball("Ombligo", (0, 0, 1.10), 0.07, "Spine")
for s, sx in (("L", 1), ("R", -1)):
    x, hx = 0.25 * sx, 0.1 * sx
    ball(f"Hombro.{s}", (x, 0, 1.51), 0.06, f"UpperArm.{s}")
    capsule(f"Brazo.{s}", (x, 0, 1.47), (x, 0, 1.23), 0.05, f"UpperArm.{s}")
    ball(f"Codo.{s}", (x, 0, 1.195), 0.05, f"Forearm.{s}")
    capsule(f"Antebrazo.{s}", (x, 0, 1.16), (x, 0, 0.94), 0.045, f"Forearm.{s}")
    ball(f"Mano.{s}", (x, 0, 0.88), 0.055, f"Forearm.{s}", SKIN)
    ball(f"Cadera.{s}", (hx, 0, 0.885), 0.07, f"Thigh.{s}")
    capsule(f"Muslo.{s}", (hx, 0, 0.84), (hx, 0, 0.49), 0.07, f"Thigh.{s}")
    ball(f"Rodilla.{s}", (hx, 0, 0.45), 0.06, f"Shin.{s}")
    capsule(f"Pierna.{s}", (hx, 0, 0.41), (hx, 0, 0.11), 0.055, f"Shin.{s}")
    ball(f"Tobillo.{s}", (hx, 0, 0.075), 0.045, f"Foot.{s}")
    box(f"Pie.{s}", (hx, -0.06, 0.035), (0.1, 0.24, 0.07), f"Foot.{s}", bevel=0.025)

# ---------- exportar ----------
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB, export_format="GLB", export_apply=True, export_yup=True,
    export_animations=False, export_skins=True,
)
print("EXPORTED", OUT_GLB)
if OUT_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("SAVED", OUT_BLEND)
