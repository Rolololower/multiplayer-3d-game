extends CharacterBody3D
class_name IslandGuardian

const MAX_HEALTH := 120.0
const MOVE_SPEED := 2.6
const GRAVITY := 18.0
const DETECT_RADIUS := 15.0
const ATTACK_DISTANCE := 2.25
const ATTACK_DAMAGE := 14.0
const ATTACK_INTERVAL := 1.35
const FLASH_DURATION := 0.14

var health := MAX_HEALTH
var target: CharacterBody3D
var attack_timer := 0.0
var flash_timer := 0.0
var dead := false
var health_label: Label3D
var armor_material: StandardMaterial3D
var base_armor_color := Color("#343d50")

func _ready() -> void:
	name = "Guardian"
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.25
	_build_guardian()

func set_target(player: CharacterBody3D) -> void:
	target = player

func _physics_process(delta: float) -> void:
	if dead:
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		if flash_timer == 0.0 and is_instance_valid(armor_material):
			armor_material.albedo_color = base_armor_color

	if not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * delta)
		velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * delta)
		_apply_gravity(delta)
		move_and_slide()
		return

	var offset := target.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance <= DETECT_RADIUS and distance > ATTACK_DISTANCE:
		var direction := offset.normalized()
		velocity.x = direction.x * MOVE_SPEED
		velocity.z = direction.z * MOVE_SPEED
		look_at(global_position + direction, Vector3.UP)
	elif distance <= ATTACK_DISTANCE:
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * 2.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * 2.0 * delta)
		if attack_timer <= 0.0 and target.has_method("take_damage"):
			target.call("take_damage", ATTACK_DAMAGE)
			attack_timer = ATTACK_INTERVAL
			_flash(Color("#ff574d"))
	else:
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * delta)
		velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * delta)

	_apply_gravity(delta)
	move_and_slide()

func take_damage(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_update_health_label()
	_flash(Color("#fff0a6"))
	if health <= 0.0:
		dead = true
		velocity = Vector3.ZERO
		var root := get_tree().current_scene
		if root != null and root.has_method("on_guardian_defeated"):
			root.call("on_guardian_defeated", global_position)
		queue_free()

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.1

func _build_guardian() -> void:
	armor_material = StandardMaterial3D.new()
	armor_material.albedo_color = base_armor_color
	armor_material.metallic = 0.72
	armor_material.roughness = 0.42

	var dark_material := StandardMaterial3D.new()
	dark_material.albedo_color = Color("#1c2635")
	dark_material.metallic = 0.5
	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color("#ff493e")
	eye_material.emission_enabled = true
	eye_material.emission = Color("#ff251e")
	eye_material.emission_energy_multiplier = 2.5

	_add_part(Vector3(0, 1.25, 0), Vector3(1.7, 2.0, 1.15), armor_material)
	_add_part(Vector3(0, 2.55, 0), Vector3(1.35, 1.1, 1.1), armor_material)
	_add_part(Vector3(0, 3.15, 0), Vector3(0.9, 0.22, 0.9), dark_material)
	_add_part(Vector3(-0.34, 2.65, -0.57), Vector3(0.18, 0.16, 0.08), eye_material)
	_add_part(Vector3(0.34, 2.65, -0.57), Vector3(0.18, 0.16, 0.08), eye_material)
	_add_part(Vector3(-1.0, 1.2, 0), Vector3(0.55, 1.65, 0.65), armor_material)
	_add_part(Vector3(1.0, 1.2, 0), Vector3(0.55, 1.65, 0.65), armor_material)

	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.8
	capsule.height = 3.2
	collision.shape = capsule
	collision.position.y = 1.6
	add_child(collision)

	health_label = Label3D.new()
	health_label.text = "GUARDIAN 120 / 120"
	health_label.font_size = 26
	health_label.pixel_size = 0.009
	health_label.position = Vector3(0, 3.8, 0)
	health_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_label.modulate = Color("#ff8178")
	add_child(health_label)

func _add_part(at: Vector3, dimensions: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	part.mesh = mesh
	part.position = at
	part.material_override = material
	add_child(part)

func _update_health_label() -> void:
	if is_instance_valid(health_label):
		health_label.text = "GUARDIAN %d / %d" % [int(ceil(health)), int(MAX_HEALTH)]

func _flash(color: Color) -> void:
	if not is_instance_valid(armor_material):
		return
	armor_material.albedo_color = color
	flash_timer = FLASH_DURATION
