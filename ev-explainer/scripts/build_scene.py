import bpy, math, os, json
from mathutils import Vector

OUT = os.environ.get("EV_OUTPUT_DIR", os.path.abspath("output"))
FRAMES = os.path.join(OUT, "frames")
os.makedirs(FRAMES, exist_ok=True)
os.makedirs(OUT, exist_ok=True)

# Reset the scene so this production remains self-contained.
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
    for block in list(datablocks):
        if block.users == 0:
            datablocks.remove(block)

def material(name, color, metallic=0.0, roughness=0.35, emission=None, emission_strength=0.0, transmission=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (*color, 1)
    bs.inputs["Metallic"].default_value = metallic
    bs.inputs["Roughness"].default_value = roughness
    if "Transmission" in bs.inputs:
        bs.inputs["Transmission"].default_value = transmission
    if emission:
        key = "Emission Color" if "Emission Color" in bs.inputs else "Emission"
        bs.inputs[key].default_value = (*emission, 1)
        bs.inputs["Emission Strength"].default_value = emission_strength
    return m

MAT = {
    "body": material("EkoMotion | Ceramic Graphite", (0.035,0.055,0.075), .78, .22),
    "glass": material("EkoMotion | Smart Glass", (.025,.12,.17), .38, .12, transmission=.20),
    "rubber": material("Tyre | Satin Rubber", (.012,.016,.020), .05, .8),
    "alloy": material("Machined Aluminium", (.40,.47,.53), .88, .24),
    "dark": material("Powertrain | Graphite Steel", (.055,.075,.09), .72, .29),
    "copper": material("Motor | Copper Windings", (.72,.26,.075), .78, .28),
    "magnet": material("Rotor | Permanent Magnets", (.12,.30,.62), .55, .24),
    "battery": material("Battery | Anodised Cell Casing", (.12,.18,.22), .62, .27),
    "accent": material("EkoMotion | Nigerian Teal Accent", (.03,.48,.48), .45, .24),
    "light": material("LED | Cool White", (.72,.88,1.0), .12, .18, (0.65,.85,1.0), 4.5),
    "red": material("Rear LED | Signal Red", (.55,.015,.025), .18, .2, (1,.015,.02), 3.0),
    "energy": material("Energy Flow | Electric Cyan", (.02,.5,.9), .1, .22, (.01,.42,1.0), 3.2),
    "regen": material("Recovered Energy | Green", (.08,.55,.24), .12, .22, (.04,.9,.23), 3.0),
    "amber": material("Mechanical Torque | Amber", (.9,.35,.035), .38, .25, (1,.23,.015), 2.2),
    "ground": material("Studio Floor | Charcoal", (.025,.035,.048), .32, .48),
    "brake": material("Brake Disc | Brushed Steel", (.28,.32,.36), .82, .34),
}

def assign(obj, mat):
    if mat:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    obj["asset_type"] = "EV explainer component"
    return obj

def bevel(obj, width=.04, segments=4):
    mod = obj.modifiers.new("Manufactured edge radii", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    try:
        obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    except Exception:
        pass
    return obj

def cube(name, loc, dims, mat, radius=.03):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(o, mat)
    if radius:
        bevel(o, min(radius, min(dims)*.22), 5)
    return o

def cylinder(name, loc, radius, depth, mat, axis="Z", vertices=48):
    rot = (0,0,0) if axis=="Z" else ((0,math.pi/2,0) if axis=="X" else (math.pi/2,0,0))
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    assign(o, mat)
    bevel(o, .012, 3)
    return o

def torus(name, loc, major, minor, mat, axis="X"):
    rot = (0,math.pi/2,0) if axis=="X" else (0,0,0)
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=56, minor_segments=12, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    assign(o, mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def parent_keep_world(child, parent):
    world = child.matrix_world.copy()
    child.parent = parent
    child.matrix_world = world

def poly_panel(name, verts, mat, solid=.012):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], [tuple(range(len(verts)))])
    mesh.materials.append(mat)
    mesh.update()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(o)
    if solid:
        s=o.modifiers.new("Panel thickness", "SOLIDIFY")
        s.thickness=solid
        b=o.modifiers.new("Soft panel edges", "BEVEL")
        b.width=.01
        b.segments=2
    return o

def gear(name, center, radius, depth, teeth, mat, axis="X"):
    # Gear body plus individually modelled involute-like tooth blocks.
    body = cylinder(name + "_Core", center, radius*.88, depth, mat, axis=axis, vertices=64)
    parts=[body]
    for i in range(teeth):
        a = 2*math.pi*i/teeth
        if axis=="X":
            y=center[1]+math.cos(a)*radius
            z=center[2]+math.sin(a)*radius
            t=cube(name+"_Tooth_%02d"%i,(center[0],y,z),(depth*.96,radius*.30,radius*.23),mat,.012)
            t.rotation_euler[0]=a
        else:
            t=cube(name+"_Tooth_%02d"%i,center,(radius*.25,radius*.25,depth*.25),mat,.01)
        parts.append(t)
    pivot=bpy.data.objects.new(name+"_Rotation",None)
    bpy.context.collection.objects.link(pivot)
    pivot.location=center
    for p in parts: parent_keep_world(p,pivot)
    return pivot

def scaled_frame(frame):
    return 1 if frame == 1 else frame * 2

def animate_rotation(obj, start, end, turns, axis=0):
    # Blender 5 uses layered Actions; keyframe_insert is version-safe here.
    start, end = scaled_frame(start), scaled_frame(end)
    obj.rotation_euler[axis]=0
    obj.keyframe_insert(data_path="rotation_euler", index=axis, frame=start)
    obj.rotation_euler[axis]=turns*2*math.pi
    obj.keyframe_insert(data_path="rotation_euler", index=axis, frame=end)

def emissive_path(name, pts, mat, radius=.018):
    cu=bpy.data.curves.new(name,"CURVE")
    cu.dimensions="3D"
    cu.bevel_depth=radius
    cu.bevel_resolution=4
    sp=cu.splines.new("POLY")
    sp.points.add(len(pts)-1)
    for p,co in zip(sp.points,pts):
        p.co=(co[0],co[1],co[2],1)
    ob=bpy.data.objects.new(name,cu)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob

# Vehicle body: low, long, premium electric-sedan proportions.
body = cube("EV_CarBody_MainShell",(0,0,.82),(1.92,4.72,.68),MAT["body"],.22)
body["spec_length_m"]=4.72
body["spec_width_m"]=1.92
body["spec_height_m"]=.68
undertray=cube("EV_Undertray",(0,0,.46),(1.70,3.75,.12),MAT["dark"],.07)
bonnet=cube("EV_Bonnet",(0,-1.63,1.03),(1.73,1.18,.10),MAT["body"],.10)
trunk=cube("EV_RearDeck",(0,1.72,1.02),(1.74,.76,.10),MAT["body"],.08)
cabin=cube("EV_Glasshouse_Roof",(0,.12,1.40),(1.62,2.12,.62),MAT["body"],.24)
roof=cube("EV_Panoramic_SmartGlass_Roof",(0,.12,1.72),(1.38,1.50,.035),MAT["glass"],.08)
windshield=poly_panel("EV_Windshield",[
    (-.72,-1.16,1.13),(.72,-1.16,1.13),(.65,-.63,1.68),(-.65,-.63,1.68)],MAT["glass"])
rear_glass=poly_panel("EV_Rear_Glass",[
    (-.65,.68,1.68),(.65,.68,1.68),(.72,1.24,1.12),(-.72,1.24,1.12)],MAT["glass"])
side_glass=[]
for side in (-1,1):
    x=side*.815
    side_glass.append(poly_panel("EV_SideSmartGlass_L" if side<0 else "EV_SideSmartGlass_R",[
        (x,-.96,1.16),(x,-.50,1.63),(x,.12,1.63),(x,.18,1.17)],MAT["glass"]))
    side_glass.append(poly_panel("EV_RearSideGlass_L" if side<0 else "EV_RearSideGlass_R",[
        (x,.28,1.17),(x,.32,1.63),(x,.61,1.63),(x,1.12,1.15)],MAT["glass"]))
# Door breaks, handles, accent belt line.
for side in (-1,1):
    x=side*.965
    for y in (-.38,.62):
        cube("EV_FlushDoorHandle",(x,y,1.02),(.028,.22,.035),MAT["alloy"],.016)
    cube("EV_LowerSill",(side*.89,0,.53),(.075,3.15,.12),MAT["accent"],.035)
    emissive_path("EV_BeltlineAccent_"+str(side),[(side*.965,-1.55,1.10),(side*.975,-.5,1.12),(side*.975,.85,1.11),(side*.94,1.82,1.06)],MAT["accent"],.009)
# Front and rear lighting strips.
cube("EV_FrontLightbar",(0,-2.365,.92),(1.18,.025,.055),MAT["light"],.022)
for x in (-.58,.58):
    cube("EV_FrontLampPod",(x,-2.34,.92),(.22,.06,.10),MAT["light"],.035)
cube("EV_RearLightbar",(0,2.365,.92),(1.24,.025,.055),MAT["red"],.022)
# Wheels and brake packs.
wheel_pivots=[]
wheel_specs=[("FL",-.94,-1.46),("FR",.94,-1.46),("RL",-.94,1.46),("RR",.94,1.46)]
for label,x,y in wheel_specs:
    z=.395
    pivot=bpy.data.objects.new("EV_WheelPivot_"+label,None)
    bpy.context.collection.objects.link(pivot)
    pivot.location=(x,y,z)
    tyre=torus("EV_Tyre_"+label,(x,y,z),.285,.105,MAT["rubber"])
    rim=cylinder("EV_AlloyRim_"+label,(x,y,z),.235,.105,MAT["alloy"],"X")
    hub=cylinder("EV_Hub_"+label,(x+(.065 if x>0 else -.065),y,z),.09,.12,MAT["dark"],"X")
    brake=cylinder("EV_BrakeDisc_"+label,(x,y,z),.205,.045,MAT["brake"],"X")
    caliper=cube("EV_BrakeCaliper_"+label,(x,y-.12,z+.12),(.10,.11,.22),MAT["amber"],.03)
    for obj in (tyre,rim,hub,brake,caliper):
        parent_keep_world(obj,pivot)
    # 10 split spokes around the wheel face.
    for j in range(10):
        a=2*math.pi*j/10
        sp=cube("EV_Spoke_"+label+"_%02d"%j,(x,y+math.cos(a)*.145,z+math.sin(a)*.145),(.12,.045,.16),MAT["alloy"],.018)
        sp.rotation_euler[0]=a
        parent_keep_world(sp,pivot)
    wheel_pivots.append(pivot)
# Chassis rails and structural cross members.
for side in (-1,1):
    cube("EV_ChassisRail_"+str(side),(side*.67,0,.48),(.10,3.65,.16),MAT["dark"],.035)
for y in (-1.45,0,1.45):
    cube("EV_ChassisCrossmember_"+str(y),(0,y,.48),(1.45,.12,.15),MAT["alloy"],.035)

# Traction battery pack under the floor, built from 12 modules.
battery=cube("EV_TractionBattery_Pack",(0,.05,.70),(1.34,2.45,.23),MAT["battery"],.09)
battery["energy_storage"]="Lithium-ion traction battery"
battery["position"]="under floor"
for row in range(2):
    for col in range(6):
        x=-.48+col*.192
        y=-.87+row*.92
        cell=cube("EV_BatteryModule_R%d_C%d"%(row,col),(x,y,.745),(.16,.78,.065),MAT["alloy"],.025)
        cube("EV_BatteryTerminal_R%d_C%d"%(row,col),(x,y,.785),(.07,.12,.018),MAT["accent"],.006)
# High-voltage busbars.
for x in (-.58,.58):
    cube("EV_BatteryBusbar_"+str(x),(x,.04,.80),(.035,1.9,.025),MAT["copper"],.008)

# Inverter: DC input and three-phase motor output.
inverter=cube("EV_Inverter_Housing",(0,-1.21,.65),(.68,.55,.22),MAT["alloy"],.07)
inverter["function"]="DC to controlled three-phase AC"
cube("EV_Inverter_Cover",(0,-1.21,.78),(.58,.45,.035),MAT["dark"],.025)
for i,col in enumerate((-.18,0,.18)):
    cyl=cylinder("EV_Inverter_PhaseTerminal_"+str(i),(col,-1.48,.69),.035,.10,MAT["copper"],"Z",24)
for i in range(3):
    cube("EV_Inverter_CoolingFin_"+str(i),(0,-1.06+i*.13,.80),(.46,.035,.025),MAT["accent"],.008)

# PMSM drive motor: housing, stationary stator, copper windings and magnet rotor.
motor_center=(0,-.82,.63)
motor_case=cylinder("EV_PMSM_MotorHousing",motor_center,.34,.50,MAT["dark"],"X")
motor_case["motor_architecture"]="Permanent-magnet synchronous motor (illustrative common design)"
stator=cylinder("EV_PMSM_StatorCore",motor_center,.275,.46,MAT["alloy"],"X")
stator["motion"]="stationary"
for i in range(12):
    a=2*math.pi*i/12
    yy=motor_center[1]+math.cos(a)*.235
    zz=motor_center[2]+math.sin(a)*.235
    coil=cube("EV_PMSM_CopperWinding_%02d"%i,(0,yy,zz),(.44,.10,.075),MAT["copper"],.025)
    coil.rotation_euler[0]=a
rotor_pivot=bpy.data.objects.new("EV_PMSM_Rotor_RotatingAssembly",None)
bpy.context.collection.objects.link(rotor_pivot)
rotor_pivot.location=motor_center
rotor=cylinder("EV_PMSM_Rotor_Core",motor_center,.158,.49,MAT["magnet"],"X")
parent_keep_world(rotor,rotor_pivot)
for i in range(8):
    a=2*math.pi*i/8
    yy=motor_center[1]+math.cos(a)*.17
    zz=motor_center[2]+math.sin(a)*.17
    mag=cube("EV_PMSM_PermanentMagnet_%02d"%i,(0,yy,zz),(.40,.055,.045),MAT["magnet"],.01)
    mag.rotation_euler[0]=a
    parent_keep_world(mag,rotor_pivot)
shaft=cylinder("EV_Motor_OutputShaft",(0,-.82,.63),.055,.95,MAT["alloy"],"X")
shaft["rotates_with"]="PMSM rotor"
parent_keep_world(shaft,rotor_pivot)

# Reduction gear set, 3:1 illustrative speed reduction.
input_gear=gear("EV_Reduction_InputPinion",(0,-1.04,.63),.14,.10,12,MAT["alloy"])
output_gear=gear("EV_Reduction_OutputGear",(0,-.58,.63),.33,.12,36,MAT["alloy"])
# Differential and half-shafts.
diff_case=cylinder("EV_Differential_Case",(0,-1.46,.42),.25,.38,MAT["dark"],"X")
diff_ring=torus("EV_Differential_Ring",(0,-1.46,.42),.24,.028,MAT["alloy"],"X")
for side in (-1,1):
    axle=cylinder("EV_DriveHalfshaft_"+str(side),(side*.49,-1.46,.42),.045,.78,MAT["alloy"],"X")
    axle["connects"]="differential to wheel hub"
    sidegear=cylinder("EV_Differential_SideGear_"+str(side),(side*.14,-1.46,.42),.11,.08,MAT["copper"],"X",32)
# Drive prop shaft from reduction output to differential.
prop=cylinder("EV_Differential_InputShaft",(0,-1.18,.50),.045,.75,MAT["alloy"],"Y")
# Suspension arms and damper units.
for label,x,y in wheel_specs:
    arm=cube("EV_SuspensionArm_"+label,(x*.70,y,.36),(.34,.10,.10),MAT["alloy"],.035)
    damper=cylinder("EV_Damper_"+label,(x*.82,y,.53),.035,.36,MAT["accent"],"Z",24)

# Tyre/road contact demonstration platform.
road=cube("EV_StudioRoad",(0,0,-.085),(14,18,.18),MAT["ground"],.02)
road["surface"]="road contact demonstration"
for x in (-.94,.94):
    emissive_path("EV_RoadContactMarker_"+str(x),[(x,-2.2,.005),(x,2.2,.005)],MAT["accent"],.006)

# Energy flow traces: cyan while driving; green path reversed for regeneration.
drive_pts=[(0,.05,.84),(0,-.42,.84),(0,-.88,.88),(0,-1.19,.88)]
drive_path=emissive_path("EV_EnergyFlow_Drive_DC_to_AC",drive_pts,MAT["energy"],.022)
regen_path=emissive_path("EV_EnergyFlow_Regeneration_Return",list(reversed(drive_pts)),MAT["regen"],.024)
# Phase conductors from inverter to motor.
for i,x in enumerate((-.15,0,.15)):
    emissive_path("EV_ThreePhase_UVW_"+str(i),[(x,-1.45,.85),(x,-1.25,.86),(x,-1.05,.86),(x,-.95,.86)],MAT["amber"],.012)

# Studio environment.
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-.20))
floor=bpy.context.object
floor.name="StudioFloor"
assign(floor,MAT["ground"])
world=bpy.data.worlds.new("EkoMotion Studio World") if not bpy.data.worlds else bpy.data.worlds[0]
bpy.context.scene.world=world
world.use_nodes=True
world.node_tree.nodes["Background"].inputs[0].default_value=(.012,.021,.032,1)
world.node_tree.nodes["Background"].inputs[1].default_value=.34

