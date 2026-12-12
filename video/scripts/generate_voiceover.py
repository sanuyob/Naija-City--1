from __future__ import annotations

import asyncio
from pathlib import Path
import edge_tts

TEXT = """No petrol. No engine roar. So what actually pushes an electric car forward?

Under the floor, the battery stores energy. Press the accelerator and the controller requests torque.

The inverter turns battery DC into controlled three-phase AC.

In this common motor design, current in the stator creates a rotating magnetic field. The magnet-carrying rotor follows it, spinning the shaft.

A reduction gear trades motor speed for more torque at the wheels. Think bicycle gears, but automatic.

The differential sends drive to the axles and lets the wheels turn at different speeds in a corner.

The tyres push back on the road; the road pushes the car forward.

Now slow down. The wheels drive the motor like a generator. Some motion energy becomes electricity and returns to the battery. Friction brakes may help with the rest.

Same motor, second job: regenerative braking."""

VOICE = "en-NG-AbeoNeural"

async def main() -> None:
    output = Path(__file__).resolve().parents[1] / "public" / "voiceover.mp3"
    output.parent.mkdir(parents=True, exist_ok=True)
    communicate = edge_tts.Communicate(TEXT, voice=VOICE, rate="-5%")
    await communicate.save(str(output))
    if not output.exists() or output.stat().st_size < 20_000:
        raise RuntimeError("Voiceover generation returned an empty or incomplete file.")
    print(f"Voiceover created: {output} ({output.stat().st_size} bytes) using {VOICE}")

if __name__ == "__main__":
    asyncio.run(main())
