extends CharacterBody3D

const WALK_SPEED := 5.5
const DASH_SPEED := 13.0
const DASH_DURATION := 0.18
const DASH_COOLDOWN := 0.9
const JUMP_VELOCITY := 5.5
const GRAVITY := 18.0
const PICKUP_DISTANCE := 4.5

var camera_pivot: Node3D
var camera: Camera3D
var left_hand_socket: Marker3D
var right_hand_socket: Marker3D
var left_cube: GameCube
var right_cube: GameCube
var active_hand := 0 # 0 — левая, 1 — правая
var pitch := -0.22
var mouse_sensitivity := 0.0025
var dash_time_left := 0.0
var dash_cooldown_left := 0.0
var dash_direction := Vector3.ZERO

func _ready() -> void:
	_build_character()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_character() -> void:
	var body_mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.8
	body_mesh.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#e5b46a")
	body_mesh.material_override = material
	body_mesh.position.y = 0.9
	add_child(body_mesh)

	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.8
	collider.shape = shape
	collider.position.y = 0.9
	add_child(collider)

	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0, 1.55, 0)
	add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 0.5, 6.5)
	camera.rotation.x = pitch
	camera.current = true
	camera_pivot.add_child(camera)

	left_hand_socket = Marker3D.new()
	left_hand_socket.name = "LeftHand"
	left_hand_socket.position = Vector3(-0.65, 1.05, -0.95)
	add_child(left_hand_socket)
	right_hand_socket = Marker3D.new()
	right_hand_socket.name = "RightHand"
	right_hand_socket.position = Vector3(0.65, 1.05, -0.95)
	add_child(right_hand_socket)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch = clamp(pitch - event.relative.y * mouse_sensitivity, -0.9, 0.35)
		camera.rotation.x = pitch
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	dash_time_left = maxf(0.0, dash_time_left - delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()

	# Shift запускает короткий рывок, а не постоянный бег.
	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0:
		dash_direction = direction if direction.length() > 0.01 else -global_transform.basis.z
		dash_direction.y = 0.0
		dash_direction = dash_direction.normalized()
		dash_time_left = DASH_DURATION
		dash_cooldown_left = DASH_COOLDOWN

	if dash_time_left > 0.0:
		velocity.x = dash_direction.x * DASH_SPEED
		velocity.z = dash_direction.z * DASH_SPEED
	elif direction.length() > 0.01:
		velocity.x = direction.x * WALK_SPEED
		velocity.z = direction.z * WALK_SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, WALK_SPEED * 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, WALK_SPEED * 7.0 * delta)
	move_and_slide()

	if Input.is_action_just_pressed("switch_hand"):
		active_hand = 1 - active_hand
		_set_status("Активная рука: %s." % _active_hand_name())
	if Input.is_action_just_pressed("interact"):
		_interact_with_cube()
	if Input.is_action_just_pressed("drop"):
		_drop_active_cube(true)

func _active_hand_name() -> String:
	return "правая" if active_hand == 1 else "левая"

func _get_active_cube() -> GameCube:
	return right_cube if active_hand == 1 else left_cube

func _set_active_cube(cube: GameCube) -> void:
	if active_hand == 1:
		right_cube = cube
	else:
		left_cube = cube

func _get_active_socket() -> Marker3D:
	return right_hand_socket if active_hand == 1 else left_hand_socket

func _interact_with_cube() -> void:
	if is_instance_valid(_get_active_cube()):
		_drop_active_cube(false)
		return

	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * PICKUP_DISTANCE)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_set_status("Не вижу куб. Подойдите ближе и наведите на него камеру.")
		return

	var target = hit.collider
	if target is GameCube:
		var cube := target as GameCube
		if cube.carried or cube.is_queued_for_deletion():
			return
		_set_active_cube(cube)
		cube.set_carried(true, _get_active_socket())
		_set_status("%s рука: %s. F — сменить руку, E — положить, Q — бросить." % [_active_hand_name().capitalize(), cube.cube_display_name])
	else:
		_set_status("Это нельзя подобрать.")

func _drop_active_cube(throw_it: bool) -> void:
	var cube := _get_active_cube()
	if not is_instance_valid(cube):
		_set_status("В активной руке нет куба.")
		return
	_set_active_cube(null)
	cube.set_carried(false, null)
	cube.global_position = _get_active_socket().global_position
	if throw_it:
		cube.apply_central_impulse(-camera.global_transform.basis.z * 7.0 + Vector3.UP * 2.0)
		_set_status("Куб выброшен! Попробуйте попасть им в другой куб.")
	else:
		_set_status("Куб отпущен.")

func _set_status(message: String) -> void:
	var root := get_tree().current_scene
	if root != null and root.has_method("set_status"):
		root.call("set_status", message)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
