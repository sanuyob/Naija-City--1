"""Render geometry-approval stills and low-resolution motion previews through Blender MCP."""
import bpy, os, math, json
from mathutils import Vector, Quaternion

OUT=os.environ.get("EKOMOTION_OUTPUT_DIR",os.path.abspath("artifacts"))
os.makedirs(OUT,exist_ok=True)
for d in ["stills","car_turntable","powertrain_motion"]:
    os.makedirs(os.path.join(OUT,d),exist_ok=True)
scene=bpy.context.scene
scene.render.engine="BLENDER_WORKBENCH"
scene.display.shading.light="STUDIO"
scene.display.shading.studio_light="paint.sl"
scene.display.shading.color_type="MATERIAL"
scene.display.shading.show_shadows=True
scene.display.shading.show_cavity=True
scene.display.shading.cavity_type="WORLD"
scene.display.shading.background_type="WORLD"
scene.render.image_settings.file_format="PNG"
scene.render.resolution_percentage=100
scene.render.fps=12
scene.render.resolution_x=640
scene.render.resolution_y=480
cam=bpy.data.objects.get("CAMERA_MAIN_3Q")
if cam is None: raise RuntimeError("Main camera missing")
scene.camera=cam

def aim(camera,target):
    camera.rotation_euler=(Vector(target)-camera.location).to_track_quat("-Z","Y").to_euler()

# Fixed orthographic review views (front, rear, side and top/three-quarter).
target=(0,0,.86)
view_specs={
 "front":((0,-8,2.0),(0,-.45,.78),55),
 "rear":((0,8,2.0),(0,.5,.78),55),
 "side":((8,0,1.9),(0,0,.75),55),
 "top":((0,-.1,9),(0,0,.65),55),
 "three_quarter":((6.5,-8.3,3.35),target,48),
}
cam.data.type="ORTHO"
for name,(pos,look,lens) in view_specs.items():
    cam.location=pos; aim(cam,look); cam.data.ortho_scale=6.8 if name!="top" else 6.2
    scene.render.filepath=os.path.join(OUT,"stills",name+".png")
    bpy.ops.render.render(write_still=True)

# Vehicle turntable: camera makes a smooth orbit; wheels and rotor rotate.
scene.render.resolution_x=480; scene.render.resolution_y=854
scene.render.resolution_percentage=100
scene.frame_start=1; scene.frame_end=24
cam.data.type="PERSP"; cam.data.lens=50
def spin_assembly(name, turns, reverse=False):
    ob=bpy.data.objects.get(name)
    if ob is None: return
    ob.rotation_mode="QUATERNION"
    direction=-1 if reverse else 1
    for frame,angle in [(1,0.0),(24,direction*math.tau*turns)]:
        ob.rotation_quaternion=Quaternion((1,0,0),angle)
        ob.keyframe_insert(data_path="rotation_quaternion",frame=frame)

for name in ["WHEEL_ASSEMBLY_FL","WHEEL_ASSEMBLY_FR","WHEEL_ASSEMBLY_RL","WHEEL_ASSEMBLY_RR"]:
    spin_assembly(name,2.0)
spin_assembly("MOTOR_ROTOR_ASSEMBLY",8.0)
spin_assembly("GEAR_SMALL_ASSEMBLY",3.0)
spin_assembly("GEAR_LARGE_ASSEMBLY",3.0*14.0/24.0,reverse=True)

# Per-frame camera orbit keys avoid the same-endpoint interpolation trap.
for frame in range(1,25):
    a=math.radians(-35+360*(frame-1)/23)
    radius=7.6
    cam.location=(radius*math.sin(a),-radius*math.cos(a),2.45)
    aim(cam,(0,0,.9))
    cam.keyframe_insert(data_path="location",frame=frame)
    cam.keyframe_insert(data_path="rotation_euler",frame=frame)
for ob in bpy.data.objects:
    if ob.animation_data and ob.animation_data.action:
        for fc in []:  # Blender 5.3 uses layered Actions; retain native Bezier interpolation
            for kp in fc.keyframe_points: kp.interpolation="LINEAR"
scene.render.filepath=os.path.join(OUT,"car_turntable","frame_")
bpy.ops.render.render(animation=True)

# Powertrain motion review: body panels are temporarily hidden, leaving the
# battery, inverter, motor, gears, differential, shafts and chassis visible.
hide_prefixes=("BODY_SHELL","CABIN_ROOF","SIDE_SMART_GLASS","CABIN_PILLAR","WINDSCREEN","REAR_SMART_GLASS",
               "PANORAMIC_GLASS","FRONT_BONNET","REAR_DECK","SIDE_ROCKER","DOOR_HANDLE","DOOR_PANEL_SEAM","BONNET_CHARACTER_LINE","REAR_DECK_CHARACTER_LINE","WHEEL_ARCH_TRIM","DIGITAL_SIDE_MIRROR",
               "SIDE_MIRROR","FRONT_MATRIX","REAR_LED","FRONT_LIGHTBAR","REAR_LIGHTBAR","FRONT_BADGE","REAR_BADGE",
               "SUSPENSION_UPPER_ARM","SUSPENSION_LOWER_ARM","SUSPENSION_DAMPER","WHEEL_","TYRE_","BRAKE_DISC_","AERO_RIM_","WHEEL_HUB_","AERO_SPOKE_","WHEEL_ASSEMBLY_","WHEEL_ARCH_TRIM_","SIDE_MIRROR_STALK")
hidden=[]
for ob in bpy.data.objects:
    if ob.name.startswith(hide_prefixes) or ob.name=="STUDIO_FLOOR":
        hidden.append((ob,ob.hide_render)); ob.hide_render=True
# Brighten the powertrain shot, then orbit close to the rear drive unit.
scene.render.resolution_x=480; scene.render.resolution_y=854
scene.frame_set(1)
cam.data.lens=58
# Animate the drive path in a close-up cutaway while the outer cases are hidden.
spin_assembly("MOTOR_ROTOR_ASSEMBLY",8.0)
spin_assembly("GEAR_SMALL_ASSEMBLY",3.0)
spin_assembly("GEAR_LARGE_ASSEMBLY",3.0*14.0/24.0,reverse=True)
for frame in range(1,25):
    a=math.radians(-48+360*(frame-1)/23); radius=4.2
    cam.location=(radius*math.sin(a),.82-radius*math.cos(a),1.75)
    aim(cam,(0,.78,.70))
    cam.keyframe_insert(data_path="location",frame=frame)
    cam.keyframe_insert(data_path="rotation_euler",frame=frame)
scene.render.filepath=os.path.join(OUT,"powertrain_motion","frame_")
bpy.ops.render.render(animation=True)

for ob,state in hidden: ob.hide_render=state
scene.frame_set(1)
scene.camera=cam
scene.render.filepath=os.path.join(OUT,"")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,"EkoMotion_V1_Prototype.blend"))
with open(os.path.join(OUT,"preview_manifest.json"),"w") as f:
    json.dump({"still_views":list(view_specs.keys()),"clips":["car_turntable","powertrain_motion"],"frames_per_clip":24,"fps":12,"resolution":[480,854],"renderer":"Workbench preview; geometry approval only","final_render_approved":False},f,indent=2)
print("EKOMOTION_PREVIEWS_COMPLETE")
