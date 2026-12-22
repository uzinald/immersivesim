"""Turns a Skyrim garment (_0/_1 NIFs + textures) into art/june_clothes/<id>.glb.

Needs Blender 4.4 with PyNifly. See docs/june_clothing.md.
blender --background --factory-startup --python-exit-code 1 --python tools/import_june_clothing.py
    -- --id JuneHoodie --low x_0.nif --high x_1.nif --diffuse x_d.dds [--normal x_n.dds] [--skip NAME]
"""
import argparse
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BODY = os.path.join(ROOT, "art", "3d", "JuneSkyrim", "meshes", "femalebody_1.nif")

parser = argparse.ArgumentParser()
parser.add_argument("--id", required=True)
parser.add_argument("--low", required=True)
parser.add_argument("--high", required=True)
parser.add_argument("--diffuse", required=True)
parser.add_argument("--normal")
parser.add_argument("--skip", action="append", default=[], help="extra mesh name to leave out")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
if not args.id.startswith("June"):
    parser.error("--id must start with June, e.g. JuneHoodie")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.preferences.addon_enable(module="io_scene_nifly")


def load(operator, path):
    before = set(bpy.data.objects)
    # PyNifly merges an import into a selected mesh that matches it.
    for other in bpy.context.selected_objects:
        other.select_set(False)
    bpy.context.view_layer.objects.active = None
    operator(filepath=os.path.abspath(path))
    return [o for o in bpy.data.objects if o not in before]


def meshes(objects):
    return [o for o in objects if o.type == "MESH"]


def bounds(obj):
    points = [obj.matrix_world @ v.co for v in obj.data.vertices]
    return [Vector([f(p[i] for p in points) for i in range(3)]) for f in (min, max)]


june = load(bpy.ops.import_scene.gltf, os.path.join(ROOT, "art", "June.glb"))
rig = next(o for o in june if o.type == "ARMATURE")
target = next(o for o in june if o.name == "JuneBody")

# NIFs are in game units and face the other way. Fit the transform on the body.
body = meshes(load(bpy.ops.import_scene.pynifly, BODY))
body_sizes = {len(o.data.vertices) for o in body}
low_a, high_a = bounds(max(body, key=lambda o: len(o.data.vertices)))
low_b, high_b = bounds(target)
scale = (high_b.z - low_b.z) / (high_a.z - low_a.z)
turn = Matrix.Rotation(np.pi, 4, "Z") @ Matrix.Scale(scale, 4)
offset = Vector((0, 0, low_b.z - low_a.z * scale))
to_june = Matrix.Translation(offset) @ turn


def garment(path):
    found = meshes(load(bpy.ops.import_scene.pynifly, path))
    for o in found:
        print("MESH", path, o.name, len(o.data.vertices))
    return [o for o in found if len(o.data.vertices) not in body_sizes
            and o.name.split(".")[0] not in args.skip]


high = garment(args.high)
low = garment(args.low)
if not high or [len(o.data.vertices) for o in high] != [len(o.data.vertices) for o in low]:
    sys.exit("_0 and _1 must hold the same garment meshes with the same vertex counts")

bones = {b.name for b in rig.data.bones}
for part, thin in zip(high, low):
    unknown = [g.name for g in part.vertex_groups if g.name not in bones]
    # SBP_ groups are Skyrim body-slot tags, not bones.
    missing = [name for name in unknown if not name.startswith("SBP_")]
    if missing:
        print("WARNING weights on bones June lacks are dropped:", missing)
    for name in unknown:
        part.vertex_groups.remove(part.vertex_groups[name])
    thin_points = [to_june @ thin.matrix_world @ v.co for v in thin.data.vertices]
    world = to_june @ part.matrix_world
    part.parent = None
    part.modifiers.clear()
    part.shape_key_clear()
    part.data.transform(rig.matrix_world.inverted() @ world)
    part.matrix_world = Matrix.Identity(4)
    part.shape_key_add(name="Basis")
    key = part.shape_key_add(name="Thin")
    inverse = rig.matrix_world.inverted()
    for i, point in enumerate(thin_points):
        key.data[i].co = inverse @ point

bpy.ops.object.select_all(action="DESELECT")
for part in high:
    part.select_set(True)
bpy.context.view_layer.objects.active = high[0]
if len(high) > 1:
    bpy.ops.object.join()
mesh = high[0]
mesh.name = mesh.data.name = args.id
mesh.parent = rig
mesh.matrix_parent_inverse = Matrix.Identity(4)
mesh.matrix_basis = Matrix.Identity(4)
mesh.modifiers.new("rig", "ARMATURE").object = rig


def texture(path, suffix, flip_green):
    source = bpy.data.images.load(os.path.abspath(path))
    width, height = source.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    source.pixels.foreach_get(pixels)
    if flip_green:  # DirectX to OpenGL; Skyrim keeps specular in alpha.
        pixels[1::4] = 1 - pixels[1::4]
        pixels[3::4] = 1
    image = bpy.data.images.new(args.id + suffix, width, height, alpha=True)
    image.pixels.foreach_set(pixels)
    image.filepath_raw = os.path.join(tempfile.gettempdir(), args.id + suffix + ".png")
    image.file_format = "PNG"
    image.save()
    return image


material = bpy.data.materials.new(args.id)
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
shader = nodes["Principled BSDF"]
color = nodes.new("ShaderNodeTexImage")
color.image = texture(args.diffuse, "_d", False)
links.new(color.outputs["Color"], shader.inputs["Base Color"])
if args.normal:
    normal = nodes.new("ShaderNodeTexImage")
    normal.image = texture(args.normal, "_n", True)
    normal.image.colorspace_settings.name = "Non-Color"
    bump = nodes.new("ShaderNodeNormalMap")
    links.new(normal.outputs["Color"], bump.inputs["Color"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
mesh.data.materials.clear()
mesh.data.materials.append(material)
for polygon in mesh.data.polygons:
    polygon.material_index = 0

bpy.ops.object.select_all(action="DESELECT")
mesh.select_set(True)
rig.select_set(True)
output = os.path.join(ROOT, "art", "june_clothes", args.id + ".glb")
os.makedirs(os.path.dirname(output), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=output, export_format="GLB", use_selection=True,
                          export_tangents=True, export_animations=False)
print("WROTE", output, "height", [round(v.z, 3) for v in bounds(mesh)])
