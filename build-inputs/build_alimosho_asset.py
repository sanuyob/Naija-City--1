import bpy, math, os, json
from mathutils import Vector
ROOT=os.environ.get('URBANSTRIKE_PROJECT_ROOT', os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'godot-project')))
ASSET=os.path.join(ROOT,'assets','blender')
os.makedirs(ASSET,exist_ok=True)
OUT_BLEND=os.path.join(ROOT,'..','build-inputs','alimosho_two_storey_compound_01.blend')
OUT_GLB=os.path.join(ASSET,'alimosho_courtyard_house_01.glb')
PREVIEW=os.path.join(ASSET,'alimosho_two_storey_compound_preview.png')

# Fresh, deterministic scene.
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
    pass
scene=bpy.context.scene
scene.unit_settings.system='METRIC'; scene.unit_settings.scale_length=1.0

# PBR surface construction: baked CC0 maps plus procedural micro-roughness.
def load_map(folder,suffix):
    candidates=[os.path.join(ROOT,'assets','materials',folder,f) for f in os.listdir(os.path.join(ROOT,'assets','materials',folder)) if f.endswith(suffix)]
    if not candidates: return None
    img=bpy.data.images.load(candidates[0],check_existing=True); img.pack(); return img

def make_mat(name,color,rough=0.85,metal=0.0,texture=None,scale=3.0,bump=0.1,coat=0.0):
    mat=bpy.data.materials.new(name); mat.diffuse_color=(*color,1); mat.use_nodes=True
    nt=mat.node_tree; nt.nodes.clear()
    out=nt.nodes.new('ShaderNodeOutputMaterial'); out.location=(720,80)
    bs=nt.nodes.new('ShaderNodeBsdfPrincipled'); bs.location=(440,80)
    bs.inputs['Base Color'].default_value=(*color,1); bs.inputs['Roughness'].default_value=rough; bs.inputs['Metallic'].default_value=metal
    bs.inputs['Coat Weight'].default_value=coat; bs.inputs['Coat Roughness'].default_value=0.35
    nt.links.new(bs.outputs['BSDF'],out.inputs['Surface'])
    texcoord=nt.nodes.new('ShaderNodeTexCoord'); texcoord.location=(-850,80)
    mapping=nt.nodes.new('ShaderNodeMapping'); mapping.location=(-660,80); mapping.inputs['Scale'].default_value=(scale,scale,scale)
    nt.links.new(texcoord.outputs['Generated'],mapping.inputs['Vector'])
    if texture:
        base=load_map(texture,'_Color.jpg'); normal=load_map(texture,'_NormalGL.jpg'); roughtex=load_map(texture,'_Roughness.jpg'); ao=load_map(texture,'_AmbientOcclusion.jpg')
        if base:
            image=nt.nodes.new('ShaderNodeTexImage'); image.image=base; image.location=(-410,250); image.interpolation='Linear'
            nt.links.new(mapping.outputs['Vector'],image.inputs['Vector'])
            mix=nt.nodes.new('ShaderNodeMixRGB'); mix.blend_type='MULTIPLY'; mix.inputs[0].default_value=.42; mix.inputs[2].default_value=(*color,1); mix.location=(150,250)
            nt.links.new(image.outputs['Color'],mix.inputs[1]); nt.links.new(mix.outputs['Color'],bs.inputs['Base Color'])
        if normal:
            image=nt.nodes.new('ShaderNodeTexImage'); image.image=normal; image.image.colorspace_settings.name='Non-Color'; image.location=(-410,-20)
            nt.links.new(mapping.outputs['Vector'],image.inputs['Vector'])
            nm=nt.nodes.new('ShaderNodeNormalMap'); nm.location=(170,-80); nm.inputs['Strength'].default_value=.7
            nt.links.new(image.outputs['Color'],nm.inputs['Color']); nt.links.new(nm.outputs['Normal'],bs.inputs['Normal'])
        if roughtex:
            image=nt.nodes.new('ShaderNodeTexImage'); image.image=roughtex; image.image.colorspace_settings.name='Non-Color'; image.location=(-410,-330)
            nt.links.new(mapping.outputs['Vector'],image.inputs['Vector']); nt.links.new(image.outputs['Color'],bs.inputs['Roughness'])
        if ao:
            image=nt.nodes.new('ShaderNodeTexImage'); image.image=ao; image.image.colorspace_settings.name='Non-Color'; image.location=(-410,-550)
            nt.links.new(mapping.outputs['Vector'],image.inputs['Vector'])
    else:
        noise=nt.nodes.new('ShaderNodeTexNoise'); noise.location=(-380,-260); noise.inputs['Scale'].default_value=34 if metal>.5 else 7; noise.inputs['Detail'].default_value=3.0
        nt.links.new(mapping.outputs['Vector'],noise.inputs['Vector'])
        bumpnode=nt.nodes.new('ShaderNodeBump'); bumpnode.location=(170,-230); bumpnode.inputs['Strength'].default_value=bump; bumpnode.inputs['Distance'].default_value=.025 if metal>.5 else .055
        nt.links.new(noise.outputs['Fac'],bumpnode.inputs['Height']); nt.links.new(bumpnode.outputs['Normal'],bs.inputs['Normal'])
    return mat

