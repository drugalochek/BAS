extends Node3D
## BAS — physics-based quadcopter sandbox.
## Model: original animated model is stored at res://animated_drone.glb.
## Forward direction is -Z. F toggles FPV/external camera.

@export_file("*.glb") var model_path := "res://animated_drone.glb"
@export var drone_mass := 1.4
@export var max_tilt_degrees := 28.0
@export var max_yaw_rate := 2.0
@export var altitude_speed := 2.2
@export var orbit_distance := 7.0
@export var orbit_sensitivity := 0.008

var drone: RigidBody3D
var model: Node3D
var fpv_camera: Camera3D
var orbit_pivot: Node3D
var orbit_camera: Camera3D
var target_altitude := 2.0
var fpv_mode := false
var dragging := false
var last_mouse := Vector2.ZERO
var orbit_yaw := 0.0
var orbit_pitch := -0.25
var rotor_nodes: Array[Node3D] = []
var animation_player: AnimationPlayer

func _ready() -> void:
	_setup_world()
	_setup_ground()
	_setup_drone()
	_setup_cameras()
	_load_model()
	_print_controls()

func _setup_world() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.025, 0.055, 0.105)
	sky_mat.sky_horizon_color = Color(0.28, 0.39, 0.52)
	sky_mat.ground_bottom_color = Color(0.035, 0.045, 0.055)
	sky_mat.ground_horizon_color = Color(0.18, 0.22, 0.27)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.7, 0.82)
	env.ambient_light_energy = 0.8
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)

func _setup_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var mesh_instance := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	mesh_instance.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.075, 0.095, 0.115)
	mat.roughness = 0.95
	mesh_instance.material_override = mat
	ground.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(300, 0.2, 300)
	collision.shape = shape
	collision.position.y = -0.1
	ground.add_child(collision)
	add_child(ground)

func _setup_drone() -> void:
	drone = RigidBody3D.new()
	drone.name = "DronePhysicsBody"
	drone.mass = drone_mass
	drone.gravity_scale = 1.0
	drone.linear_damp = 0.35
	drone.angular_damp = 1.8
	drone.continuous_cd = true
	drone.can_sleep = false
	drone.position = Vector3(0, 2, 0)
	add_child(drone)

	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 0.22, 0.8)
	collider.shape = box
	drone.add_child(collider)

func _load_model() -> void:
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			model = packed.instantiate() as Node3D
			if model:
				model.name = "UserDroneModel"
				drone.add_child(model)
				_find_model_features(model)
				_center_model_visuals()
				if animation_player:
					_play_animation(["hover", "Hover", "Armature|hover"])
					if not animation_player.is_playing():
						var clips := animation_player.get_animation_list()
						if not clips.is_empty():
							animation_player.play(clips[0])
				return
	push_error("Original drone model not found: %s. No placeholder model will be spawned." % model_path)

func _find_model_features(node: Node) -> void:
	if node is AnimationPlayer:
		animation_player = node
	if node is Node3D:
		var n := node.name.to_lower()
		if "rotor" in n or "propeller" in n or "prop_" in n:
			rotor_nodes.append(node as Node3D)
	for child in node.get_children():
		_find_model_features(child)

func _center_model_visuals() -> void:
	# Keep imported hierarchy and animations intact; only normalize its root transform.
	model.position = Vector3.ZERO

