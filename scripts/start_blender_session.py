"""Start both repository add-ons inside one real Blender GUI process (under Xvfb)."""
import os
import sys
import traceback
from pathlib import Path

import bpy

addons_dir = Path(os.environ["BLENDER_USER_SCRIPTS"]) / "addons"
sys.path.insert(0, str(addons_dir))

# MCP for Blender: the add-on's register hook schedules its own socket server
# startup. We deliberately use the repository's add-on, not a substitute.
import blender_mcp
blender_mcp.register()

# bl-mcp: its bridge opens 127.0.0.1:9877 and pumps typed tool requests on
# Blender's main thread.
import bl_bridge
bl_bridge.register()

scene = bpy.context.scene
if hasattr(scene, "blendermcp_port"):
    scene.blendermcp_port = int(os.environ.get("BLENDER_PORT", "9876"))
if hasattr(scene, "blendermcp_auto_start_server"):
    scene.blendermcp_auto_start_server = True

stop_file = Path(os.environ["BLENDER_STOP_FILE"])
save_path = Path(os.environ["BLENDER_FINAL_BLEND"])

def keep_session_alive():
    if stop_file.exists():
        try:
            bpy.ops.wm.save_as_mainfile(filepath=str(save_path))
        except Exception:
            traceback.print_exc()
        return None
    return 1.0

bpy.app.timers.register(keep_session_alive, first_interval=1.0)
print("EKOMOTION_SESSION_READY")
print("Blender version:", bpy.app.version_string)
print("MCP for Blender add-on imported and registered")
print("bl-mcp bridge imported and registered")