def area_light(name,loc,power,color,size,target):
    data=bpy.data.lights.new(name,"AREA")
    data.energy=power
    data.color=color
    data.shape="DISK"
    data.size=size
    o=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(o)
    o.location=loc
    o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler()
    return o

area_light("Studio_Key",(4,-5,7),1700,(.72,.84,1),5,(0,0,.8))
area_light("Studio_Fill",(-5,-1,4),1250,(.12,.62,.72),4,(0,0,.8))
area_light("Studio_Rim",(1,5,6),2100,(1,.43,.20),3,(0,0,.8))
area_light("Powertrain_Top",(0,-1,4),800,(.5,.75,1),2,(0,-.7,.5))

# Camera follows an 8-beat explainer: exterior, battery, inverter, motor, gears, tyre, regen, payoff.
cam_data=bpy.data.cameras.new("EV_Explainer_Camera")
cam=bpy.data.objects.new("EV_Explainer_Camera",cam_data)
bpy.context.collection.objects.link(cam)
cam_data.lens=48
cam_data.sensor_width=36
target=bpy.data.objects.new("EV_Camera_Target",None)
bpy.context.collection.objects.link(target)
track=cam.constraints.new("TRACK_TO")
track.target=target
track.track_axis="TRACK_NEGATIVE_Z"
track.up_axis="UP_Y"
bpy.context.scene.camera=cam
shots=[
 (1,(6,-7,3.1),(0,-.05,.85)),
 (39,(4,-6,2.5),(0,-.1,.85)),
 (40,(2.7,-2.8,3.2),(0,.05,.61)),
 (87,(2.4,-2.8,2.25),(0,.05,.60)),
 (88,(2.0,-3.0,1.65),(0,-1.20,.67)),
 (114,(1.4,-2.8,1.4),(0,-1.20,.67)),
 (115,(2.1,-2.7,1.45),(0,-.82,.64)),
 (174,(1.7,-2.55,1.15),(0,-.82,.64)),
 (175,(2.5,-2.25,1.20),(0,-.68,.63)),
 (258,(2.4,-2.0,1.00),(0,-.68,.63)),
 (259,(4.5,-3.5,1.55),(.93,-1.46,.40)),
 (297,(4.0,-3.3,1.35),(.93,-1.46,.40)),
 (298,(3.0,-2.5,1.4),(0,-.85,.63)),
 (363,(4.5,-5.5,2.6),(0,0,.80)),
 (364,(6,-7,3.1),(0,0,.85)),
 (390,(7,-8,3.5),(0,0,.85)),
]
for fr,loc,look in shots:
    fr=scaled_frame(fr)
    cam.location=loc; cam.keyframe_insert(data_path="location",frame=fr)
    target.location=look; target.keyframe_insert(data_path="location",frame=fr)
