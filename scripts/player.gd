extends CharacterBody3D

const WALK_SPEED := 5.5
const DASH_SPEED := 13.0
const DASH_DURATION := 0.18
const DASH_COOLDOWN := 0.9
const JUMP_VELOCITY := 5.5
const MAX_UPWARD_SPEED := 7.0
const GRAVITY := 24.0
const TERMINAL_VELOCITY := 48.0
const GROUND_ACCELERATION := 32.0
const AIR_ACCELERATION := 10.0
const GROUND_FRICTION := 38.0
const JUMP_BUFFER_TIME := 0.12
const COYOTE_TIME := 0.10
const PICKUP_DISTANCE := 4.5

var camera_pivot: Node3D
var camera: Camera3D
var body_mesh: MeshInstance3D
var camera_distance := 4.0
const CAMERA_MIN_DISTANCE := 0.05
const CAMERA_MAX_DISTANCE := 4.0
const CAMERA_ZOOM_STEP := 0.6
var left_hand_socket: Marker3D
var right_hand_socket: Marker3D
var left_cube: GameCube
var right_cube: GameCube
var active_hand := 0 # 0 — левая, 1 — правая
var pitch := -0.22
var mouse_sensitivity := 0.0025
var dash_time_left := 0.0
var dash_cooldown_left := 0.0
var health := 100.0
var damage_invulnerability := 0.0
const MAX_HEALTH := 100.0
var dash_direction := Vector3.ZERO
var jump_buffer_left := 0.0
var coyote_time_left := 0.0
var inventory_root: Node3D
var inventory_slots: Array[GameCube] = []
var inventory_capacity := 1
const INVENTORY_MAX_SLOTS := 6

func _ready() -> void:
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(46.0)
	safe_margin = 0.02
	_build_character()
	_build_inventory()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_character() -> void:
	body_mesh = MeshInstance3D.new()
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
	camera.position = Vector3(0, 0.35, 4.0)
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

func _build_inventory() -> void:
	inventory_root = Node3D.new()
	inventory_root.name = "InventoryStorage"
	add_child(inventory_root)
	inventory_slots.resize(INVENTORY_MAX_SLOTS)
	_update_inventory_hud()

func unlock_next_inventory_slot() -> bool:
	if inventory_capacity >= INVENTORY_MAX_SLOTS:
		return false
	inventory_capacity += 1
	_update_inventory_hud()
	_set_status("Открыт слот инвентаря %d из %d." % [inventory_capacity, INVENTORY_MAX_SLOTS])
	return true

func _update_inventory_hud() -> void:
	var descriptions: Array[String] = []
	for i in range(INVENTORY_MAX_SLOTS):
		if i >= inventory_capacity:
			descriptions.append("%d: 🔒" % [i + 1])
		elif is_instance_valid(inventory_slots[i]):
			descriptions.append("%d: %s" % [i + 1, inventory_slots[i].cube_display_name])
		else:
			descriptions.append("%d: —" % [i + 1])
	var root := get_tree().current_scene
	if root != null and root.has_method("set_inventory_status"):
		root.call("set_inventory_status", "Инвентарь (%d/%d): %s" % [inventory_capacity, INVENTORY_MAX_SLOTS, " | ".join(descriptions)])

func _use_special_cube() -> void:
	var cube := _get_active_cube()
	if not is_instance_valid(cube):
		_set_status("Возьми специальный куб в активную руку.")
		return
	if cube.cube_kind != "InventoryCore":
		_set_status("Этот куб нельзя использовать для расширения инвентаря.")
		return
	if inventory_capacity >= INVENTORY_MAX_SLOTS:
		_set_status("Инвентарь уже достиг максимума — 6 слотов.")
		return
	var unlocked_slot := inventory_capacity + 1
	_set_active_cube(null)
	cube.queue_free()
	unlock_next_inventory_slot()
	_set_status("Ядро расширения использовано! Открыт слот %d из %d." % [unlocked_slot, INVENTORY_MAX_SLOTS])

func _store_active_cube() -> void:
	var cube := _get_active_cube()
	if not is_instance_valid(cube):
		_set_status("В активной руке нет куба для инвентаря.")
		return
	var free_slot := -1
	for i in range(inventory_capacity):
		if not is_instance_valid(inventory_slots[i]):
			free_slot = i
			break
	if free_slot == -1:
		_set_status("Инвентарь заполнен. Откройте дополнительные слоты или освободите место.")
		return
	_set_active_cube(null)
	cube.set_carried(false, null)
	cube.stored_collision_layer = cube.collision_layer
	cube.stored_collision_mask = cube.collision_mask
	cube.collision_layer = 0
	cube.collision_mask = 0
	cube.linear_velocity = Vector3.ZERO
	cube.angular_velocity = Vector3.ZERO
	cube.reparent(inventory_root)
	cube.position = Vector3.ZERO
	cube.freeze = true
	cube.visible = false
	inventory_slots[free_slot] = cube
	_update_inventory_hud()
	_set_status("%s помещён в слот %d." % [cube.cube_display_name, free_slot + 1])