func _create_preview_model() -> void:
	model = Node3D.new()
	model.name = "PreviewQuadcopter"
	drone.add_child(model)
	var body_mat := _mat(Color(0.12, 0.18, 0.25), 0.35)
	var blue := _mat(Color(0.06, 0.48, 0.9), 0.28)
	var dark := _mat(Color(0.025, 0.035, 0.05), 0.45)
	var lens := _mat(Color(0.01, 0.025, 0.045), 0.12)
	_box(model, "Fuselage", Vector3(0.72, 0.2, 0.82), Vector3(0, 0, 0), body_mat)
	_box(model, "Camera housing", Vector3(0.28, 0.2, 0.16), Vector3(0, -0.015, -0.43), body_mat)
	_sphere(model, "FPV lens", 0.075, Vector3(0, -0.015, -0.525), lens)
	var points := [Vector3(-0.9,0,-0.9), Vector3(0.9,0,-0.9), Vector3(-0.9,0,0.9), Vector3(0.9,0,0.9)]
	for i in range(points.size()):
		var p: Vector3 = points[i]
		var arm := _box(model, "Arm_%d" % i, Vector3(1.3,0.07,0.1), Vector3(p.x*0.48,0,p.z*0.48), body_mat)
		arm.rotation.y = atan2(p.z,p.x)
		_cylinder(model, "Motor_%d" % i, 0.14, 0.13, p, blue)
		var rotor := _box(model, "Rotor_%d" % i, Vector3(0.82,0.025,0.075), Vector3(p.x,0.105,p.z), dark)
		rotor_nodes.append(rotor)
	_box(model, "Landing_skid_L", Vector3(0.07,0.28,0.75), Vector3(-0.28,-0.22,0), dark)
	_box(model, "Landing_skid_R", Vector3(0.07,0.28,0.75), Vector3(0.28,-0.22,0), dark)

func _deadzone(value: float, zone: float = 0.16) -> float:
	return 0.0 if absf(value) < zone else signf(value) * (absf(value) - zone) / (1.0 - zone)

func _mat(color: Color, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.42
	return m

func _box(parent: Node3D, n: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _sphere(parent: Node3D, n: String, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _cylinder(parent: Node3D, n: String, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _setup_cameras() -> void:
	fpv_camera = Camera3D.new()
	fpv_camera.name = "FPVCamera"
	fpv_camera.position = Vector3(0, 0.12, -0.48)
	fpv_camera.rotation_degrees = Vector3(-2, 0, 0)
	fpv_camera.fov = 105.0
	fpv_camera.near = 0.03
	drone.add_child(fpv_camera)

	orbit_pivot = Node3D.new()
	orbit_pivot.name = "ExternalCameraPivot"
	add_child(orbit_pivot)
	orbit_camera = Camera3D.new()
	orbit_camera.name = "ExternalCamera"
	orbit_camera.position = Vector3(0, 1.8, orbit_distance)
	orbit_camera.fov = 60.0
	orbit_camera.current = true
	orbit_pivot.add_child(orbit_camera)
	_update_orbit_camera()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(drone):
		return

	# Gamepad input is used only inside this arcade sandbox.
	var forward := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var strafe := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var lift := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	var yaw_input := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad_id: int = pads[0]
		var stick_x := _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_X))
		var stick_y := _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_Y))
		var yaw_axis := _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_X))
		var trigger_left := (Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_LEFT) + 1.0) * 0.5
		var trigger_right := (Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_RIGHT) + 1.0) * 0.5
		strafe = clampf(strafe + stick_x, -1.0, 1.0)
		forward = clampf(forward - stick_y, -1.0, 1.0)
		lift = clampf(lift + trigger_right - trigger_left, -1.0, 1.0)
		yaw_input = clampf(yaw_input + yaw_axis, -1.0, 1.0)
	target_altitude = maxf(0.35, target_altitude + lift * altitude_speed * delta)

	# Closed-loop altitude hold: gravity compensation + proportional/derivative correction.
	var altitude_error := target_altitude - drone.global_position.y
	var vertical_speed_error := -drone.linear_velocity.y
	var lift_accel := 9.8 + altitude_error * 5.0 + vertical_speed_error * 3.2
	lift_accel = clampf(lift_accel, 0.0, 22.0)
	drone.apply_central_force(Vector3.UP * drone.mass * lift_accel)

	# Tilt controls produce believable acceleration; no teleporting the model.
	var pitch_input := -forward
	var roll_input := -strafe
	var max_tilt := deg_to_rad(max_tilt_degrees)
	var right_axis := drone.global_basis.x
	var up_axis := drone.global_basis.y
	var forward_axis := drone.global_basis.z
	var local_up := drone.global_basis.inverse() * Vector3.UP
	# Rate controller plus self-leveling correction: release the keys and the frame settles.
	var desired_pitch_rate := pitch_input * max_tilt * 2.2
	var desired_roll_rate := roll_input * max_tilt * 2.2
	var pitch_torque := (desired_pitch_rate - drone.angular_velocity.dot(right_axis)) * 4.0 + local_up.z * 7.0
	var roll_torque := (desired_roll_rate - drone.angular_velocity.dot(forward_axis)) * 4.0 - local_up.x * 7.0
	var yaw_torque := (yaw_input * max_yaw_rate - drone.angular_velocity.dot(up_axis)) * 3.0
	drone.apply_torque(right_axis * pitch_torque)
	drone.apply_torque(forward_axis * roll_torque)
	drone.apply_torque(up_axis * yaw_torque)

	var horizontal_velocity := drone.linear_velocity
	horizontal_velocity.y = 0.0
	if horizontal_velocity.length() > 18.0:
		drone.linear_velocity.x = horizontal_velocity.normalized().x * 18.0
		drone.linear_velocity.z = horizontal_velocity.normalized().z * 18.0

	# Spin visible propellers with throttle/altitude demand.
	var rotor_speed := 18.0 + lift_accel * 2.0
	for rotor in rotor_nodes:
		if is_instance_valid(rotor):
			rotor.rotate_y(delta * rotor_speed)

	orbit_pivot.global_position = drone.global_position
	if not fpv_mode:
		_update_orbit_camera()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				_toggle_camera()
			KEY_R:
				_reset_drone()
			KEY_1:
				_play_animation(["hover", "Hover"])
			KEY_2:
				_play_animation(["exploded_view", "Exploded_View", "Exploded View"])
			KEY_3:
				_play_animation(["step_by_step", "Step_by_step", "Step By Step"])
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if not fpv_mode:
			if b.button_index == MOUSE_BUTTON_RIGHT:
				dragging = b.pressed
				last_mouse = b.position
			elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
				orbit_distance = maxf(2.0, orbit_distance - 0.6)
				_update_orbit_camera()
			elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				orbit_distance = minf(18.0, orbit_distance + 0.6)
				_update_orbit_camera()
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if fpv_mode:
			# FPV look is rate-controlled by body torque; cursor is captured in this mode.
			drone.apply_torque(drone.global_basis.y * -m.relative.x * 0.035)
			drone.apply_torque(drone.global_basis.x * -m.relative.y * 0.025)
		elif dragging:
			var d: Vector2 = m.position - last_mouse
			last_mouse = m.position
			orbit_yaw -= d.x * orbit_sensitivity
			orbit_pitch = clampf(orbit_pitch - d.y * orbit_sensitivity, -1.0, 0.25)
			_update_orbit_camera()

