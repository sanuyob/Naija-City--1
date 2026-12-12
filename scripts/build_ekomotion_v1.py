"""Procedural EkoMotion V1 sedan and EV powertrain.
Run only inside Blender through the mcp-for-blender execute_blender_code tool.
All dimensions are metres; vehicle +Y is rear, -Y is front, +Z is up.
"""
import bpy, bmesh, math, os, json
from mathutils import Vector

OUT = os.environ.get("EKOMOTION_OUTPUT_DIR", os.path.abspath("artifacts"))
os.makedirs(OUT, exist_ok=True)
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
for col in list(bpy.data.collections):
    if col.name != "Collection":
        bpy.data.collections.remove(col)
root = bpy.data.collections.get("Collection")
root.name = "00_SCENE"
collections = {}
for name in ["01_VEHICLE_BODY","02_CHASSIS","03_BATTERY","04_INVERTER","05_PMSM_MOTOR","06_REDUCTION_DIFFERENTIAL","07_WHEELS_SUSPENSION","08_LIGHTS_DETAILS","09_STAGE_CAMERAS"]:
    c=bpy.data.collections.new(name); bpy.context.scene.collection.children.link(c); collections[name]=c

def move_to_collection(obj, name):
    for c in list(obj.users_collection): c.objects.unlink(obj)
    collections[name].objects.link(obj)
    return obj

def mat(name, color, metallic=0.0, rough=0.45, emission=None):
    m=bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color=(*color,1)
    m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*color,1)
    p.inputs["Metallic"].default_value=metallic
    p.inputs["Roughness"].default_value=rough
    if emission:
        key="Emission Color" if "Emission Color" in p.inputs else "Emission"
        if key in p.inputs:
            p.inputs[key].default_value=(*emission,1)
            p.inputs["Emission Strength"].default_value=1.5
    return m

PAINT=mat("EkoMotion | Deep Atlantic Graphite",(.035,.095,.14),.78,.23)
GLASS=mat("EkoMotion | Smoked Smart Glass",(.012,.035,.052),.32,.13)
TRIM=mat("EkoMotion | Satin Carbon",(.018,.023,.028),.18,.38)
ALLOY=mat("EkoMotion | Brushed Titanium",(.42,.48,.52),.82,.25)
DARK=mat("EkoMotion | Cast Alloy",(.075,.09,.10),.72,.31)
RUBBER=mat("EkoMotion | Tyre Rubber",(.012,.014,.016),.0,.78)
COPPER=mat("EkoMotion | Copper Windings",(.82,.28,.075),.72,.24)
MAGNET=mat("EkoMotion | Permanent Magnet",(.16,.25,.34),.72,.27)
BATTERY=mat("EkoMotion | Battery Cell",(.07,.20,.22),.4,.3)
CYAN=mat("EkoMotion | Electric Cyan",(.015,.46,.62),.35,.24,(.01,.48,.8))
AMBER=mat("EkoMotion | Torque Amber",(.88,.31,.035),.45,.27,(.9,.18,.01))
GREEN=mat("EkoMotion | Recovery Green",(.06,.48,.20),.3,.28,(.02,.5,.14))
WHITE=mat("EkoMotion | LED White",(.72,.88,1),.15,.2,(.65,.84,1))
RED=mat("EkoMotion | Rear LED",(.52,.018,.025),.35,.22,(.8,.01,.018))

def bevel(obj, width=.02, segments=3):
    if width>0:
        mod=obj.modifiers.new("Machined edge radii","BEVEL"); mod.width=width; mod.segments=segments
        mod2=obj.modifiers.new("Weighted corner normals","WEIGHTED_NORMAL")
        try: bpy.context.view_layer.objects.active=obj; bpy.ops.object.modifier_apply(modifier=mod.name); bpy.ops.object.modifier_apply(modifier=mod2.name)
        except Exception: pass
    return obj

