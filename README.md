# BAS — Drone Sandbox

Godot 4 arcade drone sandbox with a rigid-body flight prototype, automatic model sizing, FPV as the default view, and an optional external follow camera.

## Original model

The original model is included at:

`animated_drone.glb`

At startup, the project calculates the visible mesh bounds, uniformly scales the model to a sensible in-game size, and centers it on the physics body. It keeps the imported model hierarchy and animation tracks intact. The GLTF forward direction is treated as **-Z**, with **+X** as the right side.

## Controls

- **W / S** — forward / backward
- **A / D** — left / right
- **E / Q** — altitude target up / down
- **Left / Right arrows** — yaw
- **Gamepad:** left stick — movement; right stick horizontal — yaw; triggers — altitude target
- **Mouse in FPV** — look around from the drone camera
- **V** — switch FPV / external follow camera
- **External camera:** hold right mouse button and drag to orbit; mouse wheel to zoom
- **R** — reset

## Automatic animations

The project automatically starts an ambient/hover/idle animation when one is available. If the model contains a flight/movement animation, it switches to that while moving and returns to hover/idle when stationary. Demonstration clips such as exploded-view and step-by-step are not played at random or bound to number keys.

## Flight model

The drone is a `RigidBody3D` with gravity, damping, collision, altitude-hold feedback, and torque-based attitude control. This is a playable arcade prototype, not a calibrated real-world multirotor simulator.

## Run

1. Install Godot 4.3 or newer.
2. Open `project.godot`.
3. Press F6/F5 or Run Project.