# Keep Blender 5's native interpolation; no deprecated Action.fcurves access.

# Cutaway reveal: exterior panels off during the mechanism explanation.
exterior=[body,bonnet,trunk,cabin,roof,windshield,rear_glass,*side_glass]
for ob in exterior:
    ob.hide_render=False; ob.keyframe_insert(data_path="hide_render",frame=1)
    ob.hide_render=True; ob.keyframe_insert(data_path="hide_render",frame=80)
    ob.hide_render=True; ob.keyframe_insert(data_path="hide_render",frame=726)
    ob.hide_render=False; ob.keyframe_insert(data_path="hide_render",frame=728)

# Motor, pinion, output gear and driven wheels visibly rotate.
animate_rotation(rotor_pivot,115,258,12,0)
animate_rotation(input_gear,175,258,9,0)
animate_rotation(output_gear,175,258,-3,0)
# Driven wheels turn with the road shot, then slow/reverse as the motor regenerates.
for p in wheel_pivots:
    p.rotation_euler[0]=0
    p.keyframe_insert(data_path="rotation_euler",index=0,frame=518)
    p.rotation_euler[0]=2*math.pi*1.0
    p.keyframe_insert(data_path="rotation_euler",index=0,frame=594)
    p.rotation_euler[0]=2*math.pi*0.4
    p.keyframe_insert(data_path="rotation_euler",index=0,frame=726)

