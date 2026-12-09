extends Node3D
## BAS drone viewer. Loads the supplied GLB when present; otherwise creates
## a visible procedural quadcopter so the project never opens to an empty scene.

@export_file("*.glb") var model_path: String = "res://assets/drone_gltf.glb"
@export var orbit_distance: float = 7.0
@export var min_distance: float = 2.0
@export var max_distance: float = 18.0
@export var orbit_sensitivity: float = 0.008
@export var zoom_step: float = 0.8
@export var move_speed: float = 3.0
@export var pitch_min: float = -1.15
@export var pitch_max: float = 0.15

var _model: Node3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _animation_player: AnimationPlayer
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = -0.35
var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO
var _camera_target: Vector3 = Vector3(0.0, 1.0, 0.0)

func _ready() -> void:
	_setup_environment()
	_setup_ground()
	_load_model()
	_setup_camera()
	_print_controls()

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.035, 0.07, 0.13)
	sky_material.sky_horizon_color = Color(0.24, 0.34, 0.48)
	sky_material.ground_bottom_color = Color(0.035, 0.045, 0.06)
	sky_material.ground_horizon_color = Color(0.18, 0.22, 0.29)
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.65, 0.82)
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	key_light.light_color = Color(0.78, 0.86, 1.0)
	key_light.light_energy = 1.6
	key_light.shadow_enabled = true
	add_child(key_light)

func _setup_ground() -> void:
	var floor := MeshInstance3D.new()
	floor.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor.mesh = plane
	floor.position.y = -0.12
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.075, 0.095, 0.12)
	ground_material.roughness = 0.92
	floor.material_override = ground_material
	add_child(floor)

func _load_model() -> void:
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			_model = packed.instantiate() as Node3D
			if _model != null:
				_model.name = "ImportedDrone"
				add_child(_model)
				_find_animation_player(_model)
				if _animation_player != null:
					print("Drone animations: ", _animation_player.get_animation_list())
					_play_first_available(["hover", "Hover", "Armature|hover"])
				return
		push_warning("Could not instantiate GLB. Using the built-in preview drone.")
	else:
		print("No GLB found at ", model_path, " — showing built-in preview drone.")
	_create_preview_drone()

func _create_preview_drone() -> void:
	_model = Node3D.new()
	_model.name = "PreviewDrone"
	add_child(_model)

	var body_material := _material(Color(0.12, 0.19, 0.27), 0.32, 0.72)
	var accent_material := _material(Color(0.08, 0.55, 0.95), 0.28, 0.8)
	var rotor_material := _material(Color(0.035, 0.045, 0.06), 0.42, 0.45)
	var lens_material := _material(Color(0.015, 0.025, 0.04), 0.12, 0.9)

	_add_box(_model, "Central fuselage", Vector3(0.95, 0.28, 0.72), Vector3(0.0, 1.0, 0.0), body_material)
	_add_box(_model, "Top accent", Vector3(0.52, 0.055, 0.42), Vector3(0.0, 1.17, 0.0), accent_material)
	_add_box(_model, "Front camera housing", Vector3(0.3, 0.22, 0.18), Vector3(0.0, 0.91, -0.42), body_material)
	_add_sphere(_model, "Camera lens", 0.085, Vector3(0.0, 0.92, -0.525), lens_material)

	var arm_positions: Array[Vector3] = [
		Vector3(-1.0, 1.0, -0.9),
		Vector3(1.0, 1.0, -0.9),
		Vector3(-1.0, 1.0, 0.9),
		Vector3(1.0, 1.0, 0.9)
	]
	for i in range(arm_positions.size()):
		var p: Vector3 = arm_positions[i]
		var arm := _add_box(_model, "Motor arm %d" % (i + 1), Vector3(1.35, 0.095, 0.12), Vector3(p.x * 0.48, 1.0, p.z * 0.48), body_material)
		arm.rotation.y = atan2(p.z, p.x)
		_add_cylinder(_model, "Motor %d" % (i + 1), 0.16, 0.2, Vector3(p.x, 1.0, p.z), accent_material)
		_add_cylinder(_model, "Rotor %d" % (i + 1), 0.47, 0.035, Vector3(p.x, 1.14, p.z), rotor_material)

	_add_box(_model, "Landing skid left", Vector3(0.08, 0.36, 0.9), Vector3(-0.34, 0.69, 0.0), rotor_material)
	_add_box(_model, "Landing skid right", Vector3(0.08, 0.36, 0.9), Vector3(0.34, 0.69, 0.0), rotor_material)

