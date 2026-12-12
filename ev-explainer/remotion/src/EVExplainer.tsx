import React from "react";
import {
  AbsoluteFill,
  Audio,
  Composition,
  OffthreadVideo,
  interpolate,
  staticFile,
  useCurrentFrame,
} from "remotion";

const beats = [
  {start:0,end:78,label:"THE QUESTION",caption:"No petrol. No engine roar. So what actually pushes an electric car forward?"},
  {start:78,end:174,label:"01  TRACTION BATTERY",caption:"Under the floor, the battery stores energy. The controller requests motor torque."},
  {start:174,end:228,label:"02  POWER ELECTRONICS",caption:"The inverter turns battery DC into controlled three-phase AC."},
  {start:228,end:348,label:"03  ELECTRIC MOTOR",caption:"A rotating magnetic field in the stator pulls the permanent-magnet rotor around."},
  {start:348,end:516,label:"04  REDUCTION GEAR + DIFFERENTIAL",caption:"The reduction gear trades motor speed for torque. The differential lets the wheels turn at different speeds."},
  {start:516,end:594,label:"05  TYRE + ROAD",caption:"The tyres push back on the road. The road pushes the car forward."},
  {start:594,end:726,label:"06  REGENERATIVE BRAKING",caption:"The wheels drive the motor as a generator. Some motion energy returns to the battery."},
  {start:726,end:780,label:"SAME MOTOR. TWO JOBS.",caption:"Electricity → motion → energy recovery."},
];

const VideoFrame: React.FC = () => {
  const frame = useCurrentFrame();
  const active = beats.find((b) => frame >= b.start && frame < b.end) ?? beats[beats.length - 1];
  const fadeIn = interpolate(frame - active.start,[0,5],[0,1],{extrapolateLeft:"clamp",extrapolateRight:"clamp"});
  const titleOpacity = interpolate(frame,[0,5,32,39],[0,1,1,0],{extrapolateLeft:"clamp",extrapolateRight:"clamp"});
  return (
    <AbsoluteFill style={{backgroundColor:"#07111a",fontFamily:"Arial, sans-serif",color:"#f4f7fa"}}>
      <OffthreadVideo src={staticFile("blender-preview.mp4")} volume={0} muted />
      <AbsoluteFill style={{background:"linear-gradient(180deg,rgba(2,8,14,.70) 0%,rgba(2,8,14,0) 28%,rgba(2,8,14,0) 54%,rgba(2,8,14,.84) 100%)"}} />
      <div style={{position:"absolute",top:52,left:38,right:38,display:"flex",alignItems:"center",gap:10,opacity:.92}}>
        <div style={{width:9,height:9,borderRadius:20,background:"#00c9d5",boxShadow:"0 0 16px #00c9d5"}}/>
        <div style={{fontSize:16,letterSpacing:3,fontWeight:700}}>EKOMOTION LAB</div>
        <div style={{marginLeft:"auto",fontSize:14,letterSpacing:2,color:"#b9d2df"}}>EV SYSTEMS / 01</div>
      </div>
      <div style={{position:"absolute",top:112,left:38,right:38,opacity:titleOpacity,transform:"translateY(" + interpolate(frame,[0,7],[18,0],{extrapolateRight:"clamp"}) + "px)"}}>
        <div style={{fontSize:15,letterSpacing:4,color:"#55dce3",fontWeight:700,marginBottom:12}}>ENGINEERING EXPLAINED</div>
        <div style={{fontSize:43,lineHeight:1.03,fontWeight:800,maxWidth:410}}>HOW DOES AN ELECTRIC CAR ACTUALLY MOVE?</div>
      </div>
      <div style={{position:"absolute",left:38,right:38,bottom:86,opacity:fadeIn}}>
        <div style={{fontSize:14,letterSpacing:2.4,color:"#50e0e7",fontWeight:800,marginBottom:12}}>{active.label}</div>
        <div style={{fontSize:25,lineHeight:1.28,fontWeight:700,textShadow:"0 2px 16px rgba(0,0,0,.65)"}}>{active.caption}</div>
        <div style={{height:3,background:"rgba(255,255,255,.22)",marginTop:22,borderRadius:4,overflow:"hidden"}}>
          <div style={{height:"100%",width:(((frame-active.start)/Math.max(1,active.end-active.start))*100) + "%",background:"#16ced8"}}/>
        </div>
      </div>
      <div style={{position:"absolute",bottom:32,left:38,right:38,display:"flex",justifyContent:"space-between",fontSize:12,letterSpacing:2,color:"#a7bbc6"}}>
        <span>BATTERY → MOTOR → WHEELS</span><span>EKOMOTION V1</span>
      </div>
      <Audio src={staticFile("narration.mp3")} volume={1}/>
    </AbsoluteFill>
  );
};

export const VideoRoot: React.FC = () => (
  <Composition
    id="EVExplainer"
    component={VideoFrame}
    durationInFrames={780}
    fps={12}
    width={480}
    height={854}
  />
);