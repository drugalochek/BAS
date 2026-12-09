extends Node3D
## BAS arcade drone sandbox. The imported camera/nose is already on the +Z flight axis.

@export_file("*.glb") var model_path := "res://animated_drone.glb"
@export var drone_mass := 1.4
@export var max_tilt_degrees := 22.0
@export var max_yaw_rate := 1.35
@export var altitude_speed := 1.5
@export var orbit_distance := 5.0
@export var orbit_sensitivity := 0.008
@export var model_target_size := 1.8
@export var ground_rest_height := 0.14

var drone: RigidBody3D
var model: Node3D
var visual_pivot: Node3D
var fpv_camera: Camera3D
var orbit_pivot: Node3D
var orbit_camera: Camera3D
var target_altitude := 2.0
var fpv_mode := true
var motors_on := true
var landed := false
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
var camera_bone_found := false
var transparent_camera_parts := 0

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
	drone.linear_damp = 1.8
	drone.angular_damp = 4.0
	drone.continuous_cd = true
	drone.can_sleep = false
	drone.position = Vector3(0, 2, 0)
	add_child(drone)

	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.12, 0.7)
	collider.shape = box
	collider.position.y = -0.02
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

	visual_pivot = Node3D.new()
	visual_pivot.name = "OriginalModelPivot"
	# The original GLB camera mount is already on +Z. Keep the imported orientation.
	drone.add_child(visual_pivot)
	model.name = "OriginalDroneModel"
	visual_pivot.add_child(model)

	_find_model_features(model)
	_make_camera_parts_transparent(model)
	_normalize_model_size_and_origin()
	_setup_landing_gear()
	_setup_model_camera()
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

func _looks_like_camera_part(label: String) -> bool:
	var lower := label.to_lower()
	return "camera" in lower or "lens" in lower or "gimbal" in lower or "cam_" in lower or lower.begins_with("cam")

func _make_camera_parts_transparent(node: Node, parent_label: String = "") -> void:
	# GLB imports this part as Object_183; its parent chain contains camera.119_119.
	# Carry ancestor names so the real camera mesh is found despite its generic mesh name.
	var ancestry_label := (parent_label + " " + node.name).to_lower()
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		var mesh_label := ""
		if mesh_instance.mesh != null:
			mesh_label = mesh_instance.mesh.resource_name.to_lower()
		var part_label := ancestry_label + " " + mesh_label
		var is_camera_body := _looks_like_camera_part(part_label) and not ("camera_base" in part_label) and not ("screw" in part_label)
		if is_camera_body:
			mesh_instance.transparency = 0.88
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			transparent_camera_parts += 1
		elif mesh_instance.mesh != null:
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var surface_label: String = str(mesh_instance.mesh.surface_get_name(surface_index)).to_lower()
				var surface_material := mesh_instance.get_active_material(surface_index)
				if surface_material != null:
					surface_label += " " + surface_material.resource_name.to_lower()
				if _looks_like_camera_part(surface_label) and not ("screw" in surface_label):
					if surface_material is StandardMaterial3D:
						var transparent_material := (surface_material as StandardMaterial3D).duplicate() as StandardMaterial3D
						transparent_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						var tint := transparent_material.albedo_color
						tint.a = 0.14
						transparent_material.albedo_color = tint
						transparent_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
						mesh_instance.set_surface_override_material(surface_index, transparent_material)
						mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						transparent_camera_parts += 1
	for child in node.get_children():
		_make_camera_parts_transparent(child, ancestry_label)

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
	var largest_axis := maxf(combined.size.x, maxf(combined.size.y, combined.size.z))
	var uniform_scale := model_target_size / maxf(largest_axis, 0.001)
	model.scale = Vector3.ONE * uniform_scale
	model.position = -combined.get_center() * uniform_scale
	model_bounds = AABB(-combined.size * uniform_scale * 0.5, combined.size * uniform_scale)
	print("Model size normalized: ", model_bounds.size)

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

func _is_instructional_clip(clip_name: String) -> bool:
	return "explode" in clip_name or "step" in clip_name or "assembly" in clip_name or "disassembly" in clip_name

