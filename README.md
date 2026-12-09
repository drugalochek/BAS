# BAS — Drone Sandbox

A Godot 4 starter project for viewing and testing the animated drone model, with an orbit camera and runtime animation controls.

## Setup

1. Install **Godot 4.3 or newer**.
2. Extract the supplied drone archive.
3. Copy `source/drone_gltf.glb` into this project as:
   `assets/drone_gltf.glb`
4. Open `project.godot` in Godot and run the project.

The model archive is not included in this repository yet; it is a separate ~30 MB binary asset. Until you add it, the project automatically displays a procedural preview quadcopter, ground plane, lighting, and sky. Keep the GLB at the exact path above, or change `model_path` on the root BAS node in the Inspector.

## Controls

- **Right mouse button + drag** — orbit camera
- **Mouse wheel** — zoom
- **W / A / S / D** — move drone horizontally
- **Q / E** — move drone down / up
- **1** — hover animation
- **2** — exploded view animation
- **3** — step-by-step animation
- **R** — reset camera

The script searches the imported GLB hierarchy for an `AnimationPlayer` and checks animation names before playing them. If a clip name differs in the imported model, the available names are printed to the Godot Output panel.

## Project structure

```
BAS/
├── assets/                 # Add drone_gltf.glb here
├── scenes/
│   └── main.tscn
├── scripts/
│   └── drone_viewer.gd
└── project.godot
```
