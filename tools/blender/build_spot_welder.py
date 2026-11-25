"""Repeatable low-poly asset build via Blender MCP. X right, -Y front, Z up.
Reference proportions estimated; total footprint includes belt interfaces.
Only this generator's tagged objects are replaced. No existing blend is overwritten.
"""
import bpy
import math
import json
import struct
from pathlib import Path
from mathutils import Vector, Matrix

PROJECT = Path(r"C:\Personals\CodeBuddyProjects\Refactorio\refactorio-godot")
OUT = PROJECT / "artifacts/spot_welder"
OWNER = "refactorio_spot_welder_v1"
OUT.mkdir(parents=True, exist_ok=True)
scene = next((s for s in bpy.data.scenes if s.get("generator") == OWNER), None)
if scene is None:
    scene = bpy.data.scenes.new("SpotWelder_Asset")
    scene["generator"] = OWNER
bpy.context.window.scene = scene
for o in list(bpy.data.objects):
    if o.get("generator") == OWNER:
        bpy.data.objects.remove(o, do_unlink=True)
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0

collections = {}
for name in ("Housing", "WeldingChamber", "ConveyorInterfaces", "ControlPanel", "Pipes", "SafetyDetails", "Preview"):
    c = next((c for c in scene.collection.children if c.get("role") == name), None)
    if c is None:
        c = bpy.data.collections.new("Welder_" + name)
        c["role"] = name
        scene.collection.children.link(c)
    collections[name] = c

def mat(name, color, metallic=0., roughness=.65, emission=0.):
    m = bpy.data.materials.get("Welder_" + name) or bpy.data.materials.new("Welder_" + name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1.)
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*color,1.)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = roughness
    p.inputs["Emission Color"].default_value = (*color,1.)
    p.inputs["Emission Strength"].default_value = emission
    return m

dark = mat("DarkSteel", (.075,.09,.12), .45)
light = mat("LightSteel", (.38,.43,.50), .45)
edge = mat("EdgeSteel", (.16,.19,.25), .5)
black = mat("RubberCharcoal", (.018,.024,.032))
yellow = mat("SafetyYellow", (.96,.53,.035), .15)
orange = mat("WeldOrange", (1.,.18,.008), .1, .4, 4.)
cyan = mat("ScreenCyan", (.015,.72,.85), .1, .4, 2.)
screen = mat("ScreenDark", (.008,.06,.075), .1)
red = mat("StopButton", (.7,.025,.015), .1)
copper = mat("ElectrodeCopper", (.65,.30,.08), .65)

root = bpy.data.objects.new("SpotWelder", None)
root["generator"] = OWNER
root["dimensions_m"] = "2.8 x 1.6 x 1.4; origin bottom centre"
scene.collection.objects.link(root)
parts = []

def finish(obj, name, material, collection, bevel=0.):
    obj.name = name
    obj.data.name = name + "_Mesh"
    obj["generator"] = OWNER
    for c in list(obj.users_collection): c.objects.unlink(obj)
    collections[collection].objects.link(obj)
    obj.data.materials.append(material)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel:
        modifier = obj.modifiers.new("LowPolyChamfer", "BEVEL")
        modifier.width, modifier.segments = bevel, 1
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    # Shared bottom-centre origins, identity transforms on every exported mesh.
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    if collection != "Preview":
        obj.parent = root
        parts.append(obj)
    return obj

def box(name, center, size, material=dark, group="Housing", bevel=.015):
    bpy.ops.mesh.primitive_cube_add(size=1., location=center)
    obj = bpy.context.object
    obj.dimensions = size
    return finish(obj, name, material, group, bevel)

def cylinder(name, a, b, radius, material, group="Pipes", vertices=10):
    a,b = Vector(a),Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=(b-a).length, location=(a+b)/2)
    obj = bpy.context.object
    obj.rotation_euler = (b-a).to_track_quat("Z","Y").to_euler()
    return finish(obj,name,material,group,.003)

def polygon(name, xz, y_front, thickness, material, group):
    # Front faces must point towards -Y, including concave chevron outlines.
    signed_area = sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(xz,xz[1:]+xz[:1]))
    if signed_area < 0:
        xz = list(reversed(xz))
    n = len(xz)
    verts = [(x,y,z) for y in (y_front,y_front+thickness) for x,z in xz]
    faces = [tuple(range(n)),tuple(reversed(range(n,2*n)))]
    faces += [(i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n)]
    mesh = bpy.data.meshes.new(name+"_Mesh")
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    obj = bpy.data.objects.new(name,mesh)
    collections[group].objects.link(obj)
    obj.data.materials.append(material)
    obj["generator"] = OWNER
    obj.parent = root
    parts.append(obj)
    return obj