def box(name, loc, dims, material, collection, radius=.02):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o=bpy.context.object; o.name=name; o.dimensions=dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material: o.data.materials.append(material)
    bevel(o,min(radius,min(dims)*.22),3)
    return move_to_collection(o,collection)

def cyl(name, loc, radius, depth, material, collection, rot=(0,math.pi/2,0), verts=64, edge=.008):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    o=bpy.context.object; o.name=name
    if material: o.data.materials.append(material)
    bevel(o,edge,3)
    for p in o.data.polygons: p.use_smooth=True
    return move_to_collection(o,collection)

def hollow_cyl_x(name, loc, outer_radius, inner_radius, depth, material, collection, segments=64):
    # Closed annular stator core: an actual clearance bore surrounds the rotor.
    cx,cy,cz=loc; verts=[]
    for x,r in [(cx-depth/2,outer_radius),(cx+depth/2,outer_radius),(cx-depth/2,inner_radius),(cx+depth/2,inner_radius)]:
        for i in range(segments):
            a=2*math.pi*i/segments
            verts.append((x,cy+r*math.cos(a),cz+r*math.sin(a)))
    faces=[]
    for i in range(segments):
        j=(i+1)%segments
        faces.append((i,j,segments+j,segments+i))
        faces.append((2*segments+i,3*segments+i,3*segments+j,2*segments+j))
        faces.append((i,2*segments+i,2*segments+j,j))
        faces.append((segments+i,segments+j,3*segments+j,3*segments+i))
    return mesh_obj(name,verts,faces,material,collection)

def torus(name, loc, major, minor, material, collection, rot=(0,math.pi/2,0)):
    bpy.ops.mesh.primitive_torus_add(major_segments=64, minor_segments=12, location=loc, major_radius=major, minor_radius=minor, rotation=rot)
    o=bpy.context.object; o.name=name; o.data.materials.append(material)
    for p in o.data.polygons: p.use_smooth=True
    return move_to_collection(o,collection)

def mesh_obj(name, verts, faces, material, collection):
    me=bpy.data.meshes.new(name+"_Mesh")
    me.from_pydata(verts,[],faces)
    # Consistent outward normals for all procedurally generated closed meshes.
    bm=bmesh.new()
    bm.from_mesh(me)
    if bm.faces:
        bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material)
    me.update()
    o=bpy.data.objects.new(name,me); collections[collection].objects.link(o)
    for p in me.polygons: p.use_smooth=True
    return o

def cross_section_body(name, sections, material, collection, segments=48):
    verts=[]; faces=[]
    for y,rx,cz,rz in sections:
        for i in range(segments):
            a=2*math.pi*i/segments
            verts.append((rx*math.cos(a),y,cz+rz*math.sin(a)))
    for s in range(len(sections)-1):
        for i in range(segments):
            a=s*segments+i; b=s*segments+(i+1)%segments
            c=(s+1)*segments+(i+1)%segments; d=(s+1)*segments+i
            faces.append((a,b,c,d))
    faces.append(tuple(range(segments-1,-1,-1)))
    faces.append(tuple((len(sections)-1)*segments+i for i in range(segments)))
    o=mesh_obj(name,verts,faces,material,collection)
    bevel(o,.012,2)
    return o

def polygon_panel(name, points, material, collection, thickness=.012):
    me=bpy.data.meshes.new(name+"_Mesh"); me.from_pydata(points,[],[tuple(range(len(points)))]); me.materials.append(material); me.update()
    o=bpy.data.objects.new(name,me); collections[collection].objects.link(o)
    sol=o.modifiers.new("Laminated panel thickness","SOLIDIFY"); sol.thickness=thickness
    return o

def rod_between(name, a, b, radius, material, collection):
    mid=(Vector(a)+Vector(b))/2; vec=Vector(b)-Vector(a)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=radius, depth=vec.length, location=mid)
    o=bpy.context.object; o.name=name; o.rotation_euler=vec.to_track_quat("Z","Y").to_euler()
    o.data.materials.append(material); bevel(o,.004,2)
    return move_to_collection(o,collection)