func _toggle_camera() -> void:
	fpv_mode = not fpv_mode
	fpv_camera.current = fpv_mode
	orbit_camera.current = not fpv_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if fpv_mode else Input.MOUSE_MODE_VISIBLE
	print("Camera: ", "FPV" if fpv_mode else "External")

func _update_orbit_camera() -> void:
	if not is_instance_valid(orbit_pivot):
		return
	orbit_pivot.rotation = Vector3(orbit_pitch, orbit_yaw, 0)
	orbit_camera.position = Vector3(0, 1.2, orbit_distance)
	orbit_camera.look_at(drone.global_position + Vector3(0, 0.1, 0), Vector3.UP)

func _reset_drone() -> void:
	drone.global_position = Vector3(0, 2, 0)
	drone.global_rotation = Vector3.ZERO
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	target_altitude = 2.0
	orbit_yaw = 0.0
	orbit_pitch = -0.25
	orbit_distance = 7.0
	_update_orbit_camera()

func _play_animation(candidates: Array[String]) -> void:
	if not animation_player:
		return
	for candidate in candidates:
		if animation_player.has_animation(candidate):
			animation_player.play(candidate)
			print("Playing animation: ", candidate)
			return
	print("Animation not found. Available: ", animation_player.get_animation_list())

func _print_controls() -> void:
	print("BAS controls: WASD = tilt/flight | Q/E = descend/ascend | arrows = yaw | F = FPV/external | RMB drag = orbit | wheel = zoom | R = reset | 1-3 = model clips")