func _play_motion_animation(clip_name: String) -> void:
	if animation_player == null or clip_name == "" or active_motion_animation == clip_name:
		return
	if not animation_player.has_animation(clip_name):
		return
	animation_player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	animation_player.play(clip_name)
	active_motion_animation = clip_name

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _setup_model_camera() -> void:
	# The imported GLB has no Camera3D resource. Its actual camera is a skinned
	# model part driven by the camera_jnt bone, so attach our view camera to that bone.
	var skeleton := _find_skeleton(model)
	if skeleton != null:
		for bone_index in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(bone_index).to_lower()
			if "camera_jnt" in bone_name:
				var attachment := BoneAttachment3D.new()
				attachment.name = "FPVCameraBoneAttachment"
				attachment.bone_idx = bone_index
				skeleton.add_child(attachment)
				fpv_camera = Camera3D.new()
				fpv_camera.name = "OnboardCamera"
				fpv_camera.position = Vector3(0.0, 0.0, 0.035)
				fpv_camera.scale = Vector3.ONE / maxf(model.scale.x, 0.001)
				fpv_camera.fov = 88.0
				fpv_camera.near = 0.02
				attachment.add_child(fpv_camera)
				camera_bone_found = true
				print("FPV camera attached to model bone: ", skeleton.get_bone_name(bone_index))
				break
	if not camera_bone_found:
		push_warning("camera_jnt bone not found; using a nose-position fallback camera.")
		fpv_camera = Camera3D.new()
		fpv_camera.name = "OnboardCameraFallback"
		fpv_camera.position = Vector3(0.0, 0.0, model_bounds.size.z * 0.43)
		fpv_camera.fov = 88.0
		fpv_camera.near = 0.02
		drone.add_child(fpv_camera)

func _setup_landing_gear() -> void:
	# The visible GLB already has four legs. Add matching foot colliders so the
	# rigid body rests on those feet instead of its central chassis collider.
	var half_x := maxf(model_bounds.size.x * 0.36, 0.25)
	var half_z := maxf(model_bounds.size.z * 0.36, 0.25)
	var foot_y := -model_bounds.size.y * 0.46
	var foot_radius := 0.075
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var foot := CollisionShape3D.new()
			foot.name = "LandingFoot_%s_%s" % [str(x_sign), str(z_sign)]
			var sphere := SphereShape3D.new()
			sphere.radius = foot_radius
			foot.shape = sphere
			foot.position = Vector3(half_x * x_sign, foot_y, half_z * z_sign)
			drone.add_child(foot)
	ground_rest_height = maxf(0.22, -foot_y + foot_radius + 0.015)
	target_altitude = maxf(target_altitude, ground_rest_height + 1.5)
	print("Landing gear colliders ready; rest height: ", ground_rest_height)
	if transparent_camera_parts > 0:
		print("Transparent camera mesh parts: ", transparent_camera_parts)
	else:
		push_warning("No separately named camera/lens mesh or surface was found; check imported mesh names.")

func _setup_cameras() -> void:
	orbit_pivot = Node3D.new()
	orbit_pivot.name = "ExternalCameraPivot"
	add_child(orbit_pivot)
	orbit_camera = Camera3D.new()
	orbit_camera.name = "ExternalCamera"
	orbit_camera.fov = 60.0
	orbit_pivot.add_child(orbit_camera)
	_update_orbit_camera()

func _deadzone(value: float, zone: float = 0.14) -> float:
	if absf(value) < zone:
		return 0.0
	return signf(value) * (absf(value) - zone) / (1.0 - zone)

func _process(_delta: float) -> void:
	_update_fpv_camera_orientation()

func _update_fpv_camera_orientation() -> void:
	if not is_instance_valid(fpv_camera) or not is_instance_valid(drone):
		return
	# Camera3D looks along local -Z. With the drone's nose on +Z, PI points forward.
	# Mouse right must look right; mouse down must look down.
	var camera_offset := Basis.from_euler(Vector3(fpv_pitch, PI - fpv_yaw, 0.0))
	fpv_camera.global_basis = drone.global_basis * camera_offset

