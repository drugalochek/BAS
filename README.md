# BAS — Drone Sandbox

Godot 4 arcade drone sandbox. FPV camera is active at startup; the imported model is normalized to a practical in-game size and its nose is reversed so the visual forward direction is +Z.

## Controls

**Keyboard**
- **W / S** — pitch forward / backward
- **A / D** — roll left / right
- **Up / Down arrows** — raise / lower altitude target; hold Down to settle onto the ground
- **Left / Right arrows** — yaw
- **V** — switch to external follow camera
- **R** — reset

**Gamepad**
- **Left stick vertical** — altitude up / down
- **Left stick horizontal** — yaw left / right
- **Right stick vertical** — pitch forward / backward
- **Right stick horizontal** — roll left / right

FPV mouse movement looks around from the onboard camera. The landing state cuts the arcade lift once the drone is near the ground and settled, allowing it to rest on the ground collider.

## Automatic animations

An available idle/hover clip is selected at startup. A flight/movement clip is used while moving and hover/idle resumes when stationary. Demonstration clips (exploded view, step-by-step) are not triggered by keys.

## Model

Original model: `animated_drone.glb`. The script calculates mesh bounds, uniformly scales and centers the model, then rotates the visual model 180 degrees around Y to reverse front/back. The FPV lens is mounted near the new nose.

## Run

1. Install Godot 4.3 or newer.
2. Open `project.godot`.
3. Press F6/F5 or Run Project.

This is an arcade game prototype, not a real-world aircraft controller.