def parent_in_place(name, origin, members, collection):
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=origin)
    root=bpy.context.object; root.name=name; root.empty_display_size=.12
    move_to_collection(root,collection)
    for ob in members:
        world=ob.matrix_world.copy()
        ob.parent=root
        ob.matrix_world=world
    return root

# Main body: 4.92 m long, 1.96 m wide, premium fastback proportions.
BODY_SECTIONS=[
(-2.47,.79,.72,.22),(-2.32,.91,.75,.34),(-1.92,.97,.77,.37),
(-1.20,.97,.77,.37),(-.35,.96,.77,.37),(.65,.96,.77,.37),
(1.55,.94,.76,.36),(2.20,.88,.74,.33),(2.45,.72,.71,.25)]
body=cross_section_body("BODY_SHELL",BODY_SECTIONS,PAINT,"01_VEHICLE_BODY")
# Distinct fastback cabin: roof panel sits above the glass instead of hiding it inside
# a solid oval cabin volume.
roof=cross_section_body("CABIN_ROOF",[
(-.80,.52,1.61,.08),(-.63,.68,1.62,.12),(-.30,.75,1.63,.14),
(.30,.75,1.63,.14),(.63,.68,1.62,.12),(.80,.52,1.61,.08)],
PAINT,"01_VEHICLE_BODY")
# Smoked glazing sits just outside the body shoulder, with sloped A/C pillars.
for side,label in [(-1,"L"),(1,"R")]:
    x=side*.805
    polygon_panel("SIDE_SMART_GLASS_"+label,
        [(x,-1.14,1.13),(x,-.72,1.52),(x,.70,1.52),(x,1.13,1.13)],
        GLASS,"01_VEHICLE_BODY",.014)
    rod_between("A_PILLAR_"+label,(side*.79,-1.16,1.10),(side*.76,-.72,1.54),.035,TRIM,"01_VEHICLE_BODY")
    rod_between("B_PILLAR_"+label,(side*.82,-.02,1.12),(side*.82,-.02,1.54),.032,TRIM,"01_VEHICLE_BODY")
    rod_between("C_PILLAR_"+label,(side*.78,1.13,1.10),(side*.76,.70,1.54),.035,TRIM,"01_VEHICLE_BODY")
polygon_panel("WINDSCREEN",[
(-.73,-1.20,1.12),(.73,-1.20,1.12),(.69,-.73,1.54),(-.69,-.73,1.54)],GLASS,"01_VEHICLE_BODY",.018)
polygon_panel("REAR_SMART_GLASS",[
(-.69,.73,1.54),(.69,.73,1.54),(.73,1.20,1.12),(-.73,1.20,1.12)],GLASS,"01_VEHICLE_BODY",.018)
box("PANORAMIC_GLASS_ROOF",(0,-.01,1.763),(.70,.86,.012),GLASS,"01_VEHICLE_BODY",.08)
# Hood and rear deck remain integrated with the sculpted body shell; no raised plates.
box("FRONT_LOWER_AERO",(0,-2.34,.48),(1.55,.14,.12),TRIM,"01_VEHICLE_BODY",.04)
box("REAR_DIFFUSER",(0,2.29,.48),(1.55,.18,.13),TRIM,"01_VEHICLE_BODY",.035)
for side in [-1,1]:
    box("SIDE_ROCKER_"+str(side),(side*.91,0,.48),(.11,3.55,.11),TRIM,"01_VEHICLE_BODY",.035)
    box("DOOR_HANDLE_"+str(side),(side*.973,.03,.91),(.018,.34,.035),ALLOY,"08_LIGHTS_DETAILS",.012)
    for seam_y in [-.56,.78]:
        rod_between("DOOR_PANEL_SEAM_"+label+"_"+str(seam_y),(side*.978,seam_y,.57),(side*.978,seam_y,.98),.004,TRIM,"08_LIGHTS_DETAILS")
    rod_between("SIDE_MIRROR_STALK_"+str(side),(side*.76,-.88,1.43),(side*.96,-.88,1.38),.018,ALLOY,"08_LIGHTS_DETAILS")
    box("DIGITAL_SIDE_MIRROR_"+str(side),(side*1.005,-.88,1.39),(.10,.18,.08),GLASS,"08_LIGHTS_DETAILS",.035)
