# BAS — Drone Sandbox

Godot 4 arcade drone sandbox using the original `animated_drone.glb` model.

## Keyboard

- **A / D** — bank left / right (roll).
- **W / S** — rise / descend (altitude).
- **Up / Down arrows** — pitch forward / backward.
- **Left / Right arrows** — yaw left / right.
- **Space** — toggle motors. With motors off, the drone falls and settles onto its four landing feet.
- **V** — switch between onboard FPV and external follow camera.
- **R** — reset.

## Gamepad

- **Left stick vertical** — altitude.
- **Left stick horizontal** — yaw.
- **Right stick vertical** — pitch.
- **Right stick horizontal** — roll.

## Camera

The GLB does not contain a Camera3D object. It contains the actual camera assembly and a rig bone named `camera_jnt`. The FPV Camera3D is attached to that bone with `BoneAttachment3D`, so it follows the model's camera mount rather than an arbitrary point on the chassis. The model is no longer flipped 180 degrees; the camera mount is on the model's +Z end, which is the forward end used by the sandbox.

In FPV mode, mouse movement looks around. Press **V** for the external view; hold the right mouse button and drag to orbit, and use the mouse wheel to zoom.

## Landing gear and physics

The visible model already has four landing legs. The sandbox adds four matching foot collision shapes, so the rigid body can rest on the feet instead of balancing on the center chassis collider. The central collider is kept above the foot contact points. Switching motors off lets the arcade physics bring the model down onto its landing gear.

The physics and controls are for a fictional arcade game prototype, not a real-world aircraft controller.
