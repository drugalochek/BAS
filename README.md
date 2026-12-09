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

The GLB's camera/nose end is aligned to the sandbox's **+Z forward** direction using a 180-degree correction on the visual pivot only. The physics body and its axes are not rotated by that correction. This keeps the model's real camera end facing the direction the drone flies.

The onboard FPV Camera3D follows the imported `camera_jnt` bone, while its view direction is explicitly aligned to the drone's forward axis. The script makes mesh nodes or material surfaces named for the camera, lens, or gimbal **88% transparent**, so the camera assembly does not block the FPV view. The camera part is also prevented from casting a dark shadow across the view.

In FPV mode, mouse movement looks around; moving the mouse right looks right. Press **V** for the external follow view, which stays behind the drone. In external mode, hold the right mouse button and drag to orbit, and use the mouse wheel to zoom.

## Landing gear and physics

The visible model already has four landing legs. The sandbox adds four matching foot collision shapes, so the rigid body can rest on those feet instead of balancing on the center chassis collider. The central collider is kept above the foot contact points. Switching motors off lets the arcade physics bring the model down onto its landing gear.

The physics and controls are for a fictional arcade game prototype, not a real-world aircraft controller.
