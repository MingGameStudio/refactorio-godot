"""Split the original crate without resculpting its exterior; add nested sleeves.
Run in background Blender. Original inputs are immutable backups, never outputs.
No animation tracks, Godot scripts, scene transforms or collision changes.
"""
import bpy
import json
import math
import hashlib
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'artifacts/industrial_crate/smart_crate'
BACKUP = OUT / 'backups/original'
TARGET = ROOT / 'assets/models/items'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(BACKUP / 'IndustrialCrate.blend'))
original = bpy.data.objects['IndustrialCrate']
original.name = 'OriginalCrate_SourceOnly'
mesh = original.data
source_materials = list(mesh.materials)
source_bounds = [[min((original.matrix_world @ v.co)[a] for v in mesh.vertices),
                  max((original.matrix_world @ v.co)[a] for v in mesh.vertices)] for a in range(3)]

scene = bpy.data.scenes.new('SmartCrate_Closed')
bpy.context.window.scene = scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

def empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    scene.collection.objects.link(obj)
    obj.parent = parent
    return obj

root = empty('IndustrialCrate')
root['front'] = 'Blender -Y / Godot +Z; transfer direction X'
root['godot_model_scale'] = 0.6
lid = empty('LidAssembly', root)
housing = empty('TelescopicHousing', root)
lower = empty('LowerSleeve', housing)
upper = empty('UpperSleeve', housing)
platform = empty('TransferPlatform', root)
UPPER_TRAVEL = 0.70
LOWER_TRAVEL = 0.28
# Existing welder slat upper face is Blender Z=0.5575, not the sprite center Y=0.76.
BELT_HEIGHT = 0.5575
DECK_Z = BELT_HEIGHT / 0.6 - UPPER_TRAVEL
for obj, travel in ((lid, UPPER_TRAVEL), (upper, UPPER_TRAVEL),
                    (lower, LOWER_TRAVEL), (platform, UPPER_TRAVEL)):
    obj['closed_translation'] = [0.0, 0.0, 0.0]
    obj['expanded_translation_blender'] = [0.0, 0.0, travel]
    obj['expanded_translation_godot'] = [0.0, travel, 0.0]

def mesh_obj(name, verts, faces, materials, indices=None, parent=None):
    data = bpy.data.meshes.new(name + 'Mesh')
    data.from_pydata(verts, [], faces)
    data.update()
    for mat in materials:
        data.materials.append(mat)
    if indices:
        for p, index in zip(data.polygons, indices):
            p.material_index = index
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.parent = parent
    return obj

# Original mesh comprises separate connected components. Preserve vertex positions,
# face topology and material assignments for the body exterior, lid and straps.
adj = {v.index: set() for v in mesh.vertices}
for edge in mesh.edges:
    a, b = edge.vertices
    adj[a].add(b)
    adj[b].add(a)
unseen = set(adj)
components = []
while unseen:
    group = set()
    todo = [unseen.pop()]
    while todo:
        v = todo.pop()
        group.add(v)
        for w in adj[v] & unseen:
            unseen.remove(w)
            todo.append(w)
    components.append(group)

def extract(name, groups, parent):
    ids = sorted(set().union(*groups))
    remap = {old: i for i, old in enumerate(ids)}
    faces = [p for p in mesh.polygons if p.vertices[0] in remap]
    return mesh_obj(name, [tuple(original.matrix_world @ mesh.vertices[i].co) for i in ids],
                    [[remap[i] for i in p.vertices] for p in faces], source_materials,
                    [p.material_index for p in faces], parent)

body_groups, lid_groups = [], []
for group in components:
    zmin = min(mesh.vertices[i].co.z for i in group)
    (lid_groups if zmin > 0.60 else body_groups).append(group)
body = extract('Body', body_groups, root)
lid_mesh = extract('LidAndStraps', lid_groups, lid)

