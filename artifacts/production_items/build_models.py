import bpy, math, json
from pathlib import Path
from mathutils import Vector
base = Path(__file__).resolve().parents[2]
scene = bpy.data.scenes.new('Production_Items')
bpy.context.window.scene = scene
scene.unit_settings.system = 'METRIC'
def material(name, color, metal=0.0, rough=0.45, glow=0.0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=rough
    if glow:
        p.inputs['Emission Color'].default_value=(*color,1)
        p.inputs['Emission Strength'].default_value=glow
    return m
blue=material('Item_Cobalt_Blue',(0.018,0.23,0.64),0.25)
dark=material('Item_Graphite',(0.038,0.047,0.062),0.15)
steel=material('Item_Terminal_Steel',(0.40,0.50,0.57),0.65,0.32)
cyan=material('Item_Blue_Indicator',(0.015,0.42,0.85),0.15,0.35,0.35)
parts=[]
def finish(o,name,mat,bevel):
    o.name=name; o.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if bevel:
        m=o.modifiers.new('Edge chamfer','BEVEL'); m.width=bevel; m.segments=1
        bpy.ops.object.modifier_apply(modifier=m.name)
    parts.append(o)
    return o
def cylinder(name,radius,depth,z,mat,bevel=0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=12,radius=radius,depth=depth,location=(0,0,z))
    return finish(bpy.context.object,name,mat,bevel)
def box(name,size,loc,mat,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object; o.dimensions=size
    return finish(o,name,mat,bevel)
def export(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]
    bpy.ops.object.join()
    o=bpy.context.object; o.name=name
    scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    target=base/'assets/models/items'/ (name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(target),export_format='GLB',use_selection=True,use_active_scene=True,export_yup=True)
    o.data.calc_loop_triangles()
    bounds=[[round(min(v.co[i] for v in o.data.vertices),5),round(max(v.co[i] for v in o.data.vertices),5)] for i in range(3)]
    parts.clear()
    return o,{'triangles':len(o.data.loop_triangles),'blender_bounds':bounds,'origin':'bottom center','file':str(target.relative_to(base))}
cylinder('Cell blue sleeve',.105,.29,.165,blue,.007)
cylinder('Cell bottom rim',.107,.022,.011,dark,.003)
cylinder('Cell top rim',.107,.02,.31,dark,.003)
cylinder('Cell metal cap',.092,.012,.326,steel,.002)
cylinder('Cell positive terminal',.042,.018,.341,steel,.002)
box('Cell polarity bar',(.047,.006,.009),(0,-.106,.262),cyan,.001)
cell,cell_report=export('BatteryCell')
box('Pack enclosure',(.32,.24,.19),(0,0,.095),dark,.015)
box('Pack top plate',(.282,.204,.015),(0,0,.195),dark,.006)
for x in [-.108,.108]:
    box('Pack blue strap',(.022,.242,.16),(x,0,.095),blue,.003)
    box('Pack top strap',(.022,.214,.009),(x,0,.205),blue,.002)
for x in [-.052,.052]:
    box('Pack terminal',(.04,.045,.017),(x,.055,.212),steel,.003)
box('Pack status light',(.078,.006,.018),(0,-.121,.13),cyan,.002)
pack,pack_report=export('BatteryPack')
out=base/'artifacts/production_items'; out.mkdir(parents=True,exist_ok=True)
report={'BatteryCell':cell_report,'BatteryPack':pack_report,'belt_surface_y':.5575,'item_base_y':.5625,'note':'Blender Z-up exported to Godot Y-up; one mesh per item, no textures, lights or collisions.'}
(out/'model_report.json').write_text(json.dumps(report,indent=2)+'\n')
# Save only the new authoring scene; existing user scenes are untouched.
bpy.data.libraries.write(str(out/'ProductionItems.blend'),{scene},fake_user=True)
result=report