M={
 'stucco':make_mat('M_Alimosho_Sunworn_Sand_Stucco',(0.60,.52,.40),.96,0,'Facade021A',2.3,.14),
 'concrete':make_mat('M_Alimosho_Weathered_Concrete',(0.48,.47,.43),.97,0,'Concrete036',3.2,.20),
 'brick':make_mat('M_Alimosho_Unpainted_Red_Blocks',(.43,.22,.15),.93,0,'Bricks061',3.5,.18),
 'roof':make_mat('M_Alimosho_Painted_Corrugated_Steel',(.07,.13,.16),.46,.76,None,5,.035,.18),
 'metal':make_mat('M_Alimosho_Galvanized_Security_Steel',(.07,.095,.095),.52,.72,None,4,.055,.12),
 'glass':make_mat('M_Alimosho_Tinted_Window_Glass',(.055,.13,.16),.18,.24,None,1,.008,.55),
 'wood':make_mat('M_Alimosho_Worn_Meranti_Wood',(.24,.105,.052),.79,.02,None,3,.12,.12),
 'plastic':make_mat('M_Alimosho_Black_Polytank_Polymer',(.018,.025,.028),.34,.08,None,4,.018,.1),
 'paver':make_mat('M_Alimosho_Concrete_Interlocking_Pavers',(.38,.37,.33),.94,0,'Concrete036',6,.14),
 'foliage':make_mat('M_Alimosho_Tropical_Foliage',(.08,.20,.09),.91,0,None,5,.06),
 'sign':make_mat('M_Alimosho_Weathered_Signboard',(.12,.24,.22),.65,.14,None,3,.08),
 'light':make_mat('M_Alimosho_Warm_LED_Lamp',(1.0,.48,.12),.28,0,None,1,.0),
}

# All mesh pieces are assembled by semantic material so the game imports a modest number of draw calls.
groups={k:[] for k in M}
def cube(name, loc, size, key, bevel=0.0, rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); obj=bpy.context.object; obj.name=name
    obj.dimensions=size; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if rot: obj.rotation_euler=rot
    obj.data.materials.append(M[key])
    if bevel>0:
        mod=obj.modifiers.new('Soft_Cast_Edges','BEVEL'); mod.width=bevel; mod.segments=2
        mod2=obj.modifiers.new('Weighted_Normals','WEIGHTED_NORMAL'); mod2.keep_sharp=True
        bpy.context.view_layer.objects.active=obj; bpy.ops.object.modifier_apply(modifier=mod.name); bpy.ops.object.modifier_apply(modifier=mod2.name)
    groups[key].append(obj); return obj

