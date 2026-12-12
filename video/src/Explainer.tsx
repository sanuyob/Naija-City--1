import React from "react";
import {
  AbsoluteFill,
  Audio,
  Img,
  OffthreadVideo,
  Sequence,
  staticFile,
  interpolate,
  useCurrentFrame,
  Easing,
} from "remotion";

type SceneProps = {
  kicker: string;
  title: string;
  subtitle: string;
  caption: string;
  accent?: string;
  source: string;
  sourceType?: "video" | "image";
  zoom?: number;
  panX?: number;
  panY?: number;
  index: string;
  green?: boolean;
};

const Scene: React.FC<SceneProps> = ({
  kicker, title, subtitle, caption, accent = "#45d7ed", source,
  sourceType = "video", zoom = 1.06, panX = 0, panY = 0, index, green = false,
}) => {
  const frame = useCurrentFrame();
  const scale = interpolate(frame, [0, 160], [zoom, zoom + 0.055], {
    extrapolateRight: "clamp",
    easing: Easing.inOut(Easing.quad),
  });
  const shift = interpolate(frame, [0, 160], [0, 1], { extrapolateRight: "clamp" });
  const accentColor = green ? "#55d68a" : accent;

  return (
    <AbsoluteFill style={{ backgroundColor: "#080d13", overflow: "hidden", fontFamily: "Arial, sans-serif" }}>
      {sourceType === "image" ? (
        <Img
          src={staticFile(source)}
          style={{
            width: "100%", height: "100%", objectFit: "cover",
            transform: `scale(${scale}) translate(${panX * shift}px, ${panY * shift}px)`,
            filter: "contrast(1.07) saturate(1.1)",
          }}
        />
      ) : (
        <OffthreadVideo
          src={staticFile(source)}
          volume={0}
          style={{
            width: "100%", height: "100%", objectFit: "cover",
            transform: `scale(${scale}) translate(${panX * shift}px, ${panY * shift}px)`,
            filter: "contrast(1.07) saturate(1.08)",
          }}
        />
      )}

      <AbsoluteFill
        style={{
          background: "linear-gradient(180deg, rgba(4,9,15,.76) 0%, rgba(4,9,15,.10) 31%, rgba(4,9,15,.18) 56%, rgba(4,9,15,.92) 100%)",
        }}
      />

      <div style={{ position: "absolute", top: 54, left: 46, right: 46, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
          <div style={{ width: 9, height: 32, backgroundColor: accentColor, borderRadius: 5 }} />
          <div style={{ color: "rgba(245,250,255,.82)", fontSize: 18, fontWeight: 700, letterSpacing: 3 }}>EV SYSTEMS</div>
        </div>
        <div style={{ color: "rgba(245,250,255,.72)", fontSize: 18, letterSpacing: 2 }}>{index} / 09</div>
      </div>

      <div style={{ position: "absolute", top: 164, left: 46, right: 46 }}>
        <div style={{ color: accentColor, fontSize: 20, fontWeight: 700, letterSpacing: 3, marginBottom: 14 }}>{kicker}</div>
        <div style={{ color: "#ffffff", fontSize: 47, lineHeight: 1.04, fontWeight: 800, letterSpacing: -1.2, textShadow: "0 4px 20px rgba(0,0,0,.6)" }}>{title}</div>
        <div style={{ color: "rgba(235,243,250,.92)", fontSize: 23, lineHeight: 1.25, marginTop: 18, maxWidth: 610 }}>{subtitle}</div>
      </div>

      <div style={{
        position: "absolute", left: 36, right: 36, bottom: 80,
        padding: "26px 28px 29px", borderRadius: 24,
        background: "rgba(4,10,17,.82)", border: "1px solid rgba(255,255,255,.16)",
        boxShadow: "0 18px 50px rgba(0,0,0,.36)", backdropFilter: "blur(8px)",
      }}>
        <div style={{ width: 56, height: 5, backgroundColor: accentColor, borderRadius: 5, marginBottom: 17 }} />
        <div style={{ color: "#fff", fontSize: 27, lineHeight: 1.27, fontWeight: 600 }}>{caption}</div>
      </div>

      <div style={{ position: "absolute", left: 46, right: 46, bottom: 34, height: 4, background: "rgba(255,255,255,.18)", borderRadius: 4 }}>
        <div style={{ height: 4, width: `${Math.min(100, (frame / 160) * 100)}%`, background: accentColor, borderRadius: 4 }} />
      </div>
    </AbsoluteFill>
  );
};

export const Explainer: React.FC = () => (
  <AbsoluteFill style={{ backgroundColor: "#080d13" }}>
    <Sequence from={0} durationInFrames={150}>
      <Scene
        index="01" kicker="THE QUESTION"
        title="HOW DOES AN ELECTRIC CAR ACTUALLY MOVE?"
        subtitle="No petrol. No engine roar. So what pushes it forward?"
        caption="No petrol. No engine roar. So what actually pushes an electric car forward?"
        source="car_loop.mp4" zoom={1.015} panY={-4}
      />
    </Sequence>
    <Sequence from={150} durationInFrames={180}>
      <Scene
        index="02" kicker="ENERGY STORAGE"
        title="THE TRACTION BATTERY"
        subtitle="A large battery pack sits beneath the floor."
        caption="Under the floor, the battery stores energy. Press the accelerator and the controller requests torque."
        source="stills/side.png" sourceType="image" zoom={1.04} panX={-12} panY={6}
      />
    </Sequence>
    <Sequence from={330} durationInFrames={108}>
      <Scene
        index="03" kicker="POWER ELECTRONICS"
        title="THE INVERTER"
        subtitle="Battery DC becomes controlled three-phase AC."
        caption="The inverter turns battery DC into controlled three-phase AC."
        source="powertrain_loop.mp4" zoom={1.20} panX={-10} panY={8}
      />
    </Sequence>
    <Sequence from={438} durationInFrames={264}>
      <Scene
        index="04" kicker="ELECTRIC MOTOR"
        title="STATOR → ROTOR → SHAFT"
        subtitle="A rotating magnetic field makes the rotor follow."
        caption="In this common motor design, current in the stator creates a rotating magnetic field. The magnet-carrying rotor follows it, spinning the shaft."
        source="powertrain_loop.mp4" zoom={1.28} panX={12} panY={-10}
      />
    </Sequence>
    <Sequence from={702} durationInFrames={228}>
      <Scene
        index="05" kicker="TORQUE MULTIPLICATION"
        title="THE REDUCTION GEAR"
        subtitle="High motor speed becomes useful wheel torque."
        caption="A reduction gear trades motor speed for more torque at the wheels. Think bicycle gears, but automatic."
        source="powertrain_loop.mp4" zoom={1.32} panX={-20} panY={4} accent="#ffb45d"
      />
    </Sequence>
    <Sequence from={930} durationInFrames={204}>
      <Scene
        index="06" kicker="THE DIFFERENTIAL"
        title="LEFT AND RIGHT CAN TURN DIFFERENTLY"
        subtitle="That matters when the car goes around a corner."
        caption="The differential sends drive to the axles and lets the wheels turn at different speeds in a corner."
        source="powertrain_loop.mp4" zoom={1.22} panX={18} panY={-6} accent="#ffb45d"
      />
    </Sequence>
    <Sequence from={1134} durationInFrames={132}>
      <Scene
        index="07" kicker="FORWARD MOTION"
        title="TYRE MEETS ROAD"
        subtitle="The road reaction is what accelerates the car."
        caption="The tyres push back on the road; the road pushes the car forward."
        source="car_loop.mp4" zoom={1.08} panX={-8} panY={0}
      />
    </Sequence>
    <Sequence from={1266} durationInFrames={336}>
      <Scene
        index="08" kicker="ENERGY RECOVERY"
        title="REGENERATIVE BRAKING"
        subtitle="The motor can work as a generator while slowing down."
        caption="Now slow down. The wheels drive the motor like a generator. Some motion energy becomes electricity and returns to the battery. Friction brakes may help with the rest."
        source="powertrain_reverse.mp4" zoom={1.22} panX={10} panY={4} green
      />
    </Sequence>
    <Sequence from={1602} durationInFrames={78}>
      <Scene
        index="09" kicker="THE TAKEAWAY"
        title="SAME MOTOR. TWO JOBS."
        subtitle="Drive the car. Recover some energy."
        caption="Same motor, second job: regenerative braking."
        source="car_loop.mp4" zoom={1.03}
      />
    </Sequence>
    <Audio src={staticFile("voiceover.mp3")} volume={1} />
  </AbsoluteFill>
);
