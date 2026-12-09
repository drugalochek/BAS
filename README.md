# BAS — Drone Sandbox

Godot 4 quadcopter sandbox with a rigid-body flight controller, altitude hold, an FPV camera mounted to the drone, and an external follow camera.

## Add the original drone model

The original animated model is included in the repository root:

`animated_drone.glb`

The imported GLB is instanced under the in-game physics body so it follows movement and collisions. The placeholder preview has been disabled; if the original asset is missing, the project reports an error instead of showing primitive geometry. The script searches its hierarchy for an `AnimationPlayer` and rotor/propeller nodes. If your model uses a different forward axis, scale, or rotor naming, adjust the model root in the Inspector or tell me its hierarchy so I can map it precisely.

## Controls

- **W / S** — pitch forward / backward
- **A / D** — roll left / right
- **E / Q** — increase / decrease altitude target
- **Left / Right arrows** — yaw
- **Gamepad:** left stick — in-game movement axes; right stick horizontal — yaw; triggers — altitude target up/down
- **F** — switch FPV camera / external camera
- **FPV mode:** mouse movement controls aircraft yaw/pitch; cursor is captured
- **External mode:** right mouse drag orbits; mouse wheel zooms
- **R** — reset aircraft
- **1 / 2 / 3** — play hover / exploded-view / step-by-step animation when present

## Flight model

The drone is a `RigidBody3D` with mass, gravity, linear/angular damping, a collision shape, altitude-hold feedback, and torque-based attitude control. Flight inputs apply forces and torques rather than moving the model by changing its position. The ground is a static collision body.

This is a playable prototype controller, not a calibrated real-world multirotor simulator. Motor mixing, battery discharge, per-motor thrust curves, aerodynamic drag, and prop wash are not yet modeled.

## Run

1. Install Godot 4.3 or newer.
2. Open `project.godot`.
3. Press F6/F5 or Run Project.

## Project structure

```
BAS/
├── animated_drone.glb       # original animated drone model
├── scenes/
│   └── main.tscn
├── scripts/
│   └── drone_viewer.gd
└── project.godot
```
