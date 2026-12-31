extends CharacterBody3D

const SPEED := 6.0
const JUMP_VELOCITY := 5.0
const GRAVITY := 14.0
const SEND_INTERVAL := 0.05

var player_id: int = 1
var send_timer := 0.0
var remote_target_position := Vector3.ZERO
var remote_target_yaw := 0.0
var is_local_player := false

func _ready() -> void:
	_build_visuals()
	remote_target_position = global_position

func setup(id: int, local_player: bool) -> void:
	player_id = id
	is_local_player = local_player
	name = "Player_%d" % id

func _build_visuals() -> void:
	var body_mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.8
	body_mesh.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.18 + float(player_id % 3) * 0.2, 0.55, 0.9 - float(player_id % 2) * 0.25)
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
	var label := Label3D.new()
	label.text = "Игрок %d" % player_id
	label.position.y = 2.0
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	add_child(label)
	if is_local_player:
		var follow_camera := Camera3D.new()
		follow_camera.position = Vector3(0, 3.2, 6.5)
		follow_camera.rotation_degrees = Vector3(-18, 0, 0)
		follow_camera.current = true
		add_child(follow_camera)

func _physics_process(delta: float) -> void:
	if is_local_player:
		_process_local_movement(delta)
	else:
		global_position = global_position.lerp(remote_target_position, min(1.0, delta * 12.0))
		rotation.y = lerp_angle(rotation.y, remote_target_yaw, min(1.0, delta * 12.0))

func _process_local_movement(delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	input_dir.y = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	var direction := Vector3(input_dir.x, 0.0, input_dir.y).normalized()
	if direction.length() > 0.01:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
		rotation.y = atan2(-direction.x, -direction.z)
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED * 5.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, SPEED * 5.0 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	move_and_slide()
	send_timer += delta
	if send_timer >= SEND_INTERVAL and multiplayer.has_multiplayer_peer():
		send_timer = 0.0
		rpc_unreliable("receive_transform", global_position, rotation.y)

@rpc("any_peer", "call_remote", "unreliable")
func receive_transform(pos: Vector3, yaw: float) -> void:
	if is_local_player:
		return
	remote_target_position = pos
	remote_target_yaw = yaw
	# The dedicated server relays client movement to all other players.
	if multiplayer.is_server():
		rpc_unreliable("receive_transform", pos, yaw)