def cyl(name, loc, radius, depth, key, verts=24, radius_top=None):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=radius if radius_top is None else radius_top, depth=depth, location=loc)
    obj=bpy.context.object; obj.name=name; obj.data.materials.append(M[key]); groups[key].append(obj)
    for p in obj.data.polygons: p.use_smooth=True
    return obj

def uv_sphere(name,loc,scale,key,seg=16,rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,radius=1,location=loc)
    obj=bpy.context.object; obj.name=name; obj.scale=scale; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.data.materials.append(M[key]); groups[key].append(obj)
    for p in obj.data.polygons: p.use_smooth=True
    return obj

# Architectural shell: 12m x 10m footprint, ground and first floor, flat concrete roof.
W=12.0; D=10.4; GF=3.12; FF=3.0; ZF=GF+FF
cube('GF_Floor_Slab',(0,-.12,0),(12.35,.24,10.75),'concrete',.035)
cube('FF_Floor_Slab',(0,GF-.08,0),(12.35,.24,10.75),'concrete',.035)
cube('Roof_Slab',(0,ZF+.10,0),(12.6,.34,10.95),'concrete',.035)

# A wall maker that creates a clean tiled facade with true voids for doors/windows.
def facade_wall(name,axis,center,base_y,width,height,thick,openings,key='stucco'):
    # openings: [center along width, sill height, width, height, type]
    cuts=sorted(openings,key=lambda a:a[0])
    boundaries=[-width/2]
    for o in cuts: boundaries.extend([o[0]-o[2]/2,o[0]+o[2]/2])
    boundaries.append(width/2)
    # Fill the wall below/above all window/door spans. For each interval between cuts, make full wall.
    cur=-width/2
    for idx,o in enumerate(cuts):
        left=o[0]-o[2]/2; right=o[0]+o[2]/2; sill=o[1]; opening_h=o[3]
        if left>cur:
            c=(cur+left)/2; size=(left-cur,height,thick) if axis=='front' else (thick,height,left-cur)
            loc=(center[0]+c,base_y+height/2,center[1]) if axis=='front' else (center[0],base_y+height/2,center[1]+c)
            cube(name+'_Pier_'+str(idx),loc,size,key,.018)
        if sill>0.015:
            c=(left+right)/2; size=(right-left,sill,thick) if axis=='front' else (thick,sill,right-left)
            loc=(center[0]+c,base_y+sill/2,center[1]) if axis=='front' else (center[0],base_y+sill/2,center[1]+c)
            cube(name+'_SillWall_'+str(idx),loc,size,key,.01)
        top=height-(sill+opening_h)
        if top>0.015:
            c=(left+right)/2; size=(right-left,top,thick) if axis=='front' else (thick,top,right-left)
            loc=(center[0]+c,base_y+sill+opening_h+top/2,center[1]) if axis=='front' else (center[0],base_y+sill+opening_h+top/2,center[1]+c)
            cube(name+'_LintelWall_'+str(idx),loc,size,key,.012)
        cur=right
    if cur<width/2:
        c=(cur+width/2)/2; size=(width/2-cur,height,thick) if axis=='front' else (thick,height,width/2-cur)
        loc=(center[0]+c,base_y+height/2,center[1]) if axis=='front' else (center[0],base_y+height/2,center[1]+c)
        cube(name+'_Pier_End',loc,size,key,.018)

