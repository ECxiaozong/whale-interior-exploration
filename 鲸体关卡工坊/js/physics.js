// Keep this configuration in sync with physics.json.
// prettier-ignore
export default {
  "revision": "12/01",
  "units": "tiles-seconds",
  "simulationHz": 60,
  "movement": {
    "gravity": 46,
    "fallSpeed": 22,
    "walkSpeed": 6.8,
    "jumpHeight": 3.01,
    "apexSpeed": 2.2,
    "apexGravityMultiplier": 0.62,
    "jumpCut": 0.48,
    "jumpBufferSeconds": 0.12,
    "coyoteSeconds": 0.09
  },
  "shrimp": {
    "reach": 1.35,
    "airRecoilTiles": 3,
    "hardRecoilTiles": 5,
    "hardSideLiftTiles": 2.8,
    "recoilSeconds": 0.18,
    "glideSeconds": 0.14,
    "glideGravityMultiplier": 0.08,
    "fireBufferSeconds": 0.1,
    "sweepWidth": 0.75,
    "inflatedMultiplier": 0.75,
    "cooldownSeconds": 0.12,
    "hardHitstopFrames": 2,
    "boneBoxSlideTiles": 3,
    "boneBoxSlideSpeed": 14
  },
  "puffer": {
    "size": 1.5,
    "walkSpeed": 4.8,
    "fallGravityMultiplier": 0.24,
    "fallSpeedMultiplier": 0.28,
    "horizontalWindSpeed": 12,
    "verticalWindSpeed": 10.5,
    "verticalWindAcceleration": 65,
    "maxWindStrength": 5
  },
  "octopus": {
    "clingReach": 0.42,
    "clingSpeed": 2.6,
    "plugReach": 0.65,
    "plugHoldSeconds": 0.35,
    "releaseCooldownSeconds": 0.22,
    "shotReleaseCooldownSeconds": 0.15,
    "boxPullReach": 0.38
  }
};
