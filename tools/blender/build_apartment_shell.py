"""Refactorio apartment shell, reconstructed from references/apartment_shell.png.

Run through the connected Blender MCP with exec(compile(...)). Only datablocks
tagged with OWNER are rebuilt. Existing scenes/objects/files are never deleted.
Coordinates: X right, Y rear, Z up; metres. Floor top = Z 0.
All dimensions not explicitly requested are estimates from the perspective image.
No exterior entrance is invented: the reference shows five internal openings.
"""
import bpy
import json
from mathutils import Vector
from pathlib import Path

OWNER = "refactorio_apartment_shell_v1"
OUTPUT = Path(r"C:\Personals\CodeBuddyProjects\Refactorio\refactorio-godot\artifacts\apartment_shell")
WALL, HEIGHT, FLOOR, DOOR_W, DOOR_H, COLUMN = .2, 2.8, .2, 1., 2.2, .35
CUTAWAY = .65
ROOMS = {
    "1701_FrontLeft": {"bounds": [-5.2, 0., 0., 7.2], "clear_size_m": [5., 7.]},
    "1702_Workshop": {"bounds": [0., 11.2, 0., 7.2], "clear_size_m": [11., 7.]},
    "1703_FrontRight": {"bounds": [11.2, 16.4, 0., 7.2], "clear_size_m": [5., 7.]},
    "1704_RearLarge": {"bounds": [-1.2, 7.2, 7.2, 13.4], "clear_size_m": [8.2, 6.]},
    "1705_RearMiddle": {"bounds": [7.2, 11.2, 7.2, 13.4], "clear_size_m": [3.8, 6.]},
    "1706_RearRight": {"bounds": [11.2, 16.4, 7.2, 13.4], "clear_size_m": [5., 6.]},
}
DOORS = [
    {"name": "1701_1702", "axis": "Y", "fixed": 0., "center": 3.1, "rooms": ["1701_FrontLeft", "1702_Workshop"]},
    {"name": "1702_1703", "axis": "Y", "fixed": 11.2, "center": 3.1, "rooms": ["1702_Workshop", "1703_FrontRight"]},
    {"name": "1702_1704", "axis": "X", "fixed": 7.2, "center": 2.5, "rooms": ["1702_Workshop", "1704_RearLarge"]},
    {"name": "1702_1705", "axis": "X", "fixed": 7.2, "center": 8.4, "rooms": ["1702_Workshop", "1705_RearMiddle"]},
    {"name": "1703_1706", "axis": "X", "fixed": 7.2, "center": 13.8, "rooms": ["1703_FrontRight", "1706_RearRight"]},
]

def owned(block):
    return block.get("generated_by") == OWNER

scene = next((s for s in bpy.data.scenes if owned(s)), None)
if scene is None:
    scene = bpy.data.scenes.new("Refactorio_Apartment_Shell")
    scene["generated_by"] = OWNER
bpy.context.window.scene = scene
# Deliberately remove only objects belonging to this generator.
for obj in list(bpy.data.objects):
    if owned(obj):
        bpy.data.objects.remove(obj, do_unlink=True)
for pool in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights):
    for data in list(pool):
        if owned(data) and data.users == 0:
            pool.remove(data)
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.
scene.unit_settings.length_unit = "METERS"
collections = {}
for suffix in ("Floors", "ExteriorWalls", "InteriorWalls", "Columns", "Doorways", "Cameras"):
    name = "Apartment_" + suffix
    col = next((c for c in bpy.data.collections if owned(c) and c.get("role") == suffix), None)
    if col is None:
        col = bpy.data.collections.new(name)
        col["generated_by"], col["role"] = OWNER, suffix
        scene.collection.children.link(col)
    collections[suffix] = col

def material(role, color):
    mat = next((m for m in bpy.data.materials if owned(m) and m.get("role") == role), None)
    if mat is None:
        mat = bpy.data.materials.new("Apartment_" + role)
    mat["generated_by"], mat["role"] = OWNER, role
    mat.diffuse_color = (*color, 1.)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.)
    shader.inputs["Roughness"].default_value = .85
    return mat

floor_mat = material("LightGreyFloor", (.54, .56, .58))
wall_mat = material("OffWhiteWalls", (.79, .79, .76))

def mesh_object(name, vertices, faces, role, mat):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh["generated_by"] = OWNER
    obj = bpy.data.objects.new(name, mesh)
    obj["generated_by"] = OWNER
    collections[role].objects.link(obj)
    obj.data.materials.append(mat)
    return obj

