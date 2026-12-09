extends Node3D
## Runtime viewer for the animated drone GLB.
## Put the model at res://assets/drone_gltf.glb (see README).

@export var model_path: String = "res://assets/drone_gltf.glb"
@export var orbit_distance: float = 7.0
@export var min_distance: float = 2.0
@export var max_distance: float = 18.0
@export var orbit_sensitivity: float = 0.008
@export var zoom_step: float = 0.8
@export var move_speed: float = 3.0
@export var pitch_min: float = -0.15
@export var pitch_max: float = 1.15

var _model: Node3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _animation_player: AnimationPlayer
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.35
var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO
var _camera_target: Vector3 = Vector3.ZERO

func _ready() -> void:
	_setup_environment()
	_load_model()
	_setup_camera()
	_print_controls()

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.62, 0.75)
	environment.ambient_light_energy = 0.7
	world.environment = environment
	add_child(world)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
	key_light.light_energy = 1.5
	key_light.shadow_enabled = true
	add_child(key_light)

func _load_model() -> void:
	if not ResourceLoader.exists(model_path):
		push_warning("Drone model not found at %s. Add the GLB and restart." % model_path)
		return

	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Could not load drone model as a PackedScene: " + model_path)
		return

	_model = packed.instantiate() as Node3D
	if _model == null:
		push_error("The GLB root is not a Node3D.")
		return
	add_child(_model)
	_find_animation_player(_model)
	if _animation_player != null:
		print("Drone animations: ", _animation_player.get_animation_list())
		_play_first_available(["hover", "Hover", "Armature|hover"])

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
	_camera_pivot.add_child(_camera)
	_update_camera()

func _update_camera() -> void:
	if _camera_pivot == null:
		return
	_camera_pivot.position = _camera_target
	_camera_pivot.rotation = Vector3(_orbit_pitch, _orbit_yaw, 0.0)
	if _camera != null:
		_camera.position = Vector3(0.0, 0.0, orbit_distance)
		_camera.look_at(_camera_target)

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
			KEY_ESCAPE:
				_dragging = false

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
		_model.position += direction * move_speed * delta
		_camera_target += direction * move_speed * delta
		_update_camera()

func _play_first_available(candidates: Array[String]) -> void:
	if _animation_player == null:
		push_warning("No AnimationPlayer was found in the imported drone model.")
		return
	for animation_name in candidates:
		if _animation_player.has_animation(animation_name):
			_animation_player.play(animation_name)
			print("Playing animation: ", animation_name)
			return
	var available := _animation_player.get_animation_list()
	if not available.is_empty():
		push_warning("Requested animation not found. Available animations: %s" % str(available))
	else:
		push_warning("The model contains no animations.")

func _reset_camera() -> void:
	_orbit_yaw = 0.0
	_orbit_pitch = 0.35
	orbit_distance = 7.0
	_camera_target = Vector3.ZERO
	_update_camera()

func _print_controls() -> void:
	print("BAS controls: RMB drag = orbit | mouse wheel = zoom | WASD/QE = move drone")
	print("1 = hover | 2 = exploded_view | 3 = step_by_step | R = reset camera")
