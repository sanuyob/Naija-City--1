# EkoMotion V1 build and review pipeline

## Why Blender runs under Xvfb

The current `mcp-for-blender` server documents that live socket commands do not execute in Blender's `-b` background mode. The runner therefore launches the normal Blender UI process with a virtual X display. No physical monitor or GPU is required for Workbench geometry previews.

## Repository roles

1. `ahujasid/mcp-for-blender`: live Blender Python execution to construct the car, battery, inverter, motor and reduction-drive geometry.
2. `asedias/bl-mcp`: typed scene measurements, mesh checks, symmetry, contacts, floating-part checks and specification assertions.
3. GitHub Actions: temporary CPU runtime and artifact delivery only.

## Approval gate

The first run returns an editable Blender project, named component manifest, geometry QA report, orthographic review views and short low-resolution animation previews. Review these before increasing samples/resolution, adding final lighting and completing the Remotion/FFmpeg edit.

## Engineering notes

The animated motor is a common permanent-magnet synchronous motor example, not a claim that every EV uses the same topology. The traction inverter converts battery DC into controlled AC for the motor. Regenerative braking returns only part of the vehicle's kinetic energy to the battery; friction brakes remain available.

## Local security

Both add-ons use local, unauthenticated socket bridges that can execute Python inside Blender. They bind only to loopback inside the isolated GitHub runner. Ports 9876 and 9877 are not published or tunneled.
