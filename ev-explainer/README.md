# EkoMotion V1 — Electric-car explainer

This folder contains the independent production pipeline for the 65-second vertical explainer **How Does an Electric Car Actually Move?**

## Production tools

- MCP for Blender: https://github.com/ahujasid/mcp-for-blender — builds and saves the editable Blender scene.
- bl-mcp: https://github.com/asedias/bl-mcp — inspects dimensions, mesh integrity, symmetry, contact and rendered preview sheets.
- Blender renders the low-resolution animated approval preview.
- Remotion adds the title, chapter labels and captions.
- FFmpeg packages and validates the preview MP4.

The work is isolated on the video/ev-electric-car branch and does not modify the default branch or the Naija City game.

## Review gate

The workflow produces an editable .blend, a scene manifest, MCP validation report, render frames, an eight-beat contact sheet and a captioned preview MP4. The preview is for approval only. The 1080 × 1920 / 30 fps final render is intentionally not launched until the preview is approved.

## Run

Pushing to video/ev-electric-car triggers the build-ev-explainer workflow.