# Front and rear signature lighting.
for side in [-1,1]:
    box("FRONT_MATRIX_HEADLAMP_"+str(side),(side*.61,-2.405,.88),(.43,.055,.085),WHITE,"08_LIGHTS_DETAILS",.035)
    box("REAR_LED_BLADE_"+str(side),(side*.56,2.405,.89),(.62,.05,.055),RED,"08_LIGHTS_DETAILS",.025)
box("FRONT_LIGHTBAR",(0,-2.414,.82),(1.10,.028,.024),CYAN,"08_LIGHTS_DETAILS",.01)
box("REAR_LIGHTBAR",(0,2.414,.84),(1.12,.028,.026),RED,"08_LIGHTS_DETAILS",.01)
# Chassis frame and undertray.
box("CHASSIS_MAIN",(0,0,.43),(1.62,4.28,.18),DARK,"02_CHASSIS",.045)
for side in [-1,1]:
    box("CHASSIS_RAIL_"+str(side),(side*.70,0,.39),(.13,4.42,.20),ALLOY,"02_CHASSIS",.035)
for y in [-1.65,-.55,.65,1.55]:
    box("CROSSMEMBER_"+str(y),(0,y,.38),(1.48,.12,.14),DARK,"02_CHASSIS",.025)
# Battery: modular structural pack underneath cabin.
box("BATTERY_PACK",(0,-.12,.285),(1.31,2.28,.18),DARK,"03_BATTERY",.045)
box("BATTERY_COOLING_PLATE",(0,-.12,.385),(1.20,2.15,.035),ALLOY,"03_BATTERY",.012)
for row,y in enumerate([-0.86,-.35,.16,.67]):
    for col,x in enumerate([-.40,0,.40]):
        box("BATTERY_MODULE_%02d"%(row*3+col+1),(x,y,.465),(.34,.43,.115),BATTERY,"03_BATTERY",.018)
        box("CELL_BUS_LINK_%02d"%(row*3+col+1),(x,y,.526),(.22,.035,.012),COPPER,"03_BATTERY",.004)
# Inverter above the rear drive unit, with three visible phase busbars.
box("INVERTER_HOUSING",(.56,.85,.82),(.42,.56,.20),ALLOY,"04_INVERTER",.045)
box("INVERTER_LID",(.56,.85,.9325),(.38,.52,.025),DARK,"04_INVERTER",.018)
for i,(x,m) in enumerate([(.46,CYAN),(.56,AMBER),(.66,GREEN)]):
    rod_between("INVERTER_PHASE_BUSBAR_"+str(i+1),(x,.64,.95),(x,.93,.95),.014,m,"04_INVERTER")
for x in [.40,.72]:
    for y in [.64,1.06]:
        cyl("INVERTER_BOLT",(x,y,.955),.014,.010,ALLOY,"04_INVERTER",rot=(0,0,0),verts=16,edge=.002)
# Short HV cable runs connect the pack, inverter and motor without crossing
# the main gearbox envelope.
rod_between("HV_CABLE_BATTERY_TO_INVERTER",(.40,.67,.53),(.56,.58,.72),.028,CYAN,"04_INVERTER")
rod_between("HV_CABLE_INVERTER_TO_MOTOR",(.56,.60,.74),(.20,.40,.76),.024,CYAN,"04_INVERTER")
for x in [.43,.69]:
    for y in [.66,1.04]:
        rod_between("INVERTER_MOUNT_"+str(x)+"_"+str(y),(x,y,.52),(x,y,.72),.020,ALLOY,"04_INVERTER")