func _physics_process(delta: float) -> void:
	if not is_instance_valid(drone):
		return

	# Keyboard: A = left bank, D = right bank; W/S = altitude; Left arrow = yaw left, Right arrow = yaw right.
	var pitch_input := float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))
	var roll_input := float(Input.is_key_pressed(KEY_A)) - float(Input.is_key_pressed(KEY_D))
	var altitude_input := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	# With the imported +Z nose axis, positive yaw torque around local +Y turns the +Z nose right; map the keys to that sign.
	var yaw_input := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))

	# Gamepad: left stick Y = height, X = yaw; right stick Y = pitch, X = roll.
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad_id: int = pads[0]
		yaw_input = -_deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_X))
		altitude_input = -_deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_Y))
		roll_input = _deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_X))
		pitch_input = -_deadzone(Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_Y))

	target_altitude = clampf(target_altitude + altitude_input * altitude_speed * delta, ground_rest_height, 12.0)
	var altitude_error := target_altitude - drone.global_position.y
	var vertical_speed_error := -drone.linear_velocity.y
	var close_to_ground := drone.global_position.y <= ground_rest_height + 0.07
	landed = close_to_ground and target_altitude <= ground_rest_height + 0.025 and absf(drone.linear_velocity.y) < 0.25

	var lift_accel := 0.0
	if motors_on and not landed:
		lift_accel = clampf(9.8 + altitude_error * 4.0 + vertical_speed_error * 3.0, 0.0, 18.0)
		drone.apply_central_force(Vector3.UP * drone.mass * lift_accel)

	# Body forward is +Z. W pitches the nose down into forward movement.
	var max_tilt := deg_to_rad(max_tilt_degrees)
	var right_axis := drone.global_basis.x
	var up_axis := drone.global_basis.y
	var forward_axis := drone.global_basis.z
	var local_up := drone.global_basis.inverse() * Vector3.UP
	var desired_pitch_rate := pitch_input * max_tilt * 1.35
	var desired_roll_rate := roll_input * max_tilt * 1.35
	var pitch_torque := (desired_pitch_rate - drone.angular_velocity.dot(right_axis)) * 3.0 + local_up.z * 5.0
	var roll_torque := (desired_roll_rate - drone.angular_velocity.dot(forward_axis)) * 3.0 - local_up.x * 5.0
	var yaw_torque := (yaw_input * max_yaw_rate - drone.angular_velocity.dot(up_axis)) * 2.6
	drone.apply_torque(right_axis * pitch_torque)
	drone.apply_torque(forward_axis * roll_torque)
	drone.apply_torque(up_axis * yaw_torque)

	var horizontal := Vector3(drone.linear_velocity.x, 0.0, drone.linear_velocity.z)
	if horizontal.length() > 9.0:
		horizontal = horizontal.normalized() * 9.0
		drone.linear_velocity.x = horizontal.x
		drone.linear_velocity.z = horizontal.z

	if landed:
		drone.linear_damp = 5.0
		drone.angular_damp = 8.0
		drone.angular_velocity = drone.angular_velocity.move_toward(Vector3.ZERO, delta * 2.5)
		if animation_player and animation_player.is_playing():
			animation_player.pause()
		active_motion_animation = ""
	else:
		drone.linear_damp = 1.8
		drone.angular_damp = 4.0
		var moving := horizontal.length() > 0.8 or absf(pitch_input) + absf(roll_input) > 0.2
		if motors_on and moving and flight_animation != "":
			_play_motion_animation(flight_animation)
		elif motors_on and not moving and hover_animation != "":
			_play_motion_animation(hover_animation)
		if animation_player == null or active_motion_animation == "":
			var rotor_speed := 10.0 + lift_accel * 1.2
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
		elif event.keycode == KEY_SPACE:
			motors_on = not motors_on
			if motors_on:
				landed = false
				target_altitude = maxf(drone.global_position.y, 1.2)
				if hover_animation != "":
					_play_motion_animation(hover_animation)
			else:
				target_altitude = ground_rest_height
				print("Motors OFF — descending to a stop on the ground.")
			print("Motors: ", "ON" if motors_on else "OFF")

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
			fpv_yaw = wrapf(fpv_yaw + motion.relative.x * 0.002, -PI, PI)
			fpv_pitch = clampf(fpv_pitch - motion.relative.y * 0.002, deg_to_rad(-65), deg_to_rad(65))
			_update_fpv_camera_orientation()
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
	print("Camera mode: ", "Onboard FPV" if fpv_mode else "External")

func _update_orbit_camera() -> void:
	if not is_instance_valid(orbit_pivot) or not is_instance_valid(orbit_camera):
		return
	orbit_pivot.global_position = drone.global_position
	orbit_pivot.rotation = Vector3(orbit_pitch, orbit_yaw, 0.0)
	# The drone's nose is +Z, so keep the follow camera behind it on -Z.
	orbit_camera.position = Vector3(0.0, 1.0, -orbit_distance)
	orbit_camera.look_at(drone.global_position + Vector3(0.0, 0.1, 0.0), Vector3.UP)

func _reset_drone() -> void:
	drone.global_position = Vector3(0.0, 2.0, 0.0)
	drone.global_rotation = Vector3.ZERO
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	target_altitude = 2.0
	motors_on = true
	landed = false
	fpv_yaw = 0.0
	fpv_pitch = 0.0
	_update_fpv_camera_orientation()
	orbit_yaw = 0.0
	orbit_pitch = -0.22
	orbit_distance = 5.0
	_update_orbit_camera()

func _print_controls() -> void:
	print("BAS: A/D bank left/right | W/S altitude | Up/Down pitch | Left/Right yaw left/right | mouse right/up looks right/up | SPACE motors | V external | R reset")
