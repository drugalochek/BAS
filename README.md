# BAS — Drone Sandbox

Godot 4 arcade drone sandbox. Starts in the onboard FPV camera mounted at the corrected nose of the original drone model. The visual model is placed under a separate 180-degree correction pivot, so its front/back correction does not rotate or corrupt the physics body or camera rig. Flight-forward is +Z.

## Keyboard

- **W / S** — pitch forward / backward
- **A / D** — roll left / right
- **Up / Down arrows** — climb / descend; hold Down to land on the ground
- **Left / Right arrows** — yaw left / right
- **Space** — toggle motors off/on; when switched off, the drone descends under gravity and settles on the ground
- **V** — switch to external follow camera
- **R** — reset and restart motors

## Gamepad

- **Left stick vertical** — climb / descend
- **Left stick horizontal** — yaw left / right
- **Right stick vertical** — pitch forward / backward
- **Right stick horizontal** — roll left / right

## Camera

Onboard FPV is active by default. Mouse movement looks around from the camera mounted at the model's corrected nose. V switches to the external follow camera; in that mode, hold right mouse button and drag to orbit, and use the wheel to zoom.

## Model and physics

Original model: `animated_drone.glb`. The script calculates mesh bounds, scales and centers the model, then applies the front/back correction on a separate visual pivot. The physics body uses a rigid-body collider, gravity, damped attitude response, altitude hold, and a ground-rest state. Lower the altitude target to the ground or switch motors off with Space to stop the drone.

This is an arcade game prototype, not a real-world aircraft controller.