func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

func _add_box(parent: Node3D, node_name: String, dimensions: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = dimensions
	mesh_instance.mesh = box
	mesh_instance.position = at
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_cylinder(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	mesh_instance.mesh = cylinder
	mesh_instance.position = at
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_sphere(parent: Node3D, node_name: String, radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh_instance.mesh = sphere
	mesh_instance.position = at
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance

func _find_animation_player(node: Node) -> void:
	if node is AnimationPlayer:
		_animation_player = node as AnimationPlayer
		return
	for child in node.get_children():
		_find_animation_player(child)
		if _animation_player != null:
			return

func _setup_camera() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraOrbit"
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.name = "DroneCamera"
	_camera.position = Vector3(0.0, 0.0, orbit_distance)
	_camera.current = true
	_camera.fov = 55.0
	_camera.near = 0.05
	_camera.far = 250.0
	_camera_pivot.add_child(_camera)
	_update_camera()

func _update_camera() -> void:
	if _camera_pivot == null:
		return
	_camera_pivot.position = _camera_target
	_camera_pivot.rotation = Vector3(_orbit_pitch, _orbit_yaw, 0.0)
	if _camera != null:
		_camera.position = Vector3(0.0, 0.0, orbit_distance)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mouse_button.pressed
			_last_mouse = mouse_button.position
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit_distance = maxf(min_distance, orbit_distance - zoom_step)
			_update_camera()
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit_distance = minf(max_distance, orbit_distance + zoom_step)
			_update_camera()
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		var mouse_delta: Vector2 = motion.position - _last_mouse
		_last_mouse = motion.position
		_orbit_yaw -= mouse_delta.x * orbit_sensitivity
		_orbit_pitch = clampf(_orbit_pitch - mouse_delta.y * orbit_sensitivity, pitch_min, pitch_max)
		_update_camera()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		match key_event.keycode:
			KEY_1:
				_play_first_available(["hover", "Hover"])
			KEY_2:
				_play_first_available(["exploded_view", "Exploded_View", "Exploded View"])
			KEY_3:
				_play_first_available(["step_by_step", "Step_by_step", "Step By Step"])
			KEY_R:
				_reset_camera()

func _process(delta: float) -> void:
	if _model == null:
		return
	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		direction.z += 1.0
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		direction.x += 1.0
	if Input.is_key_pressed(KEY_E):
		direction.y += 1.0
	if Input.is_key_pressed(KEY_Q):
		direction.y -= 1.0
	if direction.length_squared() > 0.0:
		direction = direction.normalized()
		var movement := direction * move_speed * delta
		_model.position += movement
		_camera_target += movement
		_update_camera()

func _play_first_available(candidates: Array[String]) -> void:
	if _animation_player == null:
		push_warning("No AnimationPlayer was found. Add the animated GLB to assets.")
		return
	for animation_name in candidates:
		if _animation_player.has_animation(animation_name):
			_animation_player.play(animation_name)
			print("Playing animation: ", animation_name)
			return
	var available := _animation_player.get_animation_list()
	push_warning("Animation not found. Available animations: %s" % str(available))

func _reset_camera() -> void:
	_orbit_yaw = 0.0
	_orbit_pitch = -0.35
	orbit_distance = 7.0
	_camera_target = Vector3(0.0, 1.0, 0.0)
	_update_camera()

func _print_controls() -> void:
	print("BAS controls: RMB drag = orbit | mouse wheel = zoom | WASD/QE = move drone")
	print("1 = hover | 2 = exploded_view | 3 = step_by_step | R = reset camera")