# PMSM motor: hollow stator, three-phase copper windings, permanent-magnet rotor and shaft.
# This package layout keeps the reduction gearbox aft of the motor with a clear interface.
motor_center=(0,.22,.70)
cyl("MOTOR_HOUSING",motor_center,.265,.60,DARK,"05_PMSM_MOTOR",edge=.025)
hollow_cyl_x("MOTOR_STATOR",motor_center,.205,.115,.49,ALLOY,"05_PMSM_MOTOR")
for i in range(12):
    a=2*math.pi*i/12
    y=motor_center[1]+.183*math.sin(a); z=motor_center[2]+.183*math.cos(a)
    torus("STATOR_COPPER_COIL_%02d"%(i+1),(0,y,z),.052,.012,COPPER,"05_PMSM_MOTOR",rot=(0,math.pi/2,0))
cyl("MOTOR_ROTOR",motor_center,.105,.48,MAGNET,"05_PMSM_MOTOR",edge=.008)
cyl("MOTOR_SHAFT",motor_center,.042,.91,ALLOY,"05_PMSM_MOTOR",edge=.005)
for i in range(8):
    a=2*math.pi*i/8
    y=motor_center[1]+.108*math.sin(a); z=motor_center[2]+.108*math.cos(a)
    o=box("ROTOR_PERMANENT_MAGNET_%02d"%(i+1),(0,y,z),(.31,.043,.026),MAGNET,"05_PMSM_MOTOR",.006)
    o.rotation_euler[0]=a
for x in [-.32,.32]:
    torus("MOTOR_END_BEARING_"+str(x),(x,motor_center[1],motor_center[2]),.115,.018,ALLOY,"05_PMSM_MOTOR")
rotor_members=[o for o in bpy.data.objects if o.name in {"MOTOR_ROTOR","MOTOR_SHAFT"} or o.name.startswith("ROTOR_PERMANENT_MAGNET_")]
rotor_assembly=parent_in_place("MOTOR_ROTOR_ASSEMBLY",motor_center,rotor_members,"05_PMSM_MOTOR")
# Two-speed-reduction teaching gear pair on parallel X axes, inside an aft case.
gear_axis_x=.48
box("REDUCTION_GEARBOX_CASE",(gear_axis_x,.82,.70),(.30,.62,.44),DARK,"06_REDUCTION_DIFFERENTIAL",.055)
cyl("REDUCTION_GEAR_SMALL",(gear_axis_x,.22,.70),.105,.13,ALLOY,"06_REDUCTION_DIFFERENTIAL",edge=.006)
cyl("REDUCTION_GEAR_LARGE",(gear_axis_x,.50,.70),.185,.13,ALLOY,"06_REDUCTION_DIFFERENTIAL",edge=.008)
for name,cy,cz,r,count in [("SMALL",.22,.70,.105,14),("LARGE",.50,.70,.185,24)]:
    for i in range(count):
        a=2*math.pi*i/count
        y=cy+(r+.008)*math.sin(a); z=cz+(r+.008)*math.cos(a)
        o=box("GEAR_"+name+"_TOOTH_%02d"%i,(gear_axis_x,y,z),(.13,.045,.027),ALLOY,"06_REDUCTION_DIFFERENTIAL",.006)
        o.rotation_euler[0]=a
