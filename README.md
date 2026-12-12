# EkoMotion V1 — Blender production workspace

This repository is reserved for the EkoMotion V1 electric sedan and powertrain explainer. The unrelated `sanuyob/Naija-City--10` repository is not modified.

## Build pipeline

The GitHub Actions workflow downloads the official Blender 5.3.0 Linux build, launches a real Blender UI process under Xvfb, and connects the two required GitHub MCP repositories:

- `ahujasid/mcp-for-blender` creates and saves the editable 3D car and powertrain.
- `asedias/bl-mcp` performs measurements, mesh checks, symmetry/contact checks and specification assertions.

The pipeline produces approval previews only. It does not render the final narrated short until the model and animation have been reviewed.

Workflow: `.github/workflows/ekomotion-blender-preview.yml`.

