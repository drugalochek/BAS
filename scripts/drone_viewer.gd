extends Node3D
## BAS — arcade drone sandbox. Imported GLTF convention: forward is -Z, right is +X.

@export_file("*.glb") var model_path := "res://animated_drone.glb"
@export var drone_mass := 1.4
@export var max_tilt_degrees := 28.0
@export var max_yaw_rate := 2.0
@export var altitude_speed := 2.2
@export var orbit_distance := 5.0
@export var orbit_sensitivity := 0.008
@export var model_target_size := 1.8

var drone: RigidBody3D
var model: Node3D
var fpv_camera: Camera3D
var orbit_pivot: Node3D
var orbit_camera: Camera3D
var target_altitude := 2.0
var fpv_mode := true
var dragging := false
var last_mouse := Vector2.ZERO
var orbit_yaw := 0.0
var orbit_pitch := -0.22
var fpv_yaw := 0.0
var fpv_pitch := 0.0
var animation_player: AnimationPlayer
var hover_animation := ""
var flight_animation := ""
var active_motion_animation := ""
var rotor_nodes: Array[Node3D] = []
var model_bounds := AABB(Vector3(-0.9, -0.3, -0.9), Vector3(1.8, 0.6, 1.8))

func _ready() -> void:
	_setup_world()
	_setup_ground()
	_setup_drone()
	_load_model()
	_setup_cameras()
	_set_camera_mode(true)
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
	box.size = Vector3(0.9, 0.28, 0.9)
	collider.shape = box
	drone.add_child(collider)

func _load_model() -> void:
	if not ResourceLoader.exists(model_path):
		push_error("Original drone model not found: %s" % model_path)
		return
	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Could not import drone model: %s" % model_path)
		return
	model = packed.instantiate() as Node3D
	if model == null:
		push_error("The root of the drone model is not Node3D.")
		return
	model.name = "OriginalDroneModel"
	drone.add_child(model)
	_find_model_features(model)
	_normalize_model_size_and_origin()
	_choose_automatic_animations()

func _find_model_features(node: Node) -> void:
	if node is AnimationPlayer and animation_player == null:
		animation_player = node as AnimationPlayer
	if node is Node3D:
		var node_name := node.name.to_lower()
		if "rotor" in node_name or "propeller" in node_name or "prop_" in node_name:
			rotor_nodes.append(node as Node3D)
	for child in node.get_children():
		_find_model_features(child)

func _normalize_model_size_and_origin() -> void:
	var found_bounds := false
	var combined := AABB()
	for node in _get_mesh_nodes(model):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var relative_transform := model.global_transform.affine_inverse() * mesh_node.global_transform
		var mesh_bounds: AABB = mesh_node.get_aabb() * relative_transform
		if not found_bounds:
			combined = mesh_bounds
			found_bounds = true
		else:
			combined = combined.merge(mesh_bounds)
	if not found_bounds or combined.size.length() < 0.001:
		push_warning("Could not calculate model bounds; keeping imported size.")
		return

	model_bounds = combined
	var largest_axis := maxf(combined.size.x, maxf(combined.size.y, combined.size.z))
	var uniform_scale := model_target_size / maxf(largest_axis, 0.001)
	model.scale = Vector3.ONE * uniform_scale
	model.position = -combined.get_center() * uniform_scale
	model_bounds = AABB(-combined.size * uniform_scale * 0.5, combined.size * uniform_scale)
	print("Drone model normalized. Bounds: ", model_bounds.size, " scale: ", uniform_scale)

func _get_mesh_nodes(root: Node) -> Array[Node]:
	var result: Array[Node] = []
	if root is MeshInstance3D:
		result.append(root)
	for child in root.get_children():
		result.append_array(_get_mesh_nodes(child))
	return result

func _choose_automatic_animations() -> void:
	if animation_player == null:
		return
	var names := animation_player.get_animation_list()
	for clip in names:
		var lower := clip.to_lower()
		if ("hover" in lower or "idle" in lower or "stand" in lower) and not _is_instructional_clip(lower):
			hover_animation = clip
			break
	for clip in names:
		var lower := clip.to_lower()
		if ("fly" in lower or "flight" in lower or "move" in lower or "forward" in lower) and not _is_instructional_clip(lower):
			flight_animation = clip
			break
	if hover_animation == "" and flight_animation == "":
		for clip in names:
			if not _is_instructional_clip(clip.to_lower()):
				hover_animation = clip
				break
	if hover_animation != "":
		_play_motion_animation(hover_animation)
	elif flight_animation != "":
		_play_motion_animation(flight_animation)
	else:
		print("No ambient/flight animation found; leaving authored demonstration clips untouched.")

func _is_instructional_clip(clip_name: String) -> bool:
	return "explode" in clip_name or "step" in clip_name or "assembly" in clip_name or "disassembly" in clip_name

func _play_motion_animation(clip_name: String) -> void:
	if animation_player == null or clip_name == "" or active_motion_animation == clip_name:
		return
	if not animation_player.has_animation(clip_name):
		return
	var clip := animation_player.get_animation(clip_name)
	clip.loop_mode = Animation.LOOP_LINEAR
	animation_player.play(clip_name)
	active_motion_animation = clip_name
	print("Automatic animation: ", clip_name)