# Hollow the originally solid body only through its hidden upper face. Existing
# exterior vertices and side/chamfer faces are preserved, including warning stripes.
import bmesh
bm = bmesh.new()
bm.from_mesh(body.data)
top = [f for f in bm.faces if all(abs(v.co.z - 0.65) < 1e-5 for v in f.verts)]
assert len(top) == 1, 'Expected one concealed body top face'
outer_loop = [v for v in top[0].verts]
assert len(outer_loop) == 4
bmesh.ops.delete(bm, geom=top, context='FACES_ONLY')
inside_top = [bm.verts.new((math.copysign(0.55, v.co.x), math.copysign(0.40, v.co.y), 0.65)) for v in outer_loop]
inside_bottom = [bm.verts.new((v.co.x, v.co.y, 0.065)) for v in inside_top]
for i in range(4):
    j = (i + 1) % 4
    bm.faces.new((outer_loop[i], outer_loop[j], inside_top[j], inside_top[i]))
    bm.faces.new((inside_top[i], inside_top[j], inside_bottom[j], inside_bottom[i]))
bm.faces.new(tuple(reversed(inside_bottom)))
bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
bm.to_mesh(body.data)
bm.free()
body['exterior_preserved'] = True

def material(name, color, roughness=0.7, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bs = mat.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = (*color, 1.0)
    bs.inputs['Roughness'].default_value = roughness
    if emission:
        bs.inputs['Emission Color'].default_value = (*color, 1.0)
        bs.inputs['Emission Strength'].default_value = emission
    return mat

dark = material('SmartCrate_OpaqueGraphite', (0.063, 0.069, 0.072))
edge = material('SmartCrate_PortEdge', (0.038, 0.043, 0.045))
roller_mat = material('SmartCrate_RollerSteel', (0.13, 0.19, 0.19), 0.52)
cyan = material('SmartCrate_CyanEmission', (0.005, 0.85, 0.91), 0.35, 3.5)
yellow = source_materials[4]

def box(name, location, size, mat, parent, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new('LowPolyChamfer', 'BEVEL')
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.parent = parent
    return obj

def octagon(w, d, cut):
    x, y = w / 2, d / 2
    return [(-x+cut,-y),(x-cut,-y),(x,-y+cut),(x,y-cut),
            (x-cut,y),(-x+cut,y),(-x,y-cut),(-x,-y+cut)]

def shell_band(name, w, d, z0, z1, parent, ports=False):
    thickness = 0.018
    outer = octagon(w, d, 0.025)
    inner = octagon(w-2*thickness, d-2*thickness, 0.014)
    verts, faces = [], []
    def quad(points):
        start = len(verts)
        verts.extend(points)
        faces.append(tuple(range(start, start+4)))
    for i in range(8):
        j = (i+1) % 8
        # X-facing long edges (right and left) contain rectangular material ports.
        if ports and i in (2, 6):
            x = outer[i][0]
            ix = inner[i][0]
            ymin, ymax = sorted((outer[i][1], outer[j][1]))
            iymin, iymax = sorted((inner[i][1], inner[j][1]))
            port_min, port_max = -0.29, 0.29
            bottom, top = DECK_Z, 0.545
            for xa, ya, yb in ((x,ymin,ymax),(ix,iymin,iymax)):
                quad([(xa,ya,z0),(xa,yb,z0),(xa,yb,bottom),(xa,ya,bottom)])
                quad([(xa,ya,top),(xa,yb,top),(xa,yb,z1),(xa,ya,z1)])
                for a,b in ((ya,port_min),(port_max,yb)):
                    quad([(xa,a,bottom),(xa,b,bottom),(xa,b,top),(xa,a,top)])
            for z in (bottom,top):
                quad([(x,port_min,z),(x,port_max,z),(ix,port_max,z),(ix,port_min,z)])
            for y in (port_min,port_max):
                quad([(x,y,bottom),(ix,y,bottom),(ix,y,top),(x,y,top)])
        else:
            for ring in (outer,inner):
                a,b = ring[i],ring[j]
                quad([(*a,z0),(*b,z0),(*b,z1),(*a,z1)])
        for z in (z0,z1):
            quad([(*outer[i],z),(*outer[j],z),(*inner[j],z),(*inner[i],z)])
    obj = mesh_obj(name,verts,faces,[dark],parent=parent)
    bm = bmesh.new();bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=0.00001)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(obj.data);bm.free()
    # Dark opaque surfaces viewed from inside the tunnel as well.
    dark.use_backface_culling = False
    return obj

shell_band('LowerSleeveShell',1.08,0.78,0.12,0.63,lower)
shell_band('UpperSleeveWithSidePorts',1.04,0.74,0.14,0.64,upper,True)
# Two small horizontal seams communicate nesting; no decorative machinery.
for side in (-1,1):
    box('UpperFrontLip' if side<0 else 'UpperBackLip',(0,side*0.371,0.615),
        (0.975,0.006,0.025),edge,upper,0.002)
box('FrontStatusLight',(0,-0.374,0.565),(0.23,0.008,0.014),cyan,upper,0.005)
for sign, label in ((-1,'Left'),(1,'Right')):
    box(label+'PortStatusLight',(sign*0.521,-0.313,0.41),(0.006,0.012,0.065),cyan,upper,0.003)
    box(label+'PortInnerLight',(sign*0.503,0,0.531),(0.01,0.40,0.012),cyan,upper,0.003)

# A short internal roller deck joins the two side openings, never beyond housing.
box('PlatformBase',(0,0,DECK_Z-0.091),(1.024,0.55,0.038),edge,platform,0.006)
for sign,label in ((-1,'Front'),(1,'Back')):
    box('Platform'+label+'Rail',(0,sign*0.267,DECK_Z-0.035),
        (1.024,0.034,0.07),yellow,platform,0.005)
for i in range(10):
    bpy.ops.mesh.primitive_cylinder_add(vertices=12,radius=0.049,depth=0.49,
        location=(-0.45+i*0.1,0,DECK_Z-0.049),rotation=(math.pi/2,0,0))
    roller = bpy.context.object
    roller.name = 'PlatformRoller_%02d' % (i+1)
    roller.data.materials.append(roller_mat)
    roller.parent = platform

def pose(expanded):
    for obj,travel in ((lid,UPPER_TRAVEL),(upper,UPPER_TRAVEL),(lower,LOWER_TRAVEL),(platform,UPPER_TRAVEL)):
        obj.location.z = travel if expanded else 0.0
    bpy.context.view_layer.update()

def bounds(objects):
    points = [o.matrix_world @ v.co for o in objects if o.type=='MESH' for v in o.data.vertices]
    return [[min(p[a] for p in points),max(p[a] for p in points)] for a in range(3)]

objects = [root]+list(root.children_recursive)
pose(False)
closed_bounds = bounds(objects)
assert all(abs(closed_bounds[a][b]-source_bounds[a][b])<1e-5 for a in range(3) for b in range(2))
assert len(lid_mesh.data.vertices)==sum(len(g) for g in lid_groups)
new_objects = list(lower.children_recursive)+list(upper.children_recursive)+list(platform.children_recursive)
retracted = bounds(new_objects)
assert retracted[2][0]>0.065 and retracted[2][1]<=0.642
assert retracted[0][0]>-0.55 and retracted[0][1]<0.55
assert retracted[1][0]>-0.40 and retracted[1][1]<0.40
pose(True)
assert abs((DECK_Z+platform.location.z)*0.6-BELT_HEIGHT)<1e-6
assert lower.location.z+0.63>upper.location.z+0.14
assert lower.location.z+0.63<DECK_Z+platform.location.z
opened_bounds = bounds(objects)
pose(False)

def export(path):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:obj.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,
        use_active_scene=True,
        export_yup=True,export_animations=False,export_cameras=False,export_lights=False,
        export_extras=True,export_materials='EXPORT')