# Energy-flow materials pulse between drive and regenerative sections.
def set_emission(mat, frames):
    bs=mat.node_tree.nodes.get("Principled BSDF")
    key="Emission Strength"
    for fr,val in frames:
        bs.inputs[key].default_value=val
        bs.inputs[key].keyframe_insert(data_path="default_value",frame=scaled_frame(fr))
set_emission(MAT["energy"],[(1,0),(40,3.5),(258,3.5),(298,0),(390,0)])
set_emission(MAT["regen"],[(1,0),(297,0),(298,3.5),(363,3.5),(364,0),(390,0)])
set_emission(MAT["amber"],[(1,0),(114,0),(115,2.7),(258,2.7),(259,0),(390,0)])

# A visible force arrow at the tyre contact shot.
force_arrow=cube("EV_RoadReaction_Arrow",(1.32,-1.46,.18),(.035,.60,.035),MAT["regen"],.01)
force_arrow.rotation_euler[2]=math.pi/2
arrow_tip=cube("EV_RoadReaction_ArrowTip",(1.62,-1.46,.18),(.04,.18,.12),MAT["regen"],.012)
arrow_tip.rotation_euler[2]=math.pi/4
for obj in (force_arrow,arrow_tip):
    obj.hide_render=True; obj.keyframe_insert(data_path="hide_render",frame=1)
    obj.hide_render=False; obj.keyframe_insert(data_path="hide_render",frame=518)
    obj.hide_render=False; obj.keyframe_insert(data_path="hide_render",frame=594)
    obj.hide_render=True; obj.keyframe_insert(data_path="hide_render",frame=596)