small_members=[o for o in bpy.data.objects if o.name=="REDUCTION_GEAR_SMALL" or o.name.startswith("GEAR_SMALL_TOOTH_")]
large_members=[o for o in bpy.data.objects if o.name=="REDUCTION_GEAR_LARGE" or o.name.startswith("GEAR_LARGE_TOOTH_")]
parent_in_place("GEAR_SMALL_ASSEMBLY",(0,.22,.70),small_members,"06_REDUCTION_DIFFERENTIAL")
parent_in_place("GEAR_LARGE_ASSEMBLY",(0,.50,.70),large_members,"06_REDUCTION_DIFFERENTIAL")
# Output shaft takes reduced-speed torque to the differential case.
rod_between("GEARBOX_OUTPUT_TO_DIFFERENTIAL",(gear_axis_x,.73,.70),(0,1.34,.50),.045,ALLOY,"06_REDUCTION_DIFFERENTIAL")
# Differential and half-shafts are aligned to the rear axle centreline.
cyl("DIFFERENTIAL_CASE",(0,1.50,.50),.19,.42,DARK,"06_REDUCTION_DIFFERENTIAL",edge=.02)
torus("DIFFERENTIAL_RING_GEAR",(0,1.50,.50),.17,.022,ALLOY,"06_REDUCTION_DIFFERENTIAL")
for side in [-1,1]:
    rod_between("DRIVE_SHAFT_"+("L" if side<0 else "R"),(side*.14,1.50,.50),(side*.87,1.50,.40),.035,ALLOY,"06_REDUCTION_DIFFERENTIAL")
# Four wheels, brake discs, hubs, 5-spoke aero rims and front/rear suspension arms.
wheel_names=[]
for axle,y in [("F",-1.50),("R",1.50)]:
    for side,label in [(-1,"L"),(1,"R")]:
        x=side*.99; z=.365; tag=axle+label
        tire=cyl("WHEEL_"+tag,(x,y,z),.355,.235,RUBBER,"07_WHEELS_SUSPENSION",edge=.035)
        wheel_names.append(tire.name)
        # Outer sidewall lettering stripe and rim stack.
        outerx=x+side*.122
        torus("TYRE_SIDEWALL_RING_"+tag,(outerx,y,z),.275,.012,TRIM,"07_WHEELS_SUSPENSION")
        cyl("BRAKE_DISC_"+tag,(outerx-side*.018,y,z),.235,.028,ALLOY,"07_WHEELS_SUSPENSION",edge=.008)
        cyl("AERO_RIM_"+tag,(outerx+side*.02,y,z),.218,.035,DARK,"07_WHEELS_SUSPENSION",edge=.012)
        cyl("WHEEL_HUB_"+tag,(outerx+side*.045,y,z),.065,.052,ALLOY,"07_WHEELS_SUSPENSION",edge=.008)
        for k in range(5):
            a=2*math.pi*k/5
            yy=y+.145*math.sin(a); zz=z+.145*math.cos(a)
            sp=box("AERO_SPOKE_"+tag+"_"+str(k),(outerx+side*.046,yy,zz),(.038,.052,.17),ALLOY,"07_WHEELS_SUSPENSION",.018)
            sp.rotation_euler[0]=a
        # Wishbone and damper geometry connect each hub toward the chassis.
        rod_between("SUSPENSION_UPPER_ARM_"+tag,(side*.88,y-.10,z+.13),(side*.56,y-.26,.49),.035,DARK,"07_WHEELS_SUSPENSION")
        rod_between("SUSPENSION_LOWER_ARM_"+tag,(side*.88,y+.10,z-.06),(side*.55,y+.27,.39),.045,ALLOY,"07_WHEELS_SUSPENSION")
        rod_between("SUSPENSION_DAMPER_"+tag,(side*.84,y,.48),(side*.62,y+.05,.76),.045,DARK,"07_WHEELS_SUSPENSION")
# Group the tyre, brake disc and aero rim so each wheel preview rotates as one unit.
for axle,y in [("F",-1.50),("R",1.50)]:
    for side,label in [(-1,"L"),(1,"R")]:
        tag=axle+label; x=side*.99; z=.365
        members=[o for o in bpy.data.objects if tag in o.name and o.name.startswith(("WHEEL_","TYRE_SIDEWALL_RING_","BRAKE_DISC_","AERO_RIM_","WHEEL_HUB_","AERO_SPOKE_"))]
        parent_in_place("WHEEL_ASSEMBLY_"+tag,(x,y,z),members,"07_WHEELS_SUSPENSION")
