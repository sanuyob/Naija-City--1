import React from "react";
import { Composition } from "remotion";
import { Explainer } from "./Explainer";

export const RemotionRoot: React.FC = () => (
  <Composition
    id="ElectricCarExplainer"
    component={Explainer}
    durationInFrames={1680}
    fps={24}
    width={720}
    height={1280}
    defaultProps={{}}
  />
);