func _setup_cameras() -> void:
	fpv_camera = Camera3D.new()
	fpv_camera.name = "FPVCamera"
	# GLTF forward is -Z; place the lens near the front of the normalized model.
	fpv_camera.position = Vector3(0.0, clampf(model_bounds.size.y * 0.10, 0.04, 0.16), -model_bounds.size.z * 0.43)
	fpv_camera.rotation = Vector3.ZERO
	fpv_camera.fov = 100.0
	fpv_camera.near = 0.025
	drone.add_child(fpv_camera)

	orbit_pivot = Node3D.new()
	orbit_pivot.name = "ExternalCameraPivot"
	add_child(orbit_pivot)
	orbit_camera = Camera3D.new()
	orbit_camera.name = "ExternalCamera"
	orbit_camera.fov = 60.0
	orbit_pivot.add_child(orbit_camera)
	orbit_pivot.global_position = drone.global_position
	_update_orbit_camera()

func _deadzone(value: float, zone: float = 0.16) -> float:
	return 0.0 if absf(value) < zone else signf(value) * (absf(value) - zone) / (1.0 - zone)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(drone):
		return

	var forward := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var strafe := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var lift := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	var yaw_input := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad_id: int = pads[0]
		strafe = clampf(strafe + _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_X)), -1.0, 1.0)
		forward = clampf(forward - _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_Y)), -1.0, 1.0)
		yaw_input = clampf(yaw_input + _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_X)), -1.0, 1.0)
		var trigger_left := (Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_LEFT) + 1.0) * 0.5
		var trigger_right := (Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_RIGHT) + 1.0) * 0.5
		lift = clampf(lift + trigger_right - trigger_left, -1.0, 1.0)

	target_altitude = maxf(0.35, target_altitude + lift * altitude_speed * delta)
	var altitude_error := target_altitude - drone.global_position.y
	var vertical_speed_error := -drone.linear_velocity.y
	var lift_accel := clampf(9.8 + altitude_error * 5.0 + vertical_speed_error * 3.2, 0.0, 22.0)
	drone.apply_central_force(Vector3.UP * drone.mass * lift_accel)

	# World-relative controls: W = forward (-Z), D = right (+X).
	var pitch_input := -forward
	var roll_input := -strafe
	var max_tilt := deg_to_rad(max_tilt_degrees)
	var right_axis := drone.global_basis.x
	var up_axis := drone.global_basis.y
	var forward_axis := drone.global_basis.z
	var local_up := drone.global_basis.inverse() * Vector3.UP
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

	var moving := Vector2(drone.linear_velocity.x, drone.linear_velocity.z).length() > 1.2 or absf(forward) + absf(strafe) > 0.25
	if moving and flight_animation != "":
		_play_motion_animation(flight_animation)
	elif not moving and hover_animation != "":
		_play_motion_animation(hover_animation)

	# Only add procedural rotor spin if no authored motion clip is driving them.
	if active_motion_animation == "" or animation_player == null:
		var rotor_speed := 12.0 + lift_accel * 1.5
		for rotor in rotor_nodes:
			if is_instance_valid(rotor):
				rotor.rotate_y(delta * rotor_speed)

	orbit_pivot.global_position = drone.global_position
	if not fpv_mode:
		_update_orbit_camera()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V:
			_set_camera_mode(not fpv_mode)
		elif event.keycode == KEY_R:
			_reset_drone()
	if event is InputEventMouseButton and not fpv_mode:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			dragging = button.pressed
			last_mouse = button.position
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit_distance = maxf(2.0, orbit_distance - 0.5)
			_update_orbit_camera()
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit_distance = minf(14.0, orbit_distance + 0.5)
			_update_orbit_camera()
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if fpv_mode:
			fpv_yaw = wrapf(fpv_yaw - motion.relative.x * 0.0025, -PI, PI)
			fpv_pitch = clampf(fpv_pitch - motion.relative.y * 0.0025, deg_to_rad(-75), deg_to_rad(75))
			fpv_camera.rotation = Vector3(fpv_pitch, fpv_yaw, 0.0)
		elif dragging:
			var mouse_delta: Vector2 = motion.position - last_mouse
			last_mouse = motion.position
			orbit_yaw -= mouse_delta.x * orbit_sensitivity
			orbit_pitch = clampf(orbit_pitch - mouse_delta.y * orbit_sensitivity, -1.0, 0.25)
			_update_orbit_camera()

func _set_camera_mode(use_fpv: bool) -> void:
	fpv_mode = use_fpv
	if is_instance_valid(fpv_camera):
		fpv_camera.current = fpv_mode
	if is_instance_valid(orbit_camera):
		orbit_camera.current = not fpv_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if fpv_mode else Input.MOUSE_MODE_VISIBLE
	print("Camera mode: ", "FPV" if fpv_mode else "External")

func _update_orbit_camera() -> void:
	if not is_instance_valid(orbit_pivot) or not is_instance_valid(orbit_camera):
		return
	orbit_pivot.rotation = Vector3(orbit_pitch, orbit_yaw, 0.0)
	orbit_camera.position = Vector3(0.0, 1.0, orbit_distance)
	orbit_camera.look_at(drone.global_position + Vector3(0.0, 0.1, 0.0), Vector3.UP)

func _reset_drone() -> void:
	drone.global_position = Vector3(0.0, 2.0, 0.0)
	drone.global_rotation = Vector3.ZERO
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	target_altitude = 2.0
	fpv_yaw = 0.0
	fpv_pitch = 0.0
	fpv_camera.rotation = Vector3.ZERO
	orbit_yaw = 0.0
	orbit_pitch = -0.22
	orbit_distance = 5.0
	_update_orbit_camera()

func _print_controls() -> void:
	print("BAS: FPV starts by default | WASD move | Q/E altitude | arrows yaw | V external/FPV | R reset")