# Ground floor, front shop, recessed pedestrian door, and protected windows.
front=-D/2
facade_wall('GF_Front_Stucco','front',(0,front),0,W,GF,.25,[(-4.25,0,1.15,2.35,'door'),(-1.75,1.0,1.52,1.22,'window'),(1.15,1.0,1.52,1.22,'window'),(4.1,0,2.05,2.48,'shop')])
facade_wall('GF_Back_Stucco','front',(0,D/2),0,W,GF,.25,[(-3.35,1.0,1.5,1.2,'window'),(0,1.0,1.5,1.2,'window'),(3.35,1.0,1.5,1.2,'window')])
facade_wall('GF_Left_Stucco','side',(-W/2,0),0,D,GF,.25,[(-2.5,1.0,1.35,1.2,'window'),(2.4,1.0,1.35,1.2,'window')])
facade_wall('GF_Right_Stucco','side',(W/2,0),0,D,GF,.25,[(-2.1,1.0,1.35,1.2,'window'),(2.3,1.0,1.35,1.2,'window')])
# Upper level: balcony access, bedrooms and side windows.
facade_wall('FF_Front_Stucco','front',(0,front),GF,W,FF,.25,[(-3.7,1.02,1.5,1.28,'window'),(-.25,0,1.55,2.38,'balcony_door'),(3.45,1.02,1.5,1.28,'window')])
facade_wall('FF_Back_Stucco','front',(0,D/2),GF,W,FF,.25,[(-3.4,1.0,1.5,1.2,'window'),(0,1.0,1.5,1.2,'window'),(3.4,1.0,1.5,1.2,'window')])
facade_wall('FF_Left_Stucco','side',(-W/2,0),GF,D,FF,.25,[(-2.2,1.0,1.45,1.22,'window'),(2.2,1.0,1.45,1.22,'window')])
facade_wall('FF_Right_Stucco','side',(W/2,0),GF,D,FF,.25,[(-2.2,1.0,1.45,1.22,'window'),(2.2,1.0,1.45,1.22,'window')])

# Localized unpainted concrete block patches, damp staining and rendered plinth bands.
cube('GF_Exposed_Red_Brick_Patch',(-5.34,1.38,front-.14),(1.0,2.55,.035),'brick',.006)
cube('GF_Red_Block_Side_Patch',(W/2+.14,1.22,2.2),(.035,2.25,2.25),'brick',.006)
for side in [-1,1]:
    cube('Ground_Floor_Damp_Course_'+str(side),(side*5.85,.16,front-.15),(.22,.23,.025),'concrete',.006)
# Plinths, floor belt course, balcony lintels and roof edge coping.
for z in [front-.18,D/2+.18]:
    cube('Stucco_Bottom_Pl inte', (0,.12,z),(12.2,.24,.18),'concrete',.018)
    cube('FF_Belt_Course',(0,GF-.06,z),(12.3,.12,.22),'concrete',.014)
    cube('Upper_Cornice',(0,ZF-.02,z),(12.35,.16,.25),'concrete',.018)

# Window and door glass, painted aluminium frames, burglar-proof steel bars.
def front_window(name,x,y,w,h,z=front-.18,bar=True):
    cube(name+'_Tinted_Glass',(x,y,z),(w-.12,h-.12,.055),'glass',.008)
    cube(name+'_Frame_Top',(x,y+h/2,z-.045),(w,.075,.10),'metal',.012)
    cube(name+'_Frame_Bottom',(x,y-h/2,z-.045),(w,.075,.10),'metal',.012)
    cube(name+'_Frame_Left',(x-w/2,y,z-.045),(.075,h,.10),'metal',.012)
    cube(name+'_Frame_Right',(x+w/2,y,z-.045),(.075,h,.10),'metal',.012)
    cube(name+'_Mullion',(x,y,z-.06),(.045,h,.10),'metal',.008)
    if bar:
        for i in range(6): cube(name+'_BurglarBarV_'+str(i),(x-w*.42+i*w*.168,y,z-.13),(.042,h+.12,.06),'metal',.009)
        for j in [-.27,.25]: cube(name+'_BurglarBarH_'+str(j),(x,y+j*h,z-.13),(w+.08,.04,.06),'metal',.009)