# Solid chassis with an open welding cavity; no Boolean geometry.
box("Housing_Base", (0,.02,.13), (1.38,1.45,.20), dark, bevel=.04)
for x,label in [(-.55,"Left"),(.55,"Right")]:
    box("Foot_"+label,(x,-.45,.065),(.24,.48,.13),black,bevel=.025)
    box("FootRear_"+label,(x,.52,.065),(.24,.32,.13),black)
    box("Housing_"+label+"Pillar",(x,-.39,.67),(.23,.48,1.04),edge,bevel=.045)
    box("Housing_"+label+"Shoulder",(x,.03,1.14),(.25,1.22,.19),light,bevel=.045)
    box("Foot_"+label+"Indicator",(x,-.697,.11),(.14,.012,.025),orange,"SafetyDetails",.004)
box("Housing_BackPanel",(0,.60,.70),(1.12,.27,1.04),dark,bevel=.035)
box("Housing_Roof",(0,.05,1.18),(1.30,1.28,.20),edge,bevel=.065)
box("Housing_RoofServiceCover",(.08,.22,1.297),(.64,.64,.045),light,bevel=.015)
box("Housing_FrontHeader",(0,-.605,1.115),(.88,.12,.18),light,bevel=.025)
box("Header_LampSocket",(0,-.671,1.13),(.43,.025,.073),black,"SafetyDetails",.01)
box("Header_OrangeLamp",(0,-.687,1.13),(.36,.015,.038),orange,"SafetyDetails",.006)

box("Chamber_BackLiner",(0,.448,.73),(.86,.025,.70),black,"WeldingChamber",.005)
box("Chamber_WorkDeck",(0,-.06,.43),(.88,1.08,.10),edge,"WeldingChamber",.012)
for x in [-.33,.33]:
    box("Chamber_DeckRail_"+str(x),(x,-.06,.488),(.05,1.02,.025),light,"WeldingChamber",.005)
box("Chamber_WeldAnvil",(0,-.25,.52),(.34,.32,.08),copper,"WeldingChamber",.012)
box("Chamber_OrangeWeldZone",(0,-.25,.565),(.23,.22,.014),orange,"WeldingChamber",.005)
box("Head_UpperActuator",(0,-.21,.98),(.30,.32,.23),dark,"WeldingChamber",.03)
cylinder("Head_CopperChuck",(0,-.21,.79),(0,-.21,.90),.085,copper,"WeldingChamber")
cylinder("Head_Electrode",(0,-.21,.665),(0,-.21,.79),.027,light,"WeldingChamber")
cylinder("Head_GlowTip",(0,-.21,.645),(0,-.21,.68),.029,orange,"WeldingChamber")

# Front hazard plate: clipped diagonal black strips are actual separate meshes.
box("Guard_YellowPlate",(0,-.701,.335),(.87,.075,.31),yellow,"SafetyDetails",.015)
def clip(poly, boundary, keep_greater):
    out=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        ia = a[0]>=boundary if keep_greater else a[0]<=boundary
        ib = b[0]>=boundary if keep_greater else b[0]<=boundary
        if ia: out.append(a)
        if ia != ib:
            t=(boundary-a[0])/(b[0]-a[0])
            out.append((boundary,a[1]+t*(b[1]-a[1])))
    return out
for i in range(-3,5):
    x=i*.24
    poly=[(x,.205),(x+.105,.205),(x+.365,.465),(x+.26,.465)]
    poly=clip(clip(poly,-.405,True),.405,False)
    if len(poly)>=3: polygon(f"Guard_BlackStripe_{i+3:02d}",poly,-.743,.006,black,"SafetyDetails")
box("Guard_BottomRail",(0,-.754,.18),(.88,.055,.065),edge,"SafetyDetails",.01)
for x in [-.41,.41]:
    for z in [.235,.43]:
        cylinder(f"Guard_Bolt_{x}_{z}",(x,-.765,z),(x,-.744,z),.018,light,"SafetyDetails",8)

