import asyncio, json, os, socket, time
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

OUT=Path(os.environ["EV_OUTPUT_DIR"])
ROOT=Path(os.environ["GITHUB_WORKSPACE"])
BUILD=ROOT/"ev-explainer"/"scripts"/"build_scene.py"

def wait_port(port, timeout=60):
    end=time.time()+timeout
    while time.time()<end:
        try:
            with socket.create_connection(("127.0.0.1",port),timeout=2):
                return
        except OSError:
            time.sleep(1)
    raise RuntimeError(f"MCP bridge did not open port {port}")

async def main():
    OUT.mkdir(parents=True,exist_ok=True)
    wait_port(9876); wait_port(9877)
    report={"mcp_for_blender":{},"bl_mcp":{}}
    env=os.environ.copy()
    blender_params=StdioServerParameters(command="uvx",args=["--from","/tmp/mcp-for-blender","mcp-for-blender"],env=env,cwd="/tmp/mcp-for-blender")
    async with stdio_client(blender_params) as (r,w):
        async with ClientSession(r,w) as s:
            await s.initialize()
            tools=await s.list_tools()
            names=[t.name for t in tools.tools]
            report["mcp_for_blender"]["tools"]=names
            if "execute_blender_code" not in names:
                raise RuntimeError("mcp-for-blender server did not expose execute_blender_code")
            code=BUILD.read_text(encoding="utf-8")
            result=await s.call_tool("execute_blender_code",{"code":code,"user_prompt":"Build and save the EkoMotion V1 electric-car explainer scene with a detailed exterior, traction battery, inverter, PMSM, reduction gears, differential, wheels and animated cutaway shots."})
            report["mcp_for_blender"]["build_result"]=[getattr(c,"text",str(c)) for c in result.content]
            if result.isError:
                raise RuntimeError("Blender MCP scene build returned an error: "+str(report["mcp_for_blender"]["build_result"]))
    # Run the quantitative geometry inspector against the same live Blender session.
    bl_params=StdioServerParameters(command="uv",args=["run","--project","/tmp/bl-mcp","bl-mcp"],env=env,cwd="/tmp/bl-mcp")
    async with stdio_client(bl_params) as (r,w):
        async with ClientSession(r,w) as s:
            await s.initialize()
            tools=await s.list_tools()
            byname={t.name:t for t in tools.tools}
            report["bl_mcp"]["tools"]=[t.name for t in tools.tools]
            status=await s.call_tool("status",{})
            report["bl_mcp"]["status"]=[getattr(c,"text",str(c)) for c in status.content]
            # Use each tool's advertised input schema; do not guess parameter names.
            targets={
              "measure":"EV_CarBody_MainShell",
              "check_mesh":"EV_CarBody_MainShell",
              "check_symmetry":"EV_CarBody_MainShell",
              "find_floating":"EV_TractionBattery_Pack",
              "check_contacts":"EV_Tyre_FL"
            }
            for tool_name,obj in targets.items():
                if tool_name not in byname:
                    report["bl_mcp"][tool_name]={"skipped":"tool not exposed by installed server"}
                    continue
                schema=byname[tool_name].inputSchema or {}
                props=schema.get("properties",{})
                required=schema.get("required",[])
                args={}
                for k,p in props.items():
                    typ=p.get("type")
                    low=k.lower()
                    if low in ("object","name","object_name","target","mesh","part"):
                        args[k]=obj
                    elif low in ("objects","names","targets","meshes") and typ=="array":
                        args[k]=[obj]
                    elif low in ("ground_z","z") and tool_name=="find_floating":
                        args[k]=0
                    elif low in ("wait","timeout"):
                        args[k]=30
                    elif k in required and typ=="string":
                        args[k]=obj
                    elif k in required and typ=="array":
                        args[k]=[obj]
                try:
                    res=await s.call_tool(tool_name,args)
                    report["bl_mcp"][tool_name]={"args":args,"result":[getattr(c,"text",str(c)) for c in res.content],"isError":res.isError}
                except Exception as e:
                    report["bl_mcp"][tool_name]={"args":args,"error":str(e)}
            for tool_name in ("scene_tree","render_sheet"):
                if tool_name in byname:
                    try:
                        res=await s.call_tool(tool_name,{})
                        report["bl_mcp"][tool_name]={"result":[getattr(c,"text",str(c)) for c in res.content],"isError":res.isError}
                    except Exception as e:
                        report["bl_mcp"][tool_name]={"error":str(e)}
    (OUT/"mcp-validation.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(json.dumps(report,indent=2))
    blend=OUT/"EkoMotion_V1.blend"
    if not blend.exists():
        raise RuntimeError("Blender MCP did not save EkoMotion_V1.blend")
    print("MCP_PIPELINE_OK")

if __name__=="__main__":
    asyncio.run(main())