# Output configuration: low-resolution animated approval preview, not final render.
scene=bpy.context.scene
scene.frame_start=1
scene.frame_end=780
scene.frame_step=2
# Fast technical approval preview. The final cinematic pass uses EEVEE after approval.
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True
scene.display.shading.cavity_type = "BOTH"
scene.display.shading.cavity_ridge_factor = 1.2
scene.display.shading.cavity_valley_factor = 1.0
scene.display.shading.show_specular_highlight = True
scene.display.render_aa = "FXAA"
scene.render.resolution_x=480
scene.render.resolution_y=854
scene.render.resolution_percentage=50
scene.render.fps=12
scene.render.image_settings.file_format="PNG"
scene.render.image_settings.color_mode="RGBA"
scene.render.filepath=os.path.join(FRAMES,"ev_")
scene.render.film_transparent=False
scene.render.use_file_extension=True
scene.render.image_settings.color_depth="8"
scene.render.resolution_percentage=100
try:
    scene.eevee.taa_render_samples=4
except Exception:
    pass
scene.view_settings.view_transform="AgX"
scene.render.image_settings.compression=20
scene.render.use_motion_blur=False

# Save from the real MCP-created Blender scene.
scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,"EkoMotion_V1.blend"))
manifest={
 "project":"EkoMotion V1 | How Does an Electric Car Actually Move?",
 "blender_version":bpy.app.version_string,
 "preview":{"width":480,"height":854,"fps":12,"frames":780,"duration_seconds":65},
 "objects":[{"name":o.name,"type":o.type,"dimensions":[round(v,4) for v in o.dimensions],"location":[round(v,4) for v in o.location]} for o in bpy.context.scene.objects],
 "critical_components":["EV_CarBody_MainShell","EV_TractionBattery_Pack","EV_Inverter_Housing","EV_PMSM_MotorHousing","EV_PMSM_StatorCore","EV_PMSM_Rotor_RotatingAssembly","EV_Reduction_InputPinion_Rotation","EV_Reduction_OutputGear_Rotation","EV_Differential_Case","EV_DriveHalfshaft_-1","EV_DriveHalfshaft_1"]
}
with open(os.path.join(OUT,"scene_manifest.json"),"w") as f: json.dump(manifest,f,indent=2)
print("EV_SCENE_BUILD_OK",len(bpy.context.scene.objects),"objects")
print("SAVED",os.path.join(OUT,"EkoMotion_V1.blend"))
