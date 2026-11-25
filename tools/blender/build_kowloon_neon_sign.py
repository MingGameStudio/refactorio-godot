"""Repeatable Blender MCP build script for the '九龙大厦 A座' Low-poly 3D Neon Sign.
Coordinate convention: meters, Z up, front faces Blender -Y (glTF +Z),
origin (0, 0, 0) at back mounting center of the lightbox.
Does not delete existing scenes/objects and preserves editable Text Objects in .blend.
"""
import bpy
import bmesh
import json
import math
from pathlib import Path
from mathutils import Vector, Matrix

PROJECT = Path(r"C:\Personals\CodeBuddyProjects\Refactorio\refactorio-godot")
BUILDINGS_DIR = PROJECT / "assets/models/buildings"
OUT_DIR = PROJECT / "artifacts/kowloon_neon_sign"
BUILDINGS_DIR.mkdir(parents=True, exist_ok=True)
OUT_DIR.mkdir(parents=True, exist_ok=True)

GLB_PATH = BUILDINGS_DIR / "KowloonNeonSign.glb"
BLEND_PATH = BUILDINGS_DIR / "KowloonNeonSign.blend"
if BLEND_PATH.exists():
    v = 2
    while (BUILDINGS_DIR / f"KowloonNeonSign_v{v:02d}.blend").exists():
        v += 1
    BLEND_PATH = BUILDINGS_DIR / f"KowloonNeonSign_v{v:02d}.blend"

FRONT_PREVIEW = OUT_DIR / "kowloon_neon_sign_front.png"
THREE_QUARTER_PREVIEW = OUT_DIR / "kowloon_neon_sign_3q.png"
REPORT_PATH = OUT_DIR / "model_report.json"

FONT_CANDIDATES = [
    r"C:\Windows\Fonts\HarmonyOS_Sans_SC_Bold.ttf",
    r"C:\Windows\Fonts\simhei.ttf",
    r"C:\Windows\Fonts\Dengb.ttf",
    r"C:\Windows\Fonts\msyhbd.ttc",
]
font_path = next((p for p in FONT_CANDIDATES if Path(p).exists()), None)
assert font_path is not None, "No supported Chinese font found in C:\\Windows\\Fonts"
vfont = bpy.data.fonts.load(font_path, check_existing=True)

scene_name = "KowloonNeonSign_Scene"
if scene_name in bpy.data.scenes:
    scene = bpy.data.scenes[scene_name]
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(scene.collection.children):
        scene.collection.children.unlink(col)
else:
    scene = bpy.data.scenes.new(scene_name)

bpy.context.window.scene = scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0

sign_col = bpy.data.collections.new("NeonSign_KowloonBuilding")
scene.collection.children.link(sign_col)

preview_col = bpy.data.collections.new("NeonSign_Preview")
scene.collection.children.link(preview_col)


