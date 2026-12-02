"""Build an isolated low-poly crate scene through Blender MCP; export only the crate."""
import bpy
from pathlib import Path
from mathutils import Vector

ROOT = Path(r'C:\Personals\CodeBuddyProjects\Refactorio\refactorio-godot')
scene = bpy.data.scenes.new('IndustrialCrate_Asset')
bpy.context.window.scene = scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0
parts = []

def material(name, color, roughness=0.8):
    m = bpy.data.materials.new('IndustrialCrate_' + name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    bs = m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = (*color, 1)
    bs.inputs['Roughness'].default_value = roughness
    return m

body = material('OliveBody', (0.24, 0.225, 0.155))
lid = material('SandLid', (0.39, 0.36, 0.235))
inset = material('LidInset', (0.285, 0.27, 0.18))
black = material('Charcoal', (0.032, 0.034, 0.035))
yellow = material('SafetyYellow', (1.0, 0.61, 0.008), 0.65)

def box(name, loc, size, mat, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(mat)
    if bevel:
        mod = ob.modifiers.new('SingleSegmentChamfer', 'BEVEL')
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    parts.append(ob)
    return ob

box('Body', (0,0,0.325), (1.2,0.9,0.65), body, 0.045)
box('LidGasket', (0,0,0.658), (1.202,0.902,0.032), black, 0.035)
box('Lid', (0,0,0.745), (1.24,0.94,0.15), lid, 0.04)
box('LidTopInset', (0,0,0.819), (1.09,0.79,0.005), inset, 0.0015)
for x, side in [(-0.33,'Left'),(0.33,'Right')]:
    box('Strap_'+side+'_Top', (x,0,0.836), (0.16,0.955,0.032), black, 0.007)
    for y, end in [(-0.475,'Front'),(0.475,'Back')]:
        box('Strap_'+side+'_'+end, (x,y,0.726), (0.16,0.032,0.24), black, 0.006)

# Thin solid panel, with individually clipped, coplanar yellow polygons.
# No image textures, shaders, text, or decals needed in the GLB.
box('HazardPanel', (0,-0.453,0.30), (0.80,0.008,0.23), black)
def clip(poly, bound, keep_left):
    out=[]
    for a,b in zip(poly, poly[1:]+poly[:1]):
        ina = a[0] >= bound if keep_left else a[0] <= bound
        inb = b[0] >= bound if keep_left else b[0] <= bound
        if ina: out.append(a)
        if ina != inb:
            t=(bound-a[0])/(b[0]-a[0])
            out.append((bound,a[1]+t*(b[1]-a[1])))
    return out
verts=[]; faces=[]
for start in [-0.62,-0.34,-0.06,0.22]:
    poly=[(start,0.185),(start+0.14,0.185),(start+0.37,0.415),(start+0.23,0.415)]
    poly=clip(clip(poly,-0.4,True),0.4,False)
    if len(poly)>=3:
        n=len(verts); verts += [(x,-0.4575,z) for x,z in poly]
        faces.append(tuple(range(n,n+len(poly))))
mesh=bpy.data.meshes.new('HazardStripeGeometry')
mesh.from_pydata(verts,[],faces); mesh.update()
ob=bpy.data.objects.new('YellowHazardStripes',mesh)
scene.collection.objects.link(ob); ob.data.materials.append(yellow); parts.append(ob)

bpy.ops.object.select_all(action='DESELECT')
for ob in parts: ob.select_set(True)
bpy.context.view_layer.objects.active=parts[0]
bpy.ops.object.join()
crate=bpy.context.object
crate.name='IndustrialCrate'; crate.data.name='IndustrialCrateMesh'
scene.cursor.location=(0,0,0)
bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
bpy.context.view_layer.update()
crate['asset_description']='Low-poly industrial logistics crate; solid colors; bottom-center pivot'
crate['front_direction']='Blender -Y; glTF +Z'
export=ROOT/'assets/models/items/IndustrialCrate.glb'
bpy.ops.export_scene.gltf(filepath=str(export),export_format='GLB',use_selection=True,use_active_scene=True,export_yup=True,export_animations=False,export_cameras=False,export_lights=False,export_materials='EXPORT')
crate.data.calc_loop_triangles()
triangles=len(crate.data.loop_triangles)
# Save only this asset scene, without altering the user's existing scene/file.
bpy.data.libraries.write(str(ROOT/'artifacts/industrial_crate/IndustrialCrate.blend'), {scene}, fake_user=True)

# Preview stage is separate and is never selected/exported.
stage=bpy.data.scenes.new('IndustrialCrate_Preview')
bpy.context.window.scene=stage
stage.collection.objects.link(crate)
mat_floor=material('PreviewFloor',(0.055,0.058,0.065))
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-0.006))
bpy.context.object.data.materials.append(mat_floor)
cam_data=bpy.data.cameras.new('CratePreviewCamera'); cam=bpy.data.objects.new('CratePreviewCamera',cam_data)
stage.collection.objects.link(cam); cam.location=(1.55,-2.5,1.8)
cam.rotation_euler=(Vector((0,0,0.4))-cam.location).to_track_quat('-Z','Y').to_euler()
cam_data.type='ORTHO'; cam_data.ortho_scale=2.1; stage.camera=cam
for name,location,power,size in [('Key',(-3,-4,5),450,4),('Fill',(3,-1,3),120,3),('Rim',(0,3,4),250,3)]:
    light=bpy.data.lights.new('CratePreview'+name,'AREA'); light.energy=power; light.shape='DISK'; light.size=size
    obj=bpy.data.objects.new(light.name,light); stage.collection.objects.link(obj); obj.location=location
    obj.rotation_euler=(Vector((0,0,0.3))-obj.location).to_track_quat('-Z','Y').to_euler()
stage.world=bpy.data.worlds.new('CratePreviewWorld'); stage.world.use_nodes=True
stage.world.node_tree.nodes['Background'].inputs[0].default_value=(0.12,0.12,0.12,1)
stage.world.node_tree.nodes['Background'].inputs[1].default_value=0.4
stage.render.engine='CYCLES'; stage.cycles.samples=24
stage.render.resolution_x=900; stage.render.resolution_y=750; stage.render.resolution_percentage=100
stage.render.image_settings.file_format='PNG'
stage.render.filepath=str(ROOT/'artifacts/industrial_crate/IndustrialCrate_preview.png')
stage.view_settings.view_transform='AgX'
result={'export':str(export),'triangles':triangles,'materials':len(crate.data.materials),'origin':list(crate.location),'dimensions':list(crate.dimensions),'scenes_preserved':True}