# The interfaces, including yellow endcaps, define the requested 2.8 m width.
for side,sign in [("Left",-1),("Right",1)]:
    cx=sign*1.015
    box(f"Belt_{side}_Frame",(cx,-.03,.445),(.75,.84,.14),edge,"ConveyorInterfaces",.018)
    box(f"Belt_{side}_Bed",(cx,-.03,.525),(.72,.69,.025),black,"ConveyorInterfaces",.004)
    for i in range(7):
        box(f"Belt_{side}_Slat_{i:02d}",(sign*(.69+i*.105),-.03,.545),(.085,.65,.025),dark,"ConveyorInterfaces",.003)
    for y in [-.44,.38]:
        box(f"Belt_{side}_SideRail_{y}",(cx,y,.52),(.75,.045,.08),light,"ConveyorInterfaces",.006)
    box(f"Belt_{side}_YellowEnd",(sign*1.37,-.03,.47),(.06,.85,.15),yellow,"ConveyorInterfaces",.008)
    box(f"Belt_{side}_Foot",(sign*1.20,.01,.20),(.19,.44,.40),dark,"ConveyorInterfaces",.014)
    box(f"Belt_{side}_Sole",(sign*1.20,.01,.035),(.24,.48,.07),black,"ConveyorInterfaces",.008)
    for k in range(2):
        x=sign*1.015+(k-.5)*.14
        polygon(f"Belt_{side}_FlowArrow_{k}",[(x-.035,.45),(x,.485),(x-.035,.52),(x-.012,.52),(x+.025,.485),(x-.012,.45)],-.465,.008,cyan,"ConveyorInterfaces")

# Right-hand console + semi-open output frame for clear conveyor visibility.
box("Console_Cabinet",(.80,-.5503,.69),(.32,.1593,.78),dark,"ControlPanel",.025)
box("Console_TopBeam",(.80,-.1203,1.14),(.32,1.0193,.16),dark,"ControlPanel",.028)
box("Console_RearPost",(.905,.3443,.76),(.11,.09,.64),dark,"ControlPanel",.014)
box("Console_FrontPanel",(.80,-.646,.82),(.31,.08,.76),light,"ControlPanel",.018)
box("Console_ScreenBezel",(.80,-.696,1.00),(.25,.035,.25),black,"ControlPanel",.014)
box("Console_CyanScreen",(.80,-.718,1.00),(.202,.012,.198),cyan,"ControlPanel",.006)
box("Console_ScreenInset",(.80,-.726,1.00),(.177,.008,.174),screen,"ControlPanel",.004)
for i,h in enumerate([.035,.065,.105,.075]):
    box(f"Console_ScreenBar_{i}",(.743+i*.036,-.733,.953+h/2),(.018,.005,h),cyan,"ControlPanel",.001)
box("Console_ScreenStatus",(.80,-.734,1.065),(.12,.005,.008),cyan,"ControlPanel",.001)
box("Console_StartButton",(.73,-.705,.79),(.075,.035,.07),yellow,"ControlPanel",.008)
cylinder("Console_RedStop",(.87,-.73,.79),(.87,-.69,.79),.043,red,"ControlPanel",12)
for i in range(3):
    box(f"Console_Vent_{i}",(.80,-.693,.46+i*.052),(.18,.015,.02),black,"ControlPanel",.002)
box("Console_TopCap",(.80,-.18,1.23),(.22,.33,.05),yellow,"ControlPanel",.01)

# Low-sided pipe segments, yellow couplings, rear service vents.
route=[(-.70,.55,.58),(-.70,.55,1.21),(-.64,.55,1.30),(-.18,.55,1.30)]
for i,(a,b) in enumerate(zip(route,route[1:])):
    cylinder(f"Pipe_Main_{i:02d}",a,b,.055,edge)
for z in [.72,1.12]:
    cylinder(f"Pipe_VerticalCoupling_{z}",(-.70,.55,z-.035),(-.70,.55,z+.035),.073,yellow)
cylinder("Pipe_RoofCoupling",(-.48,.55,1.30),(-.40,.55,1.30),.075,yellow)
box("Pipe_RoofMotor",(-.12,.46,1.35),(.25,.32,.10),dark,"Pipes",.025)
route2=[(.48,.77,.38),(.48,.77,1.12),(.29,.77,1.25)]
for i,(a,b) in enumerate(zip(route2,route2[1:])):
    cylinder(f"Pipe_BackReturn_{i}",a,b,.03,light)
for z in [.52,.94]:
    cylinder(f"Pipe_BackClamp_{z}",(.48,.77,z-.025),(.48,.77,z+.025),.041,yellow)