for x in [-1.75,1.15]: front_window('GF_Burglar_Proof_Window_'+str(x),x,1.62,1.50,1.25,front-.19,True)
for x in [-3.7,3.45]: front_window('FF_Bedroom_Window_'+str(x),x,GF+1.66,1.5,1.28,front-.19,True)
for x in [-3.35,0,3.35]:
    front_window('Rear_Window_'+str(x),x,1.64,1.5,1.2,D/2+.18,False)
# Shop shutter, individual horizontal corrugations and steel side channels.
cube('Shop_Metal_Roller_Shutter',(4.1,1.25,front-.20),(1.95,2.38,.075),'metal',.015)
for i in range(18): cube('Shop_Shutter_Corrugation_'+str(i),(4.1,.18+i*.125,front-.25),(1.92,.028,.025),'roof',.005)
for x in [3.05,5.15]: cube('Shop_Shutter_Guide_'+str(x),(x,1.24,front-.26),(.07,2.55,.09),'metal',.012)
# Main security door and timber paneling/handles.
cube('Main_Wood_Security_Door',(-4.25,1.17,front-.20),(1.10,2.30,.10),'wood',.024)
for i in range(5): cube('Door_Timber_Panel_'+str(i),(-4.25,0.30+i*.42,front-.265),(.92,.028,.016),'wood',.004)
cube('Door_Handle',(-3.9,1.15,front-.31),(.045,.16,.035),'metal',.01)
# Upper balcony slab and parapet, metal handrail with a Nigerian residential verandah feel.
cube('Balcony_Concrete_Slab',(-.25,GF+.08,front-.85),(4.9,.24,1.55),'concrete',.035)
cube('Balcony_Parapet_Low_Wall',(-.25,GF+.53,front-1.57),(4.8,.68,.16),'stucco',.025)
cube('Balcony_Parapet_Coping',(-.25,GF+.89,front-1.57),(4.95,.08,.22),'concrete',.015)
for i in range(15): cube('Balcony_Steel_Baluster_'+str(i),(-2.55+i*.33,GF+.53,front-1.57),(.045,.62,.045),'metal',.009)
# Flat reinforced roof and parapet walls.
cube('Roof_Concrete_Parapet_Front',(0,ZF+.63,front-.04),(12.25,1.0,.25),'concrete',.028)
cube('Roof_Concrete_Parapet_Back',(0,ZF+.63,D/2+.04),(12.25,1.0,.25),'concrete',.028)
cube('Roof_Concrete_Parapet_Left',(-6.08,ZF+.63,0),(.25,1.0,10.15),'concrete',.028)
cube('Roof_Concrete_Parapet_Right',(6.08,ZF+.63,0),(.25,1.0,10.15),'concrete',.028)
# Rooftop water tank with a proper elevated metal stand, ladder, pipes and satellite dish.
for x in [3.15,4.95]:
    for z in [1.7,3.5]: cube('Roof_Tank_Support_Leg_'+str(x)+'_'+str(z),(x,ZF+1.34,z),(.11,1.60,.11),'metal',.012)
cube('Roof_Tank_Support_Crossbar',(4.05,ZF+2.05,2.6),(2.15,.12,2.05),'metal',.012)
cyl('Black_Plastic_2500L_Water_Tank',(4.05,ZF+2.92,2.6),.92,1.60,'plastic',32,.85)
cyl('Water_Tank_Lid',(4.05,ZF+3.76,2.6),.23,.10,'plastic',24,.23)
cyl('Water_Tank_Inlet_Pipe',(4.78,ZF+2.95,2.6),.045,1.05,'metal',12,.045)
for i in range(7): cube('Tank_Service_Ladder_Rung_'+str(i),(-4.85,ZF+.25+i*.27,-2.3),(.06,.045,.68),'metal',.008)
for x in [-4.8,-4.15]: cube('Tank_Service_Ladder_Side_'+str(x),(x,ZF+1.10,-2.3),(.055,2.05,.055),'metal',.009)
cyl('Satellite_Dish_Support',(-3.9,ZF+.44,2.5),.04,.88,'metal',12)
uv_sphere('Satellite_Dish',(-3.9,ZF+.93,2.5),(.65,.10,.65),'metal',24,10)
# External staircase on the right side: individual cast steps up to a steel landing.
for i in range(18):
    rise=(i+1)*.18; z=2.9-i*.255
    cube('External_Concrete_Stair_Step_'+str(i),(7.05,rise/2,z),(1.18,rise,.34),'concrete',.018)
