"""Start both requested repository add-ons in the same live Blender GUI process."""
import bpy, os, sys
from pathlib import Path

addons_dir = Path(os.environ["BLENDER_USER_SCRIPTS"]) / "addons"
sys.path.insert(0, str(addons_dir))

# Register the exact add-ons from the two selected GitHub repositories.
import blender_mcp
blender_mcp.register()
import bl_bridge
bl_bridge.register()

# Keep the Blender MCP socket on localhost; the paired stdio MCP server uses it.
scene = bpy.context.scene
scene.blendermcp_port = int(os.environ.get("BLENDER_PORT", "9876"))
scene.blendermcp_auto_start_server = True
bpy.ops.wm.save_userpref()
print("EV_MCP_ADDONS_ENABLED", bpy.app.version_string)
print("MCP_FOR_BLENDER_READY", "127.0.0.1:9876")
print("BL_MCP_BRIDGE_READY", "127.0.0.1:9877")