def box(name, center, size, role, mat=wall_mat):
    x, y, z = (v / 2 for v in size)
    vertices = [(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
    obj = mesh_object(name, vertices, [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)], role, mat)
    obj.location = center
    return obj

def wall(name, axis, fixed, start, end, role="InteriorWalls", height=HEIGHT, bottom=0.):
    assert end > start
    if axis == "X":
        center, size = ((start+end)/2, fixed, bottom+height/2), (end-start, WALL, height)
    else:
        center, size = (fixed, (start+end)/2, bottom+height/2), (WALL, end-start, height)
    return box(name, center, size, role)

# Single watertight concave slab, continuous through every doorway, no seams.
outline = [(-5.3,-.1),(16.5,-.1),(16.5,13.5),(-1.3,13.5),(-1.3,7.3),(-5.3,7.3)]
vertices = [(x,y,z) for z in (-FLOOR, 0.) for x,y in outline]
n = len(outline)
faces = [tuple(reversed(range(n))), tuple(range(n,2*n))]
faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
mesh_object("Floor_1700_ContinuousSlab", vertices, faces, "Floors", floor_mat)

wall("Wall_1701_Front_01", "X", 0., -5.3, -.1, "ExteriorWalls", CUTAWAY)
wall("Wall_1702_Front_01", "X", 0., -.1, 11.3, "ExteriorWalls", CUTAWAY)
wall("Wall_1703_Front_01", "X", 0., 11.3, 16.5, "ExteriorWalls", CUTAWAY)
wall("Wall_1701_Left_01", "Y", -5.2, .1, 7.3, "ExteriorWalls")
wall("Wall_1701_Rear_01", "X", 7.2, -5.1, -1.1, "ExteriorWalls")
wall("Wall_1704_Left_01", "Y", -1.2, 7.3, 13.5, "ExteriorWalls")
for room, a, b in [("1704",-1.1,7.1),("1705",7.1,11.3),("1706",11.3,16.3)]:
    wall(f"Wall_{room}_Rear_01", "X", 13.4, a, b, "ExteriorWalls")
wall("Wall_1703_Right_01", "Y", 16.4, .1, 7.2, "ExteriorWalls")
wall("Wall_1706_Right_01", "Y", 16.4, 7.2, 13.5, "ExteriorWalls")

def partition(name, axis, fixed, start, end, door, cut_front=False):
    lo, hi = door["center"] - DOOR_W/2, door["center"] + DOOR_W/2
    if cut_front:
        wall(name + "_01", axis, fixed, start, 1.4, height=CUTAWAY)
        wall(name + "_02", axis, fixed, 1.4, lo)
    else:
        wall(name + "_01", axis, fixed, start, lo)
    wall(name + "_03", axis, fixed, hi, end)
    obj = wall("Lintel_" + door["name"], axis, fixed, lo, hi, "Doorways", HEIGHT-DOOR_H, DOOR_H)
    obj["opening_width_m"], obj["opening_height_m"] = DOOR_W, DOOR_H
    obj["connects_rooms"] = " <-> ".join(door["rooms"])

partition("Wall_1702_Left", "Y", 0., .1, 7.1, DOORS[0], True)
partition("Wall_1702_Right", "Y", 11.2, .1, 7.1, DOORS[1], True)
partition("Wall_1704_Front", "X", 7.2, -1.1, 7.1, DOORS[2])
partition("Wall_1705_Front", "X", 7.2, 7.1, 11.3, DOORS[3])
partition("Wall_1706_Front", "X", 7.2, 11.3, 16.3, DOORS[4])
wall("Wall_1704_Right_01", "Y", 7.2, 7.3, 13.3)
wall("Wall_1705_Right_01", "Y", 11.2, 7.3, 13.3)

# Image-visible corner/junction piers, plus intermediate rear-wall piers.
column_positions = [(-5.2,7.2),(-1.2,7.2),(-1.2,13.4),(4.9,13.4),(7.2,13.4),(9.5,13.4),(11.2,13.4),(16.4,13.4),(16.4,7.2),(5.5,7.2)]
for i, (x,y) in enumerate(column_positions, 1):
    box(f"Column_1700_{i:02d}", (x,y,(HEIGHT+.05)/2), (COLUMN,COLUMN,HEIGHT+.05), "Columns")

def link_data_object(name, data):
    data["generated_by"] = OWNER
    obj = bpy.data.objects.new(name, data)
    obj["generated_by"] = OWNER
    collections["Cameras"].objects.link(obj)
    return obj

camera = link_data_object("Camera_Apartment_Orthographic", bpy.data.cameras.new("Apartment_Ortho"))
camera.location = (8.6,-24.,29.)
target = Vector((5.6,6.5,.5))
camera.rotation_euler = (target-camera.location).to_track_quat("-Z","Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 26.
camera.data.lens = 45
scene.camera = camera
for name, location, power, size in [("Key",(-5,-4,17),2300,11),("Fill",(14,6,15),1700,10)]:
    lamp = link_data_object("Light_Apartment_"+name, bpy.data.lights.new("Apartment_"+name,"AREA"))
    lamp.location = location
    lamp.rotation_euler = (Vector((5.6,6,0))-lamp.location).to_track_quat("-Z","Y").to_euler()
    lamp.data.energy, lamp.data.shape, lamp.data.size = power, "DISK", size
world = next((w for w in bpy.data.worlds if owned(w)), None)
if world is None:
    world = bpy.data.worlds.new("Apartment_SoftEnvironment")
world["generated_by"] = OWNER
world.use_nodes = True
world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.55,.60,.68,1)
world.node_tree.nodes.get("Background").inputs["Strength"].default_value = .45
scene.world = world
scene.render.engine = "CYCLES"
scene.cycles.samples = 32
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = 1600, 1100, 100
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = True
scene.view_settings.view_transform = "AgX"
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_perspective = "CAMERA"
            area.spaces.active.overlay.show_overlays = False
            area.spaces.active.shading.color_type = "MATERIAL"

# Independent geometric check: nothing intersects the five passage volumes.
bpy.context.view_layer.update()
meshes = [o for o in scene.objects if owned(o) and o.type == "MESH"]
def bounds(obj):
    pts = [obj.matrix_world @ Vector(p) for p in obj.bound_box]
    return [(min(p[i] for p in pts), max(p[i] for p in pts)) for i in range(3)]
for door in DOORS:
    along = (door["center"]-.5, door["center"]+.5)
    across = (door["fixed"]-.1, door["fixed"]+.1)
    passage = [along,across,(0.,DOOR_H)] if door["axis"] == "X" else [across,along,(0.,DOOR_H)]
    blockers = [o.name for o in meshes if all(min(a[1],b[1])-max(a[0],b[0]) > .0001 for a,b in zip(bounds(o),passage))]
    assert not blockers, (door["name"], blockers)

report = {
    "scene": scene.name, "units": "metres", "rooms": ROOMS, "doorways": DOORS,
    "dimensions": {"wall_height": HEIGHT,"wall_thickness": WALL,"floor_thickness": FLOOR,"door_width":DOOR_W,"door_height":DOOR_H,"column_width":COLUMN,"front_cutaway_height":CUTAWAY},
    "counts_by_collection": {c.name: len(c.objects) for c in collections.values()},
    "mesh_count": len(meshes), "total_objects": len([o for o in scene.objects if owned(o)]),
    "validation": "All five doorway volumes unobstructed; one continuous slab with top Z=0",
    "estimates": ["Six rooms inferred from visible walls; rear-left footprint steps inward 4 m relative to front-left.", "Room clear dimensions exclude wall thickness, but local column projections reduce usable floor locally.", "Front parapets and first 1.3 m of workshop side partitions are 0.65 m tall for visibility.", "Rear depth 6 m; side rooms width 5 m; rear divider positions and all doorway positions estimated.", "Only five visible internal connections; no exterior entrance or extra partitions invented.", "Columns placed at visible piers, with tops 0.05 m above walls to avoid coplanar surfaces; perspective image does not establish engineering structure."],
}
scene["apartment_report"] = json.dumps(report)
OUTPUT.mkdir(parents=True, exist_ok=True)
(OUTPUT / "model_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
# Write a new standalone asset without changing or overwriting the open .blend.
blend_path = OUTPUT / "apartment_shell.blend"
index = 2
while blend_path.exists():
    blend_path = OUTPUT / f"apartment_shell_v{index:02d}.blend"
    index += 1
bpy.data.libraries.write(str(blend_path), {scene}, fake_user=True)
report["blend_file"] = str(blend_path)
(OUTPUT / "model_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
scene.render.filepath = str(OUTPUT / "apartment_shell_preview.png")
result = report