# Aero details, charge port and model branding.
box("CHARGE_PORT_DOOR",(1.00,1.92,.91),(.024,.25,.24),TRIM,"08_LIGHTS_DETAILS",.035)
box("CHARGE_PORT_INDICATOR",(1.015,1.92,.91),(.012,.14,.018),CYAN,"08_LIGHTS_DETAILS",.006)
def text_obj(name,body_text,loc,size,material,collection,rot=(math.pi/2,0,0)):
    cu=bpy.data.curves.new(name+"_Curve","FONT"); cu.body=body_text; cu.size=size; cu.extrude=.001
    ob=bpy.data.objects.new(name,cu); ob.location=loc; ob.rotation_euler=rot; ob.data.materials.append(material)
    collections[collection].objects.link(ob); return ob
text_obj("FRONT_BADGE","EKO",(0,-2.43,.70),.12,ALLOY,"08_LIGHTS_DETAILS")
text_obj("REAR_BADGE","EKOMOTION  |  V1",(0,2.44,.70),.10,ALLOY,"08_LIGHTS_DETAILS")
# Electrical energy flow guides, kept separate from solid powertrain geometry.
def curve_line(name,points,material,collection,r=.012):
    c=bpy.data.curves.new(name+"_Curve","CURVE"); c.dimensions="3D"; c.bevel_depth=r; c.bevel_resolution=3
    s=c.splines.new("POLY"); s.points.add(len(points)-1)
    for p,co in zip(s.points,points): p.co=(*co,1)
    ob=bpy.data.objects.new(name,c); ob.data.materials.append(material); collections[collection].objects.link(ob); return ob
curve_line("HV_DC_FLOW_GUIDE",[(0,-.9,.60),(0,.60,.62),(0,.82,.82)],CYAN,"04_INVERTER",.014)
curve_line("THREE_PHASE_FLOW_GUIDE",[(0,.99,.82),(0,1.28,.77),(0,1.50,.72)],AMBER,"05_PMSM_MOTOR",.012)
curve_line("REGEN_RETURN_GUIDE",[(.10,1.5,.85),(.10,.9,.88),(.10,.35,.66)],GREEN,"03_BATTERY",.012)

# Flush wheel-arch accents make the tyre openings read clearly in profile.
for side,label in [(-1,"L"),(1,"R")]:
    for axle,y in [("F",-1.50),("R",1.50)]:
        pts=[]
        for k in range(19):
            a=math.pi*k/18
            pts.append((side*.978,y+.405*math.cos(a),.365+.405*math.sin(a)))
        curve_line("WHEEL_ARCH_TRIM_"+axle+label,pts,TRIM,"08_LIGHTS_DETAILS",.018)
    curve_line("BONNET_CHARACTER_LINE_"+label,
       [(side*.62,-2.20,1.055),(side*.64,-1.88,1.13),(side*.64,-1.42,1.13)],
       TRIM,"08_LIGHTS_DETAILS",.005)
    curve_line("REAR_DECK_CHARACTER_LINE_"+label,
       [(side*.62,1.42,1.12),(side*.62,1.88,1.10),(side*.56,2.22,.98)],
       TRIM,"08_LIGHTS_DETAILS",.005)

# Ground plane and studio stage.
ground=box("STUDIO_FLOOR",(0,0,-.09),(200,200,.12),mat("Stage | Charcoal",(.025,.03,.04),.12,.62),"09_STAGE_CAMERAS",.01)
def area_light(name,loc,power,color,size,target=(0,0,.8)):
    bpy.ops.object.light_add(type="AREA",location=loc); o=bpy.context.object; o.name=name; o.data.energy=power; o.data.color=color; o.data.shape="DISK"; o.data.size=size
    o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler()
    return move_to_collection(o,"09_STAGE_CAMERAS")