def make_mat(name, color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1.0)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    else:
        bsdf.inputs["Emission Color"].default_value = (0.0, 0.0, 0.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.0
    return m


mat_dark_metal = make_mat("M_Sign_DarkMetal", (0.042, 0.026, 0.062), metallic=0.55, roughness=0.48)
mat_frame = make_mat("M_Sign_Frame", (0.145, 0.135, 0.18), metallic=0.68, roughness=0.40)
mat_neon_pink = make_mat("M_Neon_HotPink", (1.0, 0.14, 0.56), metallic=0.0, roughness=0.25, emission_color=(1.0, 0.11, 0.54), emission_strength=5.5)
mat_neon_text = make_mat("M_Neon_Text", (1.0, 0.80, 0.91), metallic=0.0, roughness=0.22, emission_color=(1.0, 0.56, 0.80), emission_strength=6.5)
mat_neon_sub = make_mat("M_Neon_Text_Sub", (1.0, 0.58, 0.80), metallic=0.0, roughness=0.24, emission_color=(1.0, 0.34, 0.68), emission_strength=5.0)

root = bpy.data.objects.new("NeonSign_KowloonBuilding_Root", None)
sign_col.objects.link(root)
mesh_parts = []
text_parts = []


def finalize_bmesh(name, bm, material):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    sign_col.objects.link(obj)
    obj.data.materials.append(material)
    obj.matrix_world = Matrix.Identity(4)
    obj.parent = root
    mesh_parts.append(obj)
    return obj


def add_box_to_bm(bm, mn, mx, bevel=0.0):
    size = [mx[i] - mn[i] for i in range(3)]
    center = [(mn[i] + mx[i]) * 0.5 for i in range(3)]
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Translation(center) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    if bevel > 0.0:
        b = min(bevel, min(size) * 0.35)
        bmesh.ops.bevel(sub, geom=list(sub.edges), offset=b, offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
    vert_map = {v: bm.verts.new(v.co) for v in sub.verts}
    for f in sub.faces:
        bm.faces.new([vert_map[v] for v in f.verts])
    sub.free()


def add_cyl_to_bm(bm, a, b, radius, segments=8):
    va, vb = Vector(a), Vector(b)
    diff = vb - va
    length = diff.length
    if length <= 1e-5:
        return
    rot_m = diff.to_track_quat("Z", "Y").to_matrix().to_4x4()
    trans_m = Matrix.Translation((va + vb) * 0.5)
    sub = bmesh.new()
    bmesh.ops.create_cone(
        sub,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius,
        radius2=radius,
        depth=length,
        matrix=trans_m @ rot_m,
    )
    vert_map = {v: bm.verts.new(v.co) for v in sub.verts}
    for f in sub.faces:
        bm.faces.new([vert_map[v] for v in f.verts])
    sub.free()


bm_body = bmesh.new()
add_box_to_bm(bm_body, (-0.40, -0.18, -1.50), (0.40, 0.00, 1.50), bevel=0.015)
add_box_to_bm(bm_body, (-0.33, -0.01, -1.36), (0.33, 0.018, 1.36), bevel=0.006)
finalize_bmesh("NeonSign_Body", bm_body, mat_dark_metal)

bm_frame = bmesh.new()
add_box_to_bm(bm_frame, (-0.45, -0.205, 1.49), (0.45, 0.01, 1.55), bevel=0.008)
add_box_to_bm(bm_frame, (-0.45, -0.205, -1.55), (0.45, 0.01, -1.49), bevel=0.008)
add_box_to_bm(bm_frame, (-0.45, -0.205, -1.495), (-0.395, 0.01, 1.495), bevel=0.008)
add_box_to_bm(bm_frame, (0.395, -0.205, -1.495), (0.45, 0.01, 1.495), bevel=0.008)
for z_seam in (-0.52, 0.52):
    add_box_to_bm(bm_frame, (-0.458, -0.175, z_seam - 0.014), (-0.442, -0.015, z_seam + 0.014), bevel=0.003)
    add_box_to_bm(bm_frame, (0.442, -0.175, z_seam - 0.014), (0.458, -0.015, z_seam + 0.014), bevel=0.003)
finalize_bmesh("NeonSign_OuterFrame", bm_frame, mat_frame)

bm_vents = bmesh.new()
for sx in (-1.0, 1.0):
    x0, x1 = (0.445, 0.462) if sx > 0 else (-0.462, -0.445)
    for k in range(5):
        vz = -1.26 + k * 0.06
        add_box_to_bm(bm_vents, (x0, -0.145, vz - 0.014), (x1, -0.045, vz + 0.014), bevel=0.002)
        vz2 = 1.02 + k * 0.06
        add_box_to_bm(bm_vents, (x0, -0.145, vz2 - 0.014), (x1, -0.045, vz2 + 0.014), bevel=0.002)
finalize_bmesh("NeonSign_SideVents", bm_vents, mat_dark_metal)

bm_bolts = bmesh.new()
for bx in (-0.422, 0.422):
    for bz in (-1.52, -0.76, 0.0, 0.76, 1.52):
        add_cyl_to_bm(bm_bolts, (bx, -0.202, bz), (bx, -0.216, bz), 0.013, segments=6)
finalize_bmesh("NeonSign_Bolts", bm_bolts, mat_frame)


def build_rounded_rect_tube(name, hx, hz, corner_r, y_pos, tube_r, material):
    pts = []
    corners = [
        (hx - corner_r, hz - corner_r, 0.0, math.pi * 0.5),
        (-hx + corner_r, hz - corner_r, math.pi * 0.5, math.pi),
        (-hx + corner_r, -hz + corner_r, math.pi, math.pi * 1.5),
        (hx - corner_r, -hz + corner_r, math.pi * 1.5, math.pi * 2.0),
    ]
    for cx, cz, a0, a1 in corners:
        for s in range(4):
            ang = a0 + (a1 - a0) * (s / 3.0)
            pts.append(Vector((cx + math.cos(ang) * corner_r, y_pos, cz + math.sin(ang) * corner_r)))
    bm = bmesh.new()
    segs = 8
    rings = []
    n = len(pts)
    for i in range(n):
        p_prev, p_curr, p_next = pts[(i - 1) % n], pts[i], pts[(i + 1) % n]
        tangent = ((p_curr - p_prev).normalized() + (p_next - p_curr).normalized()).normalized()
        normal_y = Vector((0.0, -1.0, 0.0))
        binorm = tangent.cross(normal_y).normalized()
        rings.append([
            bm.verts.new(p_curr + (binorm * math.cos(2.0 * math.pi * j / segs) + normal_y * math.sin(2.0 * math.pi * j / segs)) * tube_r)
            for j in range(segs)
        ])
    for i in range(n):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new([r0[j], r0[jn], r1[jn], r1[j]])
    return finalize_bmesh(name, bm, material)


build_rounded_rect_tube("NeonSign_PinkBorder", 0.352, 1.445, 0.045, -0.202, 0.019, mat_neon_pink)

bm_div = bmesh.new()
add_cyl_to_bm(bm_div, (-0.25, -0.200, -0.98), (0.25, -0.200, -0.98), 0.011, segments=8)
finalize_bmesh("NeonSign_PinkDivider", bm_div, mat_neon_pink)

bm_clips = bmesh.new()
for cx, cz in [(-0.352, 1.1), (-0.352, 0.0), (-0.352, -1.1), (0.352, 1.1), (0.352, 0.0), (0.352, -1.1), (0.0, 1.445), (0.0, -1.445)]:
    add_cyl_to_bm(bm_clips, (cx, -0.175, cz), (cx, -0.202, cz), 0.010, segments=6)
finalize_bmesh("NeonSign_NeonStandoffs", bm_clips, mat_frame)

text_specs = [
    ("NeonSign_Text_Jiu", "九", 1.12, 0.50, mat_neon_text),
    ("NeonSign_Text_Long", "龙", 0.56, 0.50, mat_neon_text),
    ("NeonSign_Text_Da", "大", 0.00, 0.50, mat_neon_text),
    ("NeonSign_Text_Sha", "厦", -0.56, 0.50, mat_neon_text),
    ("NeonSign_Text_BlockA", "A座", -1.21, 0.29, mat_neon_sub),
]
for tname, body_str, tz, tsize, tmat in text_specs:
    curve = bpy.data.curves.new(name=tname + "_Font", type="FONT")
    curve.body = body_str
    curve.font = vfont
    curve.size = tsize
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    is_sub = tname == "NeonSign_Text_BlockA"
    curve.extrude = 0.012 if is_sub else 0.015
    curve.bevel_depth = 0.0010 if is_sub else 0.0018
    curve.bevel_resolution = 1
    curve.resolution_u = 3
    if is_sub:
        curve.space_character = 1.08
    curve.materials.append(tmat)
    tobj = bpy.data.objects.new(tname, curve)
    sign_col.objects.link(tobj)
    tobj.location = Vector((0.0, -0.196, tz))
    tobj.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    tobj.parent = root
    text_parts.append(tobj)


def build_mount(name, z_center):
    bm = bmesh.new()
    add_box_to_bm(bm, (-0.28, -0.005, z_center - 0.09), (0.28, 0.025, z_center + 0.09), bevel=0.004)
    for ax in (-0.19, 0.19):
        add_box_to_bm(bm, (ax - 0.028, 0.015, z_center - 0.032), (ax + 0.028, 0.34, z_center + 0.032), bevel=0.005)
        add_cyl_to_bm(bm, (ax, 0.03, z_center - 0.14), (ax, 0.33, z_center - 0.02), 0.016, segments=6)
    add_box_to_bm(bm, (-0.19, 0.16, z_center - 0.02), (0.19, 0.21, z_center + 0.02), bevel=0.003)
    add_box_to_bm(bm, (-0.27, 0.325, z_center - 0.13), (0.27, 0.355, z_center + 0.13), bevel=0.005)
    for bx in (-0.21, 0.21):
        for bz in (z_center - 0.085, z_center + 0.085):
            add_cyl_to_bm(bm, (bx, 0.305, bz), (bx, 0.33, bz), 0.014, segments=6)
    return finalize_bmesh(name, bm, mat_frame)


build_mount("NeonSign_Mount_Top", 0.96)
build_mount("NeonSign_Mount_Bottom", -0.96)

cable_pts = [
    Vector((0.22, 0.00, 1.24)),
    Vector((0.22, 0.10, 1.24)),
    Vector((0.25, 0.21, 1.15)),
    Vector((0.27, 0.28, 0.95)),
    Vector((0.27, 0.35, 0.78)),
]
bm_cable = bmesh.new()
for i in range(len(cable_pts) - 1):
    add_cyl_to_bm(bm_cable, cable_pts[i], cable_pts[i + 1], 0.018, segments=8)
add_cyl_to_bm(bm_cable, (0.22, -0.01, 1.24), (0.22, 0.045, 1.24), 0.030, segments=8)
finalize_bmesh("NeonSign_PowerCable", bm_cable, mat_dark_metal)

bpy.context.view_layer.update()
bpy.data.libraries.write(str(BLEND_PATH), {scene}, fake_user=True)

# Export GLB with Text Objects temporarily converted to Meshes
depsgraph = bpy.context.evaluated_depsgraph_get()
temp_mesh_objs = []
orig_renames = []
for tobj in text_parts:
    eval_obj = tobj.evaluated_get(depsgraph)
    mesh_copy = bpy.data.meshes.new_from_object(eval_obj, preserve_all_data_layers=True, depsgraph=depsgraph)
    mesh_copy.transform(tobj.matrix_local)
    mesh_copy.update()
    orig_name = tobj.name
    tobj.name = orig_name + "_EditableTextBackup"
    orig_renames.append((tobj, orig_name))
    mobj = bpy.data.objects.new(orig_name, mesh_copy)
    sign_col.objects.link(mobj)
    mobj.matrix_world = Matrix.Identity(4)
    mobj.parent = root
    temp_mesh_objs.append(mobj)

bpy.context.view_layer.update()
export_meshes = mesh_parts + temp_mesh_objs
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in export_meshes + [root]:
    o.select_set(True)
bpy.context.view_layer.objects.active = root

bpy.ops.export_scene.gltf(
    filepath=str(GLB_PATH),
    export_format="GLB",
    use_selection=True,
    use_active_scene=True,
    export_yup=True,
    export_animations=False,
    export_lights=False,
    export_cameras=False,
    export_materials="EXPORT",
)

for mobj in temp_mesh_objs:
    mdata = mobj.data
    bpy.data.objects.remove(mobj, do_unlink=True)
    if mdata.users == 0:
        bpy.data.meshes.remove(mdata)
for tobj, orig_name in orig_renames:
    tobj.name = orig_name
