from __future__ import annotations

import subprocess
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
ART_ROOT = ROOT.parent / "artifacts"
ART = ART_ROOT / "artifacts" if (ART_ROOT / "artifacts" / "EkoMotion_V1_Prototype.blend").exists() else ART_ROOT
PUB = ROOT / "public"
PUB.mkdir(parents=True, exist_ok=True)

for name in ["car_loop.mp4", "powertrain_loop.mp4", "powertrain_reverse.mp4"]:
    (PUB / name).unlink(missing_ok=True)

shutil.copytree(ART / "stills", PUB / "stills", dirs_exist_ok=True)

def repeat_clip(source: Path, target: Path, duration: int, reverse: bool = False) -> None:
    loop_source = source
    reversed_source = target.with_name(target.stem + "_reverse_source.mp4")
    if reverse:
        # Reverse a finite source first; the reverse filter must see EOF.
        subprocess.run([
            "ffmpeg", "-y", "-loglevel", "error", "-i", str(source),
            "-vf", "reverse", "-an", "-c:v", "libx264", "-preset", "veryfast",
            "-crf", "23", str(reversed_source),
        ], check=True)
        loop_source = reversed_source
    vf = "fps=24,scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,format=yuv420p"
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-stream_loop", "-1", "-i", str(loop_source),
        "-t", str(duration), "-an", "-vf", vf,
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
        "-movflags", "+faststart", str(target),
    ]
    subprocess.run(cmd, check=True)

repeat_clip(ART / "EkoMotion_V1_Car_Turntable_Preview.mp4", PUB / "car_loop.mp4", 16)
repeat_clip(ART / "EkoMotion_V1_Powertrain_Preview.mp4", PUB / "powertrain_loop.mp4", 16)
repeat_clip(ART / "EkoMotion_V1_Powertrain_Preview.mp4", PUB / "powertrain_reverse.mp4", 16, reverse=True)

for required in ["car_loop.mp4", "powertrain_loop.mp4", "powertrain_reverse.mp4", "stills/side.png"]:
    if not (PUB / required).exists():
        raise FileNotFoundError(PUB / required)
print("Video source clips and stills prepared.")