cube('External_Stair_Landing',(6.95,3.13,-1.8),(1.75,.20,1.95),'concrete',.025)
for x in [6.55,7.45]:
    cube('Stair_Railing_Post_'+str(x),(x,1.85,.65),(.055,3.7,.055),'metal',.009)
cube('Stair_Railing_Top',(7.0,3.62,.65),(1.02,.055,5.0),'metal',.009)

# Utility and services: outdoor AC compressor, prepaid meter, PVC conduits, generator cage, drain pipe.
cube('AC_Outdoor_Condenser',(6.20,1.85,-1.85),(.82,.58,.34),'metal',.055)
for i in range(5): cube('AC_Condenser_Vent_'+str(i),(6.20,1.70+i*.065,-2.035),(.53,.022,.018),'metal',.004)
cube('Electricity_Prepaid_Meter',(-5.7,1.28,front-.22),(.34,.50,.14),'glass',.025)
cube('Electricity_Meter_Outer_Frame',(-5.7,1.28,front-.29),(.42,.58,.055),'metal',.02)
for x in [-5.4,5.45]:
    cyl('Rainwater_Downpipe_'+str(x),(x,3.15,front-.19),.055,6.3,'metal',12,.055)
    for y in [.35,3.05,5.8]: cube('Downpipe_Bracket_'+str(x)+'_'+str(y),(x,y,front-.25),(.15,.045,.08),'metal',.007)
# Generator base and protective welded cage.
cube('Generator_Concrete_Base',(-7.0,.10,3.15),(1.75,.20,1.35),'concrete',.03)
cube('Generator_Weathered_Enclosure',(-7.0,.83,3.15),(1.45,1.25,1.05),'metal',.04)
for i in range(9): cube('Generator_Cage_Slat_'+str(i),(-7.64+i*.16,.85,2.60),(.035,1.20,.035),'metal',.006)
cyl('Generator_Exhaust_Stack',(-7.45,1.78,3.55),.055,.9,'metal',12)
# CCTV, exterior lamps and weathered sign.
for x in [-5.4,5.4]:
    cube('Outdoor_Lamp_Base_'+str(x),(x,2.93,front-.30),(.18,.22,.07),'metal',.02)
    uv_sphere('Outdoor_Warm_Lamp_'+str(x),(x,2.77,front-.32),(.12,.10,.12),'light',12,8)
    cube('Security_CCTV_Mount_'+str(x),(x,2.85,front-.41),(.25,.055,.07),'metal',.01)
    cyl('Security_CCTV_Camera_'+str(x),(x,2.78,front-.49),.06,.18,'metal',12)
cube('Alimosho_Compound_Signboard',(0,2.76,front-.30),(2.4,.48,.08),'sign',.025)
# Text is converted to mesh and grouped into a separate lightweight surface mesh.
font=bpy.data.curves.new('ALIMOSHO_Signage_Font','FONT'); font.body='ALIMOSHO • LAGOS'; font.size=.22; font.extrude=.006
text_obj=bpy.data.objects.new('Alimosho_Signage_Text',font); scene.collection.objects.link(text_obj); text_obj.location=(-1.04,2.69,front-.35); text_obj.rotation_euler=(math.radians(90),0,0); text_obj.data.materials.append(M['light'])
bpy.ops.object.select_all(action='DESELECT'); text_obj.select_set(True); bpy.context.view_layer.objects.active=text_obj
bpy.ops.object.convert(target='MESH')
text_obj=bpy.context.object
groups['sign'].append(text_obj)