area_light("KEY_SOFTBOX",(4,-4,6),1500,(.73,.85,1),5)
area_light("FILL_SOFTBOX",(-4,-1,3.5),1000,(.35,.58,1),4)
area_light("REAR_RIM",(0,4,5),1800,(.2,.75,1),3)
world=bpy.data.worlds.new("EkoMotion | Studio World") if not bpy.data.worlds else bpy.data.worlds[0]
bpy.context.scene.world=world
world.use_nodes=True; world.node_tree.nodes["Background"].inputs[0].default_value=(.022,.028,.04,1); world.node_tree.nodes["Background"].inputs[1].default_value=.35
# Camera positioned for the main 3/4 view.
bpy.ops.object.camera_add(location=(6.5,-8.3,3.35))
cam=bpy.context.object; cam.name="CAMERA_MAIN_3Q"; cam.data.lens=48
cam.rotation_euler=(Vector((0,0,.83))-cam.location).to_track_quat("-Z","Y").to_euler()
move_to_collection(cam,"09_STAGE_CAMERAS")
scene=bpy.context.scene; scene.camera=cam
# Set a consistent Workbench preview renderer for the initial geometry review.
scene.render.engine="BLENDER_WORKBENCH"
scene.display.shading.light="STUDIO"; scene.display.shading.studio_light="paint.sl"
scene.display.shading.color_type="MATERIAL"; scene.display.shading.show_shadows=True
scene.display.shading.show_cavity=True; scene.display.shading.cavity_type="WORLD"
scene.display.shading.cavity_ridge_factor=1.4; scene.display.shading.cavity_valley_factor=1.1
scene.display.shading.background_type="WORLD"
scene.render.resolution_x=512; scene.render.resolution_y=288; scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.view_settings.view_transform="Standard"
scene.frame_start=1; scene.frame_end=36; scene.render.fps=12
scene.render.filepath=os.path.join(OUT,"")
scene.camera.data.dof.use_dof=False
# Organise selection and select the body for a clean first-open project.
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True); bpy.context.view_layer.objects.active=body
# Set object display colours for Workbench previews.
for ob in bpy.data.objects:
    if ob.type=="MESH" and len(ob.data.materials):
        ob.color=ob.data.materials[0].diffuse_color
# Store a small metadata manifest alongside the editable native scene.
manifest={
 "asset":"EkoMotion V1","units":"metres","vehicle_length_m":4.92,"vehicle_width_m":2.23,"motor_center_m":[0,.22,.70],"gearbox_center_m":[.48,.82,.70],"differential_center_m":[0,1.50,.50],
 "wheelbase_m":3.0,"motor_architecture":"illustrative permanent-magnet synchronous motor",
 "major_components":["BODY_SHELL","CHASSIS_MAIN","BATTERY_PACK","INVERTER_HOUSING","MOTOR_HOUSING","MOTOR_STATOR","MOTOR_ROTOR","MOTOR_SHAFT","REDUCTION_GEAR_SMALL","REDUCTION_GEAR_LARGE","DIFFERENTIAL_CASE","DRIVE_SHAFT_L","DRIVE_SHAFT_R"],
 "wheel_objects":wheel_names,"animated_assemblies":["MOTOR_ROTOR_ASSEMBLY","GEAR_SMALL_ASSEMBLY","GEAR_LARGE_ASSEMBLY","WHEEL_ASSEMBLY_FL","WHEEL_ASSEMBLY_FR","WHEEL_ASSEMBLY_RL","WHEEL_ASSEMBLY_RR"],
 "note":"Concept visualization. Dimensions and topology are explanatory design assumptions, not OEM engineering drawings."
}
with open(os.path.join(OUT,"EkoMotion_V1_manifest.json"),"w") as f: json.dump(manifest,f,indent=2)
blend_path=os.path.join(OUT,"EkoMotion_V1_Prototype.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)
print("EKOMOTION_BUILD_COMPLETE",json.dumps({"blend":blend_path,"objects":len(bpy.data.objects),"meshes":sum(o.type=="MESH" for o in bpy.data.objects),"collections":list(collections)}))