export(OUT/'IndustrialCrate_Closed.glb')
pose(True)
export(OUT/'IndustrialCrate_Expanded.glb')
pose(False)
# Production asset is always closed; no animations are exported.
export(TARGET/'IndustrialCrate.glb')
bpy.data.libraries.write(str(TARGET/'IndustrialCrate.blend'),{scene},fake_user=True)

# Review scenes include lighting and cameras, separate from the actual asset.
review_scenes=[]
def review(name,expanded):
    global scene
    stage=bpy.data.scenes.new(name)
    bpy.context.window.scene=stage
    copies={}
    for obj in objects:
        copy=obj.copy()
        copy.name=obj.name+'_'+name
        stage.collection.objects.link(copy)
        copies[obj]=copy
    for obj,copy in copies.items():
        copy.parent=copies.get(obj.parent)
    for obj,travel in ((lid,UPPER_TRAVEL),(upper,UPPER_TRAVEL),(lower,LOWER_TRAVEL),(platform,UPPER_TRAVEL)):
        copies[obj].location.z=travel if expanded else 0.0
    floor=material(name+'_Floor',(0.045,0.05,0.06),0.85)
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-0.007))
    bpy.context.object.name='PreviewFloor_'+name
    bpy.context.object.data.materials.append(floor)
    cam_data=bpy.data.cameras.new(name+'_Camera')
    cam=bpy.data.objects.new(name+'_Camera',cam_data)
    stage.collection.objects.link(cam)
    cam.location=(2.45,-3.65,2.55)
    target=Vector((0,0,0.78 if expanded else 0.42))
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam_data.type='ORTHO';cam_data.ortho_scale=2.45 if expanded else 1.95;stage.camera=cam
    for label,pos,power,size in [('Key',(-3,-4,5),420,4),('Fill',(3,-1,3),180,3),('Rim',(1,3,4),280,3)]:
        data=bpy.data.lights.new(name+'_'+label,'AREA');data.energy=power;data.shape='DISK';data.size=size
        obj=bpy.data.objects.new(data.name,data);stage.collection.objects.link(obj);obj.location=pos
        obj.rotation_euler=(target-obj.location).to_track_quat('-Z','Y').to_euler()
    stage.world=bpy.data.worlds.new(name+'_World');stage.world.use_nodes=True
    stage.world.node_tree.nodes['Background'].inputs[0].default_value=(0.10,0.11,0.13,1)
    stage.world.node_tree.nodes['Background'].inputs[1].default_value=0.35
    stage.render.engine='CYCLES';stage.cycles.samples=48
    stage.cycles.use_denoising=True
    stage.render.resolution_x=1200;stage.render.resolution_y=1100;stage.render.resolution_percentage=100
    stage.render.image_settings.file_format='PNG'
    stage.view_settings.view_transform='AgX'
    stage.render.filepath=str(OUT/(name+'.png'))
    bpy.context.view_layer.update()
    review_scenes.append(stage)
    bpy.ops.render.render(write_still=True)

review('SmartCrate_Closed_Preview',False)
review('SmartCrate_Expanded_Preview',True)
bpy.data.libraries.write(str(OUT/'IndustrialCrate_Review.blend'),set(review_scenes),fake_user=True)
report={'closed_bounds':closed_bounds,'original_bounds':source_bounds,'expanded_bounds':opened_bounds,
        'closed_new_parts_bounds':retracted,'model_scale':0.6,'platform_top_world':BELT_HEIGHT,
        'lift_local':{'LidAssembly':UPPER_TRAVEL,'UpperSleeve':UPPER_TRAVEL,'LowerSleeve':LOWER_TRAVEL,'TransferPlatform':UPPER_TRAVEL},
        'meshes':sum(o.type=='MESH' for o in objects),'animation_tracks':0,
        'backup_sha256':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in BACKUP.iterdir() if p.is_file()},
        'original_materials':[{'name':m.name,'color':list(m.diffuse_color)} for m in source_materials]}
(OUT/'model_report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print('SMART_CRATE_COMPLETE',json.dumps(report))
