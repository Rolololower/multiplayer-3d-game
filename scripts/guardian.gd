extends CharacterBody3D
class_name IslandGuardian

const MAX_HEALTH := 600.0
const MOVE_SPEED := 16.0
const GRAVITY := 18.0
const DETECT_RADIUS := 15.0
const ATTACK_DISTANCE := 2.8
const ATTACK_DAMAGE := 40.0
const ATTACK_INTERVAL := 1.2
const FLASH_DURATION := 0.14

var health := MAX_HEALTH
var target: CharacterBody3D
var attack_timer := 0.0
var flash_timer := 0.0
var dead := false
var health_label: Label3D
var armor_material: StandardMaterial3D
var sword_root: Node3D
var base_armor_color := Color("#e8edf2")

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
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * 3.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * 3.0 * delta)
		if attack_timer <= 0.0 and target.has_method("take_damage"):
			_swing_sword()
			target.call("take_damage", ATTACK_DAMAGE)
			attack_timer = ATTACK_INTERVAL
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
	armor_material.metallic = 0.12
	armor_material.roughness = 0.78

	var metal_material := StandardMaterial3D.new()
	metal_material.albedo_color = Color("#687582")
	metal_material.metallic = 0.82
	metal_material.roughness = 0.34
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color("#9ba3aa")
	head_material.roughness = 0.92
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color("#28313a")
	var cross_material := StandardMaterial3D.new()
	cross_material.albedo_color = Color("#bd3038")
	var blade_material := StandardMaterial3D.new()
	blade_material.albedo_color = Color("#dce8f0")
	blade_material.metallic = 0.95
	blade_material.roughness = 0.18
	var hilt_material := StandardMaterial3D.new()
	hilt_material.albedo_color = Color("#4b3428")
	hilt_material.metallic = 0.45

	# White armor, gray head, dark simple face and red cross.
	_add_part(Vector3(0, 1.25, 0), Vector3(1.55, 1.75, 0.9), armor_material)
	_add_part(Vector3(0, 2.42, 0), Vector3(0.82, 0.88, 0.82), head_material)
	_add_part(Vector3(-0.18, 2.52, -0.425), Vector3(0.09, 0.07, 0.025), face_material)
	_add_part(Vector3(0.18, 2.52, -0.425), Vector3(0.09, 0.07, 0.025), face_material)
	_add_part(Vector3(0, 1.32, -0.47), Vector3(0.22, 0.82, 0.045), cross_material)
	_add_part(Vector3(0, 1.32, -0.50), Vector3(0.78, 0.22, 0.05), cross_material)

	# White limbs with metal plates on arms and legs.
	_add_part(Vector3(-0.98, 1.25, 0), Vector3(0.48, 1.35, 0.5), armor_material)
	_add_part(Vector3(0.98, 1.25, 0), Vector3(0.48, 1.35, 0.5), armor_material)
	_add_part(Vector3(-0.98, 1.35, -0.27), Vector3(0.52, 0.3, 0.12), metal_material)
	_add_part(Vector3(0.98, 1.35, -0.27), Vector3(0.52, 0.3, 0.12), metal_material)
	_add_part(Vector3(-0.42, 0.38, 0), Vector3(0.52, 0.78, 0.58), armor_material)
	_add_part(Vector3(0.42, 0.38, 0), Vector3(0.52, 0.78, 0.58), armor_material)
	_add_part(Vector3(-0.42, 0.38, -0.31), Vector3(0.55, 0.22, 0.12), metal_material)
	_add_part(Vector3(0.42, 0.38, -0.31), Vector3(0.55, 0.22, 0.12), metal_material)

	# Sword held in the right hand.
	sword_root = Node3D.new()
	sword_root.position = Vector3(1.18, 1.05, -0.12)
	add_child(sword_root)
	_add_sword_part(sword_root, Vector3(0, -0.05, 0), Vector3(0.13, 0.62, 0.13), hilt_material)
	_add_sword_part(sword_root, Vector3(0, 0.28, 0), Vector3(0.62, 0.12, 0.16), hilt_material)
	_add_sword_part(sword_root, Vector3(0, 1.05, 0), Vector3(0.22, 1.45, 0.09), blade_material)

	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.8
	capsule.height = 3.2
	collision.shape = capsule
	collision.position.y = 1.6
	add_child(collision)

	health_label = Label3D.new()
	health_label.text = "GUARDIAN 600 / 600"
	health_label.font_size = 26
	health_label.pixel_size = 0.009
	health_label.position = Vector3(0, 3.35, 0)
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

func _add_sword_part(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	part.mesh = mesh
	part.position = at
	part.material_override = material
	parent.add_child(part)

func _swing_sword() -> void:
	if not is_instance_valid(sword_root):
		return
	var tween := create_tween()
	tween.tween_property(sword_root, "rotation:z", -1.0, 0.09)
	tween.tween_property(sword_root, "rotation:z", 0.85, 0.18)
	tween.tween_property(sword_root, "rotation:z", 0.0, 0.13)

func _update_health_label() -> void:
	if is_instance_valid(health_label):
		health_label.text = "GUARDIAN %d / %d" % [int(ceil(health)), int(MAX_HEALTH)]

func _flash(color: Color) -> void:
	if not is_instance_valid(armor_material):
		return
	armor_material.albedo_color = color
	flash_timer = FLASH_DURATION
