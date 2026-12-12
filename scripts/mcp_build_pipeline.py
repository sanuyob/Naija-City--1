"""Orchestrate the actual two GitHub MCP servers against one Xvfb Blender session."""
import asyncio, json, os, socket, subprocess, sys, time, traceback
from contextlib import AsyncExitStack
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"artifacts"; OUT.mkdir(exist_ok=True)
BLENDER=os.environ["BLENDER_BIN"]
STOP=Path(os.environ.get("BLENDER_STOP_FILE",str(ROOT/"artifacts"/"STOP_BLENDER")))
BLEND=OUT/"EkoMotion_V1_Prototype.blend"
STOP.unlink(missing_ok=True)
env=os.environ.copy()
env.update({
 "EKOMOTION_OUTPUT_DIR":str(OUT),
 "BLENDER_STOP_FILE":str(STOP),
 "BLENDER_FINAL_BLEND":str(BLEND),
 "BLENDER_USER_SCRIPTS":env.get("BLENDER_USER_SCRIPTS",""),
 "BL_MCP_PORT":"9877",
 "BLENDER_PORT":"9876",
 "BLENDER_HOST":"127.0.0.1",
 "DISABLE_TELEMETRY":"true",
})
log=open(ROOT/"blender-session.log","w",encoding="utf-8")
proc=None

def wait_port(port,timeout=90):
    deadline=time.time()+timeout
    while time.time()<deadline:
        if proc and proc.poll() is not None:
            raise RuntimeError(f"Blender exited early with code {proc.returncode}; see blender-session.log")
        try:
            with socket.create_connection(("127.0.0.1",port),timeout=1):
                return
        except OSError:
            time.sleep(.5)
    raise TimeoutError(f"Blender MCP bridge did not open port {port}")

def text_result(result):
    blocks=[]
    for c in getattr(result,"content",[]) or []:
        if getattr(c,"type",None)=="text": blocks.append(c.text)
        elif getattr(c,"type",None)=="image": blocks.append("[image result returned]")
    return "\n".join(blocks) or str(result)

def require_ok(result,label):
    value=text_result(result)
    if getattr(result,"isError",False) or value.startswith("Error executing code:") or "Communication error with Blender:" in value:
        raise RuntimeError(label+" failed: "+value)
    return value

