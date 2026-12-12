import bpy, os, time
# Enable only the two requested repository add-ons.
for module in ("blender_mcp", "bl_bridge"):
    bpy.ops.preferences.addon_enable(module=module)
# MCP for Blender defaults to localhost:9876 and auto-starts in a GUI session.
scene=bpy.context.scene
if hasattr(scene,"blendermcp_port"):
    scene.blendermcp_port=9876
    scene.blendermcp_auto_start_server=True
bpy.ops.wm.save_userpref()
print("EV_MCP_ADDONS_ENABLED", bpy.app.version_string)