# Typical Alimosho walled family compound: plastered perimeter, coping, posts, sliding grille gate.
front_fence=-11.45
cube('Compound_Front_Fence_Left',(-6.55,1.02,front_fence),(9.0,2.04,.25),'stucco',.025)
cube('Compound_Front_Fence_Right',(6.55,1.02,front_fence),(9.0,2.04,.25),'stucco',.025)
cube('Compound_Back_Fence',(0,1.02,11.45),(22.3,2.04,.25),'stucco',.025)
cube('Compound_Left_Fence',(-11.15,1.02,0),(.25,2.04,22.8),'stucco',.025)
cube('Compound_Right_Fence',(11.15,1.02,0),(.25,2.04,22.8),'stucco',.025)
for x in [-2.05,2.05]:
    cube('Compound_Gate_Pillar_'+str(x),(x,1.23,front_fence),(.48,2.46,.52),'concrete',.035)
    cube('Compound_Pillar_Coping_'+str(x),(x,2.50,front_fence),(.62,.14,.65),'concrete',.03)
for x in [-.98,.98]:
    cube('Compound_Steel_Gate_Leaf_'+str(x),(x,1.03,front_fence-.11),(1.82,1.94,.10),'metal',.012)
    for i in range(9): cube('Compound_Gate_Vertical_Bar_'+str(x)+'_'+str(i),(x-.80+i*.20,1.03,front_fence-.18),(.04,1.88,.055),'metal',.007)
    for y in [.20,1.04,1.86]: cube('Compound_Gate_Horizontal_Rail_'+str(x)+'_'+str(y),(x,y,front_fence-.19),(1.80,.052,.06),'metal',.008)
# Broken glass shards/rail spikes on the fence top, restrained and safe for game silhouette.
for x in range(-10,11,2):
    cyl('Perimeter_Fence_Spike_'+str(x),(x,2.12,front_fence),.055,.22,'metal',8,0.0)

# Driveway apron, interlocking pavers, drainage channel and paver seams.
cube('Compound_Interlocking_Paver_Apron',(0,.015,-8.55),(15.5,.12,5.4),'paver',.018)
for x in range(-7,8): cube('Paver_Joint_X_'+str(x),(x,.078,-8.55),(.016,.008,5.24),'concrete',0)
for z in range(-10,-6): cube('Paver_Joint_Z_'+str(z),(0,.078,z),(15.3,.008,.016),'concrete',0)
cube('Roadside_Drain_Concrete_Channel',(0,-.02,-11.03),(15.4,.15,.36),'concrete',.01)
for i in range(32): cube('Roadside_Drain_Grate_Slat_'+str(i),(-7.45+i*.48,.07,-11.03),(.045,.035,.32),'metal',.006)

# Small hedge + compact palm tree for local Lagos landscaping (low-poly).
# Palm trunk.
cyl('Alimosho_Palm_Trunk',(14.4,3.1,-7.1),.24,6.2,'concrete',12,.17)
for i in range(9):
    a=2*math.pi*i/9
    start=Vector((14.4,6.0,-7.1)); end=Vector((14.4+math.cos(a)*2.2,7.0+math.sin(a*.5)*.22,-7.1+math.sin(a)*2.2))
    mid=(start+end)/2; direction=end-start
    leaf=cube('Palm_Frond_'+str(i),mid,(direction.length,.12,.20),'foliage',.035)
    leaf.rotation_euler=direction.to_track_quat('X','Z').to_euler()
    uv_sphere('Palm_Frond_Tip_'+str(i),end,(.22,.06,.24),'foliage',10,6)
for i in range(7): uv_sphere('Compound_Hedge_Lobe_'+str(i),( -8.0+i*.55,.45,-7.15),(.6,.48,.52),'foliage',12,8)