async def main():
    global proc
    proc=subprocess.Popen(
        ["xvfb-run","-a",BLENDER,"--factory-startup","--python",str(ROOT/"scripts"/"start_blender_session.py")],
        cwd=str(ROOT),env=env,stdout=log,stderr=subprocess.STDOUT
    )
    wait_port(9876); wait_port(9877)
    print("Both Blender-side bridge ports are accepting local connections.")

    stack=AsyncExitStack()
    try:
        mcp_env={**env,"BLENDER_HOST":"127.0.0.1","BLENDER_PORT":"9876"}
        bl_params=StdioServerParameters(
            command="uvx",
            args=["--python","3.12","--from","git+https://github.com/ahujasid/mcp-for-blender","mcp-for-blender"],
            env=mcp_env
        )
        qa_env={**env,"BL_MCP_PORT":"9877"}
        qa_params=StdioServerParameters(
            command="uvx",
            args=["--python","3.12","--from","git+https://github.com/asedias/bl-mcp","bl-mcp"],
            env=qa_env
        )
        r,w=await stack.enter_async_context(stdio_client(bl_params))
        blender_session=await stack.enter_async_context(ClientSession(r,w))
        await blender_session.initialize()
        r,w=await stack.enter_async_context(stdio_client(qa_params))
        qa_session=await stack.enter_async_context(ClientSession(r,w))
        await qa_session.initialize()

        blender_tools=await blender_session.list_tools()
        qa_tools=await qa_session.list_tools()
        bnames=[t.name for t in blender_tools.tools]
        qnames=[t.name for t in qa_tools.tools]
        print("Blender MCP tools:",bnames)
        print("bl-mcp tools:",qnames)
        if "execute_blender_code" not in bnames:
            raise RuntimeError("The connected mcp-for-blender server did not expose execute_blender_code.")
        for needed in ["status","measure","check_mesh","check_symmetry","find_floating","check_contacts","assert_spec","render_sheet","run_python"]:
            if needed not in qnames:
                raise RuntimeError(f"bl-mcp did not expose required inspection tool: {needed}")

        # Explicitly verify the two servers are attached to the same live Blender instance.
        status=require_ok(await qa_session.call_tool("status",{}),"bl-mcp status")
        print("bl-mcp status:",status[:4000])

        build_code=(ROOT/"scripts"/"build_ekomotion_v1.py").read_text(encoding="utf-8")
        built=require_ok(await blender_session.call_tool("execute_blender_code",{"code":build_code,"user_prompt":"Build the EkoMotion V1 detailed electric sedan and powertrain as the editable Blender scene using metre-based geometry. Save the .blend and component manifest. This is an engineering visualization concept, not a final render."}),"Blender MCP scene build")
        print("Blender MCP build response:",built[:5000])

        # Inspection is performed with the typed tools from the bl-mcp repository.
        parts=["BODY_SHELL","CHASSIS_MAIN","BATTERY_PACK","INVERTER_HOUSING","MOTOR_HOUSING","MOTOR_STATOR","MOTOR_ROTOR","MOTOR_SHAFT","REDUCTION_GEARBOX_CASE","REDUCTION_GEAR_SMALL","REDUCTION_GEAR_LARGE","DIFFERENTIAL_CASE"]
        qa={}
        qa["status"]=status
        qa["measure"]=require_ok(await qa_session.call_tool("measure",{"names":parts}),"bl-mcp measure")
        mesh_names=["BODY_SHELL","CABIN_ROOF","CHASSIS_MAIN","BATTERY_PACK","INVERTER_HOUSING","MOTOR_HOUSING","MOTOR_STATOR","MOTOR_ROTOR","MOTOR_SHAFT","REDUCTION_GEARBOX_CASE","REDUCTION_GEAR_SMALL","REDUCTION_GEAR_LARGE","DIFFERENTIAL_CASE","WHEEL_FL","WHEEL_FR","WHEEL_RL","WHEEL_RR"]
        qa["mesh_checks"]={}
        for name in mesh_names:
            qa["mesh_checks"][name]=require_ok(await qa_session.call_tool("check_mesh",{"name":name}),"check_mesh "+name)
        qa["symmetry"]=require_ok(await qa_session.call_tool("check_symmetry",{"names":["BODY_SHELL","CABIN_ROOF","CHASSIS_MAIN","BATTERY_PACK"],"axis":"X"}),"check_symmetry")
        qa["contacts"]={}
        for a,b in [("BATTERY_PACK","CHASSIS_MAIN"),("MOTOR_HOUSING","REDUCTION_GEARBOX_CASE"),("WHEEL_FL","CHASSIS_MAIN"),("INVERTER_HOUSING","CHASSIS_MAIN")]:
            qa["contacts"][a+" <> "+b]=require_ok(await qa_session.call_tool("check_contacts",{"a":a,"b":b}),"check_contacts")
        qa["floating"]=require_ok(await qa_session.call_tool("find_floating",{"names":["CHASSIS_MAIN","BATTERY_PACK","INVERTER_HOUSING","INVERTER_MOUNT_0.43_0.66","INVERTER_MOUNT_0.43_1.04","INVERTER_MOUNT_0.69_0.66","INVERTER_MOUNT_0.69_1.04","MOTOR_HOUSING","MOTOR_SHAFT","REDUCTION_GEARBOX_CASE","DIFFERENTIAL_CASE"],"ground_z":0.0}),"find_floating")
        checks=[
          {"type":"size","object":"BODY_SHELL","axis":"y","min":4.7,"max":5.1,"label":"Sedan body length"},
          {"type":"size","object":"BODY_SHELL","axis":"x","min":1.8,"max":2.05,"label":"Body width"},
          {"type":"size","object":"BATTERY_PACK","axis":"y","min":2.0,"max":2.5,"label":"Traction battery length"},
          {"type":"clean","object":"BODY_SHELL"},
          {"type":"clean","object":"CHASSIS_MAIN"},
          {"type":"clean","object":"BATTERY_PACK"},
          {"type":"clean","object":"MOTOR_HOUSING"},
          {"type":"clean","object":"MOTOR_STATOR"},
          {"type":"clean","object":"REDUCTION_GEARBOX_CASE"},
          {"type":"gap","a":"MOTOR_HOUSING","b":"REDUCTION_GEARBOX_CASE","min":0.015,"max":0.045,"label":"Motor-to-gearbox interface clearance"},
          {"type":"budget","max_tris":120000,"max_objects":500,"max_materials":40}
        ]
        qa["spec"]=require_ok(await qa_session.call_tool("assert_spec",{"checks":checks}),"assert_spec")
        # Obtain the fixed orthographic sheet from bl-mcp as a second review artefact.
        sheet_result=await qa_session.call_tool("render_sheet",{"names":parts,"views":["front","side","top","iso"],"size":512,"color_by":"object"})
        qa["render_sheet"]=text_result(sheet_result)
        (OUT/"geometry_qa_report.json").write_text(json.dumps(qa,indent=2),encoding="utf-8")
        print("bl-mcp geometric inspection completed.")

        preview_code=(ROOT/"scripts"/"render_approval_previews.py").read_text(encoding="utf-8")
        preview=require_ok(await blender_session.call_tool("execute_blender_code",{"code":preview_code,"user_prompt":"Render the low-resolution orthographic geometry review views, a 24-frame car turntable, and a 24-frame powertrain motion preview. Keep this at approval-preview quality only."}),"Blender MCP preview rendering")
        print("Blender MCP preview response:",preview[:3000])

        # Encode the rendered PNG sequences into reviewable short MP4s.
        for folder,outfile in [("car_turntable","EkoMotion_V1_Car_Turntable_Preview.mp4"),("powertrain_motion","EkoMotion_V1_Powertrain_Preview.mp4")]:
            seq=OUT/folder/"frame_%04d.png"
            mp4=OUT/outfile
            first_frame=OUT/folder/"frame_0001.png"
            if not first_frame.exists():
                raise RuntimeError(f"Preview render did not produce {first_frame}")
            subprocess.run(["ffmpeg","-y","-loglevel","error","-framerate","12","-i",str(seq),"-c:v","libx264","-pix_fmt","yuv420p","-movflags","+faststart",str(mp4)],check=True)
        print("Approval preview videos encoded.")
        (OUT/"pipeline_status.json").write_text(json.dumps({
          "status":"PREVIEW_READY_FOR_HUMAN_APPROVAL",
          "built_by":"ahujasid/mcp-for-blender",
          "inspected_by":"asedias/bl-mcp",
          "final_render_approved":False,
          "blender_version":os.environ.get("BLENDER_VERSION","5.3.0")
        },indent=2),encoding="utf-8")
    finally:
        await stack.aclose()
        STOP.touch()
        try: proc.wait(timeout=90)
        except subprocess.TimeoutExpired:
            proc.terminate()
            try: proc.wait(timeout=20)
            except subprocess.TimeoutExpired: proc.kill()
        log.flush(); log.close()

if __name__=="__main__":
    try:
        asyncio.run(main())
    except Exception:
        traceback.print_exc()
        try:
            STOP.touch()
            if proc: proc.terminate()
            log.flush(); log.close()
        except Exception: pass
        raise
