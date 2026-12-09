# BAS — Drone Sandbox

Godot 4 arcade drone sandbox using the original `animated_drone.glb` model.

## Keyboard

- **A / D** — bank left / right (roll).
- **W / S** — rise / descend (altitude).
- **Up / Down arrows** — pitch forward / backward.
- **Left / Right arrows** — yaw left / right.
- **Space** — toggle motors. With motors off, the drone descends and settles onto its four landing feet.
- **V** — switch between onboard FPV and external follow camera.
- **R** — reset.

## Gamepad

- **Left stick vertical** — altitude.
- **Left stick horizontal** — yaw.
- **Right stick vertical** — pitch.
- **Right stick horizontal** — roll.

## Camera and model axes

The original GLB's camera/nose end is already on the sandbox's **+Z forward** side. The imported model is not flipped: the physics body and visible camera face the same direction.

The onboard FPV Camera3D follows the imported `camera_jnt` bone. Its view direction is explicitly aligned to the drone's +Z forward axis, so imported bone rotation cannot make the camera look backwards. The actual camera housing is the imported mesh under the `camera.119_119` node (mesh `Object_183`); the script makes that housing **88% transparent** and disables its shadow so it does not block the FPV view.

In FPV mode, moving the mouse right looks right. Press **V** for the external follow view, which stays behind the drone on its -Z side. In external mode, hold the right mouse button and drag to orbit, and use the mouse wheel to zoom.

## Landing gear and physics

The visible model already has four landing legs. The sandbox adds four matching foot collision shapes, so the rigid body can rest on those feet instead of balancing on the center chassis collider. The central collider is kept above the foot contact points. Switching motors off lets the arcade physics bring the model down onto its landing gear.

The physics and controls are for a fictional arcade game prototype, not a real-world aircraft controller.