# Join meshes by semantic material with retained category names for Godot's material remapping.
joined=[]
for key,objs in groups.items():
    objs=[o for o in objs if o and o.name in bpy.data.objects]
    if not objs: continue
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    if len(objs)>1: bpy.ops.object.join()
    obj=bpy.context.view_layer.objects.active
    prefix={'stucco':'ASSET_Alimosho_Stucco','concrete':'ASSET_Alimosho_Concrete','brick':'ASSET_Alimosho_Brick','roof':'ASSET_Alimosho_Roof_Metal','metal':'ASSET_Alimosho_Metal','glass':'ASSET_Alimosho_Glass','wood':'ASSET_Alimosho_Door_Wood','plastic':'ASSET_Alimosho_Plastic','paver':'ASSET_Alimosho_Paver','foliage':'ASSET_Alimosho_Foliage','sign':'ASSET_Alimosho_Signage','light':'ASSET_Alimosho_Lights'}[key]
    obj.name=prefix
    obj.data.materials.clear(); obj.data.materials.append(M[key])
    for poly in obj.data.polygons: poly.use_smooth=(key in ['plastic','foliage','light'])
    # Compact mobile draw-call asset, not a one-mesh-per-brick import.
    joined.append(obj)

# World and a review camera aimed at the street-facing, slightly elevated hero side.
world=scene.world or bpy.data.worlds.new('Alimosho_Lagos_World'); scene.world=world; world.use_nodes=True
world.node_tree.nodes['Background'].inputs['Color'].default_value=(.28,.36,.42,1)
world.node_tree.nodes['Background'].inputs['Strength'].default_value=.42

def aim(o,target): o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
camdata=bpy.data.cameras.new('Alimosho_Asset_Review_Camera'); cam=bpy.data.objects.new('Alimosho_Asset_Review_Camera',camdata); scene.collection.objects.link(cam); cam.location=(22,19,23); aim(cam,(0,3.2,0)); camdata.lens=42; scene.camera=cam
for name,loc,power,size,color in [('Late_Afternoon_Key',(2,-10,18),2200,10,(1,.78,.58)),('Sky_Fill',(-12,8,12),1550,13,(.62,.76,1)),('Front_Rim',(10,15,6),900,8,(1,.88,.70))]:
    data=bpy.data.lights.new(name,'AREA'); data.energy=power; data.shape='DISK'; data.size=size; data.color=color
    light=bpy.data.objects.new(name,data); scene.collection.objects.link(light); light.location=loc; aim(light,(0,2.7,0))
scene.render.engine='BLENDER_EEVEE'; scene.render.resolution_x=960; scene.render.resolution_y=720; scene.render.resolution_percentage=100; scene.render.image_settings.file_format='PNG'; scene.render.filepath=PREVIEW
scene.view_settings.view_transform='AgX'; scene.view_settings.look='AgX - Medium High Contrast'
scene.render.film_transparent=False
os.makedirs(os.path.dirname(OUT_BLEND),exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
if not os.environ.get('CI'):
    try: bpy.ops.render.render(write_still=True)
    except Exception as exc: print('PREVIEW_RENDER_FAILED',str(exc))
else:
    print('CI_MODE: skip review render; saved editable Blender source and exported GLB')
# Export only the asset meshes; camera and review lighting are not part of game file.
bpy.ops.object.select_all(action='DESELECT')
for o in joined: o.select_set(True)
bpy.context.view_layer.objects.active=joined[0]
bpy.ops.export_scene.gltf(filepath=OUT_GLB,export_format='GLB',use_selection=True,export_apply=True,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_cameras=False,export_lights=False,export_yup=False,export_draco_mesh_compression_enable=False)
triangles=sum(sum(max(0,len(p.vertices)-2) for p in o.data.polygons) for o in joined)
print(json.dumps({'blend':OUT_BLEND,'glb':OUT_GLB,'preview':PREVIEW,'objects':len(joined),'triangles':triangles,'glb_bytes':os.path.getsize(OUT_GLB),'meshes':[o.name for o in joined]}))