for i in range(5):
    box(f"Housing_RearVent_{i}",(-.08,.742,.60+i*.07),(.65,.025,.028),black,"SafetyDetails",.003)

# Export only the root and named asset meshes, excluding the preview setup.
bpy.context.view_layer.update()
all_y = [v.co.y for o in parts for v in o.data.vertices]
center_y = (min(all_y) + max(all_y)) * 0.5
for o in parts:
    o.data.transform(Matrix.Translation((0, -center_y, 0)))
bpy.context.view_layer.update()
pts=[o.matrix_world @ Vector(p) for o in parts for p in o.bound_box]
mins=[min(v[i] for v in pts) for i in range(3)]
maxs=[max(v[i] for v in pts) for i in range(3)]
assert abs(mins[2]) < .00001
assert all(abs(o.scale[i]-1)<.00001 for o in parts for i in range(3))
for o in bpy.context.view_layer.objects: o.select_set(False)
for o in parts+[root]: o.select_set(True)
bpy.context.view_layer.objects.active=root
glb=PROJECT / "assets/models/spot_welder.glb"
glb.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(glb),export_format="GLB",use_selection=True,use_active_scene=True,export_yup=True,export_animations=False,export_lights=False,export_cameras=False,export_materials="EXPORT")

# Studio preview, deliberately outside the exported asset.
groundmat=mat("PreviewGround",(.065,.08,.11))
box("Preview_Ground",(0,0,-.045),(200,200,.07),groundmat,"Preview",0)
def add_data(name,data,location):
    o=bpy.data.objects.new(name,data)
    o["generator"]=OWNER
    collections["Preview"].objects.link(o)
    o.location=location
    return o
cam=add_data("Preview_ThreeQuarter",bpy.data.cameras.new("WelderPreviewCamera"),(3.5,-5.0,3.0))
cam.rotation_euler=(Vector((0,0,.67))-cam.location).to_track_quat("-Z","Y").to_euler()
cam.data.type="ORTHO"
cam.data.ortho_scale=3.9
scene.camera=cam
for name,pos,energy,color,size in [("Key",(-3,-4,5),550,(1,.84,.67),4),("Fill",(4,-2,3),400,(.63,.79,1),3),("Rim",(1,3,4),650,(.74,.81,1),3)]:
    o=add_data("Preview_"+name,bpy.data.lights.new("Welder"+name,"AREA"),pos)
    o.data.energy,o.data.color,o.data.shape,o.data.size=energy,color,"DISK",size
    o.rotation_euler=(Vector((0,0,.6))-o.location).to_track_quat("-Z","Y").to_euler()
glow=add_data("Preview_WeldGlow",bpy.data.lights.new("WeldGlow","POINT"),(0,-.32,.67))
glow.data.energy=9
glow.data.color=(1,.22,.015)
glow.data.shadow_soft_size=.1
world=bpy.data.worlds.new("WelderStudioWorld")
world.use_nodes=True
world.node_tree.nodes["Background"].inputs["Color"].default_value=(.18,.22,.3,1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value=.35
scene.world=world
scene.render.engine="CYCLES"
scene.cycles.samples=48
scene.cycles.use_denoising=True
scene.render.resolution_x=1400
scene.render.resolution_y=1100
scene.render.resolution_percentage=100
scene.view_settings.view_transform="AgX"
scene.render.image_settings.file_format="PNG"
scene.render.filepath=str(OUT/"spot_welder_preview.png")
for screen_area in bpy.context.screen.areas:
    if screen_area.type=="VIEW_3D":
        screen_area.spaces.active.region_3d.view_perspective="CAMERA"
        screen_area.spaces.active.overlay.show_overlays=False
blend=OUT/"spot_welder.blend"
i=2
while blend.exists():
    blend=OUT/f"spot_welder_v{i:02d}.blend"
    i+=1
bpy.data.libraries.write(str(blend),{scene},fake_user=True)
report={"mesh_count":len(parts),"dimensions_m":[round(maxs[i]-mins[i],4) for i in range(3)],"bounds":[mins,maxs],"origin":[0,0,0],"collections":{name:len([o for o in c.objects if o in parts]) for name,c in collections.items() if name!="Preview"},"glb":str(glb),"blend":str(blend),"preview":scene.render.filepath,"note":"Static asset; emission materials included, studio lights excluded. Front is Blender -Y / glTF +Z."}
(OUT/"model_report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
bpy.ops.render.render(write_still=True)
result=report
