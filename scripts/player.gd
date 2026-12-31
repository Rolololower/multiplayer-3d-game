extends CharacterBody3D

const WALK_SPEED := 5.5
const RUN_SPEED := 8.5
const JUMP_VELOCITY := 5.5
const GRAVITY := 18.0
const PICKUP_DISTANCE := 4.5

var camera_pivot: Node3D
var camera: Camera3D
var hand_socket: Marker3D
var held_cube: RigidBody3D
var pitch := -0.22
var mouse_sensitivity := 0.0025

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

	hand_socket = Marker3D.new()
	hand_socket.name = "HandSocket"
	hand_socket.position = Vector3(0.65, 1.1, -1.0)
	add_child(hand_socket)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch = clamp(pitch - event.relative.y * mouse_sensitivity, -0.9, 0.35)
		camera.rotation.x = pitch
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()
	var speed := RUN_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	if direction.length() > 0.01:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, WALK_SPEED * 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, WALK_SPEED * 7.0 * delta)
	move_and_slide()

	if Input.is_action_just_pressed("interact"):
		_interact_with_cube()
	if Input.is_action_just_pressed("drop") and held_cube:
		_drop_cube(true)

func _interact_with_cube() -> void:
	if held_cube:
		_drop_cube(false)
		return
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * PICKUP_DISTANCE)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		get_tree().current_scene.set_status("Рядом нет куба. Подойдите ближе и посмотрите на него.")
		return
	var target = hit.collider
	if target is RigidBody3D and target.has_method("set_carried"):
		held_cube = target
		held_cube.set_carried(true, hand_socket)
		get_tree().current_scene.set_status("В руках: %s. Нажмите E, чтобы положить, или Q, чтобы бросить." % held_cube.cube_display_name)
	else:
		get_tree().current_scene.set_status("Это нельзя подобрать.")

func _drop_cube(throw_it: bool) -> void:
	if not is_instance_valid(held_cube):
		held_cube = null
		return
	var cube := held_cube
	held_cube = null
	cube.set_carried(false, null)
	cube.global_position = hand_socket.global_position
	if throw_it:
		cube.apply_central_impulse(-camera.global_transform.basis.z * 7.0 + Vector3.UP * 2.0)
		get_tree().current_scene.set_status("Куб выброшен. Попробуйте попасть им в другой куб!")
	else:
		get_tree().current_scene.set_status("Куб отпущен.")

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