func _retrieve_inventory_cube(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= inventory_capacity:
		return
	if is_instance_valid(_get_active_cube()):
		_set_status("Сначала освободи активную руку.")
		return
	var cube := inventory_slots[slot_index]
	if not is_instance_valid(cube):
		_set_status("Этот слот пуст.")
		return
	inventory_slots[slot_index] = null
	cube.collision_layer = cube.stored_collision_layer
	cube.collision_mask = cube.stored_collision_mask
	_set_active_cube(cube)
	cube.visible = true
	cube.set_carried(true, _get_active_socket())
	_update_inventory_hud()
	_set_status("%s взят из слота %d." % [cube.cube_display_name, slot_index + 1])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch = clamp(pitch - event.relative.y * mouse_sensitivity, -0.9, 0.35)
		camera.rotation.x = pitch
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = maxf(CAMERA_MIN_DISTANCE, camera_distance - CAMERA_ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = minf(CAMERA_MAX_DISTANCE, camera_distance + CAMERA_ZOOM_STEP)

func take_damage(amount: float) -> void:
	if amount <= 0.0 or damage_invulnerability > 0.0:
		return
	health = maxf(0.0, health - amount)
	damage_invulnerability = 0.75
	if health <= 0.0:
		health = MAX_HEALTH
		global_position = Vector3(0, 1.25, 4)
		velocity = Vector3.ZERO
		_set_status("Страж одолел тебя. Ты вернулся на стартовую площадку.")
	else:
		_set_status("Удар Стража! Здоровье: %d / %d." % [int(health), int(MAX_HEALTH)])

func _physics_process(delta: float) -> void:
	damage_invulnerability = maxf(0.0, damage_invulnerability - delta)
	var camera_target := Vector3(0, lerpf(0.05, 0.35, camera_distance / CAMERA_MAX_DISTANCE), camera_distance)
	camera.position = camera.position.lerp(camera_target, minf(1.0, delta * 12.0))
	body_mesh.visible = camera_distance > 0.65
	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	dash_time_left = maxf(0.0, dash_time_left - delta)

	if Input.is_action_just_pressed("jump"):
		jump_buffer_left = JUMP_BUFFER_TIME
	else:
		jump_buffer_left = maxf(0.0, jump_buffer_left - delta)
	if is_on_floor():
		coyote_time_left = COYOTE_TIME
	else:
		coyote_time_left = maxf(0.0, coyote_time_left - delta)

	if jump_buffer_left > 0.0 and coyote_time_left > 0.0:
		velocity.y = JUMP_VELOCITY
		jump_buffer_left = 0.0
		coyote_time_left = 0.0
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_VELOCITY)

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
		var acceleration := GROUND_ACCELERATION if is_on_floor() else AIR_ACCELERATION
		var target_velocity := direction * WALK_SPEED
		velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
		velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)
	else:
		var friction := GROUND_FRICTION if is_on_floor() else GROUND_ACCELERATION * 0.25
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
	move_and_slide()

	if Input.is_action_just_pressed("switch_hand"):
		active_hand = 1 - active_hand
		_set_status("Активная рука: %s." % _active_hand_name())
	if Input.is_action_just_pressed("interact"):
		_interact_with_cube()
	if Input.is_action_just_pressed("drop"):
		_drop_active_cube(true)
	if Input.is_action_just_pressed("store_inventory"):
		_store_active_cube()
	if Input.is_action_just_pressed("use_special_cube"):
		_use_special_cube()
	for i in range(6):
		if Input.is_action_just_pressed("inventory_slot_%d" % [i + 1]):
			_retrieve_inventory_cube(i)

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
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * PICKUP_DISTANCE)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_set_status("Не вижу куб. Подойдите ближе и наведите на него камеру.")
		return

	var target = hit.collider
	if target is CollisionObject3D and target.has_meta("station_type"):
		var root := get_tree().current_scene
		if root != null and root.has_method("interact_station"):
			root.call("interact_station", str(target.get_meta("station_type")), self)
		return
	if is_instance_valid(_get_active_cube()):
		_drop_active_cube(false)
		return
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